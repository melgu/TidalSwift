//
//  TidalLinks.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.09.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib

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
		handleError.task { [self] in
			try await push(link)
		}
	}
	
	private func push(_ link: TidalLink) async throws {
		switch link {
		case .track(let id):
			let track = try await session.track(trackId: id).orThrow(.openingLink)
			push(album: track.album)
		case .album(let id):
			let album = try await session.album(albumId: id).orThrow(.openingLink)
			push(album: album)
		case .artist(let id):
			let artist = try await session.artist(artistId: id).orThrow(.openingLink)
			push(artist: artist)
		case .playlist(let uuid):
			let playlist = try await session.playlist(playlistId: uuid).orThrow(.openingLink)
			push(playlist: playlist)
		case .video(let id):
			#if canImport(AppKit)
			// There's no view for a single video, so it plays like on a double click
			let video = try await session.video(videoId: id).orThrow(.openingLink)
			try await player.play(video: video)
			#else
			throw ActionError.openingLink
			#endif
		}
	}
}
