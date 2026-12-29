//
//  MixContextMenu.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "MixContextMenu")

struct MixContextMenu: View {
	let mix: MixesItem
	let session: Session
	let player: Player
	
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	@Environment(Offline.self) private var offline
	@Environment(\.handleError) private var handleError
	
	var body: some View {
		Group {
			Button {
				handleError.task {
					let tracks = try await session.mixPlaylistTracks(mixId: mix.id).orThrow(.loading(title: mix.title))
					player.add(tracks: tracks, .now)
				}
			} label: {
				Text("Add Now")
			}
			Button {
				handleError.task {
					let tracks = try await session.mixPlaylistTracks(mixId: mix.id).orThrow(.loading(title: mix.title))
					player.add(tracks: tracks, .next)
				}
			} label: {
				Text("Add Next")
			}
			Button {
				handleError.task {
					let tracks = try await session.mixPlaylistTracks(mixId: mix.id).orThrow(.loading(title: mix.title))
					player.add(tracks: tracks, .last)
				}
			} label: {
				Text("Add Last")
			}
			Divider()
			Button {
				handleError.task {
					logger.debug("Add \(mix.title) to Playlist")
					let tracks = try await session.mixPlaylistTracks(mixId: mix.id).orThrow(.loading(title: mix.title))
					playlistEditingValues.set(tracks: tracks)
					playlistEditingValues.showAddTracksModal = true
				}
			} label: {
				Text("Add to Playlist …")
			}
			Divider()
			Button {
				handleError.task {
					logger.debug("Download")
					let tracks = try await session.mixPlaylistTracks(mixId: mix.id).orThrow(.loading(title: mix.title))
					try await session.helpers.download.download(tracks: tracks, parentFolder: mix.title, options: offline.downloadOptions).throwFailures()
				}
			} label: {
				Text("Download")
			}
			#if canImport(AppKit)
			Divider()
			Button {
				logger.debug("Image")
				let controller = ResizableWindowControllerFactory.create(rootView: MixImage(mix: mix, highResolutionImages: true), width: 640, height: 640)
				controller.window?.title = mix.title
				controller.showWindow(nil)
			} label: {
				Text("Image")
			}
			#endif
		}
	}
}
