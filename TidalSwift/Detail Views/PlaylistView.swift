//
//  PlaylistView.swift
//  SwiftUI Player
//
//  Created by Melvin Gundlach on 02.08.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "PlaylistView")

struct PlaylistView: View {
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(Offline.self) private var offline
	@Environment(FavoritesState.self) private var favoritesState
	@State private var isOffline: Bool = false
	
	private var isUserPlaylist: Bool {
		viewState.stack.last?.playlist?.creator.id == session.userId
	}
	
	var body: some View {
		ZStack {
			ScrollView {
				VStack(alignment: .leading) {
					if let items = viewState.stack.last?.playlistItems,
					   let playlist = viewState.stack.last?.playlist,
			   let imageUrlSmall = playlist.imageUrl(session: session, resolution: 320),
			   let imageUrlBig = playlist.imageUrl(session: session, resolution: 750) {
						ZStack(alignment: .bottomTrailing) {
							HStack {
								let image = AsyncImage(url: imageUrlSmall)
									.aspectRatio(contentMode: .fill)
									.frame(width: 100, height: 100)
									.contentShape(Rectangle())
									.clipped()
									.cornerRadius(CORNERRADIUS)
									.shadow(radius: SHADOWRADIUS, y: SHADOWY)
								#if canImport(AppKit)
								Button {
									let controller = ImageWindowController(
										imageUrl: imageUrlBig,
										title: playlist.title
									)
									controller.window?.title = playlist.title
									controller.showWindow(nil)
								} label: {
									image
										.accessibilityLabel("Show image in new window")
										.help("Show image in new window")
								}
								.buttonStyle(.plain)
								#else
								image
									.accessibilityHidden(true)
								#endif
								
								VStack(alignment: .leading) {
									HStack {
										Text(playlist.title)
											.font(.title)
											.lineLimit(2)
										Button {
											if favoritesState.contains(playlist: playlist) {
												Task {
													logger.debug("Remove from Favorites")
													if await favoritesState.removePlaylist(playlistId: playlist.uuid) {
														viewState.refreshCurrentView()
													}
												}
											} else {
												Task {
													logger.debug("Add to Favorites")
													if await favoritesState.addPlaylist(playlistId: playlist.uuid) {
														viewState.refreshCurrentView()
													}
												}
											}
										} label: {
											Image(systemName: favoritesState.contains(playlist: playlist) ? "heart.fill" : "heart")
												.accessibilityLabel("Favorite")
												.accessibilityAddTraits(favoritesState.contains(playlist: playlist) ? .isSelected : [])
										}
										.buttonStyle(.plain)
										ShareLink(item: playlist.url.tidalShareUrl, preview: SharePreview(playlist.title)) {
											Image(systemName: "square.and.arrow.up")
												.accessibilityLabel("Share")
												.help("Share")
										}
										.buttonStyle(.plain)
									}
									Text(playlist.description ?? "")
									Text(playlist.creator.name ?? "")
									Text("Created: \(DateFormatter.dateOnly.string(from: playlist.created))")
										.foregroundStyle(.secondary)
									Text("Last updated: \(DateFormatter.dateOnly.string(from: playlist.lastUpdated))")
										.foregroundStyle(.secondary)
								}
								Spacer(minLength: 5)
									.layoutPriority(-1)
								VStack(alignment: .leading) {
									Text("\(playlist.numberOfTracks) Tracks")
										.foregroundStyle(.secondary)
									if playlist.numberOfVideos > 0 {
										Text(playlist.numberOfVideos == 1 ? "1 Video" : "\(playlist.numberOfVideos) Videos")
											.foregroundStyle(.secondary)
									}
									Text(secondsToHoursMinutesSecondsString(seconds: playlist.duration))
										.foregroundStyle(.secondary)
									Spacer()
								}
							}
							Button {
								if isOffline {
									Task {
										logger.debug("Remove from Offline")
										await offline.remove(playlist: playlist)
										isOffline = false
										viewState.refreshCurrentView()
									}
								} else {
									Task {
										logger.debug("Add to Offline")
										await offline.add(playlist: playlist)
										isOffline = true
										viewState.refreshCurrentView()
									}
								}
							} label: {
								Image(systemName: isOffline ? "arrow.down.circle.fill" : "arrow.down.circle")
									.resizable()
									.scaledToFit()
									.frame(width: 30)
									.accessibilityLabel("Available Offline")
									.accessibilityAddTraits(isOffline ? .isSelected : [])
							}
							.buttonStyle(.plain)
						}
						.frame(height: 100)
						.padding(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
						
						TrackList(items: items, showCover: true, showAlbumTrackNumber: false,
								  showArtist: true, showAlbum: true, playlist: isUserPlaylist ? playlist : nil,
								  session: session, player: player)
					} else {
						HStack {
							Spacer()
						}
					}
					
					Spacer(minLength: 0)
				}
				.padding(.top, 40)
			}
			BackButton()
		}
		.task(id: viewState.stack.last?.playlist?.uuid) {
			guard let playlist = viewState.stack.last?.playlist else { return }
			isOffline = offline.isPlaylistOffline(playlist: playlist)
		}
	}
}
