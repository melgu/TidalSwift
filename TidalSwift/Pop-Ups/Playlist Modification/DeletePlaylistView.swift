//
//  DeletePlaylistView.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "DeletePlaylistView")

struct DeletePlaylistView: View {
	let session: Session
	@Environment(Offline.self) private var offline
	@Environment(\.handleError) private var handleError
	
	let playlistEditingValues: PlaylistEditingValues
	let viewState: ViewState
	
	var body: some View {
		VStack {
			if let playlist = playlistEditingValues.playlist {
				Text("Delete \(playlist.title)?")
				
				HStack {
					Button {
						logger.debug("Cancel")
						playlistEditingValues.showDeleteModal = false
					} label: {
						Text("Cancel")
					}
					Button {
						handleError.task {
							logger.debug("Delete \(playlist.title)")
							guard await playlist.delete(session: session) else {
								throw ActionError.deletingPlaylist(title: playlist.title)
							}
							await offline.remove(playlist: playlist)
							playlistEditingValues.showDeleteModal = false
							viewState.refreshCurrentView()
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
