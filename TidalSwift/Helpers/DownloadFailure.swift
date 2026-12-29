//
//  DownloadFailure.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

/// A download that failed, completely or in part, with the titles the library's errors don't have
nonisolated struct DownloadFailure: LocalizedError {
	/// What couldn't be downloaded
	let titles: [String]
	let reason: DownloadError
	var downloadedTracks = 0
	
	var errorDescription: String? {
		if titles.count == 1 {
			// System errors end with a period, the library's own don't
			let reason = reason.localizedDescription
			return "Couldn't download \(titles.quotedList()). \(reason)\(reason.hasSuffix(".") ? "" : ".")"
		}
		let summary = "Couldn't download \(titles.count) items: \(titles.quotedList())."
		return downloadedTracks == 0 ? summary : "\(summary) The other \(downloadedTracks == 1 ? "track was" : "\(downloadedTracks) tracks were") downloaded."
	}
}

extension Download {
	func downloadNamingFailure(track: Track, options: DownloadOptions) async throws {
		do {
			try await download(track: track, options: options)
		} catch {
			throw DownloadFailure(titles: [track.title], reason: error)
		}
	}
	
	func downloadNamingFailure(video: Video, options: DownloadOptions) async throws {
		do {
			try await download(video: video, options: options)
		} catch {
			throw DownloadFailure(titles: [video.title], reason: error)
		}
	}
}

extension DownloadResult {
	/// Throws a single error for everything that failed
	func throwFailures() throws {
		guard let first = failures.first else { return }
		throw DownloadFailure(titles: failures.map(\.item.title), reason: first.error, downloadedTracks: downloadedTracks)
	}
}

private extension DownloadResult.Item {
	var title: String {
		switch self {
		case .track(let track): track.title
		case .album(let album): album.title
		case .artist(let artist): artist.name
		case .playlist(let playlist): playlist.title
		}
	}
}
