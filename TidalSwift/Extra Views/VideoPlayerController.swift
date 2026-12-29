//
//  VideoPlayerController.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 21.08.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import AVKit

#if canImport(AppKit)
/// The window videos play in. There's only one, which the next video reuses.
final class VideoPlayerController: NSWindowController, NSWindowDelegate, VideoScreen {
	private let player = AVPlayer()
	
	convenience init() {
		let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
							  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
							  backing: .buffered,
							  defer: true)
		self.init(window: window)
		
		let playerView = AVPlayerView()
		playerView.player = player
		window.contentView = playerView
		window.delegate = self
		window.center()
	}
	
	func show(_ url: URL, title: String, volume: Float) {
		// Another video in the open window keeps the volume set there
		if player.currentItem == nil {
			player.volume = volume
		}
		player.replaceCurrentItem(with: AVPlayerItem(url: url))
		player.play()
		
		window?.title = title
		if window?.isMiniaturized == true {
			window?.deminiaturize(nil)
		}
		showWindow(nil)
	}
	
	/// Closes the window for the music. Closing the last visible window quits the app, so this only hides it.
	override func close() {
		stop()
		guard let window, window.isVisible || window.isMiniaturized else {
			return
		}
		if window.styleMask.contains(.fullScreen) {
			// Hiding it would leave its empty space behind
			super.close()
		} else if window.isMiniaturized {
			// Can't be hidden while it's in the Dock
			window.deminiaturize(nil)
		} else {
			window.orderOut(nil)
		}
	}
	
	func windowDidDeminiaturize(_ notification: Notification) {
		if player.currentItem == nil {
			window?.orderOut(nil)
		}
	}
	
	// When the user closes it. The window is kept for the next video, so this one has to be stopped.
	func windowWillClose(_ notification: Notification) {
		stop()
	}
	
	private func stop() {
		player.pause()
		player.replaceCurrentItem(with: nil)
	}
}
#endif
