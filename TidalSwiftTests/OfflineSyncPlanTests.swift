//
//  OfflineSyncPlanTests.swift
//  TidalSwiftTests
//

import Foundation
import Testing
import TidalSwiftLib

/// Which files the sync deletes and downloads. A mistake here deletes files or downloads them on every start.
struct OfflineSyncPlanTests {
	private func files(_ names: String...) -> [URL] {
		names.map { URL(filePath: "/Library/\($0)") }
	}
	
	private func plan(_ tracks: [Track], _ files: [URL], quality: AudioQuality = .high, atmos: Bool = false) -> OfflineTrackSyncPlan {
		OfflineTrackSyncPlan(
			tracks: tracks,
			files: OfflineTrackSyncPlan.filesByTrackId(files),
			audioQuality: quality,
			preferDolbyAtmos: atmos
		)
	}
	
	/// Compares the names, as the order of the files doesn't matter
	private func expect(
		_ plan: OfflineTrackSyncPlan,
		removes: Set<Int> = [],
		downloads: Set<Int> = [],
		leftovers: Set<String> = [],
		sourceLocation: SourceLocation = #_sourceLocation
	) {
		#expect(Set(plan.toRemove) == removes, sourceLocation: sourceLocation)
		#expect(Set(plan.toDownload.map(\.id)) == downloads, sourceLocation: sourceLocation)
		#expect(Set(plan.leftoverFiles.map(\.lastPathComponent)) == leftovers, sourceLocation: sourceLocation)
	}
	
	// MARK: - Adding and removing
	
	@Test func changesNothingWhenEverythingIsThere() {
		expect(plan(TestData.tracks(1, 2), files("1.lossless.flac", "2.lossless.flac")))
	}
	
	@Test func downloadsMissingAndRemovesUnneededTracks() {
		let plan = plan(TestData.tracks(1, 2), files("1.lossless.flac", "3.lossless.flac", "3.atmos.m4a"))
		expect(plan, removes: [3], downloads: [2])
	}
	
	@Test func removesEverythingWhenNothingIsOffline() {
		expect(plan([], files("1.lossless.flac", "2.high.m4a")), removes: [1, 2])
	}
	
	@Test func ignoresOtherFiles() {
		let files = files("Videos", ".DS_Store", "Notes.txt", "1.lossless.flac")
		#expect(OfflineTrackSyncPlan.filesByTrackId(files).keys.sorted() == [1])
		expect(plan([], files), removes: [1])
	}
	
	/// From the change of a playlist to the files, as both parts have to work together
	@Test func removingAPlaylistKeepsTracksOfAnother() {
		let first = TestData.playlist("A")
		let second = TestData.playlist("B")
		let db = OfflineDB(defaults: MemoryDefaults())
		db.add(first)
		db.setItems(for: first, to: TestData.tracks(1, 2).map(PlaylistItem.track))
		db.add(second)
		db.setItems(for: second, to: TestData.tracks(2, 3).map(PlaylistItem.track))
		let files = files("1.lossless.flac", "2.lossless.flac", "3.lossless.flac")
		expect(plan(Array(db.tracks), files))
		
		db.remove(first)
		db.setItems(for: first, to: nil)
		expect(plan(Array(db.tracks), files), removes: [1])
	}
	
	// MARK: - Quality and Dolby Atmos
	
	/// The old file is only replaced after the download, so it isn't among the files to delete
	@Test func downloadsAgainAfterAQualityChange() {
		expect(plan(TestData.tracks(1), files("1.lossless.flac"), quality: .max), downloads: [1])
		expect(plan(TestData.tracks(1), files("1.lossless.flac"), quality: .medium), downloads: [1])
	}
	
	@Test func removesLeftoversOnlyWithTheWantedFile() {
		let tracks = TestData.tracks(1)
		expect(plan(tracks, files("1.lossless.flac", "1.high.m4a")), leftovers: ["1.high.m4a"])
		expect(plan(tracks, files("1.low.m4a", "1.high.m4a")), downloads: [1])
	}
	
	@Test func followsTheDolbyAtmosPreference() {
		let track = TestData.track(1, modes: [.dolbyAtmos, .stereo])
		expect(plan([track], files("1.lossless.flac"), atmos: false))
		expect(plan([track], files("1.lossless.flac"), atmos: true), downloads: [1])
		expect(plan([track], files("1.atmos.m4a"), atmos: true))
		expect(plan([track], files("1.atmos.m4a"), atmos: false), downloads: [1])
	}
	
	@Test func dolbyAtmosPreferenceDoesNotAffectOtherTracks() {
		let track = TestData.track(1, modes: [.stereo])
		expect(plan([track], files("1.lossless.flac"), atmos: true))
	}
	
	@Test(arguments: [false, true]) func usesDolbyAtmosWithoutStereo(preferDolbyAtmos: Bool) {
		let track = TestData.track(1, modes: [.dolbyAtmos])
		expect(plan([track], files("1.atmos.m4a"), atmos: preferDolbyAtmos))
		// Stored before the marker was part of the name
		expect(plan([track], files("1.m4a"), atmos: preferDolbyAtmos))
	}
	
	/// Files stored before the quality was part of the name
	@Test func recognizesFilesWithoutQuality() {
		expect(plan(TestData.tracks(1), files("1.flac"), quality: .high))
		expect(plan(TestData.tracks(1), files("1.flac"), quality: .max), downloads: [1])
		// Could be Low or Low 320
		expect(plan(TestData.tracks(1), files("1.m4a"), quality: .medium), downloads: [1])
	}
	
	/// Otherwise the next sync would download the file again
	@Test(arguments: AudioQuality.allCases, [false, true]) func recognizesDownloadedFiles(quality: AudioQuality, isDolbyAtmos: Bool) {
		let track = TestData.track(1, modes: [.dolbyAtmos, .stereo])
		let name = OfflineTrackVariant.fileName(trackId: 1, isDolbyAtmos: isDolbyAtmos, audioQuality: quality)
		expect(plan([track], files("\(name).m4a"), quality: quality, atmos: isDolbyAtmos))
	}
	
	// MARK: - Videos
	
	@Test func syncsVideos() {
		let files = OfflineVideoSyncPlan.filesByVideoId(files("1.mp4", "3.mp4", "Notes.txt", "4.part", "Name.mp4"))
		#expect(files.keys.sorted() == [1, 3])
		
		let plan = OfflineVideoSyncPlan(videos: [TestData.video(1), TestData.video(2)], files: files)
		#expect(plan.toRemove.map(\.lastPathComponent) == ["3.mp4"])
		#expect(plan.toDownload.map(\.id) == [2])
	}
}
