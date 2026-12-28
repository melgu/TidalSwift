//
//  TestData.swift
//  TidalSwiftTests
//

import Foundation
import TidalSwiftLib

/// Made-up content. The library's models can only be made by decoding them.
enum TestData {
	private static func decode<Value: Decodable>(_ json: String) -> Value {
		do {
			return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
		} catch {
			fatalError("Invalid test data: \(error)")
		}
	}
	
	static func track(_ id: Int, modes: [AudioMode]? = nil, streamReady: Bool = true) -> Track {
		let modes = modes.map { "[\($0.map { "\"\($0.rawValue)\"" }.joined(separator: ", "))]" } ?? "null"
		return decode("""
			{
				"id": \(id), "title": "Track \(id)", "duration": 200, "replayGain": 0, "allowStreaming": true, "streamReady": \(streamReady),
				"trackNumber": 1, "volumeNumber": 1, "popularity": 0, "url": "http://www.tidal.com/track/\(id)", "editable": false,
				"explicit": false, "audioModes": \(modes), "artists": [{ "id": 1, "name": "Artist" }], "album": { "id": 1, "title": "Album" }
			}
			""")
	}
	
	static func tracks(_ ids: Int...) -> [Track] {
		ids.map { track($0) }
	}
	
	static func artist(_ id: Int) -> Artist {
		decode(#"{ "id": \#(id), "name": "Artist \#(id)" }"#)
	}
	
	static func album(_ id: Int) -> Album {
		decode(#"{ "id": \#(id), "title": "Album \#(id)" }"#)
	}
	
	static func playlist(_ id: String) -> Playlist {
		decode("""
			{
				"uuid": "\(id)", "title": "Playlist \(id)", "numberOfTracks": 1, "numberOfVideos": 0, "creator": {}, "duration": 200,
				"lastUpdated": 0, "created": 0, "type": "USER", "publicPlaylist": false, "url": "http://www.tidal.com/playlist/\(id)", "popularity": 0
			}
			""")
	}
	
	static func video(_ id: Int) -> Video {
		decode("""
			{
				"id": \(id), "title": "Video \(id)", "volumeNumber": 1, "trackNumber": 1, "duration": 200, "quality": "MP4_1080P",
				"streamReady": true, "allowStreaming": true, "explicit": false, "popularity": 0, "type": "Music Video",
				"adsPrePaywallOnly": false, "artists": []
			}
			""")
	}
	
	static func folder(_ id: String) -> PlaylistFolder {
		decode(#"{ "id": "\#(id)", "name": "Folder \#(id)" }"#)
	}
	
	static func searchResponse(tracks: [Track]) throws -> SearchResponse {
		let tracks = String(decoding: try JSONEncoder().encode(tracks), as: UTF8.self)
		return decode(#"{ "artists": [], "albums": [], "playlists": [], "tracks": \#(tracks), "videos": [] }"#)
	}
}
