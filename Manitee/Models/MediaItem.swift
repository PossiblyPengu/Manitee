//
//  MediaItem.swift
//  Manitee
//

import Foundation

struct MetaPreview: Codable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: String?

    var posterURL: URL? {
        poster.flatMap { URL(string: $0) }
    }
}

struct MetaDetail: Codable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let description: String?
    let releaseInfo: String?
    let runtime: String?
    let genres: [String]?
    let imdbRating: String?
    let videos: [MetaVideo]?

    var posterURL: URL? {
        poster.flatMap { URL(string: $0) }
    }
}

extension MetaDetail {
    /// Used when no addon provides details, so the page still shows what the catalog knew.
    init(preview: MetaPreview) {
        id = preview.id
        type = preview.type
        name = preview.name
        poster = preview.poster
        description = preview.description
        releaseInfo = preview.releaseInfo
        runtime = nil
        genres = nil
        imdbRating = preview.imdbRating
        videos = nil
    }
}

struct MetaVideo: Codable, Identifiable, Hashable {
    let id: String
    let title: String?
    let season: Int?
    let episode: Int?

    var label: String {
        if let episode {
            return "\(episode). \(title ?? "Episode")"
        }
        return title ?? "Episode"
    }
}

struct StreamItem: Codable, Identifiable, Hashable {
    struct BehaviorHints: Codable, Hashable {
        let notWebReady: Bool?
        let videoHash: String?
        let videoSize: Double?
        let filename: String?

        private enum CodingKeys: String, CodingKey {
            case notWebReady, videoHash, videoSize, filename
        }

        /// Addons send these hints in whatever type they like, so a mismatched one is dropped rather than failing the stream list.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            notWebReady = try? container.decodeIfPresent(Bool.self, forKey: .notWebReady)
            videoHash = try? container.decodeIfPresent(String.self, forKey: .videoHash)
            videoSize = try? container.decodeIfPresent(Double.self, forKey: .videoSize)
            filename = try? container.decodeIfPresent(String.self, forKey: .filename)
        }
    }

    let name: String?
    let title: String?
    let description: String?
    let url: String?
    let infoHash: String?
    let ytId: String?
    let externalUrl: String?
    let behaviorHints: BehaviorHints?

    var id: String {
        [url, infoHash, ytId, externalUrl, name, title].compactMap { $0 }.joined(separator: "|")
    }

    var streamURL: URL? {
        guard let url, let link = URL(string: url), ["http", "https"].contains(link.scheme ?? "") else {
            return nil
        }
        return link
    }

    /// How likely a Chromecast's default receiver is to play this stream, judged from its address and container.
    var playability: CastPlayability {
        guard let link = streamURL else { return .unsupported }
        if behaviorHints?.notWebReady == true { return .unsupported }
        switch link.pathExtension.lowercased() {
        case "avi", "wmv", "flv":
            return .unsupported
        case "mp4", "m4v", "webm", "m3u8":
            let text = [name, title].compactMap { $0 }.joined(separator: " ").lowercased()
            let heavyCodec = text.contains("hevc") || text.contains("x265") || text.contains("10bit")
            return heavyCodec ? .uncertain : .ready
        default:
            return .uncertain
        }
    }

    var contentType: String {
        switch streamURL?.pathExtension.lowercased() ?? "" {
        case "m3u8": return "application/x-mpegURL"
        case "webm": return "video/webm"
        case "mkv": return "video/x-matroska"
        case "ts": return "video/mp2t"
        default: return "video/mp4"
        }
    }
}

enum CastPlayability: Equatable {
    case ready
    case uncertain
    case unsupported

    var label: String {
        switch self {
        case .ready: return "Chromecast ready"
        case .uncertain: return "May not play"
        case .unsupported: return "Won't cast"
        }
    }
}

struct PlaybackRequest: Identifiable {
    let id = UUID()
    let url: URL
    let contentType: String
    let target: WatchTarget
}

/// An episode that follows the one being cast, with the stream it plays and the subtitles it offers,
/// so the Chromecast can play on without the phone.
struct QueuedEpisode {
    let request: PlaybackRequest
    let subtitles: [SubtitleOption]
}

/// The movie or episode being played, so its progress can be saved against it.
struct WatchTarget: Codable, Hashable {
    let type: String
    let videoID: String
    let title: String
    let subtitle: String?
    let posterURL: URL?
    /// Where an episode sits in its series, so the episodes after it can be queued on the TV and offered next.
    let seriesID: String?
    let season: Int?
    let episode: Int?

    init(
        type: String,
        videoID: String,
        title: String,
        subtitle: String? = nil,
        posterURL: URL? = nil,
        seriesID: String? = nil,
        season: Int? = nil,
        episode: Int? = nil
    ) {
        self.type = type
        self.videoID = videoID
        self.title = title
        self.subtitle = subtitle
        self.posterURL = posterURL
        self.seriesID = seriesID
        self.season = season
        self.episode = episode
    }
}

extension WatchTarget {
    private static let castKey = "watchTarget"

    /// Sent inside the Cast media item, so the status updates from the Chromecast name the title playing.
    var castCustomData: [String: String]? {
        guard let data = try? JSONEncoder().encode(self), let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return [Self.castKey: text]
    }

    init?(castCustomData: Any?) {
        guard let dictionary = castCustomData as? [String: Any],
              let text = dictionary[Self.castKey] as? String,
              let data = text.data(using: .utf8),
              let target = try? JSONDecoder().decode(WatchTarget.self, from: data) else {
            return nil
        }
        self = target
    }
}

/// A movie or episode that has been played and not yet watched to the end.
struct WatchProgress: Codable, Identifiable, Hashable {
    let target: WatchTarget
    let position: TimeInterval
    let duration: TimeInterval

    var id: String { target.videoID }

    var fraction: Double {
        min(max(position / duration, 0), 1)
    }

    var timeLeftText: String {
        let minutes = Int(max(duration - position, 0) / 60)
        guard minutes > 0 else { return "Less than 1 min left" }
        let hours = minutes / 60
        let rest = minutes % 60
        return hours > 0 ? "\(hours)h \(rest)m left" : "\(rest)m left"
    }
}


private extension KeyedDecodingContainer {
    /// Addons send years and ratings as text or as numbers.
    func looseText(_ key: Key) -> String? {
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            return text
        }
        if let number = try? decodeIfPresent(Double.self, forKey: key) {
            return number.rounded() == number ? String(Int(number)) : String(number)
        }
        return nil
    }
}

extension MetaPreview {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(String.self, forKey: .type)
        name = try container.decode(String.self, forKey: .name)
        poster = try container.decodeIfPresent(String.self, forKey: .poster)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        releaseInfo = container.looseText(.releaseInfo)
        imdbRating = container.looseText(.imdbRating)
    }
}

extension MetaDetail {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(String.self, forKey: .type)
        name = try container.decode(String.self, forKey: .name)
        poster = try container.decodeIfPresent(String.self, forKey: .poster)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        releaseInfo = container.looseText(.releaseInfo)
        runtime = container.looseText(.runtime)
        genres = try container.decodeIfPresent([String].self, forKey: .genres)
        imdbRating = container.looseText(.imdbRating)
        videos = try container.decodeIfPresent([MetaVideo].self, forKey: .videos)
    }
}


/// A subtitle file an addon offers for a video.
struct SubtitleOption: Decodable, Hashable {
    let url: String
    let lang: String?
    let label: String?

    /// The Chromecast's default receiver shows only WebVTT, fetched by the TV itself, so other files are not offered.
    var castURL: URL? {
        guard let link = URL(string: url), ["http", "https"].contains(link.scheme ?? ""),
              link.pathExtension.lowercased() == "vtt" else { return nil }
        return link
    }
}
