//
//  Player+Video.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 28.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

#if canImport(AppKit)
import AppKit
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "Player")

extension Player {
	/// Opens a video in a window of its own and pauses the music. Returns false if it can't be played.
	@discardableResult
	func play(video: Video) async -> Bool {
		logger.debug("Play Video: \(video.title)")
		guard let url = await source.playbackUrl(for: video) else {
			logger.error("No URL to play video \(video.id)")
			return false
		}
		pause()
		let controller = VideoPlayerController(videoUrl: url, volume: playbackInfo.volume)
		controller.window?.title = "\(video.title) - \(video.artists.formArtistString())"
		controller.showWindow(nil)
		return true
	}
}
#endif
