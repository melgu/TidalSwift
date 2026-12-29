//
//  OfflineFailures.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation

/// Something an offline sync couldn't do
nonisolated enum OfflineFailure: Hashable {
	/// The folder with the files can't be read, so nothing can be synced
	case library
	case track(id: Int, title: String)
	case video(id: Int, title: String)
	/// A file that isn't needed anymore couldn't be deleted
	case removal(fileName: String)
	
	fileprivate var downloadTitle: String? {
		switch self {
		case .track(_, let title), .video(_, let title): title
		case .library, .removal: nil
		}
	}
}

/// Decides which failures to tell the user about. Every sync tries again what failed before, so each is only told once.
nonisolated struct OfflineFailureLog {
	private var known: Set<OfflineFailure>
	
	/// - Parameter known: Failures not to tell about, which are the ones of everything that was to be offline already
	/// when the app started. Otherwise every start without an internet connection would show an alert.
	init(known: Set<OfflineFailure>) {
		self.known = known
	}
	
	/// Tells about all failures again, for when the user changes something that affects everything
	mutating func forget() {
		known = []
	}
	
	/// Returns the error to show, if there is something new.
	/// Once a sync finishes without a failure, or without the item, as it was removed, it's told again the next time.
	/// - Parameter isFinished: Whether the sync got to everything
	mutating func error(for failures: [OfflineFailure], isFinished: Bool = true) -> OfflineSyncError? {
		let new = failures.filter { !known.contains($0) }
		known = isFinished ? Set(failures) : known.union(failures)
		return new.isEmpty ? nil : OfflineSyncError(failures: new)
	}
}

nonisolated struct OfflineSyncError: LocalizedError, Equatable {
	let failures: [OfflineFailure]
	
	var errorDescription: String? {
		var sentences: [String] = []
		if failures.contains(.library) {
			sentences.append("Couldn't read the offline library in your Music folder.")
		}
		let titles = failures.compactMap(\.downloadTitle)
		if !titles.isEmpty {
			let items = titles.count == 1 ? titles.quotedList() : "\(titles.count) items for offline playback: \(titles.quotedList())"
			sentences.append("Couldn't download \(items)\(titles.count == 1 ? " for offline playback" : ""). TidalSwift tries again the next time it starts.")
		}
		let removals = failures.count { if case .removal = $0 { true } else { false } }
		if removals > 0 {
			sentences.append("Couldn't delete \(removals == 1 ? "an offline file that isn't" : "\(removals) offline files that aren't") needed anymore.")
		}
		return sentences.joined(separator: "\n")
	}
}
