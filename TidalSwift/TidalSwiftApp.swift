//
//  AppDelegate.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 16.08.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import UpdateNotification
import OSLog

private let logger = Logger(category: "TidalSwiftApp")

@main
struct TidalSwiftApp: App {
	@State private var appModel = TidalSwiftAppModel()
	@Environment(\.scenePhase) private var scenePhase
	#if canImport(AppKit)
	@NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
	#endif
	
	var body: some Scene {
		WindowGroup("TidalSwift") {
			ContentView(
				loginInfo: appModel.loginInfo,
				playlistEditingValues: appModel.playlistEditingValues,
				viewState: appModel.viewState,
				sortingState: appModel.sortingState,
				session: appModel.session,
				player: appModel.player
			)
			.environment(appModel)
			.environment(appModel.offline)
			.environment(appModel.favoritesState)
			.onAppear {
				#if canImport(AppKit)
				appDelegate.appModel = appModel
				#endif
				appModel.startupIfNeeded()
			}
			.alertErrorHandling()
			.onChange(of: scenePhase) { _, newValue in
				if newValue == .active {
					// Picks up favorites changed in other apps
					appModel.favoritesState.refresh()
				} else {
					#if os(macOS)
					// The app keeps running, and quitting saves again
					appModel.saveStateInBackground()
					#else
					// The system might suspend the app right after
					appModel.saveState()
					#endif
				}
			}
			.alert("Log Out?", isPresented: $appModel.confirmsLogout) {
				Button("Log Out", role: .destructive) {
					appModel.logout()
				}
				Button("Cancel", role: .cancel) {}
			} message: {
				Text("This removes your logins, all offline content and TidalSwift's settings from this Mac.")
			}
			.alert("Remove All Offline Content?", isPresented: $appModel.confirmsOfflineRemoval) {
				Button("Remove", role: .destructive) {
					appModel.removeAllOfflineContent()
				}
				Button("Cancel", role: .cancel) {}
			} message: {
				Text("This deletes all offline tracks, albums, playlists and videos from this Mac and stops keeping your favorites offline.")
			}
		}
		.commands {
			TidalSwiftCommands(appModel: appModel)
		}
	}
}

#if canImport(AppKit)
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
	weak var appModel: TidalSwiftAppModel?
	
	// Copy and Paste reach the app delegate at the end of the responder chain,
	// so they only land here when nothing focused, like a text field, handles them
	
	@objc func copy(_ sender: Any?) {
		guard let url = appModel?.viewState.currentShareUrl else { return }
		Pasteboard.copy(string: url.absoluteString)
	}
	
	@objc func paste(_ sender: Any?) {
		guard let link = Pasteboard.tidalLink() else { return }
		appModel?.viewState.open(link)
	}
	
	func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
		switch menuItem.action {
		case #selector(copy(_:)):
			appModel?.viewState.currentShareUrl != nil
		case #selector(paste(_:)):
			Pasteboard.tidalLink() != nil
		default:
			true
		}
	}
}
#endif

@Observable
final class TidalSwiftAppModel {
	/// UserDefaults key for whether the app checks for updates on launch, on unless turned off in the app menu
	static let checksForUpdatesAutomaticallyKey = "checksForUpdatesAutomatically"
	
	@ObservationIgnored private let updateNotification = UpdateNotification(feedUrl: URL(string: "https://www.melvin-gundlach.de/apps/app-feeds/TidalSwift.json")!)
	
	let session: Session
	let offline: Offline
	let favoritesState: FavoritesState
	let player: Player
	var viewState: ViewState
	var sortingState: SortingState
	var playlistEditingValues = PlaylistEditingValues()
	let loginInfo = LoginInfo()
	
	private var didStart = false
	private var isTerminating = false
	
	#if canImport(AppKit)
	private var lyricsViewController: NSWindowController?
	private var queueViewController: NSWindowController?
	private var viewHistoryViewController: NSWindowController?
	private var playbackHistoryViewController: NSWindowController?
	#endif
	
	@ObservationIgnored private var saveTask: Task<Void, Never>?
	/// The latest background save of each key, so one that is still encoding doesn't replace newer data.
	/// Emptied when everything is saved or cleared at once.
	@ObservationIgnored private var backgroundSaves: [String: UUID] = [:]
	
	var trackIsFavorite: Bool {
		player.queueInfo.currentItem.map(favoritesState.contains(track:)) ?? false
	}
	
	var albumIsFavorite: Bool {
		player.queueInfo.currentItem.map { favoritesState.contains(album: $0.album) } ?? false
	}
	
	/// The menu items ask first, as neither can be undone
	var confirmsLogout = false
	var confirmsOfflineRemoval = false
	
	/// Set by the main window, which shows the errors of the menu items
	@ObservationIgnored var handleError = EnvironmentValues().handleError
	
	// The offline settings are stored with AppStorage, which isn't observable, so the menus read these copies
	private(set) var offlineAudioQuality: AudioQuality
	private(set) var offlinePreferDolbyAtmos: Bool
	
	var hasCurrentTrack: Bool {
		!player.queueInfo.queue.isEmpty
	}
	
	init() {
		session = Session(config: nil)
		offline = Offline(session: session, downloadStatus: session.helpers.downloadStatus)
		favoritesState = FavoritesState(session: session)
		
		let preferDolbyAtmos = UserDefaults.standard.bool(forKey: "preferDolbyAtmos")
		// Only High is offered, so a stored Low or Low 320 falls back to it as well
		#if canImport(AppKit)
		let videoScreen: VideoScreen? = VideoPlayerController()
		#else
		let videoScreen: VideoScreen? = nil
		#endif
		player = Player(
			source: LibraryPlayerSource(session: session, offline: offline),
			nowPlaying: NowPlaying(session: session),
			videoScreen: videoScreen,
			audioQuality: .high,
			preferDolbyAtmos: preferDolbyAtmos
		)
		
		// Older versions stored the cache there
		UserDefaults.standard.removeObject(forKey: "ViewCache")
		viewState = ViewState(session: session, offline: offline, player: player, cache: ViewCache.load() ?? ViewCache())
		sortingState = SortingState()
		
		offlineAudioQuality = offline.audioQuality
		offlinePreferDolbyAtmos = offline.preferDolbyAtmos
	}
	
	func startupIfNeeded() {
		guard !didStart else { return }
		didStart = true
		startup()
	}
	
	private func startup() {
		let loggedIn = session.loadSession()
		logger.debug("Login Succesful: \(loggedIn)")
		loginInfo.showModal = !loggedIn
		loginInfo.loginKinds = loggedIn ? session.loginKinds : []
		
		if loggedIn {
			restorePlaybackState()
			restoreSortingState()
			restoreViewState()
			favoritesState.refresh()
		}
		
		startSaveLoop()
		viewState.refreshCurrentView()
		
		#if canImport(AppKit)
		initSecondaryWindows()
		registerTerminationBehavior()
		registerCloseLastWindowBehavior()
		
		if UserDefaults.standard.object(forKey: Self.checksForUpdatesAutomaticallyKey) as? Bool ?? true {
			updateCheck(showNoUpdatesAlert: false)
		}
		#endif
		
		Task {
			await offline.syncAllOfflinePlaylistsAndFavoriteTracks()
		}
		
		Task {
			await viewState.refreshNewReleases()
		}
	}
	
	#if canImport(AppKit)
	private func prepareForTermination() {
		guard !isTerminating else { return }
		isTerminating = true
		saveTask?.cancel()
		closeModals()
		saveState()
	}
	
	func quit() {
		prepareForTermination()
		NSApp.terminate(nil)
	}
	
	private func registerTerminationBehavior() {
		// Not an async sequence: its elements arrive after the app has already terminated
		_ = NotificationCenter.default.addObserver(
			forName: NSApplication.willTerminateNotification,
			object: nil,
			queue: .main
		) { [weak self] _ in
			// Safe because the observer asks for delivery on the main queue
			MainActor.assumeIsolated {
				self?.prepareForTermination()
			}
		}
	}
	
	private func registerCloseLastWindowBehavior() {
		if #available(macOS 27, *) {
			_ = NotificationCenter.default.addObserver(of: NSWindow.self, for: .willClose) { [weak self] message in
				self?.quitIfLastWindow(closing: message.window)
			}
		} else {
			_ = NotificationCenter.default.addObserver(
				forName: NSWindow.willCloseNotification,
				object: nil,
				queue: .main
			) { [weak self] notification in
				let closingWindow = notification.object as? NSWindow
				// Safe because the observer asks for delivery on the main queue
				MainActor.assumeIsolated {
					self?.quitIfLastWindow(closing: closingWindow)
				}
			}
		}
	}
	
	private func quitIfLastWindow(closing closingWindow: NSWindow?) {
		guard !isTerminating else { return }
		// The closing window still counts as visible while the notification is
		// being delivered, so ignore it and look for any other visible one
		let hasOtherVisibleWindow = NSApp.windows.contains { $0.isVisible && $0 !== closingWindow }
		if !hasOtherVisibleWindow {
			quit()
		}
	}
	
	// MARK: Secondary Windows
	
	private func initSecondaryWindows() {
		lyricsViewController = ResizableWindowControllerFactory.create(rootView:
			LyricsView(session: session, player: player)
				.environment(viewState)
				.environment(offline)
				.environment(favoritesState)
				.environment(player.queueInfo)
				.environment(player.playbackInfo),
			autosaveName: "Lyrics"
		)
		lyricsViewController?.window?.title = "Lyrics"
		// Occlusion also covers a closed, minimized or hidden window
		_ = NotificationCenter.default.addObserver(
			forName: NSWindow.didChangeOcclusionStateNotification,
			object: lyricsViewController?.window,
			queue: .main
		) { [weak self] notification in
			let window = notification.object as? NSWindow
			// Safe because the observer asks for delivery on the main queue
			MainActor.assumeIsolated {
				self?.player.setLyricsFollowing(enabled: window?.occlusionState.contains(.visible) ?? false)
			}
		}
		
		queueViewController = ResizableWindowControllerFactory.create(rootView:
			QueueView(session: session, player: player)
				.environment(viewState)
				.environment(offline)
				.environment(favoritesState)
				.environment(player.queueInfo)
				.environment(playlistEditingValues),
			autosaveName: "Queue"
		)
		queueViewController?.window?.title = "Queue"
		
		viewHistoryViewController = ResizableWindowControllerFactory.create(rootView:
			ViewHistoryView()
				.environment(viewState)
				.environment(offline)
				.environment(favoritesState),
			autosaveName: "ViewHistory"
		)
		viewHistoryViewController?.window?.title = "View History"
		
		playbackHistoryViewController = ResizableWindowControllerFactory.create(
			rootView: PlaybackHistoryView(session: session, player: player)
				.environment(viewState)
				.environment(offline)
				.environment(favoritesState)
				.environment(player.queueInfo)
				.environment(playlistEditingValues),
			autosaveName: "PlaybackHistory"
		)
		playbackHistoryViewController?.window?.title = "Playback History"
	}
	
	private func closeAllSecondaryWindows() {
		lyricsViewController?.close()
		queueViewController?.close()
		viewHistoryViewController?.close()
		playbackHistoryViewController?.close()
	}
	
	func showLyricsWindow() {
		lyricsViewController?.showWindow(nil)
	}
	
	func showQueueWindow() {
		queueViewController?.showWindow(nil)
	}
	
	func showPlaybackHistoryWindow() {
		playbackHistoryViewController?.showWindow(nil)
	}
	
	func showViewHistoryWindow() {
		viewHistoryViewController?.showWindow(nil)
	}
	#endif
	
	// MARK: Persisting
	
	private func restorePlaybackState() {
		if let data = UserDefaults.standard.data(forKey: "PlaybackInfo") {
			if let codablePI = try? JSONDecoder().decode(CodablePlaybackInfo.self, from: data) {
				player.playbackInfo.volume = codablePI.volume
				player.playbackInfo.shuffle = codablePI.shuffle
				player.playbackInfo.repeatState = codablePI.repeatState
				player.playbackInfo.pauseAfter = codablePI.pauseAfter
				
				player.queueInfo.restore(queue: codablePI.queue, nonShuffledQueue: codablePI.nonShuffledQueue)
				player.queueInfo.history = codablePI.history
				player.queueInfo.maxHistoryItems = codablePI.maxHistoryItems
				
				player.play(atIndex: codablePI.currentIndex)
				player.pause()
			}
		}
	}
	
	private func restoreSortingState() {
		if let data = UserDefaults.standard.data(forKey: "SortingState") {
			if let codableSS = try? JSONDecoder().decode(CodableSortingState.self, from: data) {
				sortingState.favoritePlaylistSorting = codableSS.favoritePlaylistSorting
				sortingState.favoritePlaylistReversed = codableSS.favoritePlaylistReversed
				sortingState.favoriteAlbumSorting = codableSS.favoriteAlbumSorting
				sortingState.favoriteAlbumReversed = codableSS.favoriteAlbumReversed
				sortingState.favoriteTrackSorting = codableSS.favoriteTrackSorting
				sortingState.favoriteTrackReversed = codableSS.favoriteTrackReversed
				sortingState.favoriteVideoSorting = codableSS.favoriteVideoSorting
				sortingState.favoriteVideoReversed = codableSS.favoriteVideoReversed
				sortingState.favoriteArtistSorting = codableSS.favoriteArtistSorting
				sortingState.favoriteArtistReversed = codableSS.favoriteArtistReversed
				sortingState.offlinePlaylistSorting = codableSS.offlinePlaylistSorting
				sortingState.offlinePlaylistReversed = codableSS.offlinePlaylistReversed
				sortingState.offlineAlbumSorting = codableSS.offlineAlbumSorting
				sortingState.offlineAlbumReversed = codableSS.offlineAlbumReversed
				sortingState.offlineTrackSorting = codableSS.offlineTrackSorting
				sortingState.offlineTrackReversed = codableSS.offlineTrackReversed
				sortingState.offlineVideoSorting = codableSS.offlineVideoSorting ?? .dateAdded
				sortingState.offlineVideoReversed = codableSS.offlineVideoReversed ?? false
				sortingState.favoritePlaylistShowsFolders = codableSS.favoritePlaylistShowsFolders ?? true
			}
		}
	}
	
	private func restoreViewState() {
		if let data = UserDefaults.standard.data(forKey: "ViewStateStack") {
			if let tempStack = try? JSONDecoder().decode([TidalSwiftView].self, from: data) {
				viewState.stack = tempStack
			}
		}
		
		if let searchTerm = UserDefaults.standard.string(forKey: "SearchTerm") {
			viewState.searchTerm = searchTerm
			viewState.lastSearchTerm = searchTerm
		}
		
		viewState.newReleasesIncludeEps = UserDefaults.standard.bool(forKey: "NewReleasesIncludeEps")
		
		if let data = UserDefaults.standard.data(forKey: "ViewStateHistory") {
			if let tempHistory = try? JSONDecoder().decode([TidalSwiftView].self, from: data) {
				viewState.history = tempHistory
			}
		}
		let tempMaxHistoryItems = UserDefaults.standard.integer(forKey: "ViewStateHistoryMaxItems")
		if tempMaxHistoryItems != 0 {
			viewState.maxHistoryItems = tempMaxHistoryItems
		} else {
			viewState.maxHistoryItems = 100
		}
	}
	
	private var codablePlaybackInfo: CodablePlaybackInfo {
		CodablePlaybackInfo(
			fraction: player.playbackInfo.fraction,
			volume: player.playbackInfo.volume,
			shuffle: player.playbackInfo.shuffle,
			repeatState: player.playbackInfo.repeatState,
			pauseAfter: player.playbackInfo.pauseAfter,
			nonShuffledQueue: player.queueInfo.nonShuffledQueue,
			queue: player.queueInfo.queue,
			currentIndex: player.queueInfo.currentIndex,
			history: player.queueInfo.history,
			maxHistoryItems: player.queueInfo.maxHistoryItems
		)
	}
	
	private func savePlaybackSettings() {
		UserDefaults.standard.set(player.nextAudioQuality.rawValue, forKey: "audioQuality")
		UserDefaults.standard.set(player.preferDolbyAtmos, forKey: "preferDolbyAtmos")
	}
	
	private func saveViewSettings() {
		UserDefaults.standard.set(viewState.searchTerm, forKey: "SearchTerm")
		UserDefaults.standard.set(viewState.newReleasesIncludeEps, forKey: "NewReleasesIncludeEps")
		UserDefaults.standard.set(viewState.maxHistoryItems, forKey: "ViewStateHistoryMaxItems")
	}
	
	private func saveFavoritesSortingState() {
		let codableSS = CodableSortingState(
			favoritePlaylistSorting: sortingState.favoritePlaylistSorting,
			favoritePlaylistReversed: sortingState.favoritePlaylistReversed,
			favoriteAlbumSorting: sortingState.favoriteAlbumSorting,
			favoriteAlbumReversed: sortingState.favoriteAlbumReversed,
			favoriteTrackSorting: sortingState.favoriteTrackSorting,
			favoriteTrackReversed: sortingState.favoriteTrackReversed,
			favoriteVideoSorting: sortingState.favoriteVideoSorting,
			favoriteVideoReversed: sortingState.favoriteVideoReversed,
			favoriteArtistSorting: sortingState.favoriteArtistSorting,
			favoriteArtistReversed: sortingState.favoriteArtistReversed,
			offlinePlaylistSorting: sortingState.offlinePlaylistSorting,
			offlinePlaylistReversed: sortingState.offlinePlaylistReversed,
			offlineAlbumSorting: sortingState.offlineAlbumSorting,
			offlineAlbumReversed: sortingState.offlineAlbumReversed,
			offlineTrackSorting: sortingState.offlineTrackSorting,
			offlineTrackReversed: sortingState.offlineTrackReversed,
			offlineVideoSorting: sortingState.offlineVideoSorting,
			offlineVideoReversed: sortingState.offlineVideoReversed,
			favoritePlaylistShowsFolders: sortingState.favoritePlaylistShowsFolders
		)
		save(codableSS, forKey: "SortingState")
	}
	
	private func save(_ value: some Encodable, forKey key: String) {
		UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
	}
	
	/// Encodes off the main actor, as the queue can hold thousands of tracks
	private func saveInBackground(_ value: some Encodable & Sendable, forKey key: String) async {
		let id = UUID()
		backgroundSaves[key] = id
		let data = await Self.encode(value)
		guard backgroundSaves[key] == id else { return }
		backgroundSaves[key] = nil
		UserDefaults.standard.set(data, forKey: key)
	}
	
	@concurrent nonisolated private static func encode(_ value: some Encodable & Sendable) async -> Data? {
		try? JSONEncoder().encode(value)
	}
	
	/// Encodes and compresses off the main actor, as the cache can hold thousands of tracks
	private func saveCacheInBackground() async {
		guard viewState.cacheHasUnsavedChanges else { return }
		viewState.cacheHasUnsavedChanges = false
		let id = UUID()
		backgroundSaves["ViewCache"] = id
		let fileContent = await Self.fileContent(of: viewState.cache)
		guard backgroundSaves["ViewCache"] == id else { return }
		backgroundSaves["ViewCache"] = nil
		write(cacheFileContent: fileContent)
	}
	
	@concurrent nonisolated private static func fileContent(of cache: ViewCache) async -> Data? {
		try? cache.fileContent()
	}
	
	private func write(cacheFileContent: Data?) {
		guard let cacheFileContent else { return }
		do {
			try ViewCache.write(cacheFileContent)
		} catch {
			logger.error("Couldn't save the view cache: \(error.localizedDescription)")
		}
	}
	
	/// Saves everything before it returns, as the app might quit right after
	func saveState() {
		// A background save that is still encoding is dropped below, so its changes have to be saved here
		if viewState.cacheHasUnsavedChanges || backgroundSaves["ViewCache"] != nil {
			viewState.cacheHasUnsavedChanges = false
			write(cacheFileContent: try? viewState.cache.fileContent())
		}
		backgroundSaves = [:]
		saveSettings()
		save(codablePlaybackInfo, forKey: "PlaybackInfo")
		save(viewState.stack.map(\.withoutContent), forKey: "ViewStateStack")
		save(viewState.history.map(\.withoutContent), forKey: "ViewStateHistory")
	}
	
	/// Saves the same as ``saveState()`` without blocking the app
	func saveStateInBackground() {
		saveSettings()
		Task {
			await saveInBackground(codablePlaybackInfo, forKey: "PlaybackInfo")
			await saveInBackground(viewState.stack.map(\.withoutContent), forKey: "ViewStateStack")
			await saveInBackground(viewState.history.map(\.withoutContent), forKey: "ViewStateHistory")
			await saveCacheInBackground()
		}
	}
	
	/// The small part of the state
	private func saveSettings() {
		session.saveConfig()
		savePlaybackSettings()
		saveViewSettings()
		saveFavoritesSortingState()
	}
	
	private func closeModals() {
		loginInfo.showModal = false
		playlistEditingValues.showAddTracksModal = false
		playlistEditingValues.showRemoveTracksModal = false
		playlistEditingValues.showDeleteModal = false
		playlistEditingValues.showEditModal = false
		playlistEditingValues.folderSheet = nil
	}
	
	private func startSaveLoop() {
		saveTask = Task { [weak self] in
			while !Task.isCancelled {
				do {
					try await Task.sleep(for: .seconds(10))
				} catch {
					return
				}
				await self?.saveUnsavedChanges()
			}
		}
	}
	
	private func saveUnsavedChanges() async {
		if player.playbackInfo.hasUnsavedChanges || player.queueInfo.hasUnsavedChanges {
			player.playbackInfo.hasUnsavedChanges = false
			player.queueInfo.hasUnsavedChanges = false
			savePlaybackSettings()
			await saveInBackground(codablePlaybackInfo, forKey: "PlaybackInfo")
		}
		if viewState.hasUnsavedChanges {
			viewState.hasUnsavedChanges = false
			saveViewSettings()
			await saveInBackground(viewState.stack.map(\.withoutContent), forKey: "ViewStateStack")
			await saveInBackground(viewState.history.map(\.withoutContent), forKey: "ViewStateHistory")
		}
		if sortingState.hasUnsavedChanges {
			sortingState.hasUnsavedChanges = false
			saveFavoritesSortingState()
		}
	}
	
	// MARK: Menu Actions
	
	#if canImport(AppKit)
	func checkForUpdates() {
		updateCheck(showNoUpdatesAlert: true)
	}
	#endif
	
	func showChangelog() {
		#if canImport(AppKit)
		updateNotification.showChangelogWindow()
		#else
		logger.debug("Not implemented")
		#endif
	}
	
	#if canImport(AppKit)
	private func updateCheck(showNoUpdatesAlert: Bool) {
		Task {
			do {
				if try await updateNotification.checkForUpdates() {
					updateNotification.showNewVersionView()
				} else if showNoUpdatesAlert {
					let alert = NSAlert()
					alert.messageText = "No updates available"
					alert.informativeText = "You are already on the latest version"
					alert.alertStyle = .informational
					alert.addButton(withTitle: "OK")
					alert.runModal()
				}
			} catch {
				logger.error("Checking for updates failed: \(String(describing: error))")
			}
		}
	}
	#endif
	
	func downloadTrack() {
		guard hasCurrentTrack else { return }
		let track = player.queueInfo.queue[player.queueInfo.currentIndex]
		Task { [self] in
			try? await session.helpers.download.download(track: track, options: offline.downloadOptions)
		}
	}
	
	func goToAlbum() {
		guard hasCurrentTrack else { return }
		let track = player.queueInfo.queue[player.queueInfo.currentIndex]
		viewState.push(album: track.album)
	}
	
	func goToArtist() {
		guard hasCurrentTrack else { return }
		let track = player.queueInfo.queue[player.queueInfo.currentIndex]
		guard !track.artists.isEmpty else { return }
		viewState.push(artist: track.artists[0])
	}
	
	func addCurrentTrackToFavorites() {
		guard hasCurrentTrack else { return }
		let trackId = player.queueInfo.queue[player.queueInfo.currentIndex].id
		handleError.task { [self] in
			if try await favoritesState.addTrack(trackId: trackId) {
				offline.asyncSyncFavoriteTracks()
				viewState.refreshCurrentView(ifShowing: .favoriteTracks)
			}
		}
	}
	
	func removeCurrentTrackFromFavorites() {
		guard hasCurrentTrack else { return }
		let trackId = player.queueInfo.queue[player.queueInfo.currentIndex].id
		handleError.task { [self] in
			if try await favoritesState.removeTrack(trackId: trackId) {
				offline.asyncSyncFavoriteTracks()
				viewState.refreshCurrentView(ifShowing: .favoriteTracks)
			}
		}
	}
	
	func addCurrentTrackToPlaylist() {
		guard hasCurrentTrack else { return }
		let track = player.queueInfo.queue[player.queueInfo.currentIndex]
		playlistEditingValues.set(tracks: [track])
		playlistEditingValues.showAddTracksModal = true
	}
	
	func addCurrentAlbumToFavorites() {
		guard hasCurrentTrack else { return }
		let albumId = player.queueInfo.queue[player.queueInfo.currentIndex].album.id
		handleError.task { [self] in
			if try await favoritesState.addAlbum(albumId: albumId) {
				viewState.refreshCurrentView(ifShowing: .favoriteAlbums)
			}
		}
	}
	
	func removeCurrentAlbumFromFavorites() {
		guard hasCurrentTrack else { return }
		let albumId = player.queueInfo.queue[player.queueInfo.currentIndex].album.id
		handleError.task { [self] in
			if try await favoritesState.removeAlbum(albumId: albumId) {
				viewState.refreshCurrentView(ifShowing: .favoriteAlbums)
			}
		}
	}
	
	func addQueueToPlaylist() {
		let tracks = player.queueInfo.queue
		playlistEditingValues.set(tracks: tracks)
		playlistEditingValues.showAddTracksModal = true
	}
	
	func togglePlay() {
		player.togglePlay()
	}
	
	func stop() {
		player.stop()
	}
	
	func next() {
		player.next()
	}
	
	func previous() {
		player.previous()
	}
	
	func increaseVolume() {
		player.increaseVolume()
	}
	
	func decreaseVolume() {
		player.decreaseVolume()
	}
	
	func toggleMute() {
		player.toggleMute()
	}
	
	func toggleShuffle() {
		player.playbackInfo.shuffle.toggle()
	}
	
	func setRepeatState(_ repeatState: RepeatState) {
		player.playbackInfo.repeatState = repeatState
	}
	
	func togglePauseAfterCurrentTrack() {
		player.playbackInfo.pauseAfter.toggle()
	}
	
	func setAudioQuality(_ audioQuality: AudioQuality) {
		player.setAudioQuality(to: audioQuality)
		player.playbackInfo.hasUnsavedChanges = true
	}
	
	func setOfflineAudioQuality(_ audioQuality: AudioQuality) {
		offline.setAudioQuality(to: audioQuality)
		offlineAudioQuality = offline.audioQuality
	}
	
	func toggleOfflinePreferDolbyAtmos() {
		offline.setPreferDolbyAtmos(to: !offline.preferDolbyAtmos)
		offlinePreferDolbyAtmos = offline.preferDolbyAtmos
	}
	
	func togglePreferDolbyAtmos() {
		player.setPreferDolbyAtmos(to: !player.preferDolbyAtmos)
		player.playbackInfo.hasUnsavedChanges = true
	}
	
	func clearQueue() {
		player.clearQueue(leavingCurrent: true)
	}
	
	func accountInfo() {
		#if canImport(AppKit)
		guard let userId = session.userId else { return }
		Task {
			guard let user = await session.user(userId: userId) else { return }
			let controller = ResizableWindowControllerFactory.create(rootView:
				AccountInfoView(session: session)
					.environment(viewState)
					.environment(offline)
			)
			controller.window?.title = user.username
			controller.showWindow(nil)
		}
		#else
		logger.debug("Coming soon")
		#endif
	}
	
	func refreshAccessToken() {
		Task {
			do {
				try await session.refreshAccessToken()
			} catch {
				logger.error("Refresh Access Token failed. Error: \(String(describing: error))")
			}
		}
	}
	
	func logout() {
		offline.removeAll()
		closeModals()
		#if canImport(AppKit)
		closeAllSecondaryWindows()
		#endif
		player.clearQueue()
		session.logout()
		backgroundSaves = [:]
		// The library only removes its own data, so this clears the app's settings, caches and offline database
		if let domain = Bundle.main.bundleIdentifier {
			UserDefaults.standard.removePersistentDomain(forName: domain)
		}
		ViewCache.removeFile()
		viewState.clearEverything()
		loginInfo.loginKinds = []
		loginInfo.addingKind = nil
		loginInfo.showModal = true
		favoritesState.clear()
	}
	
	/// Logs in with the other kind as well, for both Hi-Res and Dolby Atmos
	func addLogin(_ kind: LoginKind) {
		loginInfo.addingKind = kind
		loginInfo.showModal = true
	}
	
	func removeAllOfflineContent() {
		Task {
			offline.removeAll()
			viewState.clearEverything()
		}
	}
}

private struct TidalSwiftCommands: Commands {
	let appModel: TidalSwiftAppModel
	@FocusedValue(\.searchFieldFocus) private var searchFieldFocus
	@AppStorage(TidalSwiftAppModel.checksForUpdatesAutomaticallyKey) private var checksForUpdatesAutomatically = true
	
	/// Only the Hi-Res login gets Max and the Low qualities, so without it they stay visible, but disabled
	@ViewBuilder
	private var audioQualityOptions: some View {
		let hasHiResLogin = appModel.loginInfo.loginKinds.contains(.pkce)
		Text("Low (96 kbps)").tag(AudioQuality.low)
			.disabled(!hasHiResLogin)
		Text("Low (320 kbps)").tag(AudioQuality.medium)
			.disabled(!hasHiResLogin)
		Text("High (Lossless)").tag(AudioQuality.high)
		Text("Max (Hi-Res Lossless)").tag(AudioQuality.max)
			.disabled(!hasHiResLogin)
	}
	
	var body: some Commands {
		#if canImport(AppKit)
		CommandGroup(after: .appInfo) {
			Button("Check for Updates") {
				appModel.checkForUpdates()
			}
			Toggle("Check for Updates Automatically", isOn: $checksForUpdatesAutomatically)
			Button("Changelog") {
				appModel.showChangelog()
			}
		}
		
		CommandGroup(replacing: .appTermination) {
			Button("Quit TidalSwift") {
				appModel.quit()
			}
			.keyboardShortcut("q", modifiers: .command)
		}
		#endif
		
		CommandMenu("Track") {
			Button("Go to Album") {
				appModel.goToAlbum()
			}
			.disabled(!appModel.hasCurrentTrack)
			
			Button("Go to Artist") {
				appModel.goToArtist()
			}
			.disabled(!appModel.hasCurrentTrack)
				
				if appModel.trackIsFavorite {
					Button("Remove from Favorites") {
						appModel.removeCurrentTrackFromFavorites()
					}
					.disabled(!appModel.hasCurrentTrack)
				} else {
					Button("Add to Favorites") {
						appModel.addCurrentTrackToFavorites()
					}
					.disabled(!appModel.hasCurrentTrack)
				}
			
			Button("Add to Playlist") {
				appModel.addCurrentTrackToPlaylist()
			}
			.disabled(!appModel.hasCurrentTrack)
				
				if appModel.albumIsFavorite {
					Button("Remove Album from Favorites") {
						appModel.removeCurrentAlbumFromFavorites()
					}
					.disabled(!appModel.hasCurrentTrack)
				} else {
					Button("Add Album to Favorites") {
						appModel.addCurrentAlbumToFavorites()
					}
					.disabled(!appModel.hasCurrentTrack)
				}
			
			Button("Add Queue to Playlist") {
				appModel.addQueueToPlaylist()
			}
			.disabled(appModel.player.queueInfo.queue.isEmpty)
		}
		
		CommandMenu("Control") {
			Button(appModel.player.playbackInfo.playing ? "Pause" : "Play") {
				appModel.togglePlay()
			}
			.keyboardShortcut(.space, modifiers: []) // Explicit empty modifiers required because of implicit CMD modifier
			.disabled(!appModel.hasCurrentTrack)
			Button("Stop") {
				appModel.stop()
			}
			.keyboardShortcut(".", modifiers: .command)
			.disabled(!appModel.hasCurrentTrack)
			Button("Next") {
				appModel.next()
			}
			.keyboardShortcut(.rightArrow, modifiers: .command)
			.disabled(!appModel.hasCurrentTrack)
			Button("Previous") {
				appModel.previous()
			}
			.keyboardShortcut(.leftArrow, modifiers: .command)
			.disabled(!appModel.hasCurrentTrack)
			
			Divider()
			
			Button("Increase Volume") {
				appModel.increaseVolume()
			}
			.keyboardShortcut(.upArrow, modifiers: .command)
			Button("Decrease Volume") {
				appModel.decreaseVolume()
			}
			.keyboardShortcut(.downArrow, modifiers: .command)
			Toggle("Mute", isOn: Binding(
				get: { appModel.player.playbackInfo.volume == 0 },
				set: { _ in appModel.toggleMute() }
			))
			
			Divider()
			
			Toggle("Shuffle", isOn: Binding(
				get: { appModel.player.playbackInfo.shuffle },
				set: { _ in appModel.toggleShuffle() }
			))
			
			Picker("Repeat", selection: Binding(
				get: { appModel.player.playbackInfo.repeatState },
				set: { appModel.setRepeatState($0) }
			)) {
				Text("Off").tag(RepeatState.off)
				Text("All").tag(RepeatState.all)
				Text("Single").tag(RepeatState.single)
			}
			
			Toggle("Pause After Current Track", isOn: Binding(
				get: { appModel.player.playbackInfo.pauseAfter },
				set: { _ in appModel.togglePauseAfterCurrentTrack() }
			))
			
			Button("Clear Queue") {
				appModel.clearQueue()
			}
			.disabled(appModel.player.queueInfo.queue.isEmpty)
			
			Divider()
			
			Menu("Audio Quality") {
				Picker("Audio Quality", selection: Binding(
					get: { appModel.player.nextAudioQuality },
					set: { appModel.setAudioQuality($0) }
				)) {
					audioQualityOptions
				}
				.pickerStyle(.inline)
				.labelsHidden()
				
				Divider()
				
				Toggle("Prefer Dolby Atmos", isOn: Binding(
					get: { appModel.player.preferDolbyAtmos },
					set: { _ in appModel.togglePreferDolbyAtmos() }
				))
			}
			
			Menu("Offline Audio Quality") {
				Picker("Offline Audio Quality", selection: Binding(
					get: { appModel.offlineAudioQuality },
					set: { appModel.setOfflineAudioQuality($0) }
				)) {
					audioQualityOptions
				}
				.pickerStyle(.inline)
				.labelsHidden()
				
				Divider()
				
				Toggle("Prefer Dolby Atmos", isOn: Binding(
					get: { appModel.offlinePreferDolbyAtmos },
					set: { _ in appModel.toggleOfflinePreferDolbyAtmos() }
				))
			}
		}
		
		CommandMenu("Account") {
			Button("Account Info") {
				appModel.accountInfo()
			}
			Button("Refresh Access Token") {
				appModel.refreshAccessToken()
			}
			// Only one login exists, so the other one can be added
			if appModel.loginInfo.loginKinds.count == 1, let kind = appModel.loginInfo.loginKinds.first {
				Button("Add \(kind.other.name) Login…") {
					appModel.addLogin(kind.other)
				}
			}
			Button("Logout…") {
				appModel.confirmsLogout = true
			}
			Button("Remove All Offline Content…") {
				appModel.confirmsOfflineRemoval = true
			}
		}
		
		#if canImport(AppKit)
		CommandGroup(after: .windowArrangement) {
			Divider()
			Button("Lyrics") {
				appModel.showLyricsWindow()
			}
			.keyboardShortcut("l", modifiers: .command)
			Button("Queue") {
				appModel.showQueueWindow()
			}
			.keyboardShortcut("p", modifiers: .command)
			Button("Playback History") {
				appModel.showPlaybackHistoryWindow()
			}
			.keyboardShortcut("k", modifiers: .command)
			Button("View History") {
				appModel.showViewHistoryWindow()
			}
			.keyboardShortcut("u", modifiers: .command)
		}
		#endif
		
		CommandGroup(after: .textEditing) {
			Button("Find") {
				searchFieldFocus?.wrappedValue = true
			}
			.keyboardShortcut("f", modifiers: .command)
			.disabled(searchFieldFocus == nil)
		}
		
		CommandGroup(after: .newItem) {
			Button("Download Track") {
				appModel.downloadTrack()
			}
			.disabled(!appModel.hasCurrentTrack)
		}
	}
}
