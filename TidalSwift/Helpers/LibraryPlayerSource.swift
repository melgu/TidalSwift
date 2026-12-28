//
//  LibraryPlayerSource.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 28.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "LibraryPlayerSource")

/// Plays from the offline library and from Tidal
struct LibraryPlayerSource: PlayerSource {
	let session: Session
	let offline: Offline
	
	func stream(for track: Track, audioQuality: AudioQuality, preferDolbyAtmos: Bool) async -> AudioStream? {
		if let stream = await offline.stream(for: track) {
			logger.debug("Play \(track.title) from offline URL\(stream.isDolbyAtmos ? " (Dolby Atmos)" : ""): \(stream.url)")
			return stream
		}
		guard let stream = await track.audioStream(session: session, audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos) else {
			return nil
		}
		logger.debug("Play \(track.title) from online URL\(stream.isDolbyAtmos ? " (Dolby Atmos)" : ""): \(stream.url)")
		return stream
	}
	
	func playbackUrl(for video: Video) async -> URL? {
		await offline.playbackUrl(for: video)
	}
	
	func tracks(of playlist: Playlist) async -> [Track]? {
		// The track list would have the "Audio from video" tracks of the videos instead
		await session.playlistItems(playlistId: playlist.uuid)?.compactMap(\.track) ?? offline.getTracks(for: playlist)
	}
	
	func tracks(of album: Album) async -> [Track]? {
		await session.albumTracks(albumId: album.id) ?? offline.getTracks(for: album)
	}
	
	func topTracks(of artist: Artist) async -> [Track]? {
		await session.artistTopTracks(artistId: artist.id)
	}
}
