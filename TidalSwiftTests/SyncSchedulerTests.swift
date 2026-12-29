//
//  SyncSchedulerTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing

/// Syncs made-up downloads the way the offline library does
private final class FakeLibrary {
	var wanted: Set<Int> = []
	private(set) var files: Set<Int> = []
	private(set) var started: [Int] = []
	private(set) var cancelled: [Int] = []
	private(set) var current: Int?
	private(set) var running = 0
	private(set) var mostRunning = 0
	/// Downloads wait for it
	var isBlocked = true
	
	private(set) lazy var scheduler = SyncScheduler { [weak self] in
		await self?.sync()
	}
	
	func set(_ ids: Set<Int>) {
		wanted = ids
		scheduler.request(cancelling: current.map { !ids.contains($0) } ?? false)
	}
	
	private func sync() async {
		running += 1
		mostRunning = max(mostRunning, running)
		defer {
			current = nil
			running -= 1
		}
		files.formIntersection(wanted)
		for id in wanted.subtracting(files).sorted() {
			current = id
			started.append(id)
			do {
				repeat {
					try await Task.sleep(for: .milliseconds(1))
				} while isBlocked
			} catch {
				cancelled.append(id)
				return
			}
			files.insert(id)
			guard !scheduler.isOutdated else { return }
		}
	}
	
	func finish() async {
		isBlocked = false
		await wait(for: "the sync to finish") { running == 0 && files == wanted }
	}
}

struct SyncSchedulerTests {
	private let library = FakeLibrary()
	
	@Test func removingStopsTheDownloads() async {
		library.set([1, 2, 3])
		await wait(for: "the first download") { library.current == 1 }
		library.set([])
		await wait(for: "the sync to stop") { library.running == 0 }
		#expect(library.started == [1])
		#expect(library.cancelled == [1])
		await library.finish()
		#expect(library.files.isEmpty)
	}
	
	@Test func aDownloadThatIsStillNeededFinishes() async {
		library.set([1, 2, 3])
		await wait(for: "the first download") { library.current == 1 }
		library.set([1])
		await library.finish()
		#expect(library.started == [1])
		#expect(library.cancelled.isEmpty)
	}
	
	@Test func addingDuringASyncDownloadsEverythingOnce() async {
		library.set([1, 2])
		await wait(for: "the first download") { library.current == 1 }
		library.set([1, 2, 3])
		await library.finish()
		#expect(library.started == [1, 2, 3])
	}
	
	/// Also after a cancelled sync, in whose task every download would fail
	@Test(arguments: [true, false]) func theLastOfManyChangesCounts(endsOffline: Bool) async {
		library.set([1, 2, 3])
		await wait(for: "the first download") { library.current == 1 }
		for _ in 0..<5 {
			library.set([])
			library.set([1, 2, 3])
		}
		if !endsOffline {
			library.set([])
		}
		await library.finish()
		#expect(library.files == (endsOffline ? [1, 2, 3] : []))
		#expect(library.mostRunning == 1)
		// The changes in between don't each start a sync
		#expect(library.started.count <= 4)
	}
	
	@Test func slowChangesWork() async {
		for _ in 0..<5 {
			library.set([1, 2, 3])
			await wait(for: "the first download") { library.current == 1 }
			library.set([])
			await wait(for: "the sync to stop") { library.current == nil && library.running == 0 }
		}
		library.set([1, 2, 3])
		await library.finish()
		#expect(library.files == [1, 2, 3])
		#expect(library.mostRunning == 1)
	}
}
