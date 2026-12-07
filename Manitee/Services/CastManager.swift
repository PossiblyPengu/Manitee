//
//  CastManager.swift
//  Manitee
//

import Foundation
import GoogleCast

/// Owns the Google Cast session, loads media onto the Chromecast's default media receiver,
/// and saves playback progress from the Chromecast's status updates.
final class CastManager: NSObject, ObservableObject, GCKSessionManagerListener, GCKRemoteMediaClientListener {
    @Published private(set) var deviceName: String?
    /// The movie or episode the Chromecast is playing now, so a screen can offer the episode that follows it.
    @Published private(set) var nowPlaying: WatchTarget?
    /// A short message about the cast, shown on the phone for a few seconds.
    @Published private(set) var notice: String?
    /// Whether the Chromecast is playing what it loaded, so the phone knows when it can close its own player.
    @Published private(set) var isPlayingOnTV = false
    private var isListening = false
    private var progressStore: AddonStore?
    private var lastProgressSave: Date?
    /// The cast just sent, with the other streams of the same title still to try if it won't play.
    private var attempt: CastAttempt?
    private var noticeClear: Task<Void, Never>?
    /// The media session and its active subtitle tracks at the last status update, to tell a choice made on the TV apart from a load.
    private var subtitleBaseline: (session: Int, active: [Int])?

    private struct CastAttempt {
        let target: WatchTarget
        let stream: StreamItem
        let alternatives: [StreamItem]
        let startedAt: Date
    }

    /// Called once at launch, before any view reads the Cast context.
    static func configure() {
        let criteria = GCKDiscoveryCriteria(applicationID: kGCKDefaultMediaReceiverApplicationID)
        let options = GCKCastOptions(discoveryCriteria: criteria)
        GCKCastContext.setSharedInstanceWith(options)
        GCKCastContext.sharedInstance().useDefaultExpandedMediaControls = true
    }

    func start(recordingProgressTo store: AddonStore) {
        guard !isListening else { return }
        isListening = true
        progressStore = store
        let manager = GCKCastContext.sharedInstance().sessionManager
        manager.add(self)
        deviceName = manager.currentCastSession?.device.friendlyName
        observe(manager.currentCastSession)
    }

    /// Sends the stream to the connected Chromecast with its subtitles and, after it, the episodes that play on next.
    /// Returns false when no Cast session is active.
    func cast(_ request: PlaybackRequest, subtitles: [SubtitleOption], preferredLanguage: String?, queued: [QueuedEpisode] = []) -> Bool {
        guard let client = GCKCastContext.sharedInstance().sessionManager.currentCastSession?.remoteMediaClient else {
            return false
        }
        let episodes = [QueuedEpisode(request: request, subtitles: subtitles)] + queued
        let items = episodes.map { queueItem($0, preferredLanguage: preferredLanguage) }
        let options = GCKMediaQueueLoadOptions()
        options.startIndex = 0
        _ = client.queueLoad(items, with: options)
        nowPlaying = request.target
        GCKCastContext.sharedInstance().presentDefaultExpandedMediaControls()
        return true
    }

    /// Sends what the phone is playing to the connected Chromecast, from the position it has reached.
    /// Returns false when no Cast session is active.
    func cast(_ request: PlaybackRequest, from position: TimeInterval) -> Bool {
        guard let client = GCKCastContext.sharedInstance().sessionManager.currentCastSession?.remoteMediaClient else {
            return false
        }
        let item = queueItem(QueuedEpisode(request: request, subtitles: []), preferredLanguage: nil, startTime: position)
        let options = GCKMediaQueueLoadOptions()
        options.startIndex = 0
        options.playPosition = position
        isPlayingOnTV = false
        _ = client.queueLoad([item], with: options)
        nowPlaying = request.target
        GCKCastContext.sharedInstance().presentDefaultExpandedMediaControls()
        return true
    }

    /// Waits a few seconds for the Chromecast to report it is playing what was just handed over to it.
    func waitForPlayback() async -> Bool {
        for _ in 0..<10 {
            if isPlayingOnTV { return true }
            try? await Task.sleep(for: .seconds(1))
        }
        return isPlayingOnTV
    }

    /// Casts a movie or episode with the first stream that plays on the Chromecast. Returns false when none plays.
    func cast(_ target: WatchTarget) async -> Bool {
        guard let store = progressStore else { return false }
        let streams = await store.streams(type: target.type, id: target.videoID)
        guard let stream = await store.firstCastable(in: streams) else { return false }
        return await cast(target, stream: stream, others: streams.filter { $0.id != stream.id })
    }

    /// Casts the stream the user picked, with the subtitles it offers and the episodes after it when autoplay is on;
    /// the other streams of the same title are kept in case this one won't play.
    /// Returns false when the stream has no address to play.
    func cast(_ target: WatchTarget, stream: StreamItem, others: [StreamItem] = []) async -> Bool {
        guard let store = progressStore, let url = stream.streamURL else { return false }
        async let subtitles = store.subtitles(type: target.type, videoID: target.videoID, hints: stream.behaviorHints)
        async let queued = store.episodesToQueue(after: target)
        let request = PlaybackRequest(url: url, contentType: stream.contentType, target: target)
        let preferredLanguage = await store.preferredSubtitleLanguage
        guard cast(request, subtitles: await subtitles, preferredLanguage: preferredLanguage, queued: await queued) else {
            return false
        }
        attempt = CastAttempt(target: target, stream: stream, alternatives: others, startedAt: Date())
        return true
    }

    var isConnected: Bool {
        GCKCastContext.sharedInstance().sessionManager.currentCastSession?.remoteMediaClient != nil
    }

    /// Opens the framework's picker of Chromecast devices, to connect to one.
    func presentDevicePicker() {
        GCKCastContext.sharedInstance().presentCastDialog()
    }

    /// One entry in the Cast media queue: the media, its subtitle tracks and the one in the remembered language,
    /// starting at the position the phone has reached when it hands playback over.
    private func queueItem(_ episode: QueuedEpisode, preferredLanguage: String?, startTime: TimeInterval = 0) -> GCKMediaQueueItem {
        let target = episode.request.target
        let metadata = GCKMediaMetadata()
        metadata.setString(target.title, forKey: kGCKMetadataKeyTitle)
        if let subtitle = target.subtitle {
            metadata.setString(subtitle, forKey: kGCKMetadataKeySubtitle)
        }
        if let imageURL = target.posterURL {
            metadata.addImage(GCKImage(url: imageURL, width: 480, height: 720))
        }
        let tracks = makeSubtitleTracks(episode.subtitles)
        let builder = GCKMediaInformationBuilder(contentURL: episode.request.url)
        builder.streamType = .buffered
        builder.contentType = episode.request.contentType
        builder.metadata = metadata
        builder.customData = target.castCustomData
        builder.mediaTracks = tracks
        return GCKMediaQueueItem(
            mediaInformation: builder.build(),
            autoplay: true,
            startTime: startTime,
            preloadTime: 30,
            activeTrackIDs: activeTrackIDs(in: tracks, preferredLanguage: preferredLanguage),
            customData: nil
        )
    }

    /// The subtitle files the Chromecast can show, as the media's text tracks; the expanded controls list them.
    private func makeSubtitleTracks(_ subtitles: [SubtitleOption]) -> [GCKMediaTrack] {
        var tracks: [GCKMediaTrack] = []
        for option in subtitles {
            guard let link = option.castURL else { continue }
            if let track = GCKMediaTrack(
                identifier: tracks.count + 1,
                contentIdentifier: link.absoluteString,
                contentType: "text/vtt",
                type: .text,
                textSubtype: .subtitles,
                name: option.label ?? option.lang,
                languageCode: option.lang,
                customData: nil
            ) {
                tracks.append(track)
            }
        }
        return tracks
    }

    /// The track in the remembered language, if there is one; otherwise subtitles start off.
    private func activeTrackIDs(in tracks: [GCKMediaTrack], preferredLanguage: String?) -> [NSNumber] {
        guard let language = preferredLanguage?.lowercased(),
              let match = tracks.first(where: { $0.languageCode?.lowercased() == language }) else { return [] }
        return [NSNumber(value: match.identifier)]
    }

    func showControls() {
        GCKCastContext.sharedInstance().presentDefaultExpandedMediaControls()
    }

    func stop() {
        nowPlaying = nil
        isPlayingOnTV = false
        _ = GCKCastContext.sharedInstance().sessionManager.endSessionAndStopCasting(true)
    }

    func sessionManager(_ sessionManager: GCKSessionManager, didStart session: GCKSession) {
        deviceName = session.device.friendlyName
        observe(session)
    }

    func sessionManager(_ sessionManager: GCKSessionManager, didResume session: GCKSession) {
        deviceName = session.device.friendlyName
        observe(session)
    }

    func sessionManager(_ sessionManager: GCKSessionManager, didEnd session: GCKSession, withError error: Error?) {
        deviceName = nil
        nowPlaying = nil
        isPlayingOnTV = false
        attempt = nil
    }

    /// Receives the Chromecast's playback status for the session's media.
    /// The queue moves through the episodes on its own, and each one's status names the episode playing.
    func remoteMediaClient(_ client: GCKRemoteMediaClient, didUpdate mediaStatus: GCKMediaStatus?) {
        guard let status = mediaStatus else { return }
        if status.playerState == .idle, isFailure(status) {
            isPlayingOnTV = false
            fallBack()
            return
        }
        isPlayingOnTV = status.playerState == .playing || status.playerState == .buffering
        guard let info = status.mediaInformation else { return }
        observeSubtitleChoice(status, info)
        let target = WatchTarget(castCustomData: info.customData)
        if target?.videoID != attempt?.target.videoID {
            attempt = nil
        }
        nowPlaying = status.playerState == .idle ? nil : target
        guard let target else { return }
        let duration = info.streamDuration
        if status.playerState == .idle {
            if status.idleReason == .finished {
                report(target, position: duration, duration: duration, finished: true)
            }
        } else {
            report(target, position: status.streamPosition, duration: duration, finished: false)
        }
    }

    /// Remembers the subtitle language picked on the TV. A change within the same media session is a choice; a new load is not.
    private func observeSubtitleChoice(_ status: GCKMediaStatus, _ info: GCKMediaInformation) {
        let active = (status.activeTrackIDs ?? []).map { $0.intValue }
        let session = status.mediaSessionID
        let previous = subtitleBaseline
        subtitleBaseline = (session, active)
        guard let previous, previous.session == session, previous.active != active else { return }
        let language = info.mediaTracks?.first(where: { $0.identifier == active.first })?.languageCode
        let store = progressStore
        Task { @MainActor in
            store?.preferredSubtitleLanguage = language?.lowercased()
        }
    }

    private func observe(_ session: GCKSession?) {
        guard let client = (session as? GCKCastSession)?.remoteMediaClient else { return }
        client.remove(self)
        client.add(self)
    }

    /// Whether the Chromecast gave up on what was just cast: it reported a load error, or stopped
    /// within a few seconds of starting, which is what a stream it cannot decode does.
    private func isFailure(_ status: GCKMediaStatus) -> Bool {
        guard let attempt else { return false }
        // A status that names another episode, or another stream of it, says nothing about this cast.
        if let info = status.mediaInformation {
            if let playing = WatchTarget(castCustomData: info.customData), playing.videoID != attempt.target.videoID {
                return false
            }
            if let contentURL = info.contentURL, contentURL != attempt.stream.streamURL {
                return false
            }
        }
        switch status.idleReason {
        case .error:
            return true
        case .finished:
            return Date().timeIntervalSince(attempt.startedAt) < 8
        default:
            return false
        }
    }

    /// Moves on to the next stream of the same title when one won't play, marking the failed stream
    /// so the rest of the session doesn't pick it again.
    private func fallBack() {
        guard let failed = attempt else { return }
        attempt = nil
        nowPlaying = nil
        Task { @MainActor in
            guard let store = progressStore else { return }
            store.markFailed(failed.stream)
            guard let next = store.firstCastable(in: failed.alternatives) else {
                say("That stream wouldn't play, and there are no other streams to try.")
                return
            }
            say("That stream wouldn't play. Trying the next stream.")
            let rest = failed.alternatives.filter { $0.id != next.id }
            if !(await cast(failed.target, stream: next, others: rest)) {
                say("No stream would play on your TV.")
            }
        }
    }

    /// Shows a short notice about the cast on the phone, for a few seconds.
    private func say(_ text: String) {
        notice = text
        noticeClear?.cancel()
        noticeClear = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    /// Status updates arrive about once a second, so saves are spaced out; a finished title is always recorded.
    private func report(_ target: WatchTarget, position: TimeInterval, duration: TimeInterval, finished: Bool) {
        let now = Date()
        if !finished, let last = lastProgressSave, now.timeIntervalSince(last) < 5 { return }
        lastProgressSave = now
        let store = progressStore
        Task { @MainActor in
            if finished {
                store?.finishProgress(target)
            } else {
                store?.recordProgress(target, position: position, duration: duration)
            }
        }
    }
}
