//
//  OptimisticSetTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing

struct OptimisticSetTests {
	private let set = OptimisticSet<Int>()
	private let server = FakeServer()
	
	init() {
		load([1, 2])
	}
	
	private func load(_ ids: Set<Int>) {
		set.startLoading()
		set.finishLoading(ids)
		server.ids = ids
	}
	
	private func change(_ id: Int, _ isContained: Bool) -> Task<Bool, any Error> {
		Task {
			try await set.change(id, isContained: isContained) { [server] in
				try await server.change(id, isContained: isContained)
			}
		}
	}
	
	/// Lets the tasks run until they wait for the server
	private func settle() async {
		try? await Task.sleep(for: .milliseconds(20))
	}
	
	@Test func showsAChangeBeforeTheServerAnswers() async throws {
		server.isBlocked = true
		let adding = change(3, true)
		let removing = change(1, false)
		await settle()
		#expect(set.ids == [2, 3])
		#expect(server.ids == [1, 2])
		
		server.isBlocked = false
		#expect(try await adding.value)
		#expect(try await removing.value)
		#expect(set.ids == [2, 3])
		#expect(server.ids == [2, 3])
	}
	
	@Test func takesAFailedChangeBack() async {
		server.fails = true
		await #expect(throws: FakeServer.Failure.self) { try await change(3, true).value }
		#expect(set.ids == [1, 2])
		await #expect(throws: FakeServer.Failure.self) { try await change(1, false).value }
		#expect(set.ids == [1, 2])
		
		server.fails = false
		_ = try? await change(3, true).value
		#expect(set.ids == [1, 2, 3])
	}
	
	/// Only the state at the end counts, and the requests must not overtake each other
	@Test(arguments: 2...7) func theLastOfManyChangesCounts(count: Int) async throws {
		server.isBlocked = true
		var changes: [Task<Bool, any Error>] = []
		for number in 1...count {
			changes.append(change(3, number.isMultiple(of: 2) == false))
			await settle()
		}
		let isContained = !count.isMultiple(of: 2)
		#expect(set.ids.contains(3) == isContained)
		
		server.isBlocked = false
		for change in changes {
			_ = try await change.value
		}
		#expect(set.ids.contains(3) == isContained)
		#expect(server.ids.contains(3) == isContained)
		#expect(server.mostAtOnce == 1)
		// The first one, and another only if it has to be undone
		#expect(server.requests == (isContained ? 1 : 2))
	}
	
	/// The error of a change that was undone already isn't worth telling
	@Test func aFailedChangeKeepsALaterOne() async throws {
		server.isBlocked = true
		server.fails = true
		let adding = change(3, true)
		await settle()
		let removing = change(3, false)
		await settle()
		
		server.isBlocked = false
		#expect(try await adding.value == false)
		#expect(try await removing.value)
		#expect(set.ids == [1, 2])
	}
	
	// MARK: - Loading
	
	@Test func loadingKeepsAChangeThatIsBeingSent() async throws {
		server.isBlocked = true
		let adding = change(3, true)
		await settle()
		set.startLoading()
		set.finishLoading([1, 2, 4])
		#expect(set.ids == [1, 2, 3, 4])
		
		server.isBlocked = false
		#expect(try await adding.value)
		#expect(set.ids == [1, 2, 3, 4])
	}
	
	/// The loaded IDs can be from before the change
	@Test func loadingKeepsAChangeConfirmedInTheMeantime() async throws {
		set.startLoading()
		_ = try await change(3, true).value
		_ = try await change(1, false).value
		set.finishLoading([1, 2])
		#expect(set.ids == [2, 3])
		
		// Loaded afterwards, so the server is right
		set.startLoading()
		set.finishLoading([1])
		#expect(set.ids == [1])
	}
	
	@Test func clearingDropsAChangeThatIsBeingSent() async throws {
		server.isBlocked = true
		let adding = change(3, true)
		await settle()
		set.clear()
		
		server.isBlocked = false
		#expect(try await adding.value == false)
		#expect(set.ids.isEmpty)
	}
}

private final class FakeServer {
	struct Failure: Error {}
	
	var ids: Set<Int> = []
	/// Keeps the requests waiting
	var isBlocked = false
	var fails = false
	private(set) var requests = 0
	private(set) var mostAtOnce = 0
	private var running = 0
	
	func change(_ id: Int, isContained: Bool) async throws {
		requests += 1
		running += 1
		mostAtOnce = max(mostAtOnce, running)
		defer { running -= 1 }
		repeat {
			try await Task.sleep(for: .milliseconds(2))
		} while isBlocked
		if fails {
			throw Failure()
		}
		if isContained {
			ids.insert(id)
		} else {
			ids.remove(id)
		}
	}
}
