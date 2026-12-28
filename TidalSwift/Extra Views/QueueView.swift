//
//  QueueView.swift
//  TidalSwift
//
//  Created by Melvin Gundlach on 05.09.19.
//  Copyright © 2019 Melvin Gundlach. All rights reserved.
//

import SwiftUI
import TidalSwiftLib

struct QueueView: View {
	unowned let session: Session
	unowned let player: Player
	
	@Environment(QueueInfo.self) private var queueInfo
	
	private func calculateTotalTime(for tracks: [Track]) -> Int {
		var result = 0
		for track in tracks {
			result += track.duration
		}
		return result
	}
	
	var body: some View {
		ScrollView {
			VStack(alignment: .leading) {
				HStack {
					Text("Queue")
						.font(.title)
						.padding(.bottom)
					Spacer(minLength: 5)
					VStack {
						Button {
							player.clearQueue(leavingCurrent: true)
						} label: {
							Text("Clear")
						}
						Spacer(minLength: 0)
					}
					VStack(alignment: .trailing) {
						Text("\(queueInfo.queue.count) Tracks")
							.foregroundStyle(.secondary)
						Text(secondsToHoursMinutesSecondsString(seconds: calculateTotalTime(for: queueInfo.queue)))
							.foregroundStyle(.secondary)
						Spacer()
					}
				}
				if queueInfo.queue.isEmpty {
					Text("Empty Queue")
						.foregroundStyle(.secondary)
				} else {
					// Lazy, as the queue can hold thousands of tracks, and the window builds this even while it's closed
					LazyVStack(alignment: .leading) {
						ForEach(Array(queueInfo.queue.enumerated()), id: \.offset) { index, track in
							HStack {
								Text("\(track.title) - \(track.artists.formArtistString())")
									.fontWeight(index == queueInfo.currentIndex ? .bold : .regular)
									.lineLimit(1)
								Spacer(minLength: 5)
								Button {
									player.removeTrack(atIndex: index)
								} label: {
									Image(systemName: "x.circle.fill")
										.secondaryIconColor()
										.accessibilityLabel("Remove from Queue")
								}
								.buttonStyle(.plain)
							}
							.contentShape(.rect)
							.onTapGesture(count: 2) {
								player.play(atIndex: index)
							}
							.accessibilityAction {
								player.play(atIndex: index)
							}
							.contextMenu {
								TrackContextMenu(track: track, session: session, player: player)
							}
							.padding(.top, -12)
						}
					}
				}
				Spacer(minLength: 0)
			}
			.padding()
		}
	}
}
