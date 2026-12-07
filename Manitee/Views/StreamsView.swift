//
//  StreamsView.swift
//  Manitee
//

import SwiftUI

struct StreamsView: View {
    let type: String
    let videoID: String
    let title: String
    let subtitle: String?
    let imageURL: URL?
    /// Where an episode sits in its series, so the episodes after it can follow it on the TV.
    var seriesID: String? = nil
    var season: Int? = nil
    var episode: Int? = nil

    @EnvironmentObject private var store: AddonStore
    @EnvironmentObject private var cast: CastManager
    @AppStorage("hideNonCastStreams") private var hideNonCastStreams = false
    @State private var streams: [StreamItem]?
    @State private var player: PlaybackRequest?

    var body: some View {
        Group {
            if let streams {
                streamList(streams)
            } else {
                ProgressView("Finding streams")
            }
        }
        .navigationTitle("Streams")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .fullScreenCover(item: $player) { PlayerView(request: $0) }
    }

    @ViewBuilder
    private func streamList(_ streams: [StreamItem]) -> some View {
        let visible = visibleStreams(streams)
        if visible.isEmpty {
            ContentUnavailableView(
                "No streams found",
                systemImage: "play.slash",
                description: Text("Install an addon that provides streams in Settings.")
            )
        } else {
            List {
                Section {
                    ForEach(visible) { stream in
                        streamRow(stream)
                            .marqueeRow()
                    }
                } footer: {
                    Text("Tap a stream to watch it: on your TV when it casts there, and on this device otherwise. The play button watches it here instead.")
                        .padding(.top, 6)
                }
            }
            .listStyle(.plain)
        }
    }

    /// A stream plays on the TV when one is connected and the stream casts there; the play button keeps it on this device.
    private func streamRow(_ stream: StreamItem) -> some View {
        HStack(spacing: 12) {
            Button {
                play(stream)
            } label: {
                StreamRow(stream: stream)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(stream.streamURL == nil)

            if cast.isConnected, store.playability(of: stream) != .unsupported {
                Button {
                    playHere(stream)
                } label: {
                    Image(systemName: "play.rectangle.fill")
                        .font(.body)
                        .foregroundStyle(.tint)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Play on this device")
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .marqueePanel()
    }

    /// Chromecast-ready streams first, then the ones that may fail, then the ones that won't cast.
    private func visibleStreams(_ streams: [StreamItem]) -> [StreamItem] {
        [CastPlayability.ready, .uncertain, .unsupported]
            .filter { !(hideNonCastStreams && $0 == .unsupported) }
            .flatMap { rank in streams.filter { store.playability(of: $0) == rank } }
    }

    /// Plays on the TV when one is connected and the stream casts there, and on this device otherwise.
    private func play(_ stream: StreamItem) {
        guard cast.isConnected, store.playability(of: stream) != .unsupported,
              let request = request(for: stream) else {
            playHere(stream)
            return
        }
        Task {
            let others = visibleStreams(streams ?? []).filter { $0.id != stream.id }
            if !(await cast.cast(request.target, stream: stream, others: others)) {
                player = request
            }
        }
    }

    /// Plays the stream on this iPhone or iPad, whatever the Chromecast would make of it.
    private func playHere(_ stream: StreamItem) {
        player = request(for: stream)
    }

    private func request(for stream: StreamItem) -> PlaybackRequest? {
        guard let url = stream.streamURL else { return nil }
        let target = WatchTarget(
            type: type,
            videoID: videoID,
            title: title,
            subtitle: subtitle,
            posterURL: imageURL,
            seriesID: seriesID,
            season: season,
            episode: episode
        )
        return PlaybackRequest(url: url, contentType: stream.contentType, target: target)
    }

    private func load() async {
        guard streams == nil else { return }
        streams = await store.streams(type: type, id: videoID)
    }
}

struct StreamRow: View {
    let stream: StreamItem
    @EnvironmentObject private var store: AddonStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(stream.name ?? "Stream")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Spacer()
                Text(store.playability(of: stream).label)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(store.playability(of: stream).color)
            }
            if let detail = stream.title ?? stream.description {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }
}

extension CastPlayability {
    var color: Color {
        switch self {
        case .ready: return .green
        case .uncertain: return .orange
        case .unsupported: return .red
        }
    }
}
