//
//  FavoritesState.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 13.11.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import OSLog
import TidalSwiftLib

private let logger = Logger(category: "FavoritesState")

/// The IDs of the favorites, so views and context menus can tell right away whether something is a favorite.
///
/// Context menus are built once when they open, so a state they load themselves comes too late.
/// Loaded after the login and whenever the app becomes active, and changed along with every favorite edit made in the app.
@Observable
final class FavoritesState {
	@ObservationIgnored private let session: Session
	
	private let tracks = OptimisticSet<Int>()
	private let albums = OptimisticSet<Int>()
	private let artists = OptimisticSet<Int>()
	private let videos = OptimisticSet<Int>()
	private let playlists = OptimisticSet<String>()
	
	@ObservationIgnored private var refreshTask: Task<Void, Never>?
	
	init(session: Session) {
		self.session = session
	}
	
	func contains(track: Track) -> Bool {
		tracks.ids.contains(track.id)
	}
	
	func contains(album: Album) -> Bool {
		albums.ids.contains(album.id)
	}
	
	func contains(artist: Artist) -> Bool {
		artists.ids.contains(artist.id)
	}
	
	func contains(video: Video) -> Bool {
		videos.ids.contains(video.id)
	}
	
	func contains(playlist: Playlist) -> Bool {
		playlists.ids.contains(playlist.uuid)
	}
	
	// MARK: - Loading
	
	/// Loads all favorites. A list that fails to load keeps what it had.
	func refresh() {
		refreshTask?.cancel()
		refreshTask = Task {
			guard let favorites = session.favorites else { return }
			tracks.startLoading()
			albums.startLoading()
			artists.startLoading()
			videos.startLoading()
			playlists.startLoading()
			async let favoriteTracks = favorites.tracks()
			async let favoriteAlbums = favorites.albums()
			async let favoriteArtists = favorites.artists()
			async let favoriteVideos = favorites.videos()
			async let favoritePlaylists = favorites.playlists()
			let loaded = await (favoriteTracks, favoriteAlbums, favoriteArtists, favoriteVideos, favoritePlaylists)
			guard !Task.isCancelled else { return }
			
			if let loadedTracks = loaded.0 { tracks.finishLoading(Set(loadedTracks.map(\.item.id))) }
			if let loadedAlbums = loaded.1 { albums.finishLoading(Set(loadedAlbums.map(\.item.id))) }
			if let loadedArtists = loaded.2 { artists.finishLoading(Set(loadedArtists.map(\.item.id))) }
			if let loadedVideos = loaded.3 { videos.finishLoading(Set(loadedVideos.map(\.item.id))) }
			if let loadedPlaylists = loaded.4 { playlists.finishLoading(Set(loadedPlaylists.map(\.playlist.uuid))) }
			logger.debug("Loaded \(self.tracks.ids.count) tracks, \(self.albums.ids.count) albums, \(self.artists.ids.count) artists, \(self.videos.ids.count) videos and \(self.playlists.ids.count) playlists")
		}
	}
	
	/// After logging out
	func clear() {
		refreshTask?.cancel()
		tracks.clear()
		albums.clear()
		artists.clear()
		videos.clear()
		playlists.clear()
	}
	
	// MARK: - Editing
	// The change shows right away. Each returns whether Tidal has it now, which is false if it was changed again
	// in the meantime, and throws if Tidal didn't accept it, after taking it back.
	
	@discardableResult func addTrack(trackId: Int) async throws -> Bool {
		try await tracks.change(trackId, isContained: true) { [self] in
			try await send(.adding) { await $0.addTrack(trackId: trackId) }
		}
	}
	
	@discardableResult func removeTrack(trackId: Int) async throws -> Bool {
		try await tracks.change(trackId, isContained: false) { [self] in
			try await send(.removing) { await $0.removeTrack(trackId: trackId) }
		}
	}
	
	@discardableResult func addAlbum(albumId: Int) async throws -> Bool {
		try await albums.change(albumId, isContained: true) { [self] in
			try await send(.adding) { await $0.addAlbum(albumId: albumId) }
		}
	}
	
	@discardableResult func removeAlbum(albumId: Int) async throws -> Bool {
		try await albums.change(albumId, isContained: false) { [self] in
			try await send(.removing) { await $0.removeAlbum(albumId: albumId) }
		}
	}
	
	@discardableResult func addArtist(artistId: Int) async throws -> Bool {
		try await artists.change(artistId, isContained: true) { [self] in
			try await send(.adding) { await $0.addArtist(artistId: artistId) }
		}
	}
	
	@discardableResult func removeArtist(artistId: Int) async throws -> Bool {
		try await artists.change(artistId, isContained: false) { [self] in
			try await send(.removing) { await $0.removeArtist(artistId: artistId) }
		}
	}
	
	@discardableResult func addVideo(videoId: Int) async throws -> Bool {
		try await videos.change(videoId, isContained: true) { [self] in
			try await send(.adding) { await $0.addVideo(videoId: videoId) }
		}
	}
	
	@discardableResult func removeVideo(videoId: Int) async throws -> Bool {
		try await videos.change(videoId, isContained: false) { [self] in
			try await send(.removing) { await $0.removeVideo(videoId: videoId) }
		}
	}
	
	@discardableResult func addPlaylist(playlistId: String) async throws -> Bool {
		try await playlists.change(playlistId, isContained: true) { [self] in
			try await send(.adding) { await $0.addPlaylist(playlistId: playlistId) }
		}
	}
	
	@discardableResult func removePlaylist(playlistId: String) async throws -> Bool {
		try await playlists.change(playlistId, isContained: false) { [self] in
			try await send(.removing) { await $0.removePlaylist(playlistId: playlistId) }
		}
	}
	
	private func send(_ error: FavoritesError, request: (Favorites) async -> Bool) async throws {
		guard let favorites = session.favorites, await request(favorites) else {
			throw error
		}
	}
}

/// The library only tells that a request failed, not why
enum FavoritesError: LocalizedError {
	case adding
	case removing
	
	var errorDescription: String? {
		switch self {
		case .adding: "Couldn't add it to your favorites. Check your internet connection and try again."
		case .removing: "Couldn't remove it from your favorites. Check your internet connection and try again."
		}
	}
}
