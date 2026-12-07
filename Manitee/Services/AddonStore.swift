//
//  AddonStore.swift
//  Manitee
//

import Foundation

struct CatalogRow: Identifiable {
    let base: String
    let addonName: String
    let catalog: AddonManifest.CatalogDefinition

    var id: String { "\(base)|\(catalog.type)|\(catalog.id)" }
}

/// The installed addons, the saved library, and the lookups that fan out across addons.
@MainActor
final class AddonStore: ObservableObject {
    private static let basesKey = "installedAddonBases"
    private static let libraryKey = "libraryItems"
    private static let progressKey = "watchProgress"
    private static let subtitleLanguageKey = "preferredSubtitleLanguage"
    private static let autoplayKey = "autoplayNextEpisode"
    private static let watchedKey = "watchedItems"
    /// The share of a movie or episode that has to play before it counts as watched.
    private static let watchedShare = 0.9

    @Published private(set) var bases: [String] = [] {
        didSet { UserDefaults.standard.set(bases, forKey: Self.basesKey) }
    }

    /// Movies and episodes played but not yet watched to the end, most recent first.
    @Published private(set) var progress: [WatchProgress] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(progress) {
                UserDefaults.standard.set(data, forKey: Self.progressKey)
            }
        }
    }

    /// The subtitle language the user last picked on the Chromecast; nil means subtitles were off.
    @Published var preferredSubtitleLanguage: String? {
        didSet { UserDefaults.standard.set(preferredSubtitleLanguage, forKey: Self.subtitleLanguageKey) }
    }

    /// Whether casting an episode also sends the episodes that follow it in its season to the TV.
    @Published var autoplaysNextEpisode: Bool {
        didSet { UserDefaults.standard.set(autoplaysNextEpisode, forKey: Self.autoplayKey) }
    }

    /// The streams that would not play on the Chromecast this session, so they are not picked again.
    @Published private(set) var failedStreams: Set<String> = []

    /// The movies and episodes marked watched, by type and id; the addons that keep a library are told too.
    @Published private(set) var watched: Set<String> = [] {
        didSet { UserDefaults.standard.set(Array(watched), forKey: Self.watchedKey) }
    }

    @Published private(set) var manifests: [String: AddonManifest] = [:]

    @Published private(set) var library: [MetaPreview] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(library) {
                UserDefaults.standard.set(data, forKey: Self.libraryKey)
            }
        }
    }

    init() {
        bases = UserDefaults.standard.stringArray(forKey: Self.basesKey) ?? ["https://v3-cinemeta.strem.io"]
        preferredSubtitleLanguage = UserDefaults.standard.string(forKey: Self.subtitleLanguageKey)
        autoplaysNextEpisode = UserDefaults.standard.object(forKey: Self.autoplayKey) as? Bool ?? true
        watched = Set(UserDefaults.standard.stringArray(forKey: Self.watchedKey) ?? [])
        if let data = UserDefaults.standard.data(forKey: Self.libraryKey) {
            library = (try? JSONDecoder().decode([MetaPreview].self, from: data)) ?? []
        }
        if let data = UserDefaults.standard.data(forKey: Self.progressKey) {
            progress = (try? JSONDecoder().decode([WatchProgress].self, from: data)) ?? []
        }
    }

    var browsableCatalogs: [CatalogRow] {
        rows { $0.canBrowseWithoutArguments }
    }

    var searchableCatalogs: [CatalogRow] {
        rows { $0.supportsSearch }
    }

    func refresh() async {
        for base in bases {
            if let manifest = try? await AddonAPI.manifest(at: base) {
                manifests[base] = manifest
            }
        }
    }

    func install(_ input: String) async throws {
        guard let base = AddonAPI.normalizedBase(from: input) else { throw AddonError.invalidAddress }
        guard !bases.contains(base) else { return }
        manifests[base] = try await AddonAPI.manifest(at: base)
        bases.append(base)
    }

    func remove(at offsets: IndexSet) {
        for base in offsets.map({ bases[$0] }) {
            remove(base: base)
        }
    }

    func remove(base: String) {
        manifests[base] = nil
        bases.removeAll { $0 == base }
    }

    /// Moves an addon in the order they are asked, which decides whose catalogs and streams come first.
    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        var order = bases
        let moving = source.map { order[$0] }
        let passed = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) {
            order.remove(at: index)
        }
        order.insert(contentsOf: moving, at: min(max(destination - passed, 0), order.count))
        bases = order
    }

    /// Saves where playback of a movie or episode has got to. Very early positions are not worth keeping,
    /// and playing almost to the end marks the title watched.
    func recordProgress(_ target: WatchTarget, position: TimeInterval, duration: TimeInterval) {
        guard duration > 0, position >= 5 else { return }
        progress.removeAll { $0.id == target.videoID }
        progress.insert(WatchProgress(target: target, position: min(position, duration), duration: duration), at: 0)
        if position / duration >= Self.watchedShare {
            setWatched(target, watched: true)
        }
    }

    /// Called when a movie or episode has been watched to the end.
    func finishProgress(_ target: WatchTarget) {
        progress.removeAll { $0.id == target.videoID }
        setWatched(target, watched: true)
    }

    func removeProgress(_ entry: WatchProgress) {
        progress.removeAll { $0.id == entry.id }
    }

    func isWatched(type: String, id: String) -> Bool {
        watched.contains("\(type)|\(id)")
    }

    func isWatched(_ target: WatchTarget) -> Bool {
        isWatched(type: target.type, id: target.videoID)
    }

    func toggleWatched(_ target: WatchTarget) {
        setWatched(target, watched: !isWatched(target))
    }

    /// Marks a movie or episode watched, or no longer watched, on the device and in the addons' libraries.
    /// An episode's event names its series, and the episode's video id as the one that was watched.
    func setWatched(_ target: WatchTarget, watched: Bool) {
        let key = "\(target.type)|\(target.videoID)"
        guard watched != self.watched.contains(key) else { return }
        if watched {
            self.watched.insert(key)
        } else {
            self.watched.remove(key)
        }
        let seriesID = target.seriesID ?? target.videoID
        let videoID = target.videoID == seriesID ? nil : target.videoID
        for base in addonBases(handling: "library", type: target.type, id: seriesID) {
            Task {
                try? await AddonAPI.library(base: base, type: target.type, id: seriesID, videoID: videoID, watched: watched)
            }
        }
    }

    func isInLibrary(_ item: MetaPreview) -> Bool {
        library.contains { $0.id == item.id && $0.type == item.type }
    }

    func toggleLibrary(_ item: MetaPreview) {
        if let index = library.firstIndex(where: { $0.id == item.id && $0.type == item.type }) {
            library.remove(at: index)
        } else {
            library.insert(item, at: 0)
        }
    }

    func meta(type: String, id: String) async -> MetaDetail? {
        for base in addonBases(handling: "meta", type: type, id: id) {
            if let detail = try? await AddonAPI.meta(base: base, type: type, id: id) {
                return detail
            }
        }
        return nil
    }

    func streams(type: String, id: String, timeout: TimeInterval = 60) async -> [StreamItem] {
        let sources = addonBases(handling: "stream", type: type, id: id)
        return await withTaskGroup(of: [StreamItem].self) { group in
            for base in sources {
                group.addTask {
                    (try? await AddonAPI.streams(base: base, type: type, id: id, timeout: timeout)) ?? []
                }
            }
            var all: [StreamItem] = []
            for await found in group {
                all += found
            }
            return all
        }
    }

    /// Subtitle files from every installed addon that provides subtitles for this video, without duplicates.
    func subtitles(type: String, videoID: String, hints: StreamItem.BehaviorHints?) async -> [SubtitleOption] {
        let sources = addonBases(handling: "subtitles", type: type, id: videoID)
        let found = await withTaskGroup(of: [SubtitleOption].self) { group in
            for base in sources {
                group.addTask {
                    (try? await AddonAPI.subtitles(base: base, type: type, videoID: videoID, hints: hints)) ?? []
                }
            }
            var all: [SubtitleOption] = []
            for await options in group {
                all += options
            }
            return all
        }
        var seen = Set<String>()
        return found.filter { seen.insert($0.url).inserted }
    }

    /// The episodes after the one being cast, in its season, each with a stream that casts and its subtitles,
    /// so the Chromecast plays them in order; none when autoplay is off.
    func episodesToQueue(after target: WatchTarget, limit: Int = 3) async -> [QueuedEpisode] {
        guard autoplaysNextEpisode, let seriesID = target.seriesID, let season = target.season,
              let episode = target.episode, let meta = await meta(type: target.type, id: seriesID) else {
            return []
        }
        let upcoming = (meta.videos ?? [])
            .filter { $0.season == season && ($0.episode ?? 0) > episode }
            .sorted { ($0.episode ?? 0) < ($1.episode ?? 0) }
            .prefix(limit)
        return await withTaskGroup(of: (Int, QueuedEpisode?).self) { group in
            for (offset, video) in upcoming.enumerated() {
                group.addTask { (offset, await self.queuedEpisode(video, after: target)) }
            }
            var found: [(Int, QueuedEpisode)] = []
            for await (offset, queued) in group {
                if let queued {
                    found.append((offset, queued))
                }
            }
            return found.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// Marks a stream the Chromecast could not play, so the rest of the session treats it as one that won't cast.
    func markFailed(_ stream: StreamItem) {
        failedStreams.insert(stream.id)
    }

    /// How a stream plays on a Chromecast, with the ones that just failed counted as ones that won't cast.
    func playability(of stream: StreamItem) -> CastPlayability {
        failedStreams.contains(stream.id) ? .unsupported : stream.playability
    }

    /// The stream to cast first: the ones known to play, then the ones that may, never the ones that already failed.
    func firstCastable(in streams: [StreamItem]) -> StreamItem? {
        let open = streams.filter { !failedStreams.contains($0.id) }
        return [CastPlayability.ready, .uncertain]
            .flatMap { rank in open.filter { $0.playability == rank } }
            .first
    }

    /// An episode with the first stream that casts and the subtitles it offers, ready for the Cast queue.
    private func queuedEpisode(_ video: MetaVideo, after target: WatchTarget) async -> QueuedEpisode? {
        let offered = await streams(type: target.type, id: video.id, timeout: 10)
        guard let stream = firstCastable(in: offered), let url = stream.streamURL else { return nil }
        let subtitles = await subtitles(type: target.type, videoID: video.id, hints: stream.behaviorHints)
        let next = WatchTarget(
            type: target.type,
            videoID: video.id,
            title: target.title,
            subtitle: video.label,
            posterURL: target.posterURL,
            seriesID: target.seriesID,
            season: video.season,
            episode: video.episode
        )
        return QueuedEpisode(request: PlaybackRequest(url: url, contentType: stream.contentType, target: next), subtitles: subtitles)
    }

    func search(_ term: String) async -> [MetaPreview] {
        let sources = searchableCatalogs
        return await withTaskGroup(of: [MetaPreview].self) { group in
            for row in sources {
                group.addTask {
                    (try? await AddonAPI.catalog(base: row.base, type: row.catalog.type, id: row.catalog.id, search: term)) ?? []
                }
            }
            var all: [MetaPreview] = []
            var seen = Set<String>()
            for await found in group {
                for item in found where seen.insert("\(item.type)|\(item.id)").inserted {
                    all.append(item)
                }
            }
            return all
        }
    }

    private func rows(where include: (AddonManifest.CatalogDefinition) -> Bool) -> [CatalogRow] {
        bases.flatMap { base -> [CatalogRow] in
            guard let manifest = manifests[base] else { return [] }
            return manifest.catalogs.filter(include).map {
                CatalogRow(base: base, addonName: manifest.name, catalog: $0)
            }
        }
    }

    private func addonBases(handling resource: String, type: String, id: String) -> [String] {
        bases.filter { manifests[$0]?.handles(resource, type: type, id: id) ?? false }
    }
}
