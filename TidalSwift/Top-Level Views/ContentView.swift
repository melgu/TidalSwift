//
//  ContentView.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 16.08.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "ContentView")

struct ContentView: View {
	@Bindable var loginInfo: LoginInfo
	@Bindable var playlistEditingValues: PlaylistEditingValues
	let viewState: ViewState
	let sortingState: SortingState
	
	let session: Session
	let player: Player
	
	@Environment(TidalSwiftAppModel.self) private var appModel
	@Environment(\.handleError) private var handleError
	
	var body: some View {
		TopDetailView(session: session, player: player)
			.environment(viewState)
			.environment(sortingState)
			.environment(playlistEditingValues)
			.environment(player.playbackInfo)
			.environment(player.queueInfo)
			.environment(session.helpers.downloadStatus)
			.background(EmptyView().sheet(isPresented: $loginInfo.showModal) {
				LoginView(loginInfo: loginInfo, viewState: viewState, session: session)
			})
			.background(EmptyView().sheet(isPresented: $playlistEditingValues.showAddTracksModal) {
				AddToPlaylistView(session: session, playlistEditingValues: playlistEditingValues, viewState: viewState)
					.alertErrorHandling()
			})
			.background(EmptyView().sheet(isPresented: $playlistEditingValues.showRemoveTracksModal) {
				RemoveFromPlaylistView(session: session, playlistEditingValues: playlistEditingValues, viewState: viewState)
					.alertErrorHandling()
			})
			.background(EmptyView().sheet(isPresented: $playlistEditingValues.showDeleteModal) {
				DeletePlaylistView(session: session, playlistEditingValues: playlistEditingValues, viewState: viewState)
					.alertErrorHandling()
			})
			.background(EmptyView().sheet(isPresented: $playlistEditingValues.showEditModal) {
				EditPlaylistView(session: session, playlistEditingValues: playlistEditingValues, viewState: viewState)
					.alertErrorHandling()
			})
			.background(EmptyView().sheet(item: $playlistEditingValues.folderSheet) { sheet in
				PlaylistFolderSheetView(sheet: sheet, playlistEditingValues: playlistEditingValues, viewState: viewState)
			})
			#if canImport(AppKit)
			.touchBar {
				TouchBarView(player: player, playbackInfo: player.playbackInfo)
			}
			.background(WindowReader { window in
				if let window {
					viewState.window = window
				}
			})
			#endif
			.onAppear {
				appModel.handleError = handleError
			}
			.task {
				do {
					try await session.refreshAccessTokenIfNeeded()
					try await session.populateVariablesForAccessToken()
				} catch SessionError.network(let underlying) {
					// The stored credentials may still be valid — keep the session
					logger.error("Couldn't reach Tidal on startup: \(underlying)")
				} catch {
					loginInfo.showModal = true
				}
			}
	}
}
