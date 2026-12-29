//
//  PlaylistContextMenu.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "PlaylistContextMenu")

struct PlaylistContextMenu: View {
	let playlist: Playlist
	let session: Session
	let player: Player
	
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	@Environment(Offline.self) private var offline
	@Environment(FavoritesState.self) private var favoritesState
	@Environment(\.handleError) private var handleError
	
	/// Read when the menu is built, which a value loaded in .task would be too late for
	private var isOffline: Bool {
		offline.isPlaylistOffline(playlist: playlist)
	}
	
	var body: some View {
		Group {
			Group{
				Button {
					player.add(playlist: playlist, .now)
				} label: {
					Text("Add Now")
				}
				Button {
					player.add(playlist: playlist, .next)
				} label: {
					Text("Add Next")
				}
				Button {
					player.add(playlist: playlist, .last)
				} label: {
					Text("Add Last")
				}
			}
			Divider()
			Group {
				if playlist.creator.id == session.userId { // My playlist
					Button {
						logger.debug("Edit Playlist")
						playlistEditingValues.playlist = playlist
						playlistEditingValues.showEditModal = true
					} label: {
						Text("Edit Playlist …")
					}
					Button {
						logger.debug("Delete Playlist")
						playlistEditingValues.playlist = playlist
						playlistEditingValues.showDeleteModal = true
					} label: {
						Text("Delete Playlist …")
					}
				} else {
					if favoritesState.contains(playlist: playlist) {
						Button {
							handleError.task {
								logger.debug("Remove from Favorites")
								try await favoritesState.removePlaylist(playlistId: playlist.uuid)
							}
						} label: {
							Text("Remove from Favorites")
						}
					} else {
						Button {
							handleError.task {
								logger.debug("Add to Favorites")
								try await favoritesState.addPlaylist(playlistId: playlist.uuid)
							}
						} label: {
							Text("Add to Favorites")
						}
					}
				}
				Button {
					handleError.task {
						logger.debug("Add \(playlist.title) to Playlist")
						let items = try await session.playlistItems(playlistId: playlist.uuid).orThrow(.loading(title: playlist.title))
						playlistEditingValues.items = items
						playlistEditingValues.showAddTracksModal = true
					}
				} label: {
					Text("Add to Playlist …")
				}
				MoveToFolderMenu(item: .playlist(playlist, folderId: nil, addedAt: nil))
			}
			Divider()
			Group {
				if isOffline {
					Button {
						Task {
							logger.debug("Remove from Offline")
							await offline.remove(playlist: playlist)
						}
					} label: {
						Text("Remove from Offline")
					}
				} else {
					Button {
						handleError.task {
							logger.debug("Add to Offline")
							try await offline.add(playlist: playlist)
						}
					} label: {
						Text("Add to Offline")
					}
				}
				
				Button {
					handleError.task {
						logger.debug("Download")
						try await session.helpers.download.download(playlist: playlist, options: offline.downloadOptions).throwFailures()
					}
				} label: {
					Text("Download")
				}
			}
			Divider()
			Group {
				#if canImport(AppKit)
				if let imageUrl = playlist.imageUrl(session: session, resolution: 750) {
					Button {
						logger.debug("Image")
						let controller = ImageWindowController(
							imageUrl: imageUrl,
							title: playlist.title
						)
						controller.window?.title = playlist.title
						controller.showWindow(nil)
					} label: {
						Text("Image")
					}
				}
				#endif
				Button {
					logger.debug("Share Playlist")
					Pasteboard.copy(string: playlist.url.tidalShareUrl.absoluteString)
				} label: {
					Text("Copy URL")
				}
			}
		}
	}
}
