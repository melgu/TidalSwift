//
//  Player.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 21.08.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import AVFoundation
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "Player")

@Observable
class Player {
	private let source: PlayerSource
	private var autoplayAfterAddNow: Bool
	
	private let avPlayer = AVPlayer()
	public let playbackInfo = PlaybackInfo()
	public let queueInfo = QueueInfo()
	@ObservationIgnored private let nowPlaying: NowPlayingCenter
	/// Nil where videos can't be played yet
	private let videoScreen: VideoScreen?
	/// Set by the app model, for what fails later or on its own
	@ObservationIgnored var handleError = EnvironmentValues().handleError
	
	@ObservationIgnored private var timeObserverToken: Any?
	@ObservationIgnored private var lyricsTimeObserverToken: Any?
	@ObservationIgnored private var isFollowingLyrics = false
	@ObservationIgnored private var lyricsLineTimes: [Double] = []
	
	@ObservationIgnored private var previousValue: Float = 1.0
	/// Tracks in a row that couldn't be loaded, to stop once the whole queue failed
	@ObservationIgnored private var failedItems = 0
	/// Where to return to once the whole queue failed
	@ObservationIgnored private var firstFailedIndex: Int?
	/// Whether a chosen track is loading, or the ones after it if it can't be loaded, instead of the queue just moving on
	@ObservationIgnored private var isStarting = false
	/// Whether that is the track from the last launch, which the user didn't ask for just now
	@ObservationIgnored private var isRestoring = false
	// Incremented on every item change, so outdated async loads can be discarded
	@ObservationIgnored private var itemLoadID = 0
	// The same for videos, also incremented when the music starts
	@ObservationIgnored private var videoLoadID = 0
	@ObservationIgnored private var isFetchingStream = false
	@ObservationIgnored private var itemStatusObservation: NSKeyValueObservation?
	@ObservationIgnored private var timeControlStatusObservation: NSKeyValueObservation?
	@ObservationIgnored private var waitingReasonObservation: NSKeyValueObservation?
	
	private var currentAudioQuality: AudioQuality
	/// What Tidal says it delivers, if it does
	private var currentStreamQuality: AudioQuality?
	private var currentIsDolbyAtmos = false
	private(set) var nextAudioQuality: AudioQuality
	private(set) var preferDolbyAtmos: Bool
	
	init(source: PlayerSource, nowPlaying: NowPlayingCenter, videoScreen: VideoScreen? = nil, audioQuality: AudioQuality, preferDolbyAtmos: Bool = false, autoplayAfterAddNow: Bool = true) {
		self.source = source
		self.currentAudioQuality = audioQuality
		self.nextAudioQuality = audioQuality
		self.preferDolbyAtmos = preferDolbyAtmos
		self.autoplayAfterAddNow = autoplayAfterAddNow
		self.nowPlaying = nowPlaying
		self.videoScreen = videoScreen
		
		timeObserverToken = avPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 1), queue: nil) { [weak self] _ in
			if let self {
				Task { @MainActor in
					self.playbackInfo.fraction = CGFloat(self.fraction())
					self.playbackInfo.playbackTimeInfo = self.playbackTimeInfo()
					// Boundary observers miss seeks, but this one also fires on every time jump
					self.updateActiveLyricsLine()
				}
			}
		}
		
		// Buffering after a seek or a stall also counts as loading
		timeControlStatusObservation = avPlayer.observe(\.timeControlStatus) { [weak self] _, _ in
			Task { @MainActor in
				self?.updateLoading()
			}
		}
		waitingReasonObservation = avPlayer.observe(\.reasonForWaitingToPlay) { [weak self] _, _ in
			Task { @MainActor in
				self?.updateLoading()
			}
		}
		
		playbackInfo.onVolumeChange = { [weak self] in self?.setVolume(to: $0) }
		playbackInfo.onShuffleChange = { [weak self] in self?.shuffle(enabled: $0) }
		
		nowPlaying.register(PlayerCommands(
			play: { [weak self] in self?.play() },
			pause: { [weak self] in self?.pause() },
			togglePlay: { [weak self] in self?.togglePlay() },
			next: { [weak self] in self?.next() },
			previous: { [weak self] in self?.previous() },
			seek: { [weak self] in self?.seek(toSeconds: $0) }
		))
	}
	
	@MainActor
	deinit {
		if let token = timeObserverToken {
			avPlayer.removeTimeObserver(token)
			timeObserverToken = nil
		}
		if let token = lyricsTimeObserverToken {
			avPlayer.removeTimeObserver(token)
			lyricsTimeObserverToken = nil
		}
	}
	
	// Only runs while the lyrics are visible
	func setLyricsFollowing(enabled: Bool) {
		isFollowingLyrics = enabled
		updateLyricsTimeObserver()
	}
	
	// Start times of the current track's synced lyrics lines, empty if there are none
	func setLyricsLineTimes(_ times: [Double]) {
		lyricsLineTimes = times
		updateLyricsTimeObserver()
	}
	
	// A boundary observer fires exactly when a line starts, instead of polling the time
	private func updateLyricsTimeObserver() {
		if let token = lyricsTimeObserverToken {
			avPlayer.removeTimeObserver(token)
			lyricsTimeObserverToken = nil
		}
		guard isFollowingLyrics, !lyricsLineTimes.isEmpty else {
			playbackInfo.activeLyricsLine = nil
			return
		}
		let times = lyricsLineTimes.map { NSValue(time: CMTime(seconds: $0, preferredTimescale: 600)) }
		lyricsTimeObserverToken = avPlayer.addBoundaryTimeObserver(forTimes: times, queue: nil) { [weak self] in
			Task { @MainActor in
				self?.updateActiveLyricsLine()
			}
		}
		updateActiveLyricsLine()
	}
	
	private func updateActiveLyricsLine() {
		guard isFollowingLyrics else {
			return
		}
		// The boundary observer can fire marginally before the line's start time
		let seconds = avPlayer.currentTime().seconds + 0.05
		let activeLine = lyricsLineTimes.lastIndex { $0 <= seconds }
		if activeLine != playbackInfo.activeLyricsLine {
			playbackInfo.activeLyricsLine = activeLine
		}
	}
	
	// MARK: - Storing
	
	var codable: CodablePlaybackInfo {
		CodablePlaybackInfo(
			fraction: playbackInfo.fraction,
			volume: playbackInfo.volume,
			shuffle: playbackInfo.shuffle,
			repeatState: playbackInfo.repeatState,
			pauseAfter: playbackInfo.pauseAfter,
			nonShuffledQueue: queueInfo.nonShuffledQueue,
			queue: queueInfo.queue,
			currentIndex: queueInfo.currentIndex,
			history: queueInfo.history,
			maxHistoryItems: queueInfo.maxHistoryItems
		)
	}
	
	/// Loads the track that was the current one, without playing it
	func restore(_ stored: CodablePlaybackInfo) {
		playbackInfo.volume = stored.volume
		playbackInfo.shuffle = stored.shuffle
		playbackInfo.repeatState = stored.repeatState
		playbackInfo.pauseAfter = stored.pauseAfter
		
		queueInfo.restore(queue: stored.queue, nonShuffledQueue: stored.nonShuffledQueue)
		queueInfo.history = stored.history
		queueInfo.maxHistoryItems = stored.maxHistoryItems
		
		play(atIndex: stored.currentIndex)
		pause()
		isRestoring = true
	}
	
	// MARK: -
	
	func setAudioQuality(to audioQuality: AudioQuality) {
		nextAudioQuality = audioQuality
	}
	
	func setPreferDolbyAtmos(to preferDolbyAtmos: Bool) {
		self.preferDolbyAtmos = preferDolbyAtmos
	}
	
	/// Closes the video, so the music doesn't play at the same time
	func play() {
		guard !queueInfo.queue.isEmpty else {
			return
		}
		isRestoring = false
		// Try again after the whole queue failed
		guard avPlayer.currentItem != nil || isFetchingStream else {
			play(atIndex: queueInfo.currentIndex)
			return
		}
		videoLoadID += 1
		videoScreen?.close()
		startPlaying()
	}
	
	/// Opens a video in place of the current one and pauses the music. Throws if it can't be played.
	func play(video: Video) async throws {
		logger.debug("Play Video: \(video.title)")
		guard let videoScreen else {
			throw ActionError.playingVideo(title: video.title)
		}
		videoLoadID += 1
		let loadID = videoLoadID
		let url = await source.playbackUrl(for: video)
		// Something else was started while this one was loading
		guard loadID == videoLoadID else {
			return
		}
		guard let url else {
			throw ActionError.playingVideo(title: video.title)
		}
		pause()
		videoScreen.show(url, title: "\(video.title) - \(video.artists.formArtistString())", volume: playbackInfo.volume)
	}
	
	private func startPlaying() {
		if !queueInfo.queue.isEmpty {
//			print("Play: \(playbackInfo.queue[playbackInfo.currentIndex].track.title)")
			avPlayer.play()
			playbackInfo.playing = true
			nowPlaying.update(playing: true, elapsed: avPlayer.currentTime().seconds)
			queueInfo.addToHistory(track: queueInfo.queue[queueInfo.currentIndex])
		}
	}
	
	func play(atIndex: Int) {
		if queueInfo.move(to: atIndex) {
			failedItems = 0
			isStarting = true
			avSetItem(from: queueInfo.queue[queueInfo.currentIndex])
			play()
		}
	}
	
	func pause() {
		avPlayer.pause()
		playbackInfo.playing = false
		nowPlaying.update(playing: false, elapsed: avPlayer.currentTime().seconds)
	}
	
	func togglePlay() {
		if playbackInfo.playing {
			pause()
		} else {
			play()
		}
	}
	
	func stop() {
		pause()
		seek(to: 0)
	}
	
	func previous() {
		if avPlayer.currentTime().seconds >= 3 || !queueInfo.moveToPrevious() {
			seek(toSeconds: 0)
			// Nothing is current in an empty queue, where the media keys work as well
			if queueInfo.currentIndex == 0, let current = queueInfo.currentItem, !current.isPlayable {
				logger.error("Not possible to stream \(current.title)")
				pause()
				next()
			}
			return
		}
		
		guard let current = queueInfo.currentItem else {
			return
		}
		if current.isPlayable {
			avSetItem(from: current)
		} else {
			logger.error("Not possible to stream \(current.title)")
			previous()
		}
	}
	
	func next() {
		if playbackInfo.repeatState == .single {
			let loadID = itemLoadID
			seek(toSeconds: 0) { [weak self] in
				// The player stops at the end of a track. Resumed before the seek is done, it can get stuck there.
				if let self, loadID == self.itemLoadID, self.playbackInfo.playing {
					self.avPlayer.play()
				}
			}
			return
		}
		moveToNext()
	}
	
	/// Also leaves a track that is repeated
	private func moveToNext() {
		guard queueInfo.moveToNext(repeatsAll: playbackInfo.repeatState == .all) else {
			if failedItems > 0, isStarting || avPlayer.currentItem == nil {
				giveUp()
				return
			}
			pause()
			seek(to: 0)
			return
		}
		if queueInfo.queue[queueInfo.currentIndex].isPlayable {
//			print("next(): \(playbackInfo.currentIndex) - \(queueCount())")
			avSetItem(from: queueInfo.queue[queueInfo.currentIndex])
		} else {
			logger.error("Not possible to stream \(self.queueInfo.queue[self.queueInfo.currentIndex].title)")
			next()
		}
		
		if playbackInfo.pauseAfter {
			pause()
		}
	}
	
	private func shuffle(enabled: Bool) {
		if enabled {
			queueInfo.shuffle()
		} else {
			queueInfo.unshuffle()
		}
	}
	
	func seek(to percentage: Double) {
		guard let currentItem = avPlayer.currentItem else {
			return
		}
		seek(toSeconds: percentage * currentItem.duration.seconds)
	}
	
	/// The completion is also called when another seek replaces this one, but not when seeking isn't possible
	func seek(toSeconds seconds: Double, completion: (@MainActor () -> Void)? = nil) {
		// While a new track loads, the current item is still the previous one, or its duration is unknown
		guard playbackInfo.seekable else {
			return
		}
		// Without zero tolerance, the audio can land off the reported time, which offsets the synced lyrics
		avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in
			Task { @MainActor in
				completion?()
			}
		}
		nowPlaying.update(playing: playbackInfo.playing, elapsed: seconds)
	}
	
	private func avSetItem(from track: Track) {
		itemLoadID += 1
		let loadID = itemLoadID
		isFetchingStream = true
		itemStatusObservation = nil
		playbackInfo.seekable = false
		updateLoading()
		Task {
			await avSetItemAsync(from: track, loadID: loadID)
		}
	}
	
	private func avSetItemAsync(from track: Track, loadID: Int) async {
//		print("avSetItem(): \(track.title)")
		guard loadID == itemLoadID else {
			return
		}
		avPlayer.pause()
		
		func skip() {
			// The previous item stays current if nothing else gets loaded
			isFetchingStream = false
			playbackInfo.seekable = avPlayer.currentItem?.status == .readyToPlay
			updateLoading()
			if failedItems == 0 {
				firstFailedIndex = queueInfo.currentIndex
			}
			failedItems += 1
			if failedItems >= queueInfo.queue.count {
				giveUp()
			} else {
				moveToNext()
			}
		}
		
		if !track.isPlayable {
			skip()
			return
		}
		
		guard let stream = await source.stream(for: track, audioQuality: nextAudioQuality, preferDolbyAtmos: preferDolbyAtmos) else {
			guard loadID == itemLoadID else {
				return
			}
			logger.error("No URL so skipping \(track.title)")
			skip()
			return
		}
		// Another item was requested while this one was loading
		guard loadID == itemLoadID else {
			return
		}
		failedItems = 0
		isStarting = false
		isRestoring = false
		
		NotificationCenter.default.removeObserver(self, name: NSNotification.Name.AVPlayerItemDidPlayToEndTime, object: avPlayer.currentItem)
		
		// DASH streams only play through the asset the library makes.
		// Without the precise duration, seeking in a progressive stream only estimates the position.
		let asset = stream.makeAsset(options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
		let item = AVPlayerItem(asset: asset)
		NotificationCenter.default.addObserver(self, selector: #selector(self.playerDidFinishPlaying(sender:)), name: NSNotification.Name.AVPlayerItemDidPlayToEndTime, object: item)
		avPlayer.replaceCurrentItem(with: item)
		isFetchingStream = false
		updateLoading()
		observeReadiness(of: item)
		
		currentAudioQuality = nextAudioQuality
		currentStreamQuality = stream.audioQuality
		currentIsDolbyAtmos = stream.isDolbyAtmos
		
		nowPlaying.update(track: track)
		if playbackInfo.playing {
			// Not play(), as the queue moving on isn't a reason to drop a video that is about to open
			startPlaying()
		} else {
			nowPlaying.update(playing: false, elapsed: 0)
		}
	}
	
	/// Stops when nothing could be loaded, e.g. without an internet connection. The queue stays, so playing tries again.
	private func giveUp() {
		let isRestoring = isRestoring
		unload()
		if let firstFailedIndex {
			_ = queueInfo.move(to: firstFailedIndex)
		}
		if !isRestoring {
			handleError(ActionError.nothingPlayable)
		}
	}
	
	/// Stops without anything loaded or loading
	private func unload() {
		itemLoadID += 1
		failedItems = 0
		isStarting = false
		isRestoring = false
		avPlayer.pause()
		playbackInfo.playing = false
		clearItem()
		nowPlaying.clear()
	}
	
	// The duration, and with it seeking, is only available once the item is ready
	private func observeReadiness(of item: AVPlayerItem) {
		itemStatusObservation = item.observe(\.status, options: [.initial]) { [weak self] item, _ in
			let itemID = ObjectIdentifier(item)
			let ready = item.status == .readyToPlay
			Task { @MainActor in
				guard let self, let currentItem = self.avPlayer.currentItem, ObjectIdentifier(currentItem) == itemID else {
					return
				}
				self.playbackInfo.seekable = ready
			}
		}
	}
	
	private func updateLoading() {
		let isBuffering = avPlayer.timeControlStatus == .waitingToPlayAtSpecifiedRate
			&& avPlayer.reasonForWaitingToPlay != .noItemToPlay
		let loading = isFetchingStream || isBuffering
		if loading != playbackInfo.loading {
			playbackInfo.loading = loading
		}
	}
	
	private func clearItem() {
		avPlayer.replaceCurrentItem(with: nil)
		isFetchingStream = false
		itemStatusObservation = nil
		playbackInfo.seekable = false
		updateLoading()
	}
	
	@objc private func playerDidFinishPlaying(sender: Notification) {
//		print("Song finished playing")
		// An item that played was ready, even if a busy main thread hasn't heard of it yet
		if !isFetchingStream {
			playbackInfo.seekable = true
		}
		next()
	}
	
	private func add(playlists: [Playlist], _ when: When) {
		playlists.forEach { playlist in
			add(playlist: playlist, when)
		}
	}
	
	func add(playlist: Playlist, _ when: When) {
		handleError.task { [self] in
			let tracks = try await source.tracks(of: playlist).orThrow(.loading(title: playlist.title))
			add(tracks: tracks, when)
		}
	}
	
	private func add(albums: [Album], _ when: When) {
		albums.forEach { album in
			add(album: album, when)
		}
	}
	
	func add(album: Album, _ when: When) {
		handleError.task { [self] in
			guard let tracks = await source.tracks(of: album) else {
				if when == .now {
					clearQueue()
				}
				throw ActionError.loading(title: album.title)
			}
			add(tracks: tracks, when)
		}
	}
	
	func add(artist: Artist, _ when: When) {
		handleError.task { [self] in
			let tracks = try await source.topTracks(of: artist).orThrow(.loading(title: artist.name))
			add(tracks: tracks, when)
		}
	}
	
	func add(track: Track, _ when: When) {
		add(tracks: [track], when)
	}
	
	enum When {
		case now
		case next
		case last
	}
	
	func add(tracks: [Track], _ when: When, playAt index: Int = 0) {
		let unavailableCount = tracks[0..<index].filter { !$0.isPlayable }.count
		let tracks = tracks.filter(\.isPlayable)
		if tracks.isEmpty {
			return
		}
		let newIndex = min(index - unavailableCount, tracks.count - 1)
		logger.debug("New Index: \(newIndex), index: \(index), \(unavailableCount)")
		
		if when == .now {
			clearQueue()
			queueInfo.replace(with: tracks, playAt: newIndex, isShuffled: playbackInfo.shuffle)
			play(atIndex: newIndex)
		} else if when == .next {
			addNext(tracks: tracks)
		} else {
			addLast(tracks: tracks)
		}
	}
	
	private func addNext(tracks: [Track]) {
		let wasEmpty = queueInfo.queue.isEmpty
		queueInfo.insertNext(tracks, isShuffled: playbackInfo.shuffle)
		if wasEmpty {
			avSetItem(from: queueInfo.queue[queueInfo.currentIndex])
		}
	}
	
	private func addLast(tracks: [Track]) {
		let wasEmpty = queueInfo.queue.isEmpty
		queueInfo.append(tracks)
		if wasEmpty {
			avSetItem(from: queueInfo.queue[queueInfo.currentIndex])
		}
	}
	
	func removeTrack(atIndex: Int) {
		guard let removedCurrent = queueInfo.remove(at: atIndex, isShuffled: playbackInfo.shuffle) else {
			logger.error("removeTrack(): No track to remove at \(atIndex)")
			return
		}
		guard removedCurrent else {
			return
		}
		if let current = queueInfo.currentItem {
			avSetItem(from: current)
		} else {
			// Stops the playback, which would otherwise continue with the next track that's added
			clearQueue()
		}
	}
	
	func clearQueue(leavingCurrent: Bool = false) {
		if leavingCurrent && queueInfo.currentItem != nil {
			queueInfo.clear(leavingCurrent: true)
		} else {
			unload()
			queueInfo.clear()
		}
	}
	
	private func queueCount() -> Int {
		queueInfo.queue.count
	}
	
	private func fraction() -> Double {
		guard let totalTime = avPlayer.currentItem?.duration.seconds else {
			return 0
		}
		guard !totalTime.isNaN else {
			return 0
		}
		
		let r = avPlayer.currentTime().seconds / totalTime
//		print("fraction(): r: \(r), currentTime: \(avPlayer.currentTime().seconds), totalTime: \(totalTime)")
		
		return r
	}
	
	private func playbackTimeInfo() -> String {
		guard let totalTime = avPlayer.currentItem?.duration.seconds else {
			return ""
		}
		guard !totalTime.isNaN else {
			return ""
		}
		
		let currentTimeString = secondsToHoursMinutesSecondsString(seconds: Int(avPlayer.currentTime().seconds))
		let totalTimeString = secondsToHoursMinutesSecondsString(seconds: Int(totalTime))
		return "\(currentTimeString) / \(totalTimeString)"
	}
	
	private func setVolume(to volume: Float) {
		avPlayer.volume = volume
	}
	
	func increaseVolume() {
		var newVolume = playbackInfo.volume + 0.1
		if newVolume > 1 {
			newVolume = 1
		}
		playbackInfo.volume = newVolume
	}
	
	func decreaseVolume() {
		var newVolume = playbackInfo.volume - 0.1
		if newVolume < 0 {
			newVolume = 0
		}
		playbackInfo.volume = newVolume
	}
	
	func toggleMute() {
		if playbackInfo.volume == 0 {
			playbackInfo.volume = previousValue
		} else {
			previousValue = playbackInfo.volume
			playbackInfo.volume = 0
		}
	}
	
	func currentQualityString() -> String {
		guard !queueInfo.queue.isEmpty else {
			return ""
		}
		if currentIsDolbyAtmos {
			return "ATMOS"
		}
		if let currentStreamQuality {
			return qualityToString(quality: currentStreamQuality)
		}
		guard let quality = queueInfo.queue[queueInfo.currentIndex].audioQuality else {
			return ""
		}
		
		var chosenQuality = currentAudioQuality
//		print("\(chosenQuality) \(quality)")
		
		// Without a Hi-Res stream, Tidal falls back to lossless
		if chosenQuality == .max {
			chosenQuality = .high
		}
		if chosenQuality == .high && (quality == .medium || quality == .low) {
			chosenQuality = .medium
		}
		if chosenQuality == .medium && quality == .low {
			chosenQuality = .low
		}
		
		return qualityToString(quality: chosenQuality)
	}
	
	func maxQualityString() -> String {
		guard !queueInfo.queue.isEmpty else {
			return ""
		}
		let track = queueInfo.queue[queueInfo.currentIndex]
		// Tidal reports Atmos-only tracks as LOW, which says nothing about the Atmos stream
		guard track.hasStereo else {
			return track.hasDolbyAtmos ? "ATMOS" : ""
		}
		guard let quality = track.audioQuality else {
			return ""
		}
		
		let stereoQuality = track.hasHiRes ? "MAX" : qualityToString(quality: quality)
		return stereoQuality + (track.hasDolbyAtmos ? " · ATMOS" : "")
	}
	
	private func qualityToString(quality: AudioQuality) -> String {
		switch quality {
		case .low:
			return "LOW 96"
		case .medium:
			return "LOW 320"
		case .high:
			return "HIGH"
		case .max:
			return "MAX"
		}
	}
}
