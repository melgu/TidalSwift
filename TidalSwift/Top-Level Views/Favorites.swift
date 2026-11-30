//
//  Favorites.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 21.08.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "Favorites")

let PICKERWIDTH: CGFloat = 580

struct ReverseButton: View {
	@Binding var reversed: Bool
	
	var body: some View {
		Button {
			reversed.toggle()
		} label: {
			if reversed {
				Text("∨")
//				Image(systemName: "arrow.down")
			} else {
				Text("∧")
//				Image(systemName: "arrow.up")
			}
		}
	}
}

/// The favorite playlists at the root or in a folder
struct FavoritePlaylists: View {
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(SortingState.self) private var sortingState
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	
	/// Nil at the root
	private var folder: PlaylistFolder? {
		viewState.stack.last?.viewType == .playlistFolder ? viewState.stack.last?.folder : nil
	}
	
	/// Nil if the folders couldn't be loaded
	private var folderItems: [PlaylistFolderItem]? {
		viewState.stack.last?.folderItems
	}
	
	/// In a folder always, at the root if chosen
	private var showsFolders: Bool {
		folderItems != nil && (folder != nil || sortingState.favoritePlaylistShowsFolders)
	}
	
	var body: some View {
		@Bindable var sortingState = sortingState
		
		ScrollView {
			VStack(alignment: .leading) {
				HStack {
					title
					Spacer()
					LoadingSpinner()
					Picker(selection: $sortingState.favoritePlaylistSorting, label: Spacer(minLength: 0)) {
						Text("Added").tag(PlaylistSorting.dateAdded)
						Text("Title").tag(PlaylistSorting.title)
						Text("Last Updated").tag(PlaylistSorting.lastUpdated)
						Text("Created").tag(PlaylistSorting.created)
//						Text("Track Number").tag(PlaylistSorting.numberOfTracks)
//						Text("Duration").tag(PlaylistSorting.duration)
						Text("Type").tag(PlaylistSorting.type)
//						Text("Creator").tag(PlaylistSorting.creator)
					}
					.pickerStyle(SegmentedPickerStyle())
					.frame(width: PICKERWIDTH)
					ReverseButton(reversed: $sortingState.favoritePlaylistReversed)
				}
				if let folderItems, showsFolders {
					let folders = folderItems.folders(in: folder?.id)
					let playlists = folderItems.playlists(in: folder?.id)
					toolbar(count: countText(folders: folders.count, playlists: playlists.count))
					PlaylistGrid(folders: folders, playlists: sorted(playlists), session: session, player: player)
				} else if let playlists = viewState.stack.last?.playlists {
					toolbar(count: countText(folders: 0, playlists: playlists.count))
					PlaylistGrid(playlists: sorted(playlists), session: session, player: player)
				}
				Spacer(minLength: 0)
			}
			.padding()
		}
	}
	
	/// The folder's path, whose levels go back to them
	@ViewBuilder private var title: some View {
		if let folder {
			HStack(spacing: 6) {
				Button {
					viewState.show(folder: nil)
				} label: {
					Text("Favorite Playlists")
						.foregroundStyle(.secondary)
				}
				.buttonStyle(.plain)
				ForEach(folderItems?.path(to: folder.id).dropLast() ?? []) { parent in
					Text("›")
						.foregroundStyle(.secondary)
					Button {
						viewState.show(folder: parent)
					} label: {
						Text(parent.name)
							.foregroundStyle(.secondary)
					}
					.buttonStyle(.plain)
				}
				Text("›")
					.foregroundStyle(.secondary)
				Text(folder.name)
			}
			.font(.largeTitle)
			.lineLimit(1)
		} else {
			Text("Favorite Playlists")
				.font(.largeTitle)
				.lineLimit(1)
		}
	}
	
	private func toolbar(count: String) -> some View {
		@Bindable var sortingState = sortingState
		return HStack {
			Text(count)
			Spacer()
			if folder == nil && folderItems != nil {
				Picker(selection: $sortingState.favoritePlaylistShowsFolders, label: Spacer(minLength: 0)) {
					Text("Folders").tag(true)
					Text("All").tag(false)
				}
				.pickerStyle(SegmentedPickerStyle())
				.fixedSize()
			}
			if folderItems != nil {
				Button {
					playlistEditingValues.folderSheet = .newFolder(parentId: showsFolders ? folder?.id : nil, moving: nil)
				} label: {
					Text("New Folder …")
				}
			}
			Button {
				playlistEditingValues.folderSheet = .newPlaylist(folderId: showsFolders ? folder?.id : nil)
			} label: {
				Text("New Playlist …")
			}
		}
	}
	
	private func countText(folders: Int, playlists: Int) -> String {
		let playlistText = "\(playlists) \(playlists == 1 ? "Playlist" : "Playlists")"
		guard folders > 0 else {
			return playlistText
		}
		return "\(folders) \(folders == 1 ? "Folder" : "Folders"), \(playlistText)"
	}
	
	private func sorted(_ playlists: [Playlist]) -> [Playlist] {
		playlists.sortedPlaylists(by: sortingState.favoritePlaylistSorting).reversed(sortingState.favoritePlaylistReversed)
	}
}

struct FavoriteAlbums: View {
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(SortingState.self) private var sortingState
	
	var body: some View {
		@Bindable var sortingState = sortingState
		
		ScrollView {
			VStack(alignment: .leading) {
				HStack {
					Text("Favorite Albums")
						.font(.largeTitle)
						.lineLimit(1)
					Spacer()
					LoadingSpinner()
					Picker(selection: $sortingState.favoriteAlbumSorting, label: Spacer(minLength: 0)) {
						Text("Added").tag(AlbumSorting.dateAdded)
						Text("Title").tag(AlbumSorting.title)
						Text("Artists").tag(AlbumSorting.artists)
						Text("Release Date").tag(AlbumSorting.releaseDate)
						Text("Duration").tag(AlbumSorting.duration)
						Text("Popularity").tag(AlbumSorting.popularity)
					}
					.pickerStyle(SegmentedPickerStyle())
					.frame(width: PICKERWIDTH)
					ReverseButton(reversed: $sortingState.favoriteAlbumReversed)
				}
				if let albums = viewState.stack.last?.albums {
					HStack {
						Text("\(albums.count) \(albums.count == 1 ? "Album" : "Albums")")
						Spacer()
					}
					AlbumGrid(albums: albums.sortedAlbums(by: sortingState.favoriteAlbumSorting).reversed(sortingState.favoriteAlbumReversed), showArtists: true, session: session, player: player)
				}
				Spacer(minLength: 0)
			}
			.padding()
		}
	}
}

struct FavoriteTracks: View {
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(SortingState.self) private var sortingState
	@Environment(Offline.self) private var offline
	
	@AppStorage("SaveFavoritesOffline") private var saveFavoritesOffline = false
	
	var body: some View {
		@Bindable var sortingState = sortingState
		
		ScrollView {
			VStack(alignment: .leading) {
				VStack {
					HStack {
						Text("Favorite Tracks")
							.font(.largeTitle)
							.lineLimit(1)
						Spacer()
						LoadingSpinner()
						Button {
							logger.debug("\(saveFavoritesOffline ? "Remove from Offline" : "Add to Offline")")
							saveFavoritesOffline.toggle()
							offline.asyncSyncFavoriteTracks()
							viewState.refreshCurrentView()
						} label: {
							Image(systemName: saveFavoritesOffline ? "arrow.down.circle.fill" : "arrow.down.circle")
								.resizable()
								.scaledToFit()
								.frame(width: 30)
								.accessibilityLabel("Available Offline")
								.accessibilityAddTraits(saveFavoritesOffline ? .isSelected : [])
						}
						.buttonStyle(.plain)
						Picker(selection: $sortingState.favoriteTrackSorting, label: Spacer(minLength: 0)) {
							Text("Added").tag(TrackSorting.dateAdded)
							Text("Title").tag(TrackSorting.title)
							Text("Artists").tag(TrackSorting.artists)
							Text("Album").tag(TrackSorting.album)
							Text("Release Date").tag(TrackSorting.albumReleaseDate)
//							Text("Duration").tag(TrackSorting.duration)
							Text("Popularity").tag(TrackSorting.popularity)
						}
						.pickerStyle(SegmentedPickerStyle())
						.frame(width: PICKERWIDTH)
						ReverseButton(reversed: $sortingState.favoriteTrackReversed)
					}
					if let tracks = viewState.stack.last?.tracks {
						HStack {
							Text("\(tracks.count) \(tracks.count == 1 ? "Track" : "Tracks")")
							Spacer()
						}
					}
				}
				.padding(.horizontal)
				
				if let tracks = viewState.stack.last?.tracks {
					TrackList(tracks: tracks.sortedTracks(by: sortingState.favoriteTrackSorting).reversed(sortingState.favoriteTrackReversed),
							  showCover: true, showAlbumTrackNumber: false,
							  showArtist: true, showAlbum: true, playlist: nil,
							  session: session, player: player)
				}
				Spacer(minLength: 0)
			}
			.padding(.top)
		}
	}
}

struct FavoriteVideos: View {
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(SortingState.self) private var sortingState
	
	var body: some View {
		@Bindable var sortingState = sortingState
		
		ScrollView {
			VStack(alignment: .leading) {
				HStack {
					Text("Favorite Videos")
						.font(.largeTitle)
						.lineLimit(1)
					Spacer()
					LoadingSpinner()
					Picker(selection: $sortingState.favoriteVideoSorting, label: Spacer(minLength: 0)) {
						Text("Added").tag(VideoSorting.dateAdded)
						Text("Title").tag(VideoSorting.title)
						Text("Artists").tag(VideoSorting.artists)
						Text("Release Date").tag(VideoSorting.releaseDate)
						Text("Duration").tag(VideoSorting.duration)
						Text("Popularity").tag(VideoSorting.popularity)
					}
					.pickerStyle(SegmentedPickerStyle())
					.frame(width: PICKERWIDTH)
					ReverseButton(reversed: $sortingState.favoriteVideoReversed)
				}
				if let videos = viewState.stack.last?.videos {
					HStack {
						Text("\(videos.count) \(videos.count == 1 ? "Video" : "Videos")")
						Spacer()
					}
					VideoGrid(videos: videos.sortedVideos(by: sortingState.favoriteVideoSorting).reversed(sortingState.favoriteVideoReversed),
							  showArtists: true, session: session, player: player)
				}
				Spacer(minLength: 0)
			}
			.padding()
		}
	}
}

struct FavoriteArtists: View {
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(SortingState.self) private var sortingState
	
	var body: some View {
		@Bindable var sortingState = sortingState
		
		ScrollView {
			VStack(alignment: .leading) {
				VStack {
					HStack {
						Text("Favorite Artists")
							.font(.largeTitle)
							.lineLimit(1)
						Spacer()
						LoadingSpinner()
						Picker(selection: $sortingState.favoriteArtistSorting, label: Spacer(minLength: 0)) {
							Text("Added").tag(ArtistSorting.dateAdded)
							Text("Name").tag(ArtistSorting.name)
							Text("Popularity").tag(ArtistSorting.popularity)
						}
						.pickerStyle(SegmentedPickerStyle())
						.frame(width: PICKERWIDTH)
						ReverseButton(reversed: $sortingState.favoriteArtistReversed)
					}
					if let artists = viewState.stack.last?.artists {
						HStack {
							Text("\(artists.count) \(artists.count == 1 ? "Artist" : "Artists")")
							Spacer()
						}
						ArtistGrid(artists: artists.sortedArtists(by: sortingState.favoriteArtistSorting).reversed(sortingState.favoriteArtistReversed), session: session, player: player)
					}
				}
				Spacer(minLength: 0)
			}
			.padding()
		}
	}
}
