//
//  ActionError.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import Foundation

/// Something the user asked for that didn't work. The library mostly only tells that a request failed, not why.
nonisolated enum ActionError: LocalizedError, Equatable {
	case loading(title: String)
	case addingToOffline(title: String)
	case loadingFavoriteTracksForOffline
	
	case playingVideo(title: String)
	case nothingPlayable
	case openingLink
	
	case creatingPlaylist
	case addingToPlaylist
	case removingFromPlaylist(title: String)
	case editingPlaylist(title: String)
	case deletingPlaylist(title: String)
	case movingToFolder(title: String)
	
	case loadingAccount
	case refreshingAccessToken
	case checkingForUpdates
	
	private static let tryAgain = "Check your internet connection and try again."
	
	var errorDescription: String? {
		switch self {
		case .loading(let title): "Couldn't load “\(title)”. \(Self.tryAgain)"
		case .addingToOffline(let title): "Couldn't make “\(title)” available offline. \(Self.tryAgain)"
		case .loadingFavoriteTracksForOffline: "Couldn't load your favorite tracks to make them available offline. TidalSwift tries again the next time it starts."
		case .playingVideo(let title): "Couldn't play “\(title)”. It may not be available, or there's no internet connection."
		case .nothingPlayable: "None of the tracks in the queue could be played. They may not be available, or there's no internet connection."
		case .openingLink: "Couldn't open the link. What it leads to may not be available, or there's no internet connection."
		case .creatingPlaylist: "Couldn't create the playlist. \(Self.tryAgain)"
		case .addingToPlaylist: "Couldn't add to the playlist. \(Self.tryAgain)"
		case .removingFromPlaylist(let title): "Couldn't remove it from “\(title)”. \(Self.tryAgain)"
		case .editingPlaylist(let title): "Couldn't change “\(title)”. \(Self.tryAgain)"
		case .deletingPlaylist(let title): "Couldn't delete “\(title)”. \(Self.tryAgain)"
		case .movingToFolder(let title): "Couldn't move “\(title)” into the folder. \(Self.tryAgain)"
		case .loadingAccount: "Couldn't load your account. \(Self.tryAgain)"
		case .refreshingAccessToken: "Couldn't refresh the access token. \(Self.tryAgain)"
		case .checkingForUpdates: "Couldn't check for updates. \(Self.tryAgain)"
		}
	}
}

nonisolated extension Optional {
	/// For the library's methods that return nil when a request fails
	func orThrow(_ error: ActionError) throws -> Wrapped {
		guard let self else { throw error }
		return self
	}
}

nonisolated extension [String] {
	/// The first titles in quotes, and how many more there are
	func quotedList(limit: Int = 3) -> String {
		// Naming the last one is as short as counting it
		let shown = count == limit + 1 ? self : Array(prefix(limit))
		var parts = shown.map { "“\($0)”" }
		if count > shown.count {
			parts.append("\(count - shown.count) more")
		}
		guard parts.count > 1 else { return parts.first ?? "" }
		return "\(parts.dropLast().joined(separator: ", ")) and \(parts[parts.count - 1])"
	}
}
