//
//  OfflineRestartTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

/// What's marked as offline has to survive restarts, as the sync deletes the files of everything else
struct OfflineRestartTests {
	let defaults = MemoryDefaults()
	
	private func ids(_ tracks: Set<Track>) -> Set<Int> {
		Set(tracks.map(\.id))
	}
	
	@Test func keepsEverything() {
		let album = TestData.album(1)
		let playlist = TestData.playlist("A")
		
		let db = OfflineDB(defaults: defaults)
		db.setFavoriteTracks(to: TestData.tracks(1, 2))
		db.add(album)
		db.setTracks(for: album, to: TestData.tracks(2, 3))
		db.add(playlist)
		db.setItems(for: playlist, to: [.track(TestData.track(4)), .video(TestData.video(5))])
		db.add(TestData.video(6))
		
		for restart in 1...3 {
			let db = OfflineDB(defaults: defaults)
			#expect(db.favoriteTracks.map(\.id) == [1, 2], "Restart \(restart)")
			#expect(db.albums == [album], "Restart \(restart)")
			#expect(db.albumTracks[album]?.map(\.id) == [2, 3], "Restart \(restart)")
			#expect(db.playlists == [playlist], "Restart \(restart)")
			#expect(db.playlistItems[playlist]?.map(\.mediaId) == [4, 5], "Restart \(restart)")
			#expect(db.allVideos.map(\.id) == [6, 5], "Restart \(restart)")
			#expect(ids(db.tracks) == [1, 2, 3, 4], "Restart \(restart)")
		}
	}
	
	/// The view cache keeps a limited number of albums and playlists, but the offline ones have to be there without a connection
	@Test func keepsMoreContentThanTheViewCache() {
		let albums = (1...ViewCache.maxPages + 20).map { TestData.album($0) }
		let db = OfflineDB(defaults: defaults)
		for album in albums {
			db.add(album)
			db.setTracks(for: album, to: [TestData.track(album.id)])
		}
		
		let restarted = OfflineDB(defaults: defaults)
		#expect(restarted.albums == albums)
		for album in albums {
			#expect(restarted.albumTracks[album]?.map(\.id) == [album.id])
		}
	}
	
	@Test func staysEmptyAfterClearing() {
		let album = TestData.album(1)
		let db = OfflineDB(defaults: defaults)
		db.setFavoriteTracks(to: TestData.tracks(1))
		db.add(album)
		db.setTracks(for: album, to: TestData.tracks(2))
		db.add(TestData.video(3))
		db.clear()
		
		let restarted = OfflineDB(defaults: defaults)
		#expect(restarted.tracks.isEmpty)
		#expect(restarted.albums.isEmpty)
		#expect(restarted.allVideos.isEmpty)
	}
	
	// MARK: - Shared tracks
	
	@Test func keepsTracksThatAreStillNeeded() {
		let album = TestData.album(1)
		let first = TestData.playlist("A")
		let second = TestData.playlist("B")
		
		let db = OfflineDB(defaults: defaults)
		db.setFavoriteTracks(to: TestData.tracks(1))
		db.add(album)
		db.setTracks(for: album, to: TestData.tracks(1, 2))
		db.add(first)
		db.setItems(for: first, to: TestData.tracks(2, 3).map(PlaylistItem.track))
		db.add(second)
		db.setItems(for: second, to: TestData.tracks(3, 4).map(PlaylistItem.track))
		#expect(ids(db.tracks) == [1, 2, 3, 4])
		
		db.remove(album)
		db.setTracks(for: album, to: nil)
		#expect(ids(db.tracks) == [1, 2, 3, 4])
		
		db.remove(first)
		db.setItems(for: first, to: nil)
		#expect(ids(db.tracks) == [1, 3, 4])
		
		db.setFavoriteTracks(to: [])
		#expect(ids(db.tracks) == [3, 4])
		#expect(ids(OfflineDB(defaults: defaults).tracks) == [3, 4])
	}
	
	@Test func keepsVideosThatAreStillNeeded() {
		let playlist = TestData.playlist("A")
		let video = TestData.video(1)
		
		let db = OfflineDB(defaults: defaults)
		db.add(video)
		db.add(playlist)
		db.setItems(for: playlist, to: [.video(video)])
		#expect(db.allVideos == [video])
		
		db.remove(video)
		#expect(db.allVideos == [video])
		
		db.remove(playlist)
		db.setItems(for: playlist, to: nil)
		#expect(db.allVideos.isEmpty)
	}
	
	@Test func leavesOutTracksThatCannotBePlayed() {
		let db = OfflineDB(defaults: defaults)
		db.setFavoriteTracks(to: [
			TestData.track(1),
			TestData.track(2, streamReady: false),
			TestData.track(3, modes: [.sony360RealityAudio]),
			TestData.track(4, modes: [.dolbyAtmos])
		])
		#expect(ids(db.tracks) == [1, 4])
	}
}
