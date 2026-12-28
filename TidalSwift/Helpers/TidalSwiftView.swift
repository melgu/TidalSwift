//
//  TidalSwiftView.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 16.10.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

nonisolated enum LoadingState: Int, Codable {
	case loading
	case successful
	case error
}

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
	
	static func equateBase(_ lhs: TidalSwiftView, _ rhs: TidalSwiftView) -> Bool {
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

extension [TidalSwiftView] {
	/// Adds a view to the history, which has each view only once and the latest last
	mutating func addToHistory(_ view: TidalSwiftView, maxItems: Int) {
		removeAll { TidalSwiftView.equateBase($0, view) }
		append(view)
		if count > maxItems {
			removeFirst(count - maxItems)
		}
	}
}
