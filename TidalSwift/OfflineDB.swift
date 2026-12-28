//
//  OfflineDB.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 12.12.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

/// Observable, so views showing whether something is offline update when it changes
@Observable
public final class OfflineDB {
	/// All tracks needed offline. Derived from the favorites, albums and playlists instead of stored,
	/// so a track is kept exactly as long as one of them still contains it.
	private(set) var tracks: Set<Track> = []
	
	private func updateTracks() {
		let albumTracks = albums.flatMap { self.albumTracks[$0] ?? [] }
		let playlistTracks = playlists.flatMap { (self.playlistItems[$0] ?? []).compactMap(\.track) }
		tracks = Set((favoriteTracks + albumTracks + playlistTracks).filter(\.isPlayable))
	}
	
	/// All videos needed offline: the ones added on their own, then the ones of offline playlists
	var allVideos: [Video] {
		var seen = Set<Int>()
		let playlistVideos = playlists.flatMap { (playlistItems[$0] ?? []).compactMap(\.video) }
		return (videos + playlistVideos).filter { seen.insert($0.id).inserted }
	}
	
	private(set) var favoriteTracks: [Track] = [] { // Used for Favorites
		didSet {
			updateTracks()
			save()
		}
	}
	func setFavoriteTracks(to tracks: [Track]) {
		favoriteTracks = tracks
	}
	
	var albums: [Album] = [] {
		didSet {
			updateTracks()
			save()
		}
	}
	func add(_ album: Album) {
		albums.append(album)
	}
	func remove(_ album: Album) {
		albums.removeAll(where: { $0 == album })
	}
	
	var albumTracks: [Album: [Track]] = [:] {
		didSet {
			updateTracks()
			save()
		}
	}
	func setTracks(for album: Album, to tracks: [Track]?) {
		albumTracks[album] = tracks
	}
	
	var playlists: [Playlist] = [] {
		didSet {
			updateTracks()
			save()
		}
	}
	func add(_ playlist: Playlist) {
		playlists.append(playlist)
	}
	func remove(_ playlist: Playlist) {
		playlists.removeAll(where: { $0 == playlist })
	}
	
	var playlistItems: [Playlist: [PlaylistItem]] = [:] {
		didSet {
			updateTracks()
			save()
		}
	}
	func setItems(for playlist: Playlist, to items: [PlaylistItem]?) {
		playlistItems[playlist] = items
	}
	
	/// Added on their own, not as part of a playlist
	var videos: [Video] = [] {
		didSet {
			save()
		}
	}
	func add(_ video: Video) {
		videos.append(video)
	}
	func remove(_ video: Video) {
		videos.removeAll(where: { $0 == video })
	}
	
	@ObservationIgnored private let defaults: UserDefaults
	
	init(defaults: UserDefaults = .standard) {
		self.defaults = defaults
		
		// Counters used before tracks were derived, which could drift and keep files forever
		defaults.removeObject(forKey: "OfflineDB:Tracks")
		
		if let data = defaults.data(forKey: "OfflineDB:FavoriteTracks") {
			if let temp = try? JSONDecoder().decode([Track].self, from: data) {
				self.favoriteTracks = temp
			} else {
				self.favoriteTracks = []
			}
		}
		if let data = defaults.data(forKey: "OfflineDB:Albums") {
			if let temp = try? JSONDecoder().decode([Album].self, from: data) {
				self.albums = temp
			} else {
				self.albums = []
			}
		}
		if let data = defaults.data(forKey: "OfflineDB:AlbumTracks") {
			if let temp = try? JSONDecoder().decode([Album: [Track]].self, from: data) {
				self.albumTracks = temp
			} else {
				self.albumTracks = [:]
			}
		}
		if let data = defaults.data(forKey: "OfflineDB:Playlists") {
			if let temp = try? JSONDecoder().decode([Playlist].self, from: data) {
				self.playlists = temp
			} else {
				self.playlists = []
			}
		}
		if let data = defaults.data(forKey: "OfflineDB:PlaylistItems") {
			if let temp = try? JSONDecoder().decode([Playlist: [PlaylistItem]].self, from: data) {
				self.playlistItems = temp
			} else {
				self.playlistItems = [:]
			}
		} else if let data = defaults.data(forKey: "OfflineDB:PlaylistTracks"), let temp = try? JSONDecoder().decode([Playlist: [Track]].self, from: data) {
			// Stored before playlists kept their videos. The next sync replaces the tracks Tidal had in place of the videos.
			self.playlistItems = temp.mapValues { $0.map(PlaylistItem.track) }
		}
		defaults.removeObject(forKey: "OfflineDB:PlaylistTracks")
		if let data = defaults.data(forKey: "OfflineDB:Videos") {
			if let temp = try? JSONDecoder().decode([Video].self, from: data) {
				self.videos = temp
			} else {
				self.videos = []
			}
		}
		
		// Nothing loads the tracks of an album again, so without them it would be marked as offline without its files.
		// The next sync loads the tracks of the favorites and the items of the playlists.
		self.albums = self.albums.filter { albumTracks[$0] != nil }
		// Removals used to leave these behind
		let albums = self.albums
		let playlists = self.playlists
		self.albumTracks = self.albumTracks.filter { albums.contains($0.key) }
		self.playlistItems = self.playlistItems.filter { playlists.contains($0.key) }
		
		updateTracks()
		didLoad = true
		save()
	}
	
	func clear() {
		favoriteTracks = []
		albums = []
		albumTracks = [:]
		playlists = []
		playlistItems = [:]
		videos = []
	}
	
	/// With `@Observable`, setting a property in `init` calls its `didSet` as well.
	/// Saving there would replace everything that isn't loaded yet with nothing, and the next sync would delete its files.
	@ObservationIgnored private var didLoad = false
	
	private func save() {
		guard didLoad else { return }
		
		let favoriteTracksData = try? JSONEncoder().encode(favoriteTracks)
		defaults.set(favoriteTracksData, forKey: "OfflineDB:FavoriteTracks")
		
		let albumsData = try? JSONEncoder().encode(albums)
		defaults.set(albumsData, forKey: "OfflineDB:Albums")
		
		let albumTracksData = try? JSONEncoder().encode(albumTracks)
		defaults.set(albumTracksData, forKey: "OfflineDB:AlbumTracks")
		
		let playlistsData = try? JSONEncoder().encode(playlists)
		defaults.set(playlistsData, forKey: "OfflineDB:Playlists")
		
		let playlistItemsData = try? JSONEncoder().encode(playlistItems)
		defaults.set(playlistItemsData, forKey: "OfflineDB:PlaylistItems")
		
		let videosData = try? JSONEncoder().encode(videos)
		defaults.set(videosData, forKey: "OfflineDB:Videos")
	}
}
