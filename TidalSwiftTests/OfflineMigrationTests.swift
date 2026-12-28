//
//  OfflineMigrationTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

/// Loads the offline library as released versions stored it. What can't be loaded is lost, and the next sync deletes its files.
///
/// Each fixture was written with the models of its version. When the format changes, add one and leave the others as they are.
struct OfflineMigrationTests {
	/// The last version that stored playlists without their videos, and the first with the current format that has a fixture
	nonisolated static let versions = ["1.1.2", "1.3.7"]
	
	@Test(arguments: versions) func loadsEverything(version: String) throws {
		let defaults = try MemoryDefaults(fixture: "OfflineDB-\(version)")
		// The first start stores everything in the current format, which the second one loads
		for start in 1...2 {
			let db = OfflineDB(defaults: defaults)
			
			#expect(db.favoriteTracks.map(\.id) == [101, 102], "Start \(start)")
			#expect(db.albums.map(\.id) == [201], "Start \(start)")
			let album = try #require(db.albums.first)
			#expect(db.albumTracks[album]?.map(\.id) == [101, 103, 104], "Start \(start)")
			
			#expect(db.playlists.map(\.title) == ["Example Playlist"], "Start \(start)")
			let playlist = try #require(db.playlists.first)
			// Tidal had a track in place of the video before, which the fixture leaves out
			let items = version == "1.1.2" ? [105, 102] : [105, 301, 102]
			#expect(db.playlistItems[playlist]?.map(\.mediaId) == items, "Start \(start)")
			
			#expect(db.videos.map(\.id) == [302], "Start \(start)")
			// Without 104, which can't be played
			#expect(Set(db.tracks.map(\.id)) == [101, 102, 103, 105], "Start \(start)")
		}
	}
	
	/// The sync picks the files by these
	@Test(arguments: versions) func keepsAudioModes(version: String) throws {
		let db = OfflineDB(defaults: try MemoryDefaults(fixture: "OfflineDB-\(version)"))
		let track = try #require(db.favoriteTracks.first)
		#expect(track.hasDolbyAtmos)
		#expect(track.hasStereo)
	}
	
	@Test func removesOutdatedKeys() throws {
		let defaults = try MemoryDefaults(fixture: "OfflineDB-1.1.2")
		_ = OfflineDB(defaults: defaults)
		#expect(defaults.values["OfflineDB:PlaylistTracks"] == nil)
		#expect(defaults.values["OfflineDB:PlaylistItems"] != nil)
	}
	
	// MARK: - Unreadable data
	
	nonisolated static let unreadable = Data("unreadable".utf8)
	
	/// An album without its tracks would stay marked as offline without having any files
	@Test func removesAlbumsWithoutTracks() throws {
		let defaults = try MemoryDefaults(fixture: "OfflineDB-1.3.7")
		defaults.set(Self.unreadable, forKey: "OfflineDB:AlbumTracks")
		
		for start in 1...2 {
			let db = OfflineDB(defaults: defaults)
			#expect(db.albums.isEmpty, "Start \(start)")
			#expect(db.albumTracks.isEmpty, "Start \(start)")
			#expect(Set(db.tracks.map(\.id)) == [101, 102, 105], "Start \(start)")
		}
	}
	
	/// The next sync loads the items of a playlist again
	@Test func keepsPlaylistsWithoutItems() throws {
		let defaults = try MemoryDefaults(fixture: "OfflineDB-1.3.7")
		defaults.set(Self.unreadable, forKey: "OfflineDB:PlaylistItems")
		
		let db = OfflineDB(defaults: defaults)
		#expect(db.playlists.count == 1)
		#expect(db.playlistItems.isEmpty)
	}
	
	@Test func removesContentWithoutItsAlbumOrPlaylist() throws {
		let defaults = try MemoryDefaults(fixture: "OfflineDB-1.3.7")
		defaults.set(Self.unreadable, forKey: "OfflineDB:Albums")
		defaults.set(Self.unreadable, forKey: "OfflineDB:Playlists")
		
		let db = OfflineDB(defaults: defaults)
		#expect(db.albumTracks.isEmpty)
		#expect(db.playlistItems.isEmpty)
		#expect(Set(db.tracks.map(\.id)) == [101, 102])
		#expect(db.allVideos.map(\.id) == [302])
	}
}
