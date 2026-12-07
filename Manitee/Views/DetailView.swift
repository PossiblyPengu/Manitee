//
//  DetailView.swift
//  Manitee
//

import SwiftUI

struct DetailView: View {
    let preview: MetaPreview
    @EnvironmentObject private var store: AddonStore
    @EnvironmentObject private var cast: CastManager
    @State private var meta: MetaDetail?
    @State private var season: Int?
    @State private var isPlayingNext = false
    @State private var nextStreams: MetaVideo?

    var body: some View {
        Group {
            if let meta {
                details(meta)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(preview.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $nextStreams) { video in
            if let meta {
                StreamsView(
                    type: meta.type,
                    videoID: video.id,
                    title: meta.name,
                    subtitle: video.label,
                    imageURL: meta.posterURL,
                    seriesID: meta.id,
                    season: video.season,
                    episode: video.episode
                )
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.toggleLibrary(preview)
                } label: {
                    Image(systemName: store.isInLibrary(preview) ? "bookmark.fill" : "bookmark")
                }
            }
        }
        .task {
            meta = await store.meta(type: preview.type, id: preview.id) ?? MetaDetail(preview: preview)
        }
    }

    private func details(_ meta: MetaDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 16) {
                    AsyncImage(url: meta.posterURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Rectangle().fill(.quaternary)
                    }
                    .frame(width: 120, height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                            .strokeBorder(Theme.edge)
                    }
                    .overlay(alignment: .topTrailing) {
                        if store.isWatched(type: meta.type, id: meta.id) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .green)
                                .padding(6)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(meta.name)
                            .font(.marquee(.title))
                        Text(infoLine(meta))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if let genres = meta.genres, !genres.isEmpty {
                            Text(genres.prefix(3).joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let description = meta.description {
                    Text(description)
                        .font(.body)
                }

                if let next = nextEpisode(meta) {
                    nextEpisodeRow(next)
                }

                playSection(meta)
            }
            .padding()
        }
    }

    private func infoLine(_ meta: MetaDetail) -> String {
        [meta.releaseInfo, meta.runtime, meta.imdbRating.map { "★ \($0)" }]
            .compactMap { $0 }
            .joined(separator: "  ·  ")
    }

    @ViewBuilder
    private func playSection(_ meta: MetaDetail) -> some View {
        let seasons = Set(meta.videos?.compactMap(\.season) ?? []).sorted()
        if let first = seasons.first {
            let current = season ?? first
            let episodes = (meta.videos ?? [])
                .filter { $0.season == current }
                .sorted { ($0.episode ?? 0) < ($1.episode ?? 0) }
            VStack(alignment: .leading, spacing: 12) {
                Picker("Season", selection: Binding(get: { current }, set: { season = $0 })) {
                    ForEach(seasons, id: \.self) { number in
                        Text("Season \(number)").tag(number)
                    }
                }
                .pickerStyle(.menu)

                ForEach(episodes) { video in
                    episodeRow(video, of: meta)
                }
            }
        } else {
            VStack(spacing: 12) {
                NavigationLink {
                    StreamsView(type: meta.type, videoID: meta.id, title: meta.name, subtitle: meta.releaseInfo, imageURL: meta.posterURL)
                } label: {
                    Label("Find streams", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                watchedButton(
                    WatchTarget(type: meta.type, videoID: meta.id, title: meta.name, subtitle: meta.releaseInfo, posterURL: meta.posterURL)
                )
            }
        }
    }

    /// The watched state of a movie, which a tap changes.
    private func watchedButton(_ target: WatchTarget) -> some View {
        Button {
            store.toggleWatched(target)
        } label: {
            Label(
                store.isWatched(target) ? "Watched" : "Mark as watched",
                systemImage: store.isWatched(target) ? "checkmark.circle.fill" : "circle"
            )
            .font(.subheadline)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    private func episodeRow(_ video: MetaVideo, of meta: MetaDetail) -> some View {
        let target = WatchTarget(
            type: meta.type,
            videoID: video.id,
            title: meta.name,
            subtitle: video.label,
            posterURL: meta.posterURL,
            seriesID: meta.id,
            season: video.season,
            episode: video.episode
        )
        let watched = store.isWatched(target)
        return HStack(spacing: 0) {
            NavigationLink {
                StreamsView(
                    type: meta.type,
                    videoID: video.id,
                    title: meta.name,
                    subtitle: video.label,
                    imageURL: meta.posterURL,
                    seriesID: meta.id,
                    season: video.season,
                    episode: video.episode
                )
            } label: {
                HStack {
                    Text(video.label)
                        .font(.subheadline)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 12)
                .padding(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.toggleWatched(target)
            } label: {
                Image(systemName: watched ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(watched ? Color.green : Color.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(watched ? "Mark unwatched" : "Mark watched")
        }
        .marqueePanel()
    }

    /// The episode after the one on the TV, when the TV is playing this series.
    private func nextEpisode(_ meta: MetaDetail) -> MetaVideo? {
        guard let playing = cast.nowPlaying, playing.seriesID == meta.id,
              let season = playing.season, let episode = playing.episode else {
            return nil
        }
        return (meta.videos ?? [])
            .filter { $0.season == season && ($0.episode ?? 0) > episode }
            .min { ($0.episode ?? 0) < ($1.episode ?? 0) }
    }

    private func nextEpisodeRow(_ next: MetaVideo) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Up next on your TV")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(next.label)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            Spacer()
            Button {
                playNext(next)
            } label: {
                if isPlayingNext {
                    ProgressView()
                } else {
                    Label("Next episode", systemImage: "forward.end.fill")
                        .font(.subheadline)
                }
            }
            .buttonStyle(.bordered)
            .disabled(isPlayingNext)
        }
        .padding(12)
        .marqueePanel()
    }

    /// Casts the next episode now; when nothing on offer plays, the stream list opens so one can be picked.
    private func playNext(_ video: MetaVideo) {
        guard let meta else { return }
        isPlayingNext = true
        Task {
            let target = WatchTarget(
                type: meta.type,
                videoID: video.id,
                title: meta.name,
                subtitle: video.label,
                posterURL: meta.posterURL,
                seriesID: meta.id,
                season: video.season,
                episode: video.episode
            )
            let casted = await cast.cast(target)
            isPlayingNext = false
            if !casted {
                nextStreams = video
            }
        }
    }
}
