//
//  ErrorTextTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

struct ErrorTextTests {
	@Test(arguments: [
		([], ""),
		(["A"], "“A”"),
		(["A", "B"], "“A” and “B”"),
		(["A", "B", "C", "D"], "“A”, “B”, “C” and “D”"),
		(["A", "B", "C", "D", "E"], "“A”, “B”, “C” and 2 more"),
	] as [([String], String)])
	func listsTitles(titles: [String], list: String) {
		#expect(titles.quotedList() == list)
	}
	
	@Test func namesAFailedDownload() {
		let failure = DownloadFailure(titles: ["A"], reason: .streamUnavailable)
		#expect(failure.localizedDescription == "Couldn't download “A”. No stream available.")
	}
	
	@Test func doesNotDoubleThePeriodOfSystemErrors() {
		let underlying = NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "You're offline."])
		let failure = DownloadFailure(titles: ["A"], reason: .transfer(underlying: underlying))
		#expect(failure.localizedDescription == "Couldn't download “A”. Download failed: You're offline.")
	}
	
	@Test func tellsWhatWasDownloadedAnyway() {
		let failure = DownloadFailure(titles: ["A", "B"], reason: .streamUnavailable, downloadedTracks: 10)
		#expect(failure.localizedDescription == "Couldn't download 2 items: “A” and “B”. The other 10 tracks were downloaded.")
	}
}
