//
//  SortingState.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 22.03.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

@Observable
final class SortingState {
	// Favorites
	var favoritePlaylistSorting: PlaylistSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var favoritePlaylistReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	/// Shows the playlists in their folders, instead of all in one grid
	var favoritePlaylistShowsFolders: Bool = true { didSet { hasUnsavedChanges = true } }
	
	var favoriteAlbumSorting: AlbumSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var favoriteAlbumReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	var favoriteTrackSorting: TrackSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var favoriteTrackReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	var favoriteVideoSorting: VideoSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var favoriteVideoReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	var favoriteArtistSorting: ArtistSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var favoriteArtistReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	// Offline
	var offlinePlaylistSorting: PlaylistSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var offlinePlaylistReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	var offlineAlbumSorting: AlbumSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var offlineAlbumReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	var offlineTrackSorting: TrackSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var offlineTrackReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	var offlineVideoSorting: VideoSorting = .dateAdded { didSet { hasUnsavedChanges = true } }
	var offlineVideoReversed: Bool = false { didSet { hasUnsavedChanges = true } }
	
	@ObservationIgnored var hasUnsavedChanges = false
	
	// MARK: - Storing
	
	var codable: CodableSortingState {
		CodableSortingState(
			favoritePlaylistSorting: favoritePlaylistSorting,
			favoritePlaylistReversed: favoritePlaylistReversed,
			favoriteAlbumSorting: favoriteAlbumSorting,
			favoriteAlbumReversed: favoriteAlbumReversed,
			favoriteTrackSorting: favoriteTrackSorting,
			favoriteTrackReversed: favoriteTrackReversed,
			favoriteVideoSorting: favoriteVideoSorting,
			favoriteVideoReversed: favoriteVideoReversed,
			favoriteArtistSorting: favoriteArtistSorting,
			favoriteArtistReversed: favoriteArtistReversed,
			offlinePlaylistSorting: offlinePlaylistSorting,
			offlinePlaylistReversed: offlinePlaylistReversed,
			offlineAlbumSorting: offlineAlbumSorting,
			offlineAlbumReversed: offlineAlbumReversed,
			offlineTrackSorting: offlineTrackSorting,
			offlineTrackReversed: offlineTrackReversed,
			offlineVideoSorting: offlineVideoSorting,
			offlineVideoReversed: offlineVideoReversed,
			favoritePlaylistShowsFolders: favoritePlaylistShowsFolders
		)
	}
	
	func restore(_ stored: CodableSortingState) {
		favoritePlaylistSorting = stored.favoritePlaylistSorting
		favoritePlaylistReversed = stored.favoritePlaylistReversed
		favoriteAlbumSorting = stored.favoriteAlbumSorting
		favoriteAlbumReversed = stored.favoriteAlbumReversed
		favoriteTrackSorting = stored.favoriteTrackSorting
		favoriteTrackReversed = stored.favoriteTrackReversed
		favoriteVideoSorting = stored.favoriteVideoSorting
		favoriteVideoReversed = stored.favoriteVideoReversed
		favoriteArtistSorting = stored.favoriteArtistSorting
		favoriteArtistReversed = stored.favoriteArtistReversed
		offlinePlaylistSorting = stored.offlinePlaylistSorting
		offlinePlaylistReversed = stored.offlinePlaylistReversed
		offlineAlbumSorting = stored.offlineAlbumSorting
		offlineAlbumReversed = stored.offlineAlbumReversed
		offlineTrackSorting = stored.offlineTrackSorting
		offlineTrackReversed = stored.offlineTrackReversed
		offlineVideoSorting = stored.offlineVideoSorting ?? .dateAdded
		offlineVideoReversed = stored.offlineVideoReversed ?? false
		favoritePlaylistShowsFolders = stored.favoritePlaylistShowsFolders ?? true
	}
}

struct CodableSortingState: Codable {
	// Favorites
	var favoritePlaylistSorting: PlaylistSorting
	var favoritePlaylistReversed: Bool
	
	var favoriteAlbumSorting: AlbumSorting
	var favoriteAlbumReversed: Bool
	
	var favoriteTrackSorting: TrackSorting
	var favoriteTrackReversed: Bool
	
	var favoriteVideoSorting: VideoSorting
	var favoriteVideoReversed: Bool
	
	var favoriteArtistSorting: ArtistSorting
	var favoriteArtistReversed: Bool
	
	// Offline
	var offlinePlaylistSorting: PlaylistSorting
	var offlinePlaylistReversed: Bool
	
	var offlineAlbumSorting: AlbumSorting
	var offlineAlbumReversed: Bool
	
	var offlineTrackSorting: TrackSorting
	var offlineTrackReversed: Bool
	
	// Optional, as states saved before offline videos lack them
	var offlineVideoSorting: VideoSorting?
	var offlineVideoReversed: Bool?
	
	// Optional, as states saved before playlist folders lack it
	var favoritePlaylistShowsFolders: Bool?
}
