//
//  RefreshOffline.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 01.08.20.
//  Copyright © 2020 Melvin Gundlach. All rights reserved.
//

import Foundation
import TidalSwiftLib

extension ViewState {
	func offlinePlaylists() {
		guard var view = stack.last else {
			return
		}
		view.playlists = offline.allOfflinePlaylists()
		view.loadingState = .successful
		replaceCurrentView(with: view)
	}
	
	func offlineAlbums() {
		guard var view = stack.last else {
			return
		}
		view.albums = offline.allOfflineAlbums()
		view.loadingState = .successful
		replaceCurrentView(with: view)
	}
	
	func offlineTracks() {
		guard var view = stack.last else {
			return
		}
		view.tracks = Array(offline.allOfflineTracks())
		view.loadingState = .successful
		replaceCurrentView(with: view)
	}
	
	func offlineVideos() {
		guard var view = stack.last else {
			return
		}
		view.videos = offline.allOfflineVideos()
		view.loadingState = .successful
		replaceCurrentView(with: view)
	}
}
