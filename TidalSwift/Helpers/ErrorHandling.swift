//
//  ErrorHandling.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 29.12.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import OSLog

nonisolated private let logger = Logger(category: "ErrorHandling")

// MARK: - Action

nonisolated struct ErrorAction: Sendable {
	let action: @Sendable (Error) -> Void
	
	init(_ action: @escaping @Sendable (Error) -> Void) {
		self.action = action
	}
	
	func callAsFunction(_ error: Error) {
		action(error)
	}
	
	/// Runs the work in a task and handles the error it throws
	@MainActor
	func task(_ work: @escaping @MainActor () async throws -> Void) {
		Task {
			do {
				try await work()
			} catch {
				self(error)
			}
		}
	}
}

// MARK: - Environment

extension EnvironmentValues {
	/// Reports errors to the user. Only logs them where ``SwiftUI/View/alertErrorHandling()`` isn't used.
	@Entry var handleError = ErrorAction { logger.error("Unhandled error: \($0)") }
}

// MARK: - Error Alert

extension Error {
	/// Whether the error only reports that the work was cancelled, which is nothing to show
	nonisolated var isCancellation: Bool {
		if self is CancellationError { return true }
		if let error = self as? URLError, error.code == .cancelled { return true }
		return false
	}
}

private struct AlertErrorHandlerModifier: ViewModifier {
	@State private var error: Error?
	@State private var isPresented = false
	
	func body(content: Content) -> some View {
		content
			.environment(\.handleError, ErrorAction { error in
				logger.error("Handling error: \(error)")
				guard !error.isCancellation else { return }
				Task { @MainActor in
					self.error = error
					isPresented = true
				}
			})
			.alert("Something went wrong.", isPresented: $isPresented, presenting: error) { _ in
				Button("OK") {}
			} message: { error in
				Text(error.localizedDescription)
			}
	}
}

extension View {
	/// Shows errors in an alert with their localized description. Every window needs it on its own.
	func alertErrorHandling() -> some View {
		modifier(AlertErrorHandlerModifier())
	}
}
