//
//  ArtistContextMenu.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "ArtistContextMenu")

struct ArtistContextMenu: View {
	let artist: Artist
	let session: Session
	let player: Player
	
	@Environment(ViewState.self) private var viewState
	@Environment(Offline.self) private var offline
	@Environment(FavoritesState.self) private var favoritesState
	@Environment(\.handleError) private var handleError
	
	var body: some View {
		Group {
			Button {
				player.add(artist: artist, .now)
			} label: {
				Text("Add Now")
			}
			Button {
				player.add(artist: artist, .next)
			} label: {
				Text("Add Next")
			}
			Button {
				player.add(artist: artist, .last)
			} label: {
				Text("Add Last")
			}
			Divider()
			Group {
				if favoritesState.contains(artist: artist) {
					Button {
						handleError.task {
							logger.debug("Remove from Favorites")
							if try await favoritesState.removeArtist(artistId: artist.id) {
								viewState.refreshCurrentView(ifShowing: .favoriteArtists)
							}
						}
					} label: {
						Text("Remove from Favorites")
					}
				} else {
					Button {
						handleError.task {
							logger.debug("Add to Favorites")
							try await favoritesState.addArtist(artistId: artist.id)
						}
					} label: {
						Text("Add to Favorites")
					}
				}
			}
			Divider()
			Button {
				logger.debug("Offline")
			} label: {
				Text("Offline")
			}
			Button {
				handleError.task {
					logger.debug("Download all Albums of \(artist.name)")
					try await session.helpers.download.downloadAllAlbums(from: artist, options: offline.downloadOptions).throwFailures()
				}
			} label: {
				Text("Download all Albums")
			}
			Divider()
			Group {
				Button {
					handleError.task {
						logger.debug("Radio")
						let radioTracks = try await artist.radio(session: session).orThrow(.loading(title: "Radio of \(artist.name)"))
						player.add(tracks: radioTracks, .now)
					}
				} label: {
					Text("Radio")
				}
				#if canImport(AppKit)
				if let pictureUrl = artist.pictureUrl(session: session, resolution: 750) {
					Button {
						logger.debug("Picture")
						let controller = ImageWindowController(
							imageUrl: pictureUrl,
							title: artist.name
						)
						controller.window?.title = artist.name
						controller.showWindow(nil)
					} label: {
						Text("Picture")
					}
				}
				Button {
					logger.debug("Bio")
					let controller = ResizableWindowControllerFactory.create(rootView:
						ArtistBioView(session: session, artist: artist)
							.environment(viewState)
					)
					controller.window?.title = "Bio – \(artist.name)"
					controller.showWindow(nil)
				} label: {
					Text("Bio")
				}
				#endif
				if let url = artist.url {
					Button {
						logger.debug("Share Artist")
						Pasteboard.copy(string: url.tidalShareUrl.absoluteString)
					} label: {
						Text("Copy URL")
					}
				}
			}
		}
	}
}
