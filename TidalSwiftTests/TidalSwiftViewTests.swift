//
//  TidalSwiftViewTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

/// The view stack and history
struct TidalSwiftViewTests {
	/// Has all kinds of content, more than any view really has
	private func viewWithContent() throws -> TidalSwiftView {
		var view = TidalSwiftView(viewType: .album, album: TestData.album(1))
		view.loadingState = .successful
		view.searchResponse = try TestData.searchResponse(tracks: TestData.tracks(1))
		view.mixes = []
		view.artists = [TestData.artist(1)]
		view.albums = [TestData.album(2)]
		view.albumsEpsAndSingles = [TestData.album(3)]
		view.albumsAppearances = [TestData.album(4)]
		view.playlists = [TestData.playlist("A")]
		view.tracks = TestData.tracks(1, 2)
		view.videos = [TestData.video(1)]
		view.playlistItems = [.track(TestData.track(1))]
		view.folderItems = [.folder(TestData.folder("F"))]
		return view
	}
	
	/// Compares the stored keys, so content added to the view later is noticed as well
	@Test func isSavedWithoutContent() throws {
		let data = try JSONEncoder().encode(viewWithContent().withoutContent)
		let content = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
		#expect(Set(content.keys) == ["viewType", "album", "loadingState"])
	}
	
	@Test func opensTheSameViewsAfterARestart() throws {
		let stack = [
			TidalSwiftView(viewType: .favoriteTracks),
			TidalSwiftView(viewType: .artist, artist: TestData.artist(1)),
			try viewWithContent(),
			TidalSwiftView(viewType: .playlist, playlist: TestData.playlist("A")),
			TidalSwiftView(viewType: .playlistFolder, folder: TestData.folder("F"))
		]
		
		let data = try JSONEncoder().encode(stack.map(\.withoutContent))
		let restored = try JSONDecoder().decode([TidalSwiftView].self, from: data)
		
		#expect(restored.map(\.id) == stack.map(\.id))
		#expect(restored[1].artist?.name == "Artist 1")
		#expect(restored[2].album?.title == "Album 1")
		// The views load their content themselves
		#expect(restored.allSatisfy { $0.loadingState == .loading && $0.tracks == nil })
	}
	
	/// TidalSwift 1.3.6 and earlier saved it
	@Test func loadsViewsSavedWithContent() throws {
		let data = try JSONEncoder().encode([viewWithContent()])
		let restored = try JSONDecoder().decode([TidalSwiftView].self, from: data)
		#expect(restored.first?.album?.id == 1)
	}
	
	// MARK: - History
	
	@Test func historyHasEachViewOnce() throws {
		var history: [TidalSwiftView] = []
		history.addToHistory(TidalSwiftView(viewType: .album, album: TestData.album(1)), maxItems: 10)
		history.addToHistory(TidalSwiftView(viewType: .album, album: TestData.album(2)), maxItems: 10)
		// The same album, but with its content
		history.addToHistory(try viewWithContent(), maxItems: 10)
		#expect(history.map(\.album?.id) == [2, 1])
	}
	
	@Test func historyKeepsTheLatestViews() {
		var history: [TidalSwiftView] = []
		for id in 1...5 {
			history.addToHistory(TidalSwiftView(viewType: .album, album: TestData.album(id)), maxItems: 3)
		}
		#expect(history.map(\.album?.id) == [3, 4, 5])
	}
}
