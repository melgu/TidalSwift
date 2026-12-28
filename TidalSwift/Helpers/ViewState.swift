//
//  ViewState.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 16.10.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "ViewState")

nonisolated enum ViewType: String, Codable {
	case search = "Search"
	
	case newReleases = "New Releases"
	case myMixes = "My Mixes"
	
	case favoriteArtists = "Favorite Artists"
	case favoriteAlbums = "Favorite Albums"
	case favoritePlaylists = "Favorite Playlists"
	case favoriteTracks = "Favorite Tracks"
	case favoriteVideos = "Favorite Videos"
	
	case offlineAlbums = "Offline Albums"
	case offlinePlaylists = "Offline Playlists"
	case offlineTracks = "Offline Tracks"
	case offlineVideos = "Offline Videos"
	
	case artist = "Artist"
	case album = "Album"
	case playlist = "Playlist"
	case playlistFolder = "Playlist Folder"
	case mix = "Mix"
}

nonisolated struct TidalSwiftView: Codable, Equatable, Identifiable {
	var id: String { viewType.rawValue +
		String(describing: artist?.id) +
		String(describing: album?.id) +
		String(describing: playlist?.uuid) +
		String(describing: folder?.id) +
		String(describing: mix?.id)
	}
	
	var viewType: ViewType
	var artist: Artist?
	var album: Album?
	var playlist: Playlist?
	var folder: PlaylistFolder?
	var mix: MixesItem?
	
	var loadingState: LoadingState = .loading
	
	var searchResponse: SearchResponse?
	var mixes: [MixesItem]?
	var artists: [Artist]?
	var albums: [Album]?
	var albumsEpsAndSingles: [Album]?	// Artist EPS & Singles
	var albumsAppearances: [Album]?		// Artist Appearances
	var playlists: [Playlist]?
	var tracks: [Track]?
	var videos: [Video]?
	/// Of a playlist, in their order, while `tracks` has only its tracks
	var playlistItems: [PlaylistItem]?
	/// The favorite playlists with their folders. Nil if they couldn't be loaded, then `playlists` has them without folders.
	var folderItems: [PlaylistFolderItem]?
	
	static func == (lhs: TidalSwiftView, rhs: TidalSwiftView) -> Bool {
		lhs.viewType == rhs.viewType && lhs.artist == rhs.artist &&
			lhs.album == rhs.album && lhs.playlist == rhs.playlist &&
			lhs.folder == rhs.folder && lhs.folderItems == rhs.folderItems &&
			lhs.mix == rhs.mix && lhs.loadingState == rhs.loadingState &&
			lhs.searchResponse == rhs.searchResponse && lhs.mixes == rhs.mixes &&
			lhs.artists == rhs.artists && lhs.albums == rhs.albums &&
			lhs.playlists == rhs.playlists && lhs.tracks == rhs.tracks &&
			lhs.videos == rhs.videos && lhs.playlistItems == rhs.playlistItems
	}
	
	fileprivate static func equateBase(_ lhs: TidalSwiftView, _ rhs: TidalSwiftView) -> Bool {
		lhs.viewType == rhs.viewType && lhs.artist == rhs.artist &&
			lhs.album == rhs.album && lhs.playlist == rhs.playlist &&
			lhs.folder?.id == rhs.folder?.id && lhs.mix == rhs.mix
	}
	
	/// Only what's needed to open the view again. Its content can be large, and refreshing the view loads it from the cache anyway.
	var withoutContent: TidalSwiftView {
		TidalSwiftView(viewType: viewType, artist: artist, album: album, playlist: playlist, folder: folder, mix: mix)
	}
	
	func isBase() -> Bool {
		viewType == .newReleases || viewType == .myMixes ||
			viewType == .favoriteArtists || viewType == .favoriteAlbums ||
			viewType == .favoritePlaylists || viewType == .favoriteTracks ||
			viewType == .favoriteVideos || viewType == .offlineAlbums ||
			viewType == .offlinePlaylists || viewType == .offlineTracks ||
			viewType == .offlineVideos
	}
}

@Observable
final class ViewState {
	let session: Session
	let offline: Offline
	/// Plays videos opened by a link
	@ObservationIgnored let player: Player
	@ObservationIgnored var cache: ViewCache { didSet { cacheHasUnsavedChanges = true } }
	
	@ObservationIgnored var searchTerm: String = ""
	var newReleasesIncludeEps: Bool = false
	var stack: [TidalSwiftView] = [] { didSet { hasUnsavedChanges = true } }
	var history: [TidalSwiftView] = []
	@ObservationIgnored var maxHistoryItems: Int = 100
	
	@ObservationIgnored var refreshTask: Task<Void, Never>?
	@ObservationIgnored var lastSearchTerm: String = ""
	
	@ObservationIgnored var hasUnsavedChanges = false
	@ObservationIgnored var cacheHasUnsavedChanges = false
	
	#if canImport(AppKit)
	/// The main window showing this view state, so other windows can bring it forward
	@ObservationIgnored weak var window: NSWindow?
	#endif
	
	init(session: Session, offline: Offline, player: Player, cache: ViewCache) {
		self.session = session
		self.offline = offline
		self.player = player
		self.cache = cache
	}
	
	func push(view: TidalSwiftView) {
		refreshTask?.cancel()
		stack.append(view)
		if view.viewType != .search {
			addToHistory(view)
		}
		refreshCurrentView()
	}
	
	func push(artist: Artist) {
		let view = TidalSwiftView(viewType: .artist, artist: artist)
		push(view: view)
	}
	
	func push(album: Album) {
		let view = TidalSwiftView(viewType: .album, album: album)
		push(view: view)
	}
	
	func push(playlist: Playlist) {
		let view = TidalSwiftView(viewType: .playlist, playlist: playlist)
		push(view: view)
	}
	
	func push(mix: MixesItem) {
		let view = TidalSwiftView(viewType: .mix, mix: mix)
		push(view: view)
	}
	
	/// Goes back to a folder of the favorite playlists, or to the root for nil, if it's on the stack, and opens it otherwise
	func show(folder: PlaylistFolder?) {
		let index = stack.lastIndex { view in
			if let folder {
				view.viewType == .playlistFolder && view.folder?.id == folder.id
			} else {
				view.viewType == .favoritePlaylists
			}
		}
		if let index {
			refreshTask?.cancel()
			stack.removeLast(stack.count - 1 - index)
			refreshCurrentView()
		} else if let folder {
			push(view: TidalSwiftView(viewType: .playlistFolder, folder: folder))
		} else {
			push(view: TidalSwiftView(viewType: .favoritePlaylists))
		}
	}
	
	func pop() {
		stack.removeLast()
		refreshCurrentView()
	}
	
	func clearStack() {
		stack.removeAll()
	}
	
	func addToHistory(_ view: TidalSwiftView) {
		// Ensure View only exists once in History
		history.removeAll(where: { TidalSwiftView.equateBase($0, view) })
		
		history.append(view)
		
		// Enforce Maximum
		if history.count > maxHistoryItems {
			history.removeFirst(history.count - maxHistoryItems)
		}
//		print("History count: \(history.count). Max items: \(maxHistoryItems)")
	}
	
	func clearHistory() {
		logger.debug("Clear History")
		history.removeAll()
		cache = ViewCache()
	}
	
	func clearEverything() {
		searchTerm = ""
		clearStack()
		clearHistory()
	}
}
