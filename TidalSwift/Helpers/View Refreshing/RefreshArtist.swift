//
//  RefreshArtist.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "RefreshArtist")

extension ViewState {
	func artist() {
		guard var view = stack.last else {
			return
		}
		guard let artist = stack.last?.artist else {
			view.loadingState = .error
			replaceCurrentView(with: view)
			return
		}
		
		view.tracks = cache.artistTopTracks[artist.id]
		view.albums = cache.artistAlbums[artist.id]
		view.albumsEpsAndSingles = cache.artistAlbumsEpsAndSingles[artist.id]
		view.albumsAppearances = cache.artistAlbumsAppearances[artist.id]
		view.videos = cache.artistVideos[artist.id]
		view.loadingState = .loading
		replaceCurrentView(with: view)
		
		refreshTask?.cancel()
		refreshTask = Task { [self] in
			await refreshArtist()
		}
	}
	
	private func refreshArtist() async {
		guard var view = stack.last else {
			return
		}
		
		guard let artist = stack.last?.artist else {
			guard !Task.isCancelled else { return }
			view.loadingState = .error
			replaceCurrentView(with: view)
			return
		}
		
		if artist.url == nil {
			logger.debug("Album incomplete. Loading complete Artist: \(artist.name)")
			if let tArtist = await session.artist(artistId: artist.id) {
				guard !Task.isCancelled else { return }
				view.artist = tArtist
			} else {
				guard !Task.isCancelled else { return }
				view.loadingState = .error
				replaceCurrentView(with: view)
				return
			}
		}
		
		view.tracks = await session.artistTopTracks(artistId: artist.id, limit: 30, offset: 0)
		view.albums = await session.artistAlbums(artistId: artist.id)
		view.albumsEpsAndSingles = await session.artistAlbums(artistId: artist.id, filter: .epsAndSingles)
		view.albumsAppearances = await session.artistAlbums(artistId: artist.id, filter: .appearances)
		view.videos = await session.artistVideos(artistId: artist.id)
		
		guard !Task.isCancelled else { return }
		if view.tracks != nil && view.albums != nil && view.videos != nil {
			view.loadingState = .successful
			cache.artistTopTracks[artist.id] = view.tracks
			cache.artistAlbums[artist.id] = view.albums
			// These may have failed to load, which shouldn't clear them from the cache
			if let albumsEpsAndSingles = view.albumsEpsAndSingles {
				cache.artistAlbumsEpsAndSingles[artist.id] = albumsEpsAndSingles
			}
			if let albumsAppearances = view.albumsAppearances {
				cache.artistAlbumsAppearances[artist.id] = albumsAppearances
			}
			cache.artistVideos[artist.id] = view.videos
			cache.didStore(.artist(artist.id))
		} else {
			view.tracks = view.tracks ?? cache.artistTopTracks[artist.id]
			view.albums = view.albums ?? cache.artistAlbums[artist.id]
			view.albumsEpsAndSingles = view.albumsEpsAndSingles ?? cache.artistAlbumsEpsAndSingles[artist.id]
			view.albumsAppearances = view.albumsAppearances ?? cache.artistAlbumsAppearances[artist.id]
			view.videos = view.videos ?? cache.artistVideos[artist.id]
			view.loadingState = .error
		}
		replaceCurrentView(with: view)
	}
}
