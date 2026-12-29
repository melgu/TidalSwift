//
//  TrackContextMenu.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "TrackContextMenu")

struct TrackContextMenu: View {
	let track: Track
	let indexInPlaylist: Int? // This having a value implies TrackList is User Playlist
	let playlist: Playlist?
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	@Environment(Offline.self) private var offline
	@Environment(FavoritesState.self) private var favoritesState
	@Environment(\.handleError) private var handleError
	
	init(track: Track, indexInPlaylist: Int? = nil, playlist: Playlist? = nil, session: Session, player: Player) {
		self.track = track
		self.session = session
		self.player = player
		self.indexInPlaylist = indexInPlaylist
		self.playlist = playlist
	}
	
	var body: some View {
		Group {
			Group {
				if track.isPlayable {
					Button {
						player.add(track: track, .now)
					} label: {
						Text("Add Now")
					}
					Button {
						player.add(track: track, .next)
					} label: {
						Text("Add Next")
					}
					Button {
						player.add(track: track, .last)
					} label: {
						Text("Add Last")
					}
				} else {
					Text("Track not available")
						.italic()
				}
			}
			Divider()
			Group {
				if track.artists[0].name != "Various Artists" {
					ForEach(track.artists) { artist in
						Button {
							viewState.push(artist: artist)
						} label: {
							Text("Go to \(artist.name)")
						}
					}
					Divider()
				}
				Button {
					viewState.push(album: track.album)
				} label: {
					Text("Go to Album")
				}
			}
			Divider()
			Group {
				if favoritesState.contains(track: track) {
					Button {
						handleError.task {
							logger.debug("Remove from Favorites")
							if try await favoritesState.removeTrack(trackId: track.id) {
								offline.asyncSyncFavoriteTracks()
								viewState.refreshCurrentView(ifShowing: .favoriteTracks)
							}
						}
					} label: {
						Text("Remove from Favorites")
					}
				} else {
					Button {
						handleError.task {
							logger.debug("Add to Favorites")
							if try await favoritesState.addTrack(trackId: track.id) {
								offline.asyncSyncFavoriteTracks()
								viewState.refreshCurrentView(ifShowing: .favoriteTracks)
							}
						}
					} label: {
						Text("Add to Favorites")
					}
				}
				if track.streamReady {
					Button {
						logger.debug("Add \(track.title) to Playlist")
						playlistEditingValues.set(tracks: [track])
						playlistEditingValues.showAddTracksModal = true
					} label: {
						Text("Add to Playlist …")
					}
				}
				if indexInPlaylist != nil {
					Button {
						logger.debug("Remove \(track.title) from Playlist")
						playlistEditingValues.set(tracks: [track])
						playlistEditingValues.indexToRemove = indexInPlaylist
						playlistEditingValues.playlist = playlist
						playlistEditingValues.showRemoveTracksModal = true
					} label: {
						Text("Remove from Playlist …")
					}
				}
				Divider()
				if track.isPlayable {
					Button {
						handleError.task {
							logger.debug("Download")
							try await session.helpers.download.downloadNamingFailure(track: track, options: offline.downloadOptions)
						}
					} label: {
						Text("Download")
					}
					Divider()
					Button {
						handleError.task {
							logger.debug("Radio")
							let radioTracks = try await track.radio(session: session).orThrow(.loading(title: "Radio of \(track.title)"))
							player.add(tracks: radioTracks, .now)
						}
					} label: {
						Text("Radio")
					}
					#if canImport(AppKit)
					if let coverUrl = track.album.getCoverUrl(session: session, resolution: 1280) {
						Button {
							logger.debug("Cover")
							let title = "\(track.title) – \(track.album.title)"
							let controller = ImageWindowController(
								imageUrl: coverUrl,
								title: title
							)
							controller.window?.title = title
							controller.showWindow(nil)
						} label: {
							Text("Cover")
						}
					}
					Button {
						logger.debug("Credits")
						let controller = ResizableWindowControllerFactory.create(rootView:
							CreditsView(session: session, track: track)
								.environment(viewState)
						)
						controller.window?.title = "Credits – \(track.title)"
						controller.showWindow(nil)
					} label: {
						Text("Credits")
					}
					#endif
					Button {
						logger.debug("Share Track")
						Pasteboard.copy(string: track.url.tidalShareUrl.absoluteString)
					} label: {
						Text("Copy URL")
					}
				}
			}
		}
	}
}
