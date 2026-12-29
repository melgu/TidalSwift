//
//  Offline.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 12.12.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib
import OSLog

private let logger = Logger(category: "Offline")

private func displayError(title: String, content: String) {
	logger.error("\(title). \(content)")
}

// MARK: - Offline

/// Views observe the DB and the downloaded tracks through it
@Observable
public final class Offline {
	@ObservationIgnored private unowned let session: Session
	@ObservationIgnored private let downloadStatus: DownloadStatus
	@ObservationIgnored private let mainPath = "TidalSwift Offline Library"
	/// Separate from the tracks, so the track sync doesn't treat video files as leftover tracks and delete them. Files are named "<video ID>.mp4".
	private var videosPath: String { "\(mainPath)/Videos" }
	
	@ObservationIgnored @AppStorage("SaveFavoritesOffline") public var saveFavoritesOffline = false
	@ObservationIgnored @AppStorage("offlinePreferDolbyAtmos") public private(set) var preferDolbyAtmos = false
	@ObservationIgnored @AppStorage("offlineAudioQuality") public private(set) var audioQuality = AudioQuality.high
	
	/// Downloads use the offline settings and go to the Downloads folder, the only one the sandbox allows writing to
	public var downloadOptions: DownloadOptions {
		DownloadOptions(audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos, destination: .downloadsDirectory)
	}
	
	@ObservationIgnored private let db = OfflineDB()
	
	/// Set by the app model. The syncs run on their own, so they have no window to show errors in.
	@ObservationIgnored var handleError = EnvironmentValues().handleError
	@ObservationIgnored private var failureLog: OfflineFailureLog
	
	public init(session: Session, downloadStatus: DownloadStatus) {
		self.session = session
		self.downloadStatus = downloadStatus
		failureLog = OfflineFailureLog(known: Set(db.tracks.map(OfflineFailure.init) + db.allVideos.map(OfflineFailure.init)))
		
		// Older versions stored the audio quality in the library's config
		if UserDefaults.standard.string(forKey: "offlineAudioQuality") == nil,
		   let configInformation = UserDefaults.standard.dictionary(forKey: "Config Information") as? [String: String],
		   let audioQualityString = configInformation["offlineAudioQuality"],
		   let audioQuality = AudioQuality(rawValue: audioQualityString) {
			self.audioQuality = audioQuality
		}
		
		// Create main folder if it doesn't exist
		do {
			var path = try FileManager.default.url(for: .musicDirectory,
												   in: .userDomainMask,
												   appropriateFor: nil,
												   create: false)
			path.appendPathComponent(mainPath)
			if !FileManager.default.fileExists(atPath: path.relativePath) {
				logger.debug("Library Folder doesn't exist. Redownloading all Songs.")
				try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
			}
		} catch {
			displayError(title: "Offline: Error while creating Offline management class", content: "Error: \(error)")
		}
		
		Task { asyncSync() }
	}
	
	public func stream(for track: Track) async -> AudioStream? {
		if !db.tracks.contains(track) {
			return nil
		}
		guard let files = localFilesByTrackId()?[track.id], !files.isEmpty else {
			return nil
		}
		// An older variant can be left over, e.g. when removing it after a download failed
		let wantedVariant = OfflineTrackVariant(wantedFor: track, audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos)
		let url = files.first(where: { OfflineTrackVariant(of: $0, track: track) == wantedVariant }) ?? files[0]
		return AudioStream(url: url, pathExtension: url.pathExtension, isDolbyAtmos: OfflineTrackVariant(of: url, track: track) == .dolbyAtmos)
	}
	
	/// Changing it replaces offline files in other qualities on the next sync
	public func setAudioQuality(to audioQuality: AudioQuality) {
		guard audioQuality != self.audioQuality else { return }
		self.audioQuality = audioQuality
		failureLog.forget()
		asyncSync()
	}
	
	/// Changing it replaces offline files of tracks with Dolby Atmos on the next sync
	public func setPreferDolbyAtmos(to preferDolbyAtmos: Bool) {
		guard preferDolbyAtmos != self.preferDolbyAtmos else { return }
		self.preferDolbyAtmos = preferDolbyAtmos
		failureLog.forget()
		asyncSync()
	}
	
	// The following always show the goal state (planned), i.e., after all downloads have finished
	public func numberOfOfflineTracks() async -> Int {
		db.tracks.count
	}
	public func allOfflineTracks() -> Set<Track> {
		db.tracks
	}
	
	public func numberOfOfflineAlbums() async -> Int {
		db.albums.count
	}
	public func allOfflineAlbums() -> [Album] {
		db.albums
	}
	
	public func numberOfOfflinePlaylists() async -> Int {
		db.playlists.count
	}
	public func allOfflinePlaylists() -> [Playlist] {
		db.playlists
	}
	
	public func isTrackMarkedForOffline(track: Track) async -> Bool {
		db.tracks.contains(track)
	}
	
	// Actual state
	
	/// Files on disk by track ID
	private func localFilesByTrackId() -> [Int: [URL]]? {
		do {
			guard let path = buildPath(parentFolder: nil, name: mainPath, pathExtension: nil) else {
				displayError(title: "Offline: Error loading Track IDs on Disk", content: "Error while building path to: \(mainPath)")
				return nil
			}
			let directoryContents = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil, options: [])
			return OfflineTrackSyncPlan.filesByTrackId(directoryContents)
		} catch {
			displayError(title: "Offline: Couldn't load Track IDs from Disk", content: error.localizedDescription)
			return nil
		}
	}
	
	/// IDs of the tracks with a file on disk. Kept up to date by the sync, so views showing it update with every download.
	private var downloadedTrackIds: Set<Int> = []
	
	/// Video files on disk by video ID
	private func localVideoFilesByVideoId() -> [Int: URL]? {
		// Not passing the whole path as the name, as that turns its slashes into colons
		guard let path = buildPath(parentFolder: mainPath, name: "Videos", pathExtension: nil) else {
			displayError(title: "Offline: Error loading Video IDs on Disk", content: "Error while building path to: \(videosPath)")
			return nil
		}
		// Only created by the first video download
		guard FileManager.default.fileExists(atPath: path.path) else {
			return [:]
		}
		do {
			let directoryContents = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil, options: [])
			return OfflineVideoSyncPlan.filesByVideoId(directoryContents)
		} catch {
			displayError(title: "Offline: Couldn't load Video IDs from Disk", content: error.localizedDescription)
			return nil
		}
	}
	
	/// Whether the track is downloaded already
	public func isTrackOffline(track: Track) -> Bool {
		downloadedTrackIds.contains(track.id)
	}
	
	// MARK: - Sync
	
	private enum CurrentDownload {
		case track(id: Int)
		case video(id: Int)
	}
	@ObservationIgnored private var currentDownload: CurrentDownload?
	
	private var isCurrentDownloadNeeded: Bool {
		switch currentDownload {
		case .track(let id):
			db.tracks.contains { $0.id == id }
		case .video(let id):
			db.allVideos.contains { $0.id == id }
		case nil:
			true
		}
	}
	
	@ObservationIgnored private lazy var syncScheduler = SyncScheduler { [weak self] in
		await self?.sync()
	}
	
	/// Doesn't finish the current download if the change made it unnecessary
	private func asyncSync() {
		syncScheduler.request(cancelling: !isCurrentDownloadNeeded)
	}
	
	private func report(_ failures: [OfflineFailure], isFinished: Bool = true) {
		if let error = failureLog.error(for: failures, isFinished: isFinished) {
			handleError(error)
		}
	}
	
	private func sync() async {
		let task = downloadStatus.startTask(title: "Offline Sync")
		defer {
			currentDownload = nil
			downloadStatus.finishTask(task)
		}
		
		// Can change during the sync, but the files have to be named after what was downloaded
		let audioQuality = audioQuality
		let preferDolbyAtmos = preferDolbyAtmos
		
		logger.debug("--- Starting Sync ---")
		
		// Load Local Track IDs
		let dbTracks = Array(db.tracks)
		guard let localFiles = localFilesByTrackId() else {
			displayError(title: "Offline: Sync Error", content: "Couldn't load Tracks from Disk")
			report([.library], isFinished: false)
			return
		}
		// Only told once the sync is finished, as a stopped one is followed by another, which tries again
		var failures: [OfflineFailure] = []
		// The files can have changed outside of the app
		downloadedTrackIds = Set(localFiles.keys)
		logger.debug("DB IDs: \(dbTracks.map { $0.id })")
		logger.debug("Track IDs: \(Array(localFiles.keys))")
		
		// Diff
		let plan = OfflineTrackSyncPlan(tracks: dbTracks, files: localFiles, audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos)
		
		// Do
		if !plan.toRemove.isEmpty {
			for trackId in plan.toRemove {
				logger.debug("Removing \(trackId)")
				do {
					guard let files = localFiles[trackId], !files.isEmpty else {
						displayError(title: "Offline: Error while removing offline track", content: "File to remove doesn't exist: \(mainPath)/\(trackId)")
						continue
					}
					for file in files {
						try FileManager.default.removeItem(at: file)
					}
					downloadedTrackIds.remove(trackId)
					logger.debug("Removed \(trackId)")
				} catch {
					displayError(title: "Offline: Error while removing offline track", content: "Error: \(error)")
					failures.append(.removal(fileName: String(trackId)))
				}
			}
		}
		
		for file in plan.leftoverFiles {
			logger.debug("Removing leftover file \(file.lastPathComponent)")
			do {
				try FileManager.default.removeItem(at: file)
			} catch {
				displayError(title: "Offline: Error while removing old offline file", content: "Error: \(error)")
				failures.append(.removal(fileName: file.lastPathComponent))
			}
		}
		
		for (index, track) in plan.toDownload.enumerated() {
			currentDownload = .track(id: track.id)
			task.track = DownloadTask.Step(title: track.title, index: index + 1, count: plan.toDownload.count)
			logger.debug("Downloading \(track.title)")
			let existingFiles = localFiles[track.id] ?? []
			let loadedStream = await track.audioStream(session: session, audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos)
			guard !syncScheduler.isOutdated else {
				logger.debug("--- Stopped Sync, as something changed ---")
				return
			}
			guard let stream = loadedStream else {
				if !existingFiles.isEmpty {
					logger.debug("Keeping existing file of \(track.title), as no Audio URL is available")
					continue
				}
				displayError(title: "Offline: Error while loading offline track", content: "Couldn't get Audio URL for \(track.title)")
				failures.append(OfflineFailure(track))
				continue
			}
			// The Atmos stream can be unavailable, in which case the existing file can be what we'd download again
			let streamVariant = stream.isDolbyAtmos ? OfflineTrackVariant.dolbyAtmos : .stereo(audioQuality)
			if existingFiles.contains(where: { OfflineTrackVariant(of: $0, track: track) == streamVariant }) {
				logger.debug("Keeping existing file of \(track.title)")
				continue
			}
			let pathExtension = stream.pathExtension
			let name = OfflineTrackVariant.fileName(trackId: track.id, isDolbyAtmos: stream.isDolbyAtmos, audioQuality: audioQuality)
			guard let path = buildPath(parentFolder: mainPath, name: name, pathExtension: pathExtension) else {
				displayError(title: "Offline: Error while loading offline track", content: "Error while building path to: \(mainPath)/\(name).\(pathExtension)")
				failures.append(OfflineFailure(track))
				continue
			}
			do {
				// DASH streams have to be joined from their segments
				try await stream.download(to: path)
			} catch {
				if Task.isCancelled {
					logger.debug("--- Stopped Sync, as \(track.title) isn't needed anymore ---")
					return
				}
				displayError(title: "Offline: Error while loading offline track", content: "Network error: \(error)")
				failures.append(OfflineFailure(track))
				continue
			}
			for file in existingFiles where file.standardizedFileURL != path.standardizedFileURL {
				do {
					try FileManager.default.removeItem(at: file)
				} catch {
					displayError(title: "Offline: Error while removing old offline file", content: "Error: \(error)")
					failures.append(.removal(fileName: file.lastPathComponent))
				}
			}
			logger.debug("Finished Download of \(track.title)")
			downloadedTrackIds.insert(track.id)
			guard !syncScheduler.isOutdated else {
				logger.debug("--- Stopped Sync, as something changed ---")
				return
			}
		}
		currentDownload = nil
		task.track = nil
		
		failures += await syncVideos(task: task)
		guard !syncScheduler.isOutdated else {
			logger.debug("--- Stopped Sync, as something changed ---")
			return
		}
		report(failures)
		logger.debug("--- Finished Sync ---")
	}
	
	/// Returns what failed
	private func syncVideos(task: DownloadTask) async -> [OfflineFailure] {
		guard let localFiles = localVideoFilesByVideoId() else {
			return [.library]
		}
		var failures: [OfflineFailure] = []
		let plan = OfflineVideoSyncPlan(videos: db.allVideos, files: localFiles)
		
		for file in plan.toRemove {
			logger.debug("Removing video \(file.lastPathComponent)")
			do {
				try FileManager.default.removeItem(at: file)
			} catch {
				displayError(title: "Offline: Error while removing offline video", content: "Error: \(error)")
				failures.append(.removal(fileName: file.lastPathComponent))
			}
		}
		
		for (index, video) in plan.toDownload.enumerated() {
			guard !syncScheduler.isOutdated else {
				break
			}
			currentDownload = .video(id: video.id)
			task.video = DownloadTask.Step(title: video.title, index: index + 1, count: plan.toDownload.count)
			task.progress = nil
			logger.debug("Downloading video \(video.title)")
			let loadedUrl = await video.videoUrl(session: session)
			guard !syncScheduler.isOutdated else {
				break
			}
			guard let url = loadedUrl else {
				displayError(title: "Offline: Error while loading offline video", content: "Couldn't get Video URL for \(video.title)")
				failures.append(OfflineFailure(video))
				continue
			}
			guard let path = buildPath(parentFolder: videosPath, name: String(video.id), pathExtension: "mp4") else {
				displayError(title: "Offline: Error while loading offline video", content: "Error while building path to: \(videosPath)/\(video.id).mp4")
				failures.append(OfflineFailure(video))
				continue
			}
			do {
				try await HLSDownloader.download(url, to: path, tags: nil) { progress in
					task.progress = progress
				}
			} catch {
				if Task.isCancelled {
					break
				}
				displayError(title: "Offline: Error while loading offline video", content: "Error: \(error)")
				failures.append(OfflineFailure(video))
				continue
			}
			logger.debug("Finished Download of video \(video.title)")
		}
		task.video = nil
		task.progress = nil
		return failures
	}
	
	// MARK: - All
	
	public func removeAll() {
		Task {
			let (tracks, albums, playlists) = (db.tracks.count, db.albums.count, db.playlists.count)
			logger.debug("Removing all \(tracks) tracks in \(albums) albums & \(playlists) playlists")
		}
		
		syncFavoriteTracksTask?.cancel()
		syncPlaylistsTask?.cancel()
		playlistsToSync = []
		
		saveFavoritesOffline = false
		Task {
			db.clear()
			asyncSync()
		}
	}
	
	// MARK: - Favorite Tracks
	
	private var favTracksSyncRunning = false
	private var favTracksSyncAgain = false
	private var favTracksSyncReportsErrors = false
	
	private func syncFavoriteTracks() async {
		// Preparations (e.g. setting favTracksSyncRunning) happen in asyncSyncFavoriteTracks func beforehand
		
		// Prepare
		var tracks: [Track] = []
		if saveFavoritesOffline {
			if let favTracks = await session.favorites?.tracks() {
				tracks = favTracks.map { $0.item }
			} else {
				displayError(title: "Offline: Error while synchronizing Favorite Tracks", content: "")
				if favTracksSyncReportsErrors {
					handleError(ActionError.loadingFavoriteTracksForOffline)
				}
				favTracksSyncReportsErrors = false
				favTracksSyncAgain = false
				favTracksSyncRunning = false
				return
			}
		}
		
		// Do
		// Turned off while loading, e.g. by removing everything
		if !saveFavoritesOffline {
			tracks = []
		}
		db.setFavoriteTracks(to: tracks)
		logger.debug("Favorite Tracks synchronized")
		
		// Outro
		if favTracksSyncAgain {
			favTracksSyncAgain = false
			await syncFavoriteTracks()
		} else {
			favTracksSyncRunning = false
			favTracksSyncReportsErrors = false
			asyncSync()
		}
	}
	
	private var syncFavoriteTracksTask: Task<Void, Never>?
	
	private func _asyncSyncFavoriteTracks() {
		if favTracksSyncRunning {
			favTracksSyncAgain = true // If Sync is requested while running, do another one afterwards
			return
		}
		favTracksSyncRunning = true
		
		syncFavoriteTracksTask = Task { await syncFavoriteTracks() }
	}
	
	/// - Parameter reportsErrors: For when the user turned it on or off, unlike the syncs that keep it up to date
	@MainActor
	public func asyncSyncFavoriteTracks(reportsErrors: Bool = false) {
		if reportsErrors {
			favTracksSyncReportsErrors = true
		}
		Task { _asyncSyncFavoriteTracks() }
	}
	
	// MARK: - Album
	
	public func isAlbumOffline(album: Album) -> Bool {
		db.albums.contains(album)
	}
	
	public func getTracks(for album: Album) -> [Track]? {
		db.albumTracks[album]
	}
	
	// Probably no need to do async, as it's only a single quick call to the Tidal API
	public func add(album: Album) async throws {
		if db.albums.contains(album) {
			logger.error("Album \(album.title) is offline already. This suggests a bug.")
			return
		}
		let tracks = try await session.albumTracks(albumId: album.id).orThrow(.addingToOffline(title: album.title))
		// Added again while loading
		guard !db.albums.contains(album) else {
			return
		}
		db.add(album)
		db.setTracks(for: album, to: tracks)
		asyncSync()
	}
	
	public func remove(album: Album) async {
		db.remove(album)
		db.setTracks(for: album, to: nil)
		asyncSync()
	}
	
	// MARK: - Playlist
	
	private var playlistsToSync: [Playlist] = []
	private var playlistSyncRunning = false
	
	public func isPlaylistOffline(playlist: Playlist) -> Bool {
		db.playlists.contains(playlist)
	}
	
	public func getItems(for playlist: Playlist) -> [PlaylistItem]? {
		db.playlistItems[playlist]
	}
	
	public func getTracks(for playlist: Playlist) -> [Track]? {
		getItems(for: playlist)?.compactMap(\.track)
	}
	
	private func syncPlaylists() async {
		// Preparations (e.g. setting playlistSyncRunning) happen in syncPlaylist func beforehand
		
		logger.debug("--- Sync Playlist ---")
		
		// Prepare
		if playlistsToSync.isEmpty {
			logger.debug("No more Playlists to sync.")
			logger.debug("--- Sync Playlists finished ---")
			playlistSyncRunning = false
			return
		}
		let playlist = playlistsToSync[0]
		playlistsToSync.remove(at: 0)
		
		logger.debug("Sync Playlist: \(playlist.title)")
		
		if db.playlists.contains(playlist) {
			if let items = await session.playlistItems(playlistId: playlist.id) {
				logger.debug("Playlist items: \(items.map(\.mediaId))")
				// Removed while loading, e.g. by removing everything
				if db.playlists.contains(playlist) {
					db.setItems(for: playlist, to: items)
				}
			} else {
				// Keep the stored items and carry on with the other playlists
				displayError(title: "Offline: Error while synchronizing Playlist Items", content: "Couldn't load playlist items from Tidal API.")
			}
		} else {
			logger.debug("Playlist isn't marked to be offline, so deleting offline items, if there are any")
			db.setItems(for: playlist, to: nil)
		}
		
		// Outro
		if !playlistsToSync.isEmpty {
			logger.debug("Another Playlist to Sync")
			await syncPlaylists()
		} else {
			playlistSyncRunning = false
			logger.debug("--- Sync Playlists finished ---")
			asyncSync()
		}
	}
	
	private var syncPlaylistsTask: Task<Void, Never>?
	
	public func syncPlaylist(_ playlist: Playlist) {
		if !playlistsToSync.contains(playlist) {
			playlistsToSync.append(playlist)
		}
		if !playlistSyncRunning {
			playlistSyncRunning = true
			syncPlaylistsTask = Task { await syncPlaylists() }
		}
	}
	
	/// Shows it as offline right away, and takes that back if its items can't be loaded
	public func add(playlist: Playlist) async throws {
		guard !db.playlists.contains(playlist) else {
			return
		}
		db.add(playlist)
		guard let items = await session.playlistItems(playlistId: playlist.id) else {
			db.remove(playlist)
			throw ActionError.addingToOffline(title: playlist.title)
		}
		// Removed while loading
		guard db.playlists.contains(playlist) else {
			return
		}
		db.setItems(for: playlist, to: items)
		asyncSync()
	}
	
	public func remove(playlist: Playlist) async {
		db.remove(playlist)
		db.setItems(for: playlist, to: nil)
		asyncSync()
	}
	
	// MARK: - Video
	
	/// In the order they were added, then the ones of offline playlists
	public func allOfflineVideos() -> [Video] {
		db.allVideos
	}
	
	/// Also true for the videos of offline playlists
	public func isVideoOffline(video: Video) -> Bool {
		db.allVideos.contains(video)
	}
	
	/// Whether the video was made available offline on its own, so removing it is possible
	public func isVideoOfflineOnItsOwn(video: Video) -> Bool {
		db.videos.contains(video)
	}
	
	/// The downloaded file, once the video is offline and downloaded
	public func url(for video: Video) -> URL? {
		guard db.allVideos.contains(video) else {
			return nil
		}
		return localVideoFilesByVideoId()?[video.id]
	}
	
	/// The offline file if there is one, otherwise the stream
	public func playbackUrl(for video: Video) async -> URL? {
		if let url = url(for: video) {
			return url
		}
		return await video.videoUrl(session: session)
	}
	
	public func add(video: Video) {
		guard !db.videos.contains(video) else { return }
		db.add(video)
		asyncSync()
	}
	
	public func remove(video: Video) {
		db.remove(video)
		asyncSync()
	}
	
	// Useful at startup to check for changes in all Offline Playlists
	public func syncAllOfflinePlaylistsAndFavoriteTracks() async {
		for playlist in db.playlists {
			syncPlaylist(playlist)
		}
		_asyncSyncFavoriteTracks()
	}
	
	private func buildPath(parentFolder: String?, name: String, pathExtension: String?) -> URL? {
		var path: URL
		do {
			path = try FileManager.default.url(for: .musicDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
		} catch {
			displayError(title: "Path Building Error", content: "File Error: \(error)")
			return nil
		}
		if let parentFolder {
			path.appendPathComponent(parentFolder)
		}
		path.appendPathComponent(name.replacingOccurrences(of: "/", with: ":"))
		if let pathExtension {
			path.appendPathExtension(pathExtension)
		}
		return path
	}
}

nonisolated private extension OfflineFailure {
	init(_ track: Track) {
		self = .track(id: track.id, title: track.title)
	}
	
	init(_ video: Video) {
		self = .video(id: video.id, title: video.title)
	}
}
