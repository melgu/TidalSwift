//
//  PlaylistFolderItems.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 30.11.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

/// Reading the tree of the favorite playlists and their folders
extension Array where Element == PlaylistFolderItem {
	var playlists: [Playlist] {
		compactMap { item in
			if case let .playlist(playlist, _, _) = item { playlist } else { nil }
		}
	}
	
	var folders: [PlaylistFolder] {
		compactMap { item in
			if case let .folder(folder) = item { folder } else { nil }
		}
	}
	
	/// The playlists directly in a folder, or at the root for nil
	func playlists(in folderId: String?) -> [Playlist] {
		filter { $0.folderId == folderId }.playlists
	}
	
	/// The folders directly in a folder, or at the root for nil, by name
	func folders(in folderId: String?) -> [PlaylistFolder] {
		filter { $0.folderId == folderId }.folders
			.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
	}
	
	func folder(id: String) -> PlaylistFolder? {
		folders.first { $0.id == id }
	}
	
	/// The folder a playlist is in, `.some(nil)` at the root, nil if it isn't among the favorite playlists
	func folderId(ofPlaylist uuid: String) -> String?? {
		for item in self {
			if case let .playlist(playlist, folderId, _) = item, playlist.uuid == uuid {
				return .some(folderId)
			}
		}
		return nil
	}
	
	/// The folders from the root down to the given one, including it
	func path(to folderId: String) -> [PlaylistFolder] {
		var path: [PlaylistFolder] = []
		var id: String? = folderId
		while let current = id, let folder = folder(id: current), !path.contains(folder) {
			path.insert(folder, at: 0)
			id = folder.parentId
		}
		return path
	}
	
	/// Whether a folder is the other one or inside it
	func isFolder(_ folderId: String, within otherId: String) -> Bool {
		path(to: folderId).contains { $0.id == otherId }
	}
}
