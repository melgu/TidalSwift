//
//  OptimisticSet.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation

/// IDs stored on a server. Changes are shown right away, and taken back if the server doesn't accept them.
@Observable
final class OptimisticSet<ID: Hashable> {
	/// What to show, including changes that are still being sent
	private(set) var ids: Set<ID> = []
	
	/// What the server has, as far as known
	@ObservationIgnored private var confirmed: Set<ID> = []
	/// The latest change of each ID, until it's done
	@ObservationIgnored private var changes: [ID: (number: Int, task: Task<Bool, any Error>)] = [:]
	@ObservationIgnored private var changeCount = 0
	/// Loaded IDs might be from before these were confirmed
	@ObservationIgnored private var confirmedWhileLoading: Set<ID> = []
	
	// MARK: - Loading
	
	func startLoading() {
		confirmedWhileLoading = []
	}
	
	/// Keeps the changes made since the loading started
	func finishLoading(_ loaded: Set<ID>) {
		var loaded = loaded
		for id in confirmedWhileLoading {
			loaded.set(id, isContained: confirmed.contains(id))
		}
		confirmed = loaded
		for id in changes.keys {
			loaded.set(id, isContained: ids.contains(id))
		}
		ids = loaded
	}
	
	/// Also drops the changes that are still being sent
	func clear() {
		ids = []
		confirmed = []
		changes = [:]
		confirmedWhileLoading = []
	}
	
	// MARK: - Changing
	
	/// Sends one request at a time for each ID, so they arrive in order.
	/// - Returns: Whether the server has the change now. False if a later one replaced it.
	/// - Throws: The error of the request, after taking the change back
	func change(_ id: ID, isContained: Bool, request: @escaping () async throws -> Void) async throws -> Bool {
		ids.set(id, isContained: isContained)
		changeCount += 1
		let number = changeCount
		let previous = changes[id]?.task
		let task = Task {
			_ = await previous?.result
			return try await send(id, isContained: isContained, number: number, request: request)
		}
		changes[id] = (number, task)
		return try await task.value
	}
	
	private func send(_ id: ID, isContained: Bool, number: Int, request: () async throws -> Void) async throws -> Bool {
		guard changes[id]?.number == number else {
			return false
		}
		defer {
			if changes[id]?.number == number {
				changes[id] = nil
			}
		}
		// Changed back before the previous request was done
		guard confirmed.contains(id) != isContained else {
			return true
		}
		
		do {
			try await request()
		} catch {
			// A later change decides what to show
			guard changes[id]?.number == number else {
				return false
			}
			ids.set(id, isContained: confirmed.contains(id))
			throw error
		}
		// Cleared in the meantime
		guard changes[id] != nil else {
			return false
		}
		confirmed.set(id, isContained: isContained)
		confirmedWhileLoading.insert(id)
		return true
	}
}

private extension Set {
	mutating func set(_ element: Element, isContained: Bool) {
		if isContained {
			insert(element)
		} else {
			remove(element)
		}
	}
}
