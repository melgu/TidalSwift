//
//  QueueInfoTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

struct QueueInfoTests {
	private let queueInfo = QueueInfo()
	
	private var ids: [Int] {
		queueInfo.queue.map(\.id)
	}
	
	private var nonShuffledIds: [Int] {
		queueInfo.nonShuffledQueue.map(\.id)
	}
	
	private var currentId: Int? {
		queueInfo.currentItem?.id
	}
	
	private func fill(_ ids: [Int], current: Int = 0) {
		queueInfo.append(ids.map { TestData.track($0) })
		#expect(queueInfo.move(to: current))
	}
	
	// MARK: - Removing
	
	/// The current track keeps playing, so it has to stay the current one
	@Test func removingAnotherTrackKeepsTheCurrentOne() {
		for current in 0..<4 {
			for removed in 0..<4 where removed != current {
				queueInfo.clear()
				fill([1, 2, 3, 4], current: current)
				
				#expect(queueInfo.remove(at: removed, isShuffled: false) == false)
				#expect(currentId == current + 1, "Removed \(removed) while \(current) was the current one")
				#expect(ids == [1, 2, 3, 4].filter { $0 != removed + 1 })
				#expect(nonShuffledIds == ids)
			}
		}
	}
	
	@Test func removingTheCurrentTrackContinuesWithTheNext() {
		fill([1, 2, 3], current: 1)
		#expect(queueInfo.remove(at: 1, isShuffled: false) == true)
		#expect(currentId == 3)
	}
	
	@Test func removingTheCurrentTrackAtTheEndGoesBack() {
		fill([1, 2, 3], current: 2)
		#expect(queueInfo.remove(at: 2, isShuffled: false) == true)
		#expect(currentId == 2)
	}
	
	@Test func removingTheOnlyTrackLeavesAnEmptyQueue() {
		fill([1])
		#expect(queueInfo.remove(at: 0, isShuffled: false) == true)
		#expect(queueInfo.currentItem == nil)
		#expect(queueInfo.currentIndex == 0)
	}
	
	@Test func removingNothingChangesNothing() {
		fill([1, 2])
		#expect(queueInfo.remove(at: 2, isShuffled: false) == nil)
		#expect(ids == [1, 2])
	}
	
	/// Only the chosen one of several equal tracks
	@Test func removesOneOfSeveralEqualTracks() {
		fill([1, 2, 1, 3], current: 1)
		#expect(queueInfo.remove(at: 2, isShuffled: false) == false)
		#expect(ids == [1, 2, 3])
		#expect(nonShuffledIds == [1, 2, 3])
		#expect(currentId == 2)
	}
	
	@Test func removingWhileShuffledRemovesFromBothOrders() {
		fill(Array(1...10), current: 3)
		queueInfo.shuffle()
		let removed = ids[7]
		
		#expect(queueInfo.remove(at: 7, isShuffled: true) == false)
		#expect(!ids.contains(removed))
		#expect(nonShuffledIds == (1...10).filter { $0 != removed })
		#expect(currentId == 4)
	}
	
	// MARK: - Adding
	
	@Test func insertsAfterTheCurrentTrack() {
		fill([1, 2, 3], current: 1)
		queueInfo.insertNext(TestData.tracks(8, 9), isShuffled: false)
		#expect(ids == [1, 2, 8, 9, 3])
		#expect(nonShuffledIds == ids)
		#expect(currentId == 2)
	}
	
	@Test func insertsAfterTheCurrentOneOfSeveralEqualTracks() {
		fill([1, 2, 1, 3], current: 2)
		queueInfo.insertNext(TestData.tracks(9), isShuffled: false)
		#expect(ids == [1, 2, 1, 9, 3])
		#expect(nonShuffledIds == ids)
	}
	
	@Test func insertsAfterTheCurrentTrackInBothOrders() {
		fill(Array(1...10), current: 3)
		queueInfo.shuffle()
		_ = queueInfo.moveToNext(repeatsAll: false)
		let current = currentId
		queueInfo.insertNext(TestData.tracks(20), isShuffled: true)
		
		#expect(currentId == current)
		#expect(ids[5] == 20)
		let index = nonShuffledIds.firstIndex(of: 20)
		#expect(index.map { nonShuffledIds[$0 - 1] } == current)
	}
	
	@Test func insertsIntoAnEmptyQueue() {
		queueInfo.insertNext(TestData.tracks(1, 2), isShuffled: false)
		#expect(ids == [1, 2])
		#expect(nonShuffledIds == [1, 2])
		#expect(currentId == 1)
	}
	
	@Test func replacesTheQueue() {
		fill([8, 9], current: 1)
		queueInfo.replace(with: TestData.tracks(1, 2, 3), playAt: 1, isShuffled: false)
		#expect(ids == [1, 2, 3])
		#expect(nonShuffledIds == [1, 2, 3])
	}
	
	@Test(arguments: [0, 4, 19, 20]) func replacesTheQueueWhileShuffled(index: Int) {
		let tracks = (1...20).map { TestData.track($0) }
		queueInfo.replace(with: tracks, playAt: index, isShuffled: true)
		// The chosen track stays where it is, and the ones before it are still in order
		#expect(ids.prefix(index + 1) == Array(1...20).prefix(index + 1))
		#expect(ids.sorted() == Array(1...20))
		#expect(nonShuffledIds == Array(1...20))
	}
	
	// MARK: - Shuffling
	
	@Test(arguments: [0, 3, 9]) func shufflingKeepsTheCurrentTrack(current: Int) {
		fill(Array(1...10), current: current)
		queueInfo.shuffle()
		#expect(currentId == current + 1)
		#expect(ids.prefix(current + 1) == Array(1...10).prefix(current + 1))
		#expect(ids.sorted() == Array(1...10))
	}
	
	@Test func unshufflingRestoresTheOrder() {
		fill(Array(1...10), current: 2)
		queueInfo.shuffle()
		for _ in 1...3 {
			_ = queueInfo.moveToNext(repeatsAll: false)
		}
		let current = currentId
		
		queueInfo.unshuffle()
		#expect(ids == Array(1...10))
		#expect(currentId == current)
	}
	
	@Test func shufflingAnEmptyQueueDoesNothing() {
		queueInfo.shuffle()
		queueInfo.unshuffle()
		#expect(queueInfo.queue.isEmpty)
	}
	
	/// The saved state has both orders, so unshuffling still works after a restart
	@Test func restoresAShuffledQueue() {
		queueInfo.restore(queue: TestData.tracks(3, 1, 2), nonShuffledQueue: TestData.tracks(1, 2, 3))
		#expect(queueInfo.move(to: 1))
		#expect(ids == [3, 1, 2])
		#expect(currentId == 1)
		
		queueInfo.unshuffle()
		#expect(ids == [1, 2, 3])
		#expect(currentId == 1)
	}
	
	// MARK: - Moving
	
	@Test(arguments: [-1, 2]) func doesNotMoveOutsideTheQueue(index: Int) {
		fill([1, 2], current: 1)
		#expect(!queueInfo.move(to: index))
		#expect(currentId == 2)
	}
	
	@Test func stopsAtTheEnd() {
		fill([1, 2])
		#expect(queueInfo.moveToNext(repeatsAll: false))
		#expect(currentId == 2)
		#expect(!queueInfo.moveToNext(repeatsAll: false))
		#expect(currentId == 2)
	}
	
	@Test func stopsAtTheStart() {
		fill([1, 2], current: 1)
		#expect(queueInfo.moveToPrevious())
		#expect(currentId == 1)
		#expect(!queueInfo.moveToPrevious())
		#expect(currentId == 1)
	}
	
	@Test func startsAgainWhenRepeating() {
		fill([1, 2], current: 1)
		#expect(queueInfo.moveToNext(repeatsAll: true))
		#expect(currentId == 1)
	}
	
	/// The media keys work with an empty queue as well
	@Test(arguments: [false, true]) func doesNotMoveInAnEmptyQueue(repeatsAll: Bool) {
		#expect(!queueInfo.moveToNext(repeatsAll: repeatsAll))
		#expect(!queueInfo.moveToPrevious())
		#expect(queueInfo.currentIndex == 0)
	}
	
	// MARK: - Clearing
	
	@Test func clearsTheQueue() {
		fill([1, 2, 3], current: 2)
		queueInfo.clear()
		#expect(queueInfo.queue.isEmpty)
		#expect(queueInfo.nonShuffledQueue.isEmpty)
		#expect(queueInfo.currentIndex == 0)
	}
	
	@Test func clearsEverythingButTheCurrentTrack() {
		fill([1, 2, 3], current: 2)
		queueInfo.clear(leavingCurrent: true)
		#expect(ids == [3])
		#expect(nonShuffledIds == [3])
		#expect(currentId == 3)
	}
	
	// MARK: - History
	
	@Test func historyHasEachTrackOnce() {
		for id in [1, 2, 1] {
			queueInfo.addToHistory(track: TestData.track(id))
		}
		#expect(queueInfo.history.map(\.id) == [2, 1])
	}
	
	@Test func historyKeepsTheLatestTracks() {
		queueInfo.maxHistoryItems = 3
		for id in 1...5 {
			queueInfo.addToHistory(track: TestData.track(id))
		}
		#expect(queueInfo.history.map(\.id) == [3, 4, 5])
	}
}
