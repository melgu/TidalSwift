//
//  SyncScheduler.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation

/// Runs one sync at a time. A change during a sync starts another one afterwards, however many changes there were.
final class SyncScheduler {
	private let sync: () async -> Void
	private var task: Task<Void, Never>?
	
	/// Something changed since the sync started. It should stop at the next opportunity, as another one follows.
	private(set) var isOutdated = false
	
	init(sync: @escaping () async -> Void) {
		self.sync = sync
	}
	
	/// - Parameter cancelling: Also cancels what the running sync is doing right now, instead of letting it finish that
	func request(cancelling: Bool = false) {
		guard let task else {
			start()
			return
		}
		isOutdated = true
		if cancelling {
			task.cancel()
		}
	}
	
	private func start() {
		isOutdated = false
		// A new task each time, as everything in a cancelled one fails
		task = Task {
			await sync()
			task = nil
			if isOutdated {
				start()
			}
		}
	}
}
