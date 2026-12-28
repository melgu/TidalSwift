//
//  MemoryDefaults.swift
//  TidalSwiftTests
//

import Foundation
import Testing

/// User defaults that only exist in memory, so a test neither reads nor changes the ones of the app
nonisolated final class MemoryDefaults: UserDefaults {
	nonisolated(unsafe) private(set) var values: [String: Any] = [:]
	
	init() {
		super.init(suiteName: "TidalSwiftTests")!
	}
	
	/// Starts with a stored state of the app, a JSON file with the value of each key
	convenience init(fixture: String) throws {
		self.init()
		let url = try #require(Bundle(for: MemoryDefaults.self).url(forResource: fixture, withExtension: "json"))
		let content = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
		for (key, value) in content {
			values[key] = try JSONSerialization.data(withJSONObject: value)
		}
	}
	
	override func object(forKey defaultName: String) -> Any? {
		values[defaultName]
	}
	
	override func data(forKey defaultName: String) -> Data? {
		values[defaultName] as? Data
	}
	
	override func set(_ value: Any?, forKey defaultName: String) {
		values[defaultName] = value
	}
	
	override func removeObject(forKey defaultName: String) {
		values[defaultName] = nil
	}
}
