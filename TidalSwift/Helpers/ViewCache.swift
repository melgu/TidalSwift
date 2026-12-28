//
//  ViewCache.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 26.11.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

/// The content views show until it's loaded again. Offline albums and playlists don't depend on it, `Offline` keeps their content itself.
nonisolated struct ViewCache: Codable {
	/// A page with content of its own. There can be any number of them, so only the latest are kept, unlike the favorites.
	enum Page: Codable, Hashable {
		case search(String)
		case mix(String)
		case artist(Int)
		case album(Int)
		case playlist(String)
	}
	
	static let maxPages = 100
	/// The latest is the last
	private(set) var pages: [Page] = []
	
	var newReleases: [Album]?
	var mixes: [MixesItem]?
	
	var favoriteArtists: [Artist]?
	var favoriteAlbums: [Album]?
	var favoritePlaylists: [Playlist]?
	/// The favorite playlists with their folders
	var playlistFolderItems: [PlaylistFolderItem]?
	var favoriteTracks: [Track]?
	var favoriteVideos: [Video]?
	
	var searchResponses: [String: SearchResponse] = [:]
	var mixTracks: [String: [Track]] = [:]
	var artistTopTracks: [Int: [Track]] = [:]
	var artistAlbums: [Int: [Album]] = [:]
	var artistAlbumsEpsAndSingles: [Int: [Album]] = [:]
	var artistAlbumsAppearances: [Int: [Album]] = [:]
	var artistVideos: [Int: [Video]] = [:]
	var albumTracks: [Int: [Track]] = [:]
	var playlistItems: [String: [PlaylistItem]] = [:]
	
	/// Call it after storing the content of a page. Removes the oldest pages if there are too many.
	mutating func didStore(_ page: Page) {
		pages.removeAll { $0 == page }
		pages.append(page)
		while pages.count > Self.maxPages {
			removeContent(of: pages.removeFirst())
		}
	}
	
	private mutating func removeContent(of page: Page) {
		switch page {
		case .search(let term):
			searchResponses[term] = nil
		case .mix(let id):
			mixTracks[id] = nil
		case .artist(let id):
			artistTopTracks[id] = nil
			artistAlbums[id] = nil
			artistAlbumsEpsAndSingles[id] = nil
			artistAlbumsAppearances[id] = nil
			artistVideos[id] = nil
		case .album(let id):
			albumTracks[id] = nil
		case .playlist(let id):
			playlistItems[id] = nil
		}
	}
}

// MARK: - File

/// A compressed file in the caches folder, as the cache gets too large for the user defaults. The system can delete it when space runs low.
nonisolated extension ViewCache {
	private static var file: URL {
		.cachesDirectory.appending(path: "ViewCache.json.lzfse")
	}
	
	static func load() -> ViewCache? {
		guard let fileContent = try? Data(contentsOf: file) else { return nil }
		return try? ViewCache(fileContent: fileContent)
	}
	
	init(fileContent: Data) throws {
		let data = try (fileContent as NSData).decompressed(using: .lzfse) as Data
		self = try JSONDecoder().decode(ViewCache.self, from: data)
	}
	
	func fileContent() throws -> Data {
		try (JSONEncoder().encode(self) as NSData).compressed(using: .lzfse) as Data
	}
	
	static func write(_ fileContent: Data) throws {
		try fileContent.write(to: file, options: .atomic)
	}
	
	static func removeFile() {
		try? FileManager.default.removeItem(at: file)
	}
}
