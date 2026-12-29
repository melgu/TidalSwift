//
//  PlaylistFolderContextMenu.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 30.11.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib

struct PlaylistFolderContextMenu: View {
	let folder: PlaylistFolder
	
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	
	var body: some View {
		Button {
			playlistEditingValues.folderSheet = .rename(folder)
		} label: {
			Text("Rename Folder …")
		}
		MoveToFolderMenu(item: .folder(folder))
		Divider()
		Button {
			playlistEditingValues.folderSheet = .delete(folder)
		} label: {
			Text("Delete Folder …")
		}
	}
}

/// Moves a playlist or folder into another folder of the favorite playlists. Empty if the playlist isn't among them.
struct MoveToFolderMenu: View {
	let item: PlaylistFolderItem
	
	@Environment(ViewState.self) private var viewState
	@Environment(\.handleError) private var handleError
	@Environment(PlaylistEditingValues.self) private var playlistEditingValues
	
	/// The folder the item is in now, `.some(nil)` at the root
	private var currentFolderId: String?? {
		switch item {
		case let .playlist(playlist, _, _):
			viewState.cache.playlistFolderItems?.folderId(ofPlaylist: playlist.uuid)
		case let .folder(folder):
			.some(folder.parentId)
		}
	}
	
	var body: some View {
		if let items = viewState.cache.playlistFolderItems, let currentFolderId {
			Menu {
				Button {
					move(to: nil)
				} label: {
					Text("Top Level")
				}
				.disabled(currentFolderId == nil)
				FolderMenuLevel(items: items, parentId: nil, currentFolderId: currentFolderId, movingFolderId: movingFolderId, move: move)
				Divider()
				Button {
					playlistEditingValues.folderSheet = .newFolder(parentId: nil, moving: item)
				} label: {
					Text("New Folder …")
				}
			} label: {
				Text("Move to Folder")
			}
		}
	}
	
	private var movingFolderId: String? {
		if case let .folder(folder) = item { folder.id } else { nil }
	}
	
	private func move(to folderId: String?) {
		handleError.task {
			try await viewState.move(item, to: folderId)
		}
	}
}

/// The folders in a folder, each with a submenu for the folders in it.
/// Leaves out the folder being moved, as it can't go into itself.
private struct FolderMenuLevel: View {
	let items: [PlaylistFolderItem]
	let parentId: String?
	let currentFolderId: String?
	let movingFolderId: String?
	let move: (String?) -> Void
	
	var body: some View {
		ForEach(items.folders(in: parentId).filter { $0.id != movingFolderId }) { folder in
			let subfolders = items.folders(in: folder.id).filter { $0.id != movingFolderId }
			if subfolders.isEmpty {
				Button {
					move(folder.id)
				} label: {
					Text(folder.name)
				}
				.disabled(folder.id == currentFolderId)
			} else {
				Menu {
					Button {
						move(folder.id)
					} label: {
						Text("Into \(folder.name)")
					}
					.disabled(folder.id == currentFolderId)
					Divider()
					FolderMenuLevel(items: items, parentId: folder.id, currentFolderId: currentFolderId, movingFolderId: movingFolderId, move: move)
				} label: {
					Text(folder.name)
				}
			}
		}
	}
}
