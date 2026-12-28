//
//  ViewCacheTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

struct ViewCacheTests {
	private func store(album id: Int, in cache: inout ViewCache) {
		cache.albumTracks[id] = [TestData.track(id)]
		cache.didStore(.album(id))
	}
	
	@Test func keepsTheLatestPages() {
		var cache = ViewCache()
		for id in 1...ViewCache.maxPages + 5 {
			store(album: id, in: &cache)
		}
		
		#expect(cache.pages.count == ViewCache.maxPages)
		#expect(Set(cache.albumTracks.keys) == Set(6...ViewCache.maxPages + 5))
	}
	
	@Test func openingAPageAgainKeepsItLonger() {
		var cache = ViewCache()
		for id in 1...ViewCache.maxPages {
			store(album: id, in: &cache)
		}
		store(album: 1, in: &cache)
		#expect(cache.pages.count == ViewCache.maxPages)
		
		store(album: ViewCache.maxPages + 1, in: &cache)
		#expect(cache.albumTracks[1] != nil)
		#expect(cache.albumTracks[2] == nil)
	}
	
	/// Content that isn't removed with its page would stay in the file forever
	@Test func removesAllContentOfAPage() throws {
		var cache = ViewCache()
		cache.searchResponses["term"] = try TestData.searchResponse(tracks: TestData.tracks(1))
		cache.didStore(.search("term"))
		cache.mixTracks["mix"] = TestData.tracks(1)
		cache.didStore(.mix("mix"))
		cache.artistTopTracks[1] = TestData.tracks(1)
		cache.artistAlbums[1] = [TestData.album(1)]
		cache.artistAlbumsEpsAndSingles[1] = [TestData.album(2)]
		cache.artistAlbumsAppearances[1] = [TestData.album(3)]
		cache.artistVideos[1] = [TestData.video(1)]
		cache.didStore(.artist(1))
		cache.playlistItems["A"] = [.track(TestData.track(1))]
		cache.didStore(.playlist("A"))
		
		for id in 1...ViewCache.maxPages {
			store(album: id, in: &cache)
		}
		#expect(cache.searchResponses.isEmpty)
		#expect(cache.mixTracks.isEmpty)
		#expect(cache.artistTopTracks.isEmpty)
		#expect(cache.artistAlbums.isEmpty)
		#expect(cache.artistAlbumsEpsAndSingles.isEmpty)
		#expect(cache.artistAlbumsAppearances.isEmpty)
		#expect(cache.artistVideos.isEmpty)
		#expect(cache.playlistItems.isEmpty)
	}
	
	@Test func theLimitDoesNotAffectFavorites() {
		var cache = ViewCache()
		cache.favoriteTracks = (1...ViewCache.maxPages * 2).map { TestData.track($0) }
		cache.favoriteAlbums = [TestData.album(1)]
		cache.newReleases = [TestData.album(2)]
		for id in 1...ViewCache.maxPages + 5 {
			store(album: id, in: &cache)
		}
		
		#expect(cache.favoriteTracks?.count == ViewCache.maxPages * 2)
		#expect(cache.favoriteAlbums?.map(\.id) == [1])
		#expect(cache.newReleases?.map(\.id) == [2])
	}
	
	@Test func savesAndLoads() throws {
		var cache = ViewCache()
		cache.favoriteTracks = TestData.tracks(1, 2)
		cache.playlistItems["A"] = [.track(TestData.track(3)), .video(TestData.video(4))]
		cache.didStore(.playlist("A"))
		store(album: 5, in: &cache)
		
		let loaded = try ViewCache(fileContent: cache.fileContent())
		#expect(loaded.favoriteTracks?.map(\.id) == [1, 2])
		#expect(loaded.playlistItems["A"]?.map(\.mediaId) == [3, 4])
		#expect(loaded.albumTracks[5]?.map(\.id) == [5])
		// Otherwise the limit wouldn't apply to pages stored before a restart
		#expect(loaded.pages == [.playlist("A"), .album(5)])
	}
	
	@Test func rejectsADamagedFile() {
		#expect(throws: (any Error).self) {
			try ViewCache(fileContent: Data("damaged".utf8))
		}
	}
}
