//
//  PlayerFakes.swift
//  TidalSwiftTests
//

import AVFoundation
import Foundation
import Testing
import TidalSwiftLib

/// Plays silence instead of tracks
final class FakePlayerSource: PlayerSource {
	/// Tracks and videos Tidal has no stream for
	var unavailable: Set<Int> = []
	/// Tracks and videos that keep loading until they are taken out
	var blocked: Set<Int> = []
	private(set) var requests: [Int] = []
	
	/// By the ID of the playlist, album or artist
	var trackLists: [String: [Track]] = [:]
	
	private let silence: URL
	
	/// Long enough by default that no track ends during a test
	init(duration: Double = 60) throws {
		silence = try Self.makeSilence(duration: duration)
	}
	
	isolated deinit {
		try? FileManager.default.removeItem(at: silence)
	}
	
	private static func makeSilence(duration: Double) throws -> URL {
		let url = FileManager.default.temporaryDirectory.appending(path: "TidalSwiftTests-\(UUID().uuidString).caf")
		let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
		let frames = AVAudioFrameCount(duration * format.sampleRate)
		let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
		buffer.frameLength = frames
		try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
		return url
	}
	
	func stream(for track: Track, audioQuality: AudioQuality, preferDolbyAtmos: Bool) async -> AudioStream? {
		requests.append(track.id)
		while blocked.contains(track.id) {
			try? await Task.sleep(for: .milliseconds(5))
		}
		guard !unavailable.contains(track.id) else { return nil }
		return AudioStream(url: silence, pathExtension: "caf", isDolbyAtmos: false)
	}
	
	func playbackUrl(for video: Video) async -> URL? {
		while blocked.contains(video.id) {
			try? await Task.sleep(for: .milliseconds(5))
		}
		return unavailable.contains(video.id) ? nil : Self.url(ofVideo: video.id)
	}
	
	static func url(ofVideo id: Int) -> URL {
		URL(filePath: "/\(id).mp4")
	}
	
	func tracks(of playlist: Playlist) async -> [Track]? {
		trackLists[playlist.uuid]
	}
	
	func tracks(of album: Album) async -> [Track]? {
		trackLists[String(album.id)]
	}
	
	func topTracks(of artist: Artist) async -> [Track]? {
		trackLists[String(artist.id)]
	}
}

/// Records what the player reports, instead of taking over the media keys
final class FakeNowPlayingCenter: NowPlayingCenter {
	private(set) var commands: PlayerCommands?
	/// The track that is really loaded, not just the current one of the queue
	private(set) var trackId: Int?
	private(set) var loadedTrackIds: [Int] = []
	private(set) var isPlaying = false
	/// How often the track was played from its start
	private(set) var starts = 0
	
	func register(_ commands: PlayerCommands) {
		self.commands = commands
	}
	
	func update(track: Track) {
		trackId = track.id
		loadedTrackIds.append(track.id)
	}
	
	func update(playing: Bool, elapsed: Double) {
		isPlaying = playing
		if playing && elapsed == 0 {
			starts += 1
		}
	}
	
	func clear() {
		trackId = nil
		isPlaying = false
	}
}

/// Records the video, instead of opening a window
final class FakeVideoScreen: VideoScreen {
	private(set) var current: URL?
	private(set) var shown: [URL] = []
	
	func show(_ url: URL, title: String, volume: Float) {
		current = url
		shown.append(url)
	}
	
	func close() {
		current = nil
	}
}

/// Records errors, instead of showing them
final class RecordedErrors {
	private(set) var all: [ActionError] = []
	
	func record(_ error: Error) {
		if let error = error as? ActionError {
			all.append(error)
		} else {
			Issue.record("Unexpected error: \(error)")
		}
	}
}

/// Waits for something that happens asynchronously. Records an issue if it doesn't.
func wait(
	for description: Comment,
	timeout: Duration = .seconds(10),
	sourceLocation: SourceLocation = #_sourceLocation,
	until condition: () -> Bool
) async {
	let end = ContinuousClock.now + timeout
	while !condition() {
		guard ContinuousClock.now < end else {
			Issue.record("Timed out waiting for \(description)", sourceLocation: sourceLocation)
			return
		}
		try? await Task.sleep(for: .milliseconds(5))
	}
}
