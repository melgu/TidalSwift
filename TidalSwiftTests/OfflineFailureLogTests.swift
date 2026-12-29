//
//  OfflineFailureLogTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing

struct OfflineFailureLogTests {
	private let first = OfflineFailure.track(id: 1, title: "A")
	private let second = OfflineFailure.video(id: 2, title: "B")
	
	@Test func tellsAFailureOnlyOnce() {
		var log = OfflineFailureLog(known: [])
		#expect(log.error(for: [first])?.failures == [first])
		#expect(log.error(for: [first]) == nil)
		#expect(log.error(for: [first, second])?.failures == [second])
	}
	
	@Test func staysQuietAboutWhatWasOfflineAtTheStart() {
		var log = OfflineFailureLog(known: [first])
		#expect(log.error(for: [first]) == nil)
	}
	
	@Test func tellsAgainOnceItWorkedOrWasRemoved() {
		var log = OfflineFailureLog(known: [first])
		#expect(log.error(for: []) == nil)
		#expect(log.error(for: [first])?.failures == [first])
	}
	
	@Test func tellsEverythingAgainAfterForgetting() {
		var log = OfflineFailureLog(known: [first])
		log.forget()
		#expect(log.error(for: [first])?.failures == [first])
	}
	
	@Test func anUnfinishedSyncDoesNotForgetTheOthers() {
		var log = OfflineFailureLog(known: [first])
		#expect(log.error(for: [.library], isFinished: false)?.failures == [.library])
		#expect(log.error(for: [.library], isFinished: false) == nil)
		#expect(log.error(for: [first]) == nil)
	}
	
	@Test func describesTheFailures() {
		#expect(OfflineSyncError(failures: [first]).localizedDescription
			== "Couldn't download “A” for offline playback. TidalSwift tries again the next time it starts.")
		#expect(OfflineSyncError(failures: [first, second, .removal(fileName: "3")]).localizedDescription
			== "Couldn't download 2 items for offline playback: “A” and “B”. TidalSwift tries again the next time it starts.\nCouldn't delete an offline file that isn't needed anymore.")
	}
}
