//
//  PlayerTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

/// The player with a real `AVPlayer`, but silence instead of tracks
struct PlayerTests {
	private let source: FakePlayerSource
	private let nowPlaying = FakeNowPlayingCenter()
	private let videoScreen = FakeVideoScreen()
	private let player: Player
	
	init() throws {
		source = try FakePlayerSource()
		player = Player(source: source, nowPlaying: nowPlaying, videoScreen: videoScreen, audioQuality: .high)
	}
	
	private var queueIds: [Int] {
		player.queueInfo.queue.map(\.id)
	}
	
	private var currentId: Int? {
		player.queueInfo.currentItem?.id
	}
	
	private var historyIds: [Int] {
		player.queueInfo.history.map(\.id)
	}
	
	private func waitUntilLoaded(_ id: Int, sourceLocation: SourceLocation = #_sourceLocation) async {
		await wait(for: "track \(id) to load", sourceLocation: sourceLocation) {
			nowPlaying.trackId == id && !player.playbackInfo.loading
		}
	}
	
	/// The errors shown to the user
	private func recordErrors() -> RecordedErrors {
		let errors = RecordedErrors()
		player.handleError = ErrorAction { error in
			MainActor.assumeIsolated {
				errors.record(error)
			}
		}
		return errors
	}
	
	/// Gives something that must not happen the chance to
	private func settle() async {
		try? await Task.sleep(for: .milliseconds(100))
	}
	
	// MARK: - Starting
	
	@Test func startsAtTheChosenTrack() async {
		player.add(tracks: TestData.tracks(1, 2, 3), .now, playAt: 1)
		await waitUntilLoaded(2)
		#expect(currentId == 2)
		#expect(player.playbackInfo.playing)
		#expect(nowPlaying.isPlaying)
	}
	
	@Test func startsAtTheChosenTrackAfterUnplayableOnes() async {
		let tracks = [TestData.track(1, streamReady: false), TestData.track(2), TestData.track(3)]
		player.add(tracks: tracks, .now, playAt: 2)
		await waitUntilLoaded(3)
		#expect(queueIds == [2, 3])
		#expect(currentId == 3)
	}
	
	@Test func addingUnplayableTracksKeepsPlaying() async {
		player.add(tracks: TestData.tracks(1, 2), .now, playAt: 1)
		await waitUntilLoaded(2)
		player.add(tracks: [TestData.track(3, streamReady: false)], .now)
		await settle()
		#expect(queueIds == [1, 2])
		#expect(nowPlaying.trackId == 2)
	}
	
	@Test func historyOnlyHasPlayedTracks() async {
		player.add(tracks: TestData.tracks(1), .now)
		await waitUntilLoaded(1)
		player.add(tracks: TestData.tracks(5, 6, 7), .now, playAt: 1)
		await waitUntilLoaded(6)
		#expect(historyIds == [1, 6])
	}
	
	/// As the app does it after starting
	@Test func restoresWithoutPlaying() async {
		player.queueInfo.restore(queue: TestData.tracks(1, 2), nonShuffledQueue: TestData.tracks(1, 2))
		player.play(atIndex: 1)
		player.pause()
		await waitUntilLoaded(2)
		#expect(!player.playbackInfo.playing)
		#expect(!nowPlaying.isPlaying)
	}
	
	// MARK: - Adding
	
	@Test(arguments: [Player.When.next, .last]) func addingToAnEmptyQueueDoesNotPlay(when: Player.When) async {
		player.add(tracks: TestData.tracks(1, 2), when)
		await waitUntilLoaded(1)
		#expect(queueIds == [1, 2])
		#expect(!player.playbackInfo.playing)
	}
	
	@Test(arguments: [Player.When.next, .last]) func addingKeepsTheCurrentTrack(when: Player.When) async {
		player.add(tracks: TestData.tracks(1, 2), .now)
		await waitUntilLoaded(1)
		player.add(tracks: TestData.tracks(3), when)
		await settle()
		#expect(queueIds == (when == .next ? [1, 3, 2] : [1, 2, 3]))
		#expect(nowPlaying.loadedTrackIds.last == 1)
	}
	
	@Test func addsAlbumsPlaylistsAndArtists() async {
		source.trackLists = ["1": TestData.tracks(1), "A": TestData.tracks(2), "3": TestData.tracks(3)]
		player.add(album: TestData.album(1), .last)
		await wait(for: "the album") { queueIds == [1] }
		player.add(playlist: TestData.playlist("A"), .last)
		await wait(for: "the playlist") { queueIds == [1, 2] }
		player.add(artist: TestData.artist(3), .last)
		await wait(for: "the artist") { queueIds == [1, 2, 3] }
	}
	
	// MARK: - Removing
	
	@Test(arguments: [Player.When.next, .last]) func removingTheOnlyTrackStops(when: Player.When) async {
		player.add(tracks: TestData.tracks(1), .now)
		await waitUntilLoaded(1)
		player.removeTrack(atIndex: 0)
		#expect(!player.playbackInfo.playing)
		#expect(nowPlaying.trackId == nil)
		
		// Must not continue with the next one
		player.add(tracks: TestData.tracks(2), when)
		await waitUntilLoaded(2)
		#expect(!player.playbackInfo.playing)
		#expect(!nowPlaying.isPlaying)
	}
	
	@Test func removingATrackWhileItLoadsStops() async {
		source.blocked = [1]
		player.add(tracks: TestData.tracks(1), .now)
		await wait(for: "the request") { source.requests == [1] }
		player.removeTrack(atIndex: 0)
		
		source.blocked = []
		await settle()
		#expect(nowPlaying.loadedTrackIds.isEmpty)
		#expect(!player.playbackInfo.playing)
		#expect(!player.playbackInfo.loading)
	}
	
	@Test func removingTheCurrentTrackPlaysTheNext() async {
		player.add(tracks: TestData.tracks(1, 2), .now)
		await waitUntilLoaded(1)
		player.removeTrack(atIndex: 0)
		await waitUntilLoaded(2)
		#expect(player.playbackInfo.playing)
	}
	
	@Test func removingAnotherTrackDoesNotLoadAnything() async {
		player.add(tracks: TestData.tracks(1, 2, 3), .now, playAt: 2)
		await waitUntilLoaded(3)
		let requests = source.requests
		player.removeTrack(atIndex: 0)
		await settle()
		#expect(source.requests == requests)
		#expect(currentId == 3)
	}
	
	// MARK: - Moving
	
	@Test func movesBetweenTracks() async {
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		await waitUntilLoaded(1)
		player.next()
		await waitUntilLoaded(2)
		player.next()
		await waitUntilLoaded(3)
		player.previous()
		await waitUntilLoaded(2)
		#expect(currentId == 2)
		#expect(player.playbackInfo.playing)
	}
	
	@Test func aSlowTrackDoesNotReplaceTheCurrentOne() async {
		source.blocked = [1, 2]
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		player.next()
		player.next()
		await waitUntilLoaded(3)
		
		source.blocked = []
		await settle()
		#expect(nowPlaying.loadedTrackIds == [3])
		#expect(currentId == 3)
	}
	
	@Test func pausesAtTheEndOfTheQueue() async {
		player.add(tracks: TestData.tracks(1), .now)
		await waitUntilLoaded(1)
		player.next()
		#expect(!player.playbackInfo.playing)
		#expect(currentId == 1)
	}
	
	@Test func pausesAfterTheTrack() async {
		player.playbackInfo.pauseAfter = true
		player.add(tracks: TestData.tracks(1, 2), .now)
		await waitUntilLoaded(1)
		player.next()
		await waitUntilLoaded(2)
		#expect(!player.playbackInfo.playing)
	}
	
	@Test(arguments: RepeatState.allCases) func mediaKeysDoNothingWithAnEmptyQueue(repeatState: RepeatState) async throws {
		player.playbackInfo.repeatState = repeatState
		let commands = try #require(nowPlaying.commands)
		commands.previous()
		commands.next()
		commands.play()
		commands.togglePlay()
		await settle()
		#expect(source.requests.isEmpty)
		#expect(!nowPlaying.isPlaying)
	}
	
	// MARK: - Videos
	
	@Test func aVideoPausesTheMusic() async throws {
		player.add(tracks: TestData.tracks(1), .now)
		await waitUntilLoaded(1)
		try await player.play(video: TestData.video(10))
		#expect(videoScreen.current == FakePlayerSource.url(ofVideo: 10))
		#expect(!player.playbackInfo.playing)
		#expect(!nowPlaying.isPlaying)
	}
	
	@Test func aVideoAlsoPausesATrackThatIsStillLoading() async throws {
		source.blocked = [1]
		player.add(tracks: TestData.tracks(1), .now)
		try await player.play(video: TestData.video(10))
		source.blocked = []
		await waitUntilLoaded(1)
		#expect(videoScreen.current != nil)
		#expect(!nowPlaying.isPlaying)
	}
	
	@Test func playingTheMusicClosesTheVideo() async throws {
		player.add(tracks: TestData.tracks(1, 2), .now)
		await waitUntilLoaded(1)
		
		try await player.play(video: TestData.video(10))
		player.play()
		#expect(videoScreen.current == nil)
		#expect(nowPlaying.isPlaying)
		
		try await player.play(video: TestData.video(10))
		player.add(tracks: TestData.tracks(3), .now)
		#expect(videoScreen.current == nil)
	}
	
	@Test func changingThePausedQueueKeepsTheVideo() async throws {
		player.add(tracks: TestData.tracks(1, 2), .now)
		await waitUntilLoaded(1)
		try await player.play(video: TestData.video(10))
		player.next()
		await waitUntilLoaded(2)
		player.add(tracks: TestData.tracks(3), .last)
		#expect(videoScreen.current != nil)
		#expect(!player.playbackInfo.playing)
	}
	
	@Test func onlyTheLastRequestedVideoOpens() async throws {
		source.blocked = [10]
		let first = Task { try await player.play(video: TestData.video(10)) }
		await settle()
		try await player.play(video: TestData.video(11))
		source.blocked = []
		try await first.value
		#expect(videoScreen.shown == [FakePlayerSource.url(ofVideo: 11)])
	}
	
	@Test func aSlowVideoDoesNotInterruptMusicStartedAfterIt() async throws {
		source.blocked = [10]
		let video = Task { try await player.play(video: TestData.video(10)) }
		await settle()
		player.add(tracks: TestData.tracks(1), .now)
		await waitUntilLoaded(1)
		source.blocked = []
		try await video.value
		#expect(videoScreen.shown.isEmpty)
		#expect(player.playbackInfo.playing)
	}
	
	@Test func theNextTrackDoesNotDropALoadingVideo() async throws {
		player.add(tracks: TestData.tracks(1, 2), .now)
		await waitUntilLoaded(1)
		source.blocked = [10]
		let video = Task { try await player.play(video: TestData.video(10)) }
		await settle()
		// As at the end of a track
		player.next()
		await waitUntilLoaded(2)
		source.blocked = []
		try await video.value
		#expect(videoScreen.current != nil)
		#expect(!player.playbackInfo.playing)
	}
	
	@Test func anUnavailableVideoKeepsTheMusicPlaying() async throws {
		source.unavailable = [10]
		player.add(tracks: TestData.tracks(1), .now)
		await waitUntilLoaded(1)
		await #expect(throws: ActionError.playingVideo(title: "Video 10")) {
			try await player.play(video: TestData.video(10))
		}
		#expect(player.playbackInfo.playing)
	}
	
	// MARK: - Unavailable tracks
	
	@Test func doesNotThrowForAVideoThatWasReplaced() async throws {
		source.blocked = [10]
		source.unavailable = [10]
		let first = Task { try await player.play(video: TestData.video(10)) }
		await settle()
		try await player.play(video: TestData.video(11))
		source.blocked = []
		try await first.value
		#expect(videoScreen.shown == [FakePlayerSource.url(ofVideo: 11)])
	}
	
	@Test func tellsWhenSomethingCannotBeLoaded() async {
		let errors = recordErrors()
		player.add(album: TestData.album(1), .last)
		player.add(playlist: TestData.playlist("a"), .last)
		player.add(artist: TestData.artist(1), .last)
		await wait(for: "the errors") { errors.all.count == 3 }
		#expect(Set(errors.all.map(\.localizedDescription)).count == 3)
		#expect(errors.all.first == .loading(title: "Album 1"))
	}
	
	@Test func skipsUnavailableTracks() async {
		let errors = recordErrors()
		source.unavailable = [1, 2]
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		await waitUntilLoaded(3)
		#expect(currentId == 3)
		#expect(player.playbackInfo.playing)
		#expect(errors.all.isEmpty)
	}
	
	@Test func skipsUnavailableTracksWhileRepeatingOne() async {
		player.playbackInfo.repeatState = .single
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		await waitUntilLoaded(1)
		source.unavailable = [2]
		player.play(atIndex: 1)
		await waitUntilLoaded(3)
		#expect(currentId == 3)
	}
	
	@Test func stopsWhenNoTrackIsAvailable() async {
		let errors = recordErrors()
		source.unavailable = [1, 2, 3]
		player.playbackInfo.repeatState = .all
		player.add(tracks: TestData.tracks(1, 2, 3), .now, playAt: 1)
		await wait(for: "the player to give up") { !player.playbackInfo.playing }
		#expect(source.requests == [2, 3, 1])
		#expect(errors.all == [.nothingPlayable])
		#expect(queueIds == [1, 2, 3])
		#expect(currentId == 2)
		#expect(!player.playbackInfo.loading)
	}
	
	@Test func returnsToTheChosenTrackWhenTheRestIsUnavailable() async {
		let errors = recordErrors()
		source.unavailable = [2, 3]
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		await waitUntilLoaded(1)
		player.play(atIndex: 1)
		await wait(for: "the player to give up") { !player.playbackInfo.playing }
		#expect(errors.all == [.nothingPlayable])
		#expect(currentId == 2)
	}
	
	@Test func playsAfterNoTrackWasAvailable() async {
		source.unavailable = [1, 2]
		player.add(tracks: TestData.tracks(1, 2), .now)
		await wait(for: "the player to give up") { !player.playbackInfo.playing }
		
		source.unavailable = []
		player.togglePlay()
		await waitUntilLoaded(1)
		#expect(player.playbackInfo.playing)
		#expect(queueIds == [1, 2])
	}
	
	@Test func keepsTheRestoredQueueWhenNoTrackIsAvailable() async {
		let errors = recordErrors()
		player.add(tracks: TestData.tracks(1, 2, 3), .now, playAt: 1)
		await waitUntilLoaded(2)
		let stored = player.codable
		player.clearQueue()
		
		source.unavailable = [1, 2, 3]
		player.restore(stored)
		await wait(for: "the player to give up") { !player.playbackInfo.loading }
		await settle()
		#expect(queueIds == [1, 2, 3])
		#expect(currentId == 2)
		#expect(!player.playbackInfo.playing)
		// The user didn't ask for it
		#expect(errors.all.isEmpty)
		
		player.play()
		await wait(for: "the error") { errors.all == [.nothingPlayable] }
		
		source.unavailable = []
		player.play()
		await waitUntilLoaded(2)
		#expect(player.playbackInfo.playing)
	}
	
	/// As at the end of the queue when all tracks are available
	@Test func endsQuietlyWhenTheLastTracksAreUnavailable() async {
		let errors = recordErrors()
		source.unavailable = [2, 3]
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		await waitUntilLoaded(1)
		player.next()
		await wait(for: "the end of the queue") { !player.playbackInfo.playing }
		#expect(errors.all.isEmpty)
		#expect(queueIds == [1, 2, 3])
	}
	
	/// It must not count the tracks that failed before, as it would never stop otherwise
	@Test func stopsAgainWhenNoTrackIsAvailable() async {
		source.unavailable = [1, 2, 3, 4]
		player.playbackInfo.repeatState = .all
		player.add(tracks: TestData.tracks(1, 2, 3), .now)
		await wait(for: "the player to give up") { !player.playbackInfo.playing }
		
		player.add(tracks: TestData.tracks(4), .now)
		await wait(for: "the player to give up again", timeout: .seconds(1)) { !player.playbackInfo.playing }
		#expect(source.requests == [1, 2, 3, 4])
		player.clearQueue()
	}
	
	@Test func tracksThatFailedBeforeDoNotClearTheQueue() async {
		source.unavailable = [1, 2]
		player.add(tracks: TestData.tracks(1, 2), .now, playAt: 1)
		await wait(for: "the end of the queue") { !player.playbackInfo.playing }
		
		source.unavailable = [1]
		player.play(atIndex: 0)
		await waitUntilLoaded(2)
		#expect(queueIds == [1, 2])
	}
}

/// Tracks that are short enough to play until their end
struct PlayerEndOfTrackTests {
	private let source: FakePlayerSource
	private let nowPlaying = FakeNowPlayingCenter()
	private let player: Player
	
	init() throws {
		source = try FakePlayerSource(duration: 0.3)
		player = Player(source: source, nowPlaying: nowPlaying, audioQuality: .high)
	}
	
	@Test func continuesWithTheNextTrackAndStopsAtTheEnd() async {
		player.add(tracks: TestData.tracks(1, 2), .now)
		await wait(for: "the end of the queue") { nowPlaying.trackId == 2 && !player.playbackInfo.playing }
		#expect(nowPlaying.loadedTrackIds == [1, 2])
	}
	
	@Test func repeatsTheQueue() async {
		player.playbackInfo.repeatState = .all
		player.add(tracks: TestData.tracks(1, 2), .now)
		await wait(for: "the queue to repeat") { nowPlaying.loadedTrackIds.count >= 4 }
		player.clearQueue()
		#expect(nowPlaying.loadedTrackIds.prefix(4) == [1, 2, 1, 2])
	}
	
	@Test func repeatsATrack() async {
		player.playbackInfo.repeatState = .single
		player.add(tracks: TestData.tracks(1, 2), .now)
		// Loading it is the first start, or two
		await wait(for: "the track to repeat") { nowPlaying.starts >= 5 }
		player.clearQueue()
		#expect(nowPlaying.loadedTrackIds == [1])
	}
	
	/// The player got stuck at the end of the track when the main thread was busy at that time
	@Test func repeatsATrackWhileBusy() async {
		player.playbackInfo.repeatState = .single
		player.add(tracks: TestData.tracks(1), .now)
		await wait(for: "the track") { nowPlaying.trackId == 1 }
		usleep(900_000)
		await wait(for: "the track to repeat") { nowPlaying.starts >= 5 }
		player.clearQueue()
	}
	
	@Test func resumesOnlyAPlayingTrack() async {
		player.playbackInfo.repeatState = .single
		player.add(tracks: TestData.tracks(1), .last)
		await wait(for: "the track") { player.playbackInfo.seekable }
		player.next()
		try? await Task.sleep(for: .seconds(1))
		#expect(!nowPlaying.isPlaying)
		#expect(nowPlaying.starts == 0)
	}
	
	@Test func pausesAfterATrack() async {
		player.playbackInfo.pauseAfter = true
		player.add(tracks: TestData.tracks(1, 2), .now)
		await wait(for: "the second track") { nowPlaying.trackId == 2 }
		#expect(!player.playbackInfo.playing)
	}
}
