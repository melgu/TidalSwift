//
//  RefreshFavoritePlaylists.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

extension ViewState {
	/// The favorite playlists, at the root or in the folder of the current view
	func favoritePlaylists() {
		let folder = stack.last?.viewType == .playlistFolder ? stack.last?.folder : nil
		replaceCurrentView(with: cachedFavoritePlaylistsView(folder: folder, loadingState: .loading))
		
		refreshTask?.cancel()
		refreshTask = Task { [self] in
			await refreshFavoritePlaylists(folder: folder)
		}
	}
	
	private func cachedFavoritePlaylistsView(folder: PlaylistFolder?, loadingState: LoadingState) -> TidalSwiftView {
		var view = TidalSwiftView(viewType: folder == nil ? .favoritePlaylists : .playlistFolder)
		// A renamed folder keeps its ID, so the view is still the same
		view.folder = folder.map { cache.playlistFolderItems?.folder(id: $0.id) ?? $0 }
		view.playlists = cache.favoritePlaylists
		view.folderItems = cache.playlistFolderItems
		view.loadingState = loadingState
		return view
	}
	
	private func refreshFavoritePlaylists(folder: PlaylistFolder?) async {
		let loaded = await loadPlaylistFolders()
		guard !Task.isCancelled else { return }
		replaceCurrentView(with: cachedFavoritePlaylistsView(folder: folder, loadingState: loaded ? .successful : .error))
	}
	
	/// Loads the favorite playlists into the cache, with their folders if possible
	/// - Returns: Whether the playlists could be loaded
	@discardableResult
	func loadPlaylistFolders() async -> Bool {
		if let items = await session.playlistFolders.all() {
			cache.playlistFolderItems = items
			cache.favoritePlaylists = items.playlists
			return true
		}
		guard let favorites = session.favorites,
			  let playlists = await favorites.playlists(order: .dateAdded, orderDirection: .descending) else {
			return false
		}
		cache.playlistFolderItems = nil
		cache.favoritePlaylists = playlists.unwrapped()
		return true
	}
	
	/// Reloads the favorite playlists after a change, and shows them if they're open
	func playlistFoldersChanged() async {
		await loadPlaylistFolders()
		if stack.last?.viewType == .favoritePlaylists || stack.last?.viewType == .playlistFolder {
			let folder = stack.last?.viewType == .playlistFolder ? stack.last?.folder : nil
			replaceCurrentView(with: cachedFavoritePlaylistsView(folder: folder, loadingState: .successful))
		}
	}
}
