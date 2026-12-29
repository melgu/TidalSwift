//
//  AlbumContextMenu.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "AlbumContextMenu")

struct AlbumContextMenu: View {
	let album: Album
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	@Environment(Offline.self) private var offline
	@Environment(FavoritesState.self) private var favoritesState
	@Environment(\.handleError) private var handleError
	
	/// Read when the menu is built, which a value loaded in .task would be too late for
	private var isOffline: Bool {
		offline.isAlbumOffline(album: album)
	}
	
	var body: some View {
		Group {
			Group {
				if album.streamReady ?? false {
					Button {
						player.add(album: album, .now)
					} label: {
						Text("Add Now")
					}
					Button {
						player.add(album: album, .next)
					} label: {
						Text("Add Next")
					}
					Button {
						player.add(album: album, .last)
					} label: {
						Text("Add Last")
					}
				} else {
					Text("Album not available")
						.italic()
				}
			}
			Divider()
			if let artists = album.artists, artists[0].name != "Various Artists" {
				Group {
					ForEach(album.artists!) { artist in
						Button {
							viewState.push(artist: artist)
						} label: {
							Text("Go to \(artist.name)")
						}
					}
				}
				Divider()
			}
			Group {
				if favoritesState.contains(album: album) {
					Button {
						handleError.task {
							logger.debug("Remove from Favorites")
							if try await favoritesState.removeAlbum(albumId: album.id) {
								viewState.refreshCurrentView(ifShowing: .favoriteAlbums)
							}
						}
					} label: {
						Text("Remove from Favorites")
					}
				} else {
					Button {
						handleError.task {
							logger.debug("Add to Favorites")
							try await favoritesState.addAlbum(albumId: album.id)
						}
					} label: {
						Text("Add to Favorites")
					}
				}
				if album.streamReady ?? false {
					Button {
						handleError.task {
							logger.debug("Add \(album.title) to Playlist")
							let tracks = try await session.albumTracks(albumId: album.id).orThrow(.loading(title: album.title))
							playlistEditingValues.set(tracks: tracks)
							playlistEditingValues.showAddTracksModal = true
						}
					} label: {
						Text("Add to Playlist …")
					}
					Divider()
					Group {
						if isOffline {
							Button {
								Task {
									logger.debug("Remove from Offline")
									await offline.remove(album: album)
								}
							} label: {
								Text("Remove from Offline")
							}
						} else {
							Button {
								handleError.task {
									logger.debug("Add to Offline")
									try await offline.add(album: album)
								}
							} label: {
								Text("Add to Offline")
							}
						}
						
						Button {
							handleError.task {
								logger.debug("Download")
								try await session.helpers.download.download(album: album, options: offline.downloadOptions).throwFailures()
							}
						} label: {
							Text("Download")
						}
					}
					Divider()
					#if canImport(AppKit)
					if let coverUrl = album.getCoverUrl(session: session, resolution: 1280) {
						Button {
							logger.debug("Cover")
							let controller = ImageWindowController(
								imageUrl: coverUrl,
								title: album.title
							)
							controller.window?.title = album.title
							controller.showWindow(nil)
						} label: {
							Text("Cover")
						}
					}
					Button {
						logger.debug("Credits")
						let controller = ResizableWindowControllerFactory.create(rootView:
							CreditsView(session: session, album: album)
								.environment(viewState)
						)
						controller.window?.title = "Credits – \(album.title)"
						controller.showWindow(nil)
					} label: {
						Text("Credits")
					}
					#endif
					if let url = album.url {
						Button {
							logger.debug("Share")
							Pasteboard.copy(string: url.tidalShareUrl.absoluteString)
						} label: {
							Text("Copy URL")
						}
					}
				}
			}
		}
	}
}
