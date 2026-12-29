//
//  RemoveFromPlaylistView.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "RemoveFromPlaylistView")

struct RemoveFromPlaylistView: View {
	let session: Session
	@Environment(Offline.self) private var offline
	@Environment(\.handleError) private var handleError
	
	let playlistEditingValues: PlaylistEditingValues
	let viewState: ViewState
	
	var body: some View {
		VStack {
			if let playlist = playlistEditingValues.playlist {
				Text("Delete \(playlistEditingValues.items.first?.title ?? "item") from \(playlist.title)?")
				
				HStack {
					Button {
						logger.debug("Cancel")
						playlistEditingValues.showRemoveTracksModal = false
					} label: {
						Text("Cancel")
					}
					Button {
						handleError.task {
							let i = playlistEditingValues.indexToRemove!
							logger.debug("Delete Index \(i) from \(playlist.title)")
							guard await playlist.removeItem(atIndex: i, session: session) else {
								throw ActionError.removingFromPlaylist(title: playlist.title)
							}
							offline.syncPlaylist(playlist)
							viewState.refreshCurrentView()
							playlistEditingValues.showRemoveTracksModal = false
						}
					} label: {
						Text("Delete")
					}
				}
			} else {
				Text("Missing Playlist")
			}
		}
		.padding()
	}
}
