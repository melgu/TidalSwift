//
//  ArtistPhotos.swift
//  TidalSwift
//
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import OSLog
import TidalSwiftLib

private let logger = Logger(category: "ArtistPhotos")

/// The photos of artists, including those that Tidal leaves out of its lists.
///
/// Tidal uses an album cover for artists without a photo of their own. The artist's own entry has it as picture,
/// but the favorites don't, so views load that entry when they show such an artist.
@Observable
final class ArtistPhotos {
	@ObservationIgnored private let session: Session
	
	/// The own entries of artists that came without a picture, by ID. They can lack one as well.
	private var entries: [Int: Artist] = [:]
	
	init(session: Session) {
		self.session = session
	}
	
	func url(for artist: Artist, resolution: Int) -> URL? {
		if let url = artist.pictureUrl(session: session, resolution: resolution) {
			return url
		}
		return entries[artist.id]?.pictureUrl(session: session, resolution: resolution)
	}
	
	/// Loads the artist's own entry if it's needed for the photo. If that fails, the next call tries again.
	func load(for artist: Artist) async {
		guard artist.picture == nil, entries[artist.id] == nil else { return }
		guard let entry = await session.artist(artistId: artist.id) else {
			logger.debug("Couldn't load the photo of \(artist.name)")
			return
		}
		entries[artist.id] = entry
	}
	
	func clear() {
		entries = [:]
	}
}
