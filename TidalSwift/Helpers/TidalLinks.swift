//
//  TidalLinks.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.09.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "TidalLinks")

extension URL {
	/// Tidal's sharing page for an item URL, which lets the recipient pick their music service
	var tidalShareUrl: URL {
		appending(path: "u")
	}
}

extension ViewState {
	/// The URL the Share button of the current view copies, if it has one
	var currentShareUrl: URL? {
		switch stack.last?.viewType {
		case .artist:
			stack.last?.artist?.url?.tidalShareUrl
		case .album:
			stack.last?.album?.url?.tidalShareUrl
		case .playlist:
			stack.last?.playlist?.url.tidalShareUrl
		default:
			nil
		}
	}
	
	/// Opens the view for a link. Tracks open their album, videos play in a window of their own.
	func open(_ link: TidalLink) {
		Task {
			if await !push(link) {
				logger.error("Couldn't load \(String(describing: link))")
				#if canImport(AppKit)
				NSSound.beep()
				#endif
			}
		}
	}
	
	private func push(_ link: TidalLink) async -> Bool {
		switch link {
		case .track(let id):
			guard let track = await session.track(trackId: id) else { return false }
			push(album: track.album)
		case .album(let id):
			guard let album = await session.album(albumId: id) else { return false }
			push(album: album)
		case .artist(let id):
			guard let artist = await session.artist(artistId: id) else { return false }
			push(artist: artist)
		case .playlist(let uuid):
			guard let playlist = await session.playlist(playlistId: uuid) else { return false }
			push(playlist: playlist)
		case .video(let id):
			#if canImport(AppKit)
			// There's no view for a single video, so it plays like on a double click
			guard let video = await session.video(videoId: id) else { return false }
			return await player.play(video: video)
			#else
			return false
			#endif
		}
		return true
	}
}
