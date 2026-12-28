//
//  QueueInfo.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

@Observable
final class QueueInfo {
	// Only changed by the methods below, which keep both orders and the index consistent
	@ObservationIgnored private(set) var nonShuffledQueue = [Track]()
	private(set) var queue = [Track]() {
		didSet {
			hasUnsavedChanges = true
		}
	}
	private(set) var currentIndex: Int = 0 {
		didSet {
			hasUnsavedChanges = true
		}
	}
	
	var history: [Track] = []
	@ObservationIgnored var maxHistoryItems: Int = 100
	
	@ObservationIgnored var hasUnsavedChanges = false
	
	var currentItem: Track? {
		queue.element(at: currentIndex)
	}
	
	// MARK: - Editing
	
	/// Replaces the queue. When shuffled, only the tracks after the one at the index are, as playback starts there.
	func replace(with tracks: [Track], playAt index: Int, isShuffled: Bool) {
		nonShuffledQueue = tracks
		if isShuffled {
			queue = tracks.prefix(index + 1) + tracks.dropFirst(index + 1).shuffled()
		} else {
			queue = tracks
		}
		currentIndex = 0
	}
	
	/// Restores a saved queue. The current track is the first one until moving to another.
	func restore(queue: [Track], nonShuffledQueue: [Track]) {
		self.nonShuffledQueue = nonShuffledQueue
		self.queue = queue
		currentIndex = 0
	}
	
	/// Inserts the tracks after the current one
	func insertNext(_ tracks: [Track], isShuffled: Bool) {
		guard !queue.isEmpty else {
			append(tracks)
			return
		}
		// After the current track in the non-shuffled order too, as currentIndex refers to the shuffled queue
		let nonShuffledIndex = if isShuffled {
			currentItem.flatMap { nonShuffledQueue.firstIndex(of: $0) }.map { $0 + 1 } ?? nonShuffledQueue.count
		} else {
			currentIndex + 1
		}
		nonShuffledQueue.insert(contentsOf: tracks, at: nonShuffledIndex)
		queue.insert(contentsOf: tracks, at: currentIndex + 1)
	}
	
	func append(_ tracks: [Track]) {
		nonShuffledQueue.append(contentsOf: tracks)
		queue.append(contentsOf: tracks)
	}
	
	/// Returns whether it was the current track, so another one has to be loaded, or nil if there was nothing to remove
	func remove(at index: Int, isShuffled: Bool) -> Bool? {
		guard queue.indices.contains(index) else { return nil }
		guard let nonShuffledIndex = isShuffled ? nonShuffledQueue.firstIndex(of: queue[index]) : index else { return nil }
		nonShuffledQueue.remove(at: nonShuffledIndex)
		queue.remove(at: index)
		let removedCurrent = index == currentIndex
		
		if index < currentIndex {
			currentIndex -= 1
		} else if currentIndex >= queue.count {
			// Removed the current track while it was last in the queue
			currentIndex = max(queue.count - 1, 0)
		}
		return removedCurrent
	}
	
	func clear(leavingCurrent: Bool = false) {
		queue = leavingCurrent ? currentItem.map { [$0] } ?? [] : []
		nonShuffledQueue = queue
		currentIndex = 0
	}
	
	// MARK: - Shuffling
	
	/// Shuffles the tracks after the current one
	func shuffle() {
		guard !queue.isEmpty else { return }
		nonShuffledQueue = queue
		queue = queue[...currentIndex] + queue[(currentIndex + 1)...].shuffled()
	}
	
	/// Restores the order from before shuffling
	func unshuffle() {
		guard let currentItem, let index = nonShuffledQueue.firstIndex(of: currentItem) else { return }
		queue = nonShuffledQueue
		currentIndex = index
	}
	
	// MARK: - Moving
	// Each returns false if there's no such track. Otherwise, the player has to load the new current one.
	
	func move(to index: Int) -> Bool {
		guard queue.indices.contains(index) else { return false }
		currentIndex = index
		return true
	}
	
	/// Returns false at the end of the queue
	func moveToNext(repeatsAll: Bool) -> Bool {
		if currentIndex + 1 < queue.count {
			currentIndex += 1
			return true
		}
		guard repeatsAll, !queue.isEmpty else { return false }
		currentIndex = 0
		return true
	}
	
	/// Returns false at the start of the queue
	func moveToPrevious() -> Bool {
		guard currentIndex > 0, !queue.isEmpty else { return false }
		currentIndex -= 1
		return true
	}
	
	// MARK: - History
	
	func addToHistory(track: Track) {
		// Ensure Track only exists once in History
		history.removeAll(where: { $0 == track })
		
		history.append(track)
		
		// Enforce Maximum
		if history.count >= maxHistoryItems {
			history.removeFirst(history.count - maxHistoryItems)
		}
	}
	
	func clearHistory() {
		history.removeAll()
	}
}
