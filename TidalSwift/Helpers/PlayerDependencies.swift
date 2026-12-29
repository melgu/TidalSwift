//
//  PlayerDependencies.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 28.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

// What the player needs from outside, so it can be tested without a login, the offline library and the media keys

/// Where the player gets its content from. Everything is nil if it can't be loaded.
protocol PlayerSource {
	func stream(for track: Track, audioQuality: AudioQuality, preferDolbyAtmos: Bool) async -> AudioStream?
	func playbackUrl(for video: Video) async -> URL?
	
	/// Without the videos, as they open in a window of their own
	func tracks(of playlist: Playlist) async -> [Track]?
	func tracks(of album: Album) async -> [Track]?
	func topTracks(of artist: Artist) async -> [Track]?
}

/// Shows what's playing outside of the app, and receives commands from there
protocol NowPlayingCenter {
	func register(_ commands: PlayerCommands)
	func update(track: Track)
	func update(playing: Bool, elapsed: Double)
	func clear()
}

/// Shows one video at a time, apart from the queue
protocol VideoScreen {
	/// Replaces the current video, if there is one
	func show(_ url: URL, title: String, volume: Float)
	/// Also stops the video
	func close()
}

struct PlayerCommands {
	let play: @MainActor () -> Void
	let pause: @MainActor () -> Void
	let togglePlay: @MainActor () -> Void
	let next: @MainActor () -> Void
	let previous: @MainActor () -> Void
	let seek: @MainActor (Double) -> Void
}
