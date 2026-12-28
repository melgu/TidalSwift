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

// MARK: DB

/// Observable, so views showing whether something is offline update when it changes
@Observable
public final class OfflineDB {
	/// All tracks needed offline. Derived from the favorites, albums and playlists instead of stored,
	/// so a track is kept exactly as long as one of them still contains it.
	private(set) var tracks: Set<Track> = []
	
	private func updateTracks() {
		let albumTracks = albums.flatMap { self.albumTracks[$0] ?? [] }
		let playlistTracks = playlists.flatMap { (self.playlistItems[$0] ?? []).compactMap(\.track) }
		tracks = Set((favoriteTracks + albumTracks + playlistTracks).filter(\.isPlayable))
	}
	
	/// All videos needed offline: the ones added on their own, then the ones of offline playlists
	var allVideos: [Video] {
		var seen = Set<Int>()
		let playlistVideos = playlists.flatMap { (playlistItems[$0] ?? []).compactMap(\.video) }
		return (videos + playlistVideos).filter { seen.insert($0.id).inserted }
	}
	
	private(set) var favoriteTracks: [Track] = [] { // Used for Favorites
		didSet {
			updateTracks()
			save()
		}
	}
	fileprivate func setFavoriteTracks(to tracks: [Track]) {
		favoriteTracks = tracks
	}
	
	fileprivate var albums: [Album] = [] {
		didSet {
			updateTracks()
			save()
		}
	}
	fileprivate func add(_ album: Album) {
		albums.append(album)
	}
	fileprivate func remove(_ album: Album) {
		albums.removeAll(where: { $0 == album })
	}
	
	fileprivate var albumTracks: [Album: [Track]] = [:] {
		didSet {
			updateTracks()
			save()
		}
	}
	fileprivate func setTracks(for album: Album, to tracks: [Track]?) {
		albumTracks[album] = tracks
	}
	
	fileprivate var playlists: [Playlist] = [] {
		didSet {
			updateTracks()
			save()
		}
	}
	fileprivate func add(_ playlist: Playlist) {
		playlists.append(playlist)
	}
	fileprivate func remove(_ playlist: Playlist) {
		playlists.removeAll(where: { $0 == playlist })
	}
	
	fileprivate var playlistItems: [Playlist: [PlaylistItem]] = [:] {
		didSet {
			updateTracks()
			save()
		}
	}
	fileprivate func setItems(for playlist: Playlist, to items: [PlaylistItem]?) {
		playlistItems[playlist] = items
	}
	
	/// Added on their own, not as part of a playlist
	fileprivate var videos: [Video] = [] {
		didSet {
			save()
		}
	}
	fileprivate func add(_ video: Video) {
		videos.append(video)
	}
	fileprivate func remove(_ video: Video) {
		videos.removeAll(where: { $0 == video })
	}
	
	init() {
		// Counters used before tracks were derived, which could drift and keep files forever
		UserDefaults.standard.removeObject(forKey: "OfflineDB:Tracks")
		
		if let data = UserDefaults.standard.data(forKey: "OfflineDB:FavoriteTracks") {
			if let temp = try? JSONDecoder().decode([Track].self, from: data) {
				self.favoriteTracks = temp
			} else {
				self.favoriteTracks = []
			}
		}
		if let data = UserDefaults.standard.data(forKey: "OfflineDB:Albums") {
			if let temp = try? JSONDecoder().decode([Album].self, from: data) {
				self.albums = temp
			} else {
				self.albums = []
			}
		}
		if let data = UserDefaults.standard.data(forKey: "OfflineDB:AlbumTracks") {
			if let temp = try? JSONDecoder().decode([Album: [Track]].self, from: data) {
				self.albumTracks = temp
			} else {
				self.albumTracks = [:]
			}
		}
		if let data = UserDefaults.standard.data(forKey: "OfflineDB:Playlists") {
			if let temp = try? JSONDecoder().decode([Playlist].self, from: data) {
				self.playlists = temp
			} else {
				self.playlists = []
			}
		}
		if let data = UserDefaults.standard.data(forKey: "OfflineDB:PlaylistItems") {
			if let temp = try? JSONDecoder().decode([Playlist: [PlaylistItem]].self, from: data) {
				self.playlistItems = temp
			} else {
				self.playlistItems = [:]
			}
		} else if let data = UserDefaults.standard.data(forKey: "OfflineDB:PlaylistTracks"), let temp = try? JSONDecoder().decode([Playlist: [Track]].self, from: data) {
			// Stored before playlists kept their videos. The next sync replaces the tracks Tidal had in place of the videos.
			self.playlistItems = temp.mapValues { $0.map(PlaylistItem.track) }
		}
		UserDefaults.standard.removeObject(forKey: "OfflineDB:PlaylistTracks")
		if let data = UserDefaults.standard.data(forKey: "OfflineDB:Videos") {
			if let temp = try? JSONDecoder().decode([Video].self, from: data) {
				self.videos = temp
			} else {
				self.videos = []
			}
		}
		
		// Removals used to leave these behind
		let albums = self.albums
		let playlists = self.playlists
		self.albumTracks = self.albumTracks.filter { albums.contains($0.key) }
		self.playlistItems = self.playlistItems.filter { playlists.contains($0.key) }
		
		updateTracks()
		didLoad = true
		save()
	}
	
	fileprivate func clear() {
		favoriteTracks = []
		albums = []
		albumTracks = [:]
		playlists = []
		playlistItems = [:]
		videos = []
	}
	
	/// With `@Observable`, setting a property in `init` calls its `didSet` as well.
	/// Saving there would replace everything that isn't loaded yet with nothing, and the next sync would delete its files.
	@ObservationIgnored private var didLoad = false
	
	private func save() {
		guard didLoad else { return }
		
		let favoriteTracksData = try? JSONEncoder().encode(favoriteTracks)
		UserDefaults.standard.set(favoriteTracksData, forKey: "OfflineDB:FavoriteTracks")
		
		let albumsData = try? JSONEncoder().encode(albums)
		UserDefaults.standard.set(albumsData, forKey: "OfflineDB:Albums")
		
		let albumTracksData = try? JSONEncoder().encode(albumTracks)
		UserDefaults.standard.set(albumTracksData, forKey: "OfflineDB:AlbumTracks")
		
		let playlistsData = try? JSONEncoder().encode(playlists)
		UserDefaults.standard.set(playlistsData, forKey: "OfflineDB:Playlists")
		
		let playlistItemsData = try? JSONEncoder().encode(playlistItems)
		UserDefaults.standard.set(playlistItemsData, forKey: "OfflineDB:PlaylistItems")
		
		let videosData = try? JSONEncoder().encode(videos)
		UserDefaults.standard.set(videosData, forKey: "OfflineDB:Videos")
	}
}

// MARK: - Offline

/// Observable only to be injected into the environment, views observe the DB
@Observable
public final class Offline {
	@ObservationIgnored private unowned let session: Session
	@ObservationIgnored private let downloadStatus: DownloadStatus
	@ObservationIgnored private let mainPath = "TidalSwift Offline Library"
	/// Separate from the tracks, so the track sync doesn't treat video files as leftover tracks and delete them. Files are named "<video ID>.mp4".
	private var videosPath: String { "\(mainPath)/Videos" }
	@ObservationIgnored @MainActor
	public var uiRefreshFunc: () -> Void = {}
	
	@ObservationIgnored @AppStorage("SaveFavoritesOffline") public var saveFavoritesOffline = false
	@ObservationIgnored @AppStorage("offlinePreferDolbyAtmos") public private(set) var preferDolbyAtmos = false
	@ObservationIgnored @AppStorage("offlineAudioQuality") public private(set) var audioQuality = AudioQuality.high
	
	/// Downloads use the offline settings and go to the Downloads folder, the only one the sandbox allows writing to
	public var downloadOptions: DownloadOptions {
		DownloadOptions(audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos, destination: .downloadsDirectory)
	}
	
	/// Dolby Atmos files are named "<track ID>.atmos.m4a", stereo files "<track ID>.<audio quality>.<extension>"
	private let dolbyAtmosFileMarker = "atmos"
	
	/// What a file on disk holds. The quality is nil for m4a files stored before it was part of the name.
	private enum FileVariant: Equatable {
		case dolbyAtmos
		case stereo(AudioQuality?)
	}
	
	@ObservationIgnored private let db = OfflineDB()
	
	public init(session: Session, downloadStatus: DownloadStatus) {
		self.session = session
		self.downloadStatus = downloadStatus
		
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
		
		Task { await asyncSync() }
	}
	
	public func stream(for track: Track) async -> AudioStream? {
		if await !db.tracks.contains(track) {
			return nil
		}
		guard let files = localFilesByTrackId()?[track.id], !files.isEmpty else {
			return nil
		}
		// An older variant can be left over, e.g. when removing it after a download failed
		let wantedVariant = wantedVariant(of: track)
		let url = files.first(where: { variant(of: $0, track: track) == wantedVariant }) ?? files[0]
		return AudioStream(url: url, pathExtension: url.pathExtension, isDolbyAtmos: variant(of: url, track: track) == .dolbyAtmos)
	}
	
	/// Changing it replaces offline files in other qualities on the next sync
	public func setAudioQuality(to audioQuality: AudioQuality) {
		guard audioQuality != self.audioQuality else { return }
		self.audioQuality = audioQuality
		asyncSync()
	}
	
	/// Changing it replaces offline files of tracks with Dolby Atmos on the next sync
	public func setPreferDolbyAtmos(to preferDolbyAtmos: Bool) {
		guard preferDolbyAtmos != self.preferDolbyAtmos else { return }
		self.preferDolbyAtmos = preferDolbyAtmos
		asyncSync()
	}
	
	/// Same choice as streaming, so offline playback sounds the same
	private func wantedVariant(of track: Track) -> FileVariant {
		if track.hasDolbyAtmos && (preferDolbyAtmos || !track.hasStereo) {
			return .dolbyAtmos
		}
		return .stereo(audioQuality)
	}
	
	private func variant(of url: URL, track: Track) -> FileVariant {
		let marker = url.deletingPathExtension().pathExtension
		// Atmos-only tracks were stored without the marker before, but can't be anything else
		if marker == dolbyAtmosFileMarker || (track.hasDolbyAtmos && !track.hasStereo) {
			return .dolbyAtmos
		}
		if let audioQuality = AudioQuality(rawValue: marker.uppercased()) {
			return .stereo(audioQuality)
		}
		// Only lossless comes as FLAC
		return .stereo(url.pathExtension == "flac" ? .high : nil)
	}
	
	private func variant(of stream: AudioStream) -> FileVariant {
		stream.isDolbyAtmos ? .dolbyAtmos : .stereo(audioQuality)
	}
	
	// The following always show the goal state (planned), i.e., after all downloads have finished
	public func numberOfOfflineTracks() async -> Int {
		await db.tracks.count
	}
	public func allOfflineTracks() async -> [Track] {
		await Array(db.tracks)
	}
	
	public func numberOfOfflineAlbums() async -> Int {
		await db.albums.count
	}
	public func allOfflineAlbums() async -> [Album] {
		await db.albums
	}
	
	public func numberOfOfflinePlaylists() async -> Int {
		await db.playlists.count
	}
	public func allOfflinePlaylists() async -> [Playlist] {
		await db.playlists
	}
	
	public func isTrackMarkedForOffline(track: Track) async -> Bool {
		await db.tracks.contains(track)
	}
	
	// Actual state
	
	/// Files on disk by track ID, whatever their extension, so files stay usable after the offline quality changes
	private func localFilesByTrackId() -> [Int: [URL]]? {
		do {
			guard let path = buildPath(parentFolder: nil, name: mainPath, pathExtension: nil) else {
				displayError(title: "Offline: Error loading Track IDs on Disk", content: "Error while building path to: \(mainPath)")
				return nil
			}
			let directoryContents = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil, options: [])
			var files: [Int: [URL]] = [:]
			for url in directoryContents {
				if let idString = url.lastPathComponent.split(separator: ".").first, let id = Int(idString) {
					files[id, default: []].append(url)
				}
			}
			return files
		} catch {
			displayError(title: "Offline: Couldn't load Track IDs from Disk", content: error.localizedDescription)
			return nil
		}
	}
	
	private func loadOfflineTrackIds() -> [Int]? {
		localFilesByTrackId().map { Array($0.keys) }
	}
	
	private var offlineTrackIdsCache: [Int]?
	private var offlineTrackIdsCacheIntact = false
	private func invalidateOfflineTrackIdsCache() {
		offlineTrackIdsCacheIntact = false
	}
	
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
			var files: [Int: URL] = [:]
			for url in directoryContents where url.pathExtension == "mp4" {
				if let id = Int(url.deletingPathExtension().lastPathComponent) {
					files[id] = url
				}
			}
			return files
		} catch {
			displayError(title: "Offline: Couldn't load Video IDs from Disk", content: error.localizedDescription)
			return nil
		}
	}
	
	public func offlineTrackIds() -> [Int]? {
		if !offlineTrackIdsCacheIntact {
			offlineTrackIdsCache = loadOfflineTrackIds()
			offlineTrackIdsCacheIntact = true
		}
		let ids = offlineTrackIdsCache
		return ids
	}
	
	public func isTrackOffline(track: Track) -> Bool {
		offlineTrackIds()?.contains(track.id) ?? false
	}
	
	// MARK: - Sync
	
	private var syncRunning = false
	private var syncAgain = false
	
	private func sync(task: DownloadTask) async {
		// Preparations (e.g. setting syncRunning) happen in asyncSync func beforehand
		
		logger.debug("--- Starting Sync ---")
		
		// Load Local Track IDs
		let dbTracks = await Array(db.tracks)
		guard let localFiles = localFilesByTrackId() else {
			displayError(title: "Offline: Sync Error", content: "Couldn't load Tracks from Disk")
			syncAgain = false
			syncRunning = false
			return
		}
		let localTracksIds = Array(localFiles.keys)
		logger.debug("DB IDs: \(dbTracks.map { $0.id })")
		logger.debug("Track IDs: \(localTracksIds)")
		
		// Diff
		var toRemove: [Int] = []
		for trackId in localTracksIds {
			if !dbTracks.contains(where: { $0.id == trackId }) {
				toRemove.append(trackId)
			}
		}
		
		var toAdd: [Track] = []
		var leftoverFiles: [URL] = []
		for track in dbTracks {
			if let files = localFiles[track.id] {
				// Replace the file once the offline quality or Dolby Atmos preference changed
				let wantedVariant = wantedVariant(of: track)
				if let wantedFile = files.first(where: { variant(of: $0, track: track) == wantedVariant }) {
					// Other variants remain when removing them after a download failed
					leftoverFiles += files.filter { $0 != wantedFile }
				} else {
					toAdd.append(track)
				}
			} else {
				toAdd.append(track)
			}
		}
		
		// Do
		if !toRemove.isEmpty {
			for trackId in toRemove {
				logger.debug("Removing \(trackId)")
				do {
					guard let files = localFiles[trackId], !files.isEmpty else {
						displayError(title: "Offline: Error while removing offline track", content: "File to remove doesn't exist: \(mainPath)/\(trackId)")
						continue
					}
					for file in files {
						try FileManager.default.removeItem(at: file)
					}
					logger.debug("Removed \(trackId)")
				} catch {
					displayError(title: "Offline: Error while removing offline track", content: "Error: \(error)")
				}
			}
			invalidateOfflineTrackIdsCache()
			await uiRefreshFunc()
		}
		
		for file in leftoverFiles {
			logger.debug("Removing leftover file \(file.lastPathComponent)")
			do {
				try FileManager.default.removeItem(at: file)
			} catch {
				displayError(title: "Offline: Error while removing old offline file", content: "Error: \(error)")
			}
		}
		
		for (index, track) in toAdd.enumerated() {
			task.track = DownloadTask.Step(title: track.title, index: index + 1, count: toAdd.count)
			logger.debug("Downloading \(track.title)")
			let existingFiles = localFiles[track.id] ?? []
			guard let stream = await track.audioStream(session: session, audioQuality: audioQuality, preferDolbyAtmos: preferDolbyAtmos) else {
				if !existingFiles.isEmpty {
					logger.debug("Keeping existing file of \(track.title), as no Audio URL is available")
					continue
				}
				displayError(title: "Offline: Error while loading offline track", content: "Couldn't get Audio URL for \(track.title)")
				continue
			}
			// The Atmos stream can be unavailable, in which case the existing file can be what we'd download again
			let streamVariant = variant(of: stream)
			if existingFiles.contains(where: { variant(of: $0, track: track) == streamVariant }) {
				logger.debug("Keeping existing file of \(track.title)")
				continue
			}
			let pathExtension = stream.pathExtension
			let marker = stream.isDolbyAtmos ? dolbyAtmosFileMarker : audioQuality.rawValue.lowercased()
			let name = "\(track.id).\(marker)"
			guard let path = buildPath(parentFolder: mainPath, name: name, pathExtension: pathExtension) else {
				displayError(title: "Offline: Error while loading offline track", content: "Error while building path to: \(mainPath)/\(name).\(pathExtension)")
				continue
			}
			do {
				// DASH streams have to be joined from their segments
				try await stream.download(to: path)
			} catch {
				displayError(title: "Offline: Error while loading offline track", content: "Network error: \(error)")
				continue
			}
			for file in existingFiles where file.standardizedFileURL != path.standardizedFileURL {
				do {
					try FileManager.default.removeItem(at: file)
				} catch {
					displayError(title: "Offline: Error while removing old offline file", content: "Error: \(error)")
				}
			}
			logger.debug("Finished Download of \(track.title)")
			invalidateOfflineTrackIdsCache()
			await uiRefreshFunc()
		}
		task.track = nil
		
		await syncVideos(task: task)
		
		// Outro
		if syncAgain {
			syncAgain = false
			logger.debug("Something changed. Restarting Sync")
			await sync(task: task)
		} else {
			syncRunning = false
			logger.debug("--- Finished Sync ---")
		}
	}
	
	private func syncVideos(task: DownloadTask) async {
		guard let localFiles = localVideoFilesByVideoId() else {
			return
		}
		let videos = db.allVideos
		
		for (videoId, file) in localFiles where !videos.contains(where: { $0.id == videoId }) {
			logger.debug("Removing video \(videoId)")
			do {
				try FileManager.default.removeItem(at: file)
			} catch {
				displayError(title: "Offline: Error while removing offline video", content: "Error: \(error)")
			}
		}
		
		let toAdd = videos.filter { localFiles[$0.id] == nil }
		for (index, video) in toAdd.enumerated() {
			task.video = DownloadTask.Step(title: video.title, index: index + 1, count: toAdd.count)
			task.progress = nil
			logger.debug("Downloading video \(video.title)")
			guard let url = await video.videoUrl(session: session) else {
				displayError(title: "Offline: Error while loading offline video", content: "Couldn't get Video URL for \(video.title)")
				continue
			}
			guard let path = buildPath(parentFolder: videosPath, name: String(video.id), pathExtension: "mp4") else {
				displayError(title: "Offline: Error while loading offline video", content: "Error while building path to: \(videosPath)/\(video.id).mp4")
				continue
			}
			do {
				try await HLSDownloader.download(url, to: path, tags: nil) { progress in
					task.progress = progress
				}
			} catch {
				// E.g. by removing everything
				if Task.isCancelled {
					break
				}
				displayError(title: "Offline: Error while loading offline video", content: "Error: \(error)")
				continue
			}
			logger.debug("Finished Download of video \(video.title)")
			await uiRefreshFunc()
		}
		task.video = nil
		task.progress = nil
	}
	
	private var syncTask: Task<Void, Never>?
	
	private func asyncSync() {
		if syncRunning {
			syncAgain = true // If Sync is requested while running, do another one afterwards
			return
		}
		// Set before the task starts, so a second call in the meantime can't start another sync
		syncRunning = true
		
		syncTask = Task {
			let task = downloadStatus.startTask(title: "Offline Sync")
			defer { downloadStatus.finishTask(task) }
			await sync(task: task)
		}
	}
	
	// MARK: - All
	
	public func removeAll() {
		Task {
			let (tracks, albums, playlists) = (await db.tracks.count, await db.albums.count, await db.playlists.count)
			logger.debug("Removing all \(tracks) tracks in \(albums) albums & \(playlists) playlists")
		}
		
		syncTask?.cancel()
		syncFavoriteTracksTask?.cancel()
		syncPlaylistsTask?.cancel()
		playlistsToSync = []
		
		saveFavoritesOffline = false
		Task {
			await db.clear()
			asyncSync()
		}
	}
	
	// MARK: - Favorite Tracks
	
	private var favTracksSyncRunning = false
	private var favTracksSyncAgain = false
	
	private func syncFavoriteTracks() async {
		// Preparations (e.g. setting favTracksSyncRunning) happen in asyncSyncFavoriteTracks func beforehand
		
		// Prepare
		var tracks: [Track] = []
		if saveFavoritesOffline {
			if let favTracks = await session.favorites?.tracks() {
				tracks = favTracks.map { $0.item }
			} else {
				displayError(title: "Offline: Error while synchronizing Favorite Tracks", content: "")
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
		await db.setFavoriteTracks(to: tracks)
		logger.debug("Favorite Tracks synchronized")
		
		// Outro
		if favTracksSyncAgain {
			favTracksSyncAgain = false
			await syncFavoriteTracks()
		} else {
			favTracksSyncRunning = false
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
	
	@MainActor
	public func asyncSyncFavoriteTracks() {
		Task { await _asyncSyncFavoriteTracks() }
	}
	
	// MARK: - Album
	
	public func isAlbumOffline(album: Album) -> Bool {
		db.albums.contains(album)
	}
	
	public func getTracks(for album: Album) async -> [Track]? {
		await db.albumTracks[album]
	}
	
	// Probably no need to do async, as it's only a single quick call to the Tidal API
	public func add(album: Album) async {
		if await db.albums.contains(album) {
			logger.error("Album \(album.title) is offline already. This suggests a bug.")
			return
		}
		guard let tracks = await session.albumTracks(albumId: album.id) else {
			return
		}
		await db.add(album)
		await db.setTracks(for: album, to: tracks)
		asyncSync()
	}
	
	public func remove(album: Album) async {
		await db.remove(album)
		await db.setTracks(for: album, to: nil)
		asyncSync()
	}
	
	// MARK: - Playlist
	
	private var playlistsToSync: [Playlist] = []
	private var playlistSyncRunning = false
	
	public func isPlaylistOffline(playlist: Playlist) -> Bool {
		db.playlists.contains(playlist)
	}
	
	public func getItems(for playlist: Playlist) async -> [PlaylistItem]? {
		await db.playlistItems[playlist]
	}
	
	public func getTracks(for playlist: Playlist) async -> [Track]? {
		await getItems(for: playlist)?.compactMap(\.track)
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
		
		if await db.playlists.contains(playlist) {
			if let items = await session.playlistItems(playlistId: playlist.id) {
				logger.debug("Playlist items: \(items.map(\.mediaId))")
				// Removed while loading, e.g. by removing everything
				if await db.playlists.contains(playlist) {
					await db.setItems(for: playlist, to: items)
				}
			} else {
				// Keep the stored items and carry on with the other playlists
				displayError(title: "Offline: Error while synchronizing Playlist Items", content: "Couldn't load playlist items from Tidal API.")
			}
		} else {
			logger.debug("Playlist isn't marked to be offline, so deleting offline items, if there are any")
			await db.setItems(for: playlist, to: nil)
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
	
	public func add(playlist: Playlist) async {
		await db.add(playlist)
		syncPlaylist(playlist)
	}
	
	public func remove(playlist: Playlist) async {
		await db.remove(playlist)
		await db.setItems(for: playlist, to: nil)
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
		for playlist in await db.playlists {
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
