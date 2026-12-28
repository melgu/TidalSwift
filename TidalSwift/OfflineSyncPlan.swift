//
//  OfflineSyncPlan.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 28.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

/// What a track's file on disk holds. The quality is nil for m4a files stored before it was part of the name.
///
/// Dolby Atmos files are named "<track ID>.atmos.m4a", stereo files "<track ID>.<audio quality>.<extension>"
nonisolated enum OfflineTrackVariant: Equatable {
	case dolbyAtmos
	case stereo(AudioQuality?)
	
	private static let dolbyAtmosMarker = "atmos"
	
	/// Same choice as streaming, so offline playback sounds the same
	init(wantedFor track: Track, audioQuality: AudioQuality, preferDolbyAtmos: Bool) {
		if track.hasDolbyAtmos && (preferDolbyAtmos || !track.hasStereo) {
			self = .dolbyAtmos
		} else {
			self = .stereo(audioQuality)
		}
	}
	
	init(of file: URL, track: Track) {
		let marker = file.deletingPathExtension().pathExtension
		if marker == Self.dolbyAtmosMarker || (track.hasDolbyAtmos && !track.hasStereo) {
			// Atmos-only tracks were stored without the marker before, but can't be anything else
			self = .dolbyAtmos
		} else if let audioQuality = AudioQuality(rawValue: marker.uppercased()) {
			self = .stereo(audioQuality)
		} else {
			// Only lossless comes as FLAC
			self = .stereo(file.pathExtension == "flac" ? .high : nil)
		}
	}
	
	/// Without the path extension, which depends on the stream
	static func fileName(trackId: Int, isDolbyAtmos: Bool, audioQuality: AudioQuality) -> String {
		"\(trackId).\(isDolbyAtmos ? dolbyAtmosMarker : audioQuality.rawValue.lowercased())"
	}
}

/// What the sync has to change so the files on disk match the tracks that should be offline
nonisolated struct OfflineTrackSyncPlan {
	/// IDs of tracks that aren't offline anymore, whose files get deleted
	private(set) var toRemove: [Int] = []
	/// Tracks without a file, or without one in the wanted variant. Files they have are only replaced after the download.
	private(set) var toDownload: [Track] = []
	/// Other variants of tracks that have the wanted one. They remain when removing them after a download failed.
	private(set) var leftoverFiles: [URL] = []
	
	init(tracks: [Track], files: [Int: [URL]], audioQuality: AudioQuality, preferDolbyAtmos: Bool) {
		let trackIds = Set(tracks.map(\.id))
		toRemove = files.keys.filter { !trackIds.contains($0) }
		
		for track in tracks {
			let trackFiles = files[track.id] ?? []
			let wantedVariant = OfflineTrackVariant(wantedFor: track, audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos)
			if let wantedFile = trackFiles.first(where: { OfflineTrackVariant(of: $0, track: track) == wantedVariant }) {
				leftoverFiles += trackFiles.filter { $0 != wantedFile }
			} else {
				toDownload.append(track)
			}
		}
	}
	
	/// Files by track ID, whatever their extension, so files stay usable after the offline quality changes.
	/// Leaves out everything else in the folder, which the sync mustn't touch.
	static func filesByTrackId(_ files: [URL]) -> [Int: [URL]] {
		var result: [Int: [URL]] = [:]
		for file in files {
			if let idString = file.lastPathComponent.split(separator: ".").first, let id = Int(idString) {
				result[id, default: []].append(file)
			}
		}
		return result
	}
}

/// The same for videos, which come in a single variant. Their files are named "<video ID>.mp4".
nonisolated struct OfflineVideoSyncPlan {
	/// Files of videos that aren't offline anymore
	let toRemove: [URL]
	let toDownload: [Video]
	
	init(videos: [Video], files: [Int: URL]) {
		let videoIds = Set(videos.map(\.id))
		toRemove = files.filter { !videoIds.contains($0.key) }.map(\.value)
		toDownload = videos.filter { files[$0.id] == nil }
	}
	
	/// Leaves out everything else in the folder, which the sync mustn't touch
	static func filesByVideoId(_ files: [URL]) -> [Int: URL] {
		var result: [Int: URL] = [:]
		for file in files where file.pathExtension == "mp4" {
			if let id = Int(file.deletingPathExtension().lastPathComponent) {
				result[id] = file
			}
		}
		return result
	}
}
