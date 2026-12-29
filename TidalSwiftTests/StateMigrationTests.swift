//
//  StateMigrationTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

/// Restores the sorting and the playback state as released versions stored them. What can't be read is reset on the next start.
///
/// When the format changes, add a fixture and leave the others as they are.
struct StateMigrationTests {
	private func stored<Value: Decodable>(_ type: Value.Type, key: String, version: String) throws -> Value {
		let defaults = try MemoryDefaults(fixture: "State-\(version)")
		return try JSONDecoder().decode(type, from: try #require(defaults.data(forKey: key)))
	}
	
	// MARK: - Sorting
	
	/// The last versions without the sorting of offline videos and without playlist folders, and one with both
	@Test(arguments: ["0.9", "1.1.2", "1.3.8"]) func restoresTheSorting(version: String) throws {
		let state = SortingState()
		state.restore(try stored(CodableSortingState.self, key: "SortingState", version: version))
		
		#expect(state.favoritePlaylistSorting == .lastUpdated)
		#expect(state.favoritePlaylistReversed)
		#expect(state.favoriteAlbumSorting == .releaseDate)
		#expect(!state.favoriteAlbumReversed)
		#expect(state.favoriteTrackSorting == .albumReleaseDate)
		#expect(state.favoriteTrackReversed)
		#expect(state.favoriteVideoSorting == .popularity)
		#expect(!state.favoriteVideoReversed)
		#expect(state.favoriteArtistSorting == .name)
		#expect(state.favoriteArtistReversed)
		#expect(state.offlinePlaylistSorting == .type)
		#expect(!state.offlinePlaylistReversed)
		#expect(state.offlineAlbumSorting == .artists)
		#expect(state.offlineAlbumReversed)
		#expect(state.offlineTrackSorting == .album)
		#expect(state.offlineTrackReversed)
		
		// The defaults, where the version didn't have them
		#expect(state.offlineVideoSorting == (version == "0.9" ? .dateAdded : .duration))
		#expect(state.offlineVideoReversed == (version != "0.9"))
		#expect(state.favoritePlaylistShowsFolders == (version != "1.3.8"))
	}
	
	// MARK: - Playback
	
	@Test(arguments: ["1.1.2", "1.3.8"]) func restoresThePlayback(version: String) async throws {
		let nowPlaying = FakeNowPlayingCenter()
		let player = Player(source: try FakePlayerSource(), nowPlaying: nowPlaying, audioQuality: .high)
		player.restore(try stored(CodablePlaybackInfo.self, key: "PlaybackInfo", version: version))
		
		#expect(player.playbackInfo.volume == 0.5)
		#expect(player.playbackInfo.shuffle)
		#expect(player.playbackInfo.repeatState == .all)
		#expect(player.playbackInfo.pauseAfter)
		// Turning on shuffle must not shuffle the restored queue again
		#expect(player.queueInfo.queue.map(\.id) == [102, 103, 101])
		#expect(player.queueInfo.nonShuffledQueue.map(\.id) == [101, 102, 103])
		#expect(player.queueInfo.currentItem?.id == 103)
		#expect(player.queueInfo.maxHistoryItems == 50)
		#expect(player.queueInfo.history.prefix(2).map(\.id) == [101, 102])
		
		await wait(for: "the current track") { nowPlaying.trackId == 103 }
		#expect(!player.playbackInfo.playing)
		#expect(!nowPlaying.isPlaying)
	}
	
	// MARK: - Current format
	
	/// If one of these fails, the format changed: add a fixture of the last release, and test with that one here
	@Test func storesTheSortingLikeTheLastRelease() throws {
		let state = SortingState()
		state.restore(try stored(CodableSortingState.self, key: "SortingState", version: "1.3.8"))
		try expectSameFormat(state.codable, key: "SortingState")
	}
	
	@Test func storesThePlaybackLikeTheLastRelease() throws {
		let player = Player(source: try FakePlayerSource(), nowPlaying: FakeNowPlayingCenter(), audioQuality: .high)
		player.restore(try stored(CodablePlaybackInfo.self, key: "PlaybackInfo", version: "1.3.8"))
		var codable = player.codable
		// Follows the player, and the restored track was added
		codable.fraction = 0.25
		codable.history.removeLast()
		try expectSameFormat(codable, key: "PlaybackInfo")
	}
	
	private func expectSameFormat(_ value: some Encodable, key: String) throws {
		let release = try #require(try MemoryDefaults(fixture: "State-1.3.8").data(forKey: key))
		let expected = try JSONSerialization.jsonObject(with: release) as? NSDictionary
		let current = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary
		#expect(expected != nil)
		#expect(current == expected)
	}
}
