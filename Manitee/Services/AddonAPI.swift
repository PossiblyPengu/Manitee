//
//  AddonAPI.swift
//  Manitee
//

import Foundation

enum AddonError: LocalizedError {
    case invalidAddress
    case badStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            return "That isn't an addon address. Paste the link that ends in manifest.json."
        case .badStatus(let code):
            return "The addon answered with status \(code)."
        }
    }
}

/// Talks to addons over the Stremio addon protocol: manifest, catalog, meta and stream resources.
enum AddonAPI {
    private struct MetasResponse: Decodable {
        let metas: [MetaPreview]
    }

    private struct MetaResponse: Decodable {
        let meta: MetaDetail?
    }

    private struct StreamsResponse: Decodable {
        let streams: [StreamItem]
    }

    private struct SubtitlesResponse: Decodable {
        let subtitles: [SubtitleOption]
    }

    /// Turns what the user pasted into the addon's base address, without manifest.json.
    static func normalizedBase(from input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("stremio://") {
            text = "https://" + String(text.dropFirst("stremio://".count))
        }
        if text.hasSuffix("/manifest.json") {
            text.removeLast("/manifest.json".count)
        }
        while text.hasSuffix("/") {
            text.removeLast()
        }
        guard let url = URL(string: text), let scheme = url.scheme, ["http", "https"].contains(scheme), url.host != nil else {
            return nil
        }
        return text
    }

    static func manifest(at base: String) async throws -> AddonManifest {
        try await fetch(AddonManifest.self, "\(base)/manifest.json")
    }

    static func catalog(base: String, type: String, id: String, search: String? = nil) async throws -> [MetaPreview] {
        let suffix = search.map { "/search=\(queryValue($0))" } ?? ""
        return try await fetch(MetasResponse.self, "\(base)/catalog/\(segment(type))/\(segment(id))\(suffix).json").metas
    }

    static func meta(base: String, type: String, id: String) async throws -> MetaDetail? {
        try await fetch(MetaResponse.self, "\(base)/meta/\(segment(type))/\(segment(id)).json").meta
    }

    static func streams(base: String, type: String, id: String, timeout: TimeInterval = 60) async throws -> [StreamItem] {
        try await fetch(StreamsResponse.self, "\(base)/stream/\(segment(type))/\(segment(id)).json", timeout: timeout).streams
    }

    /// Subtitles for a video, with the stream's file hash, size and name when it has them, so addons can match the right file.
    static func subtitles(base: String, type: String, videoID: String, hints: StreamItem.BehaviorHints?) async throws -> [SubtitleOption] {
        var parts: [String] = []
        if let hash = hints?.videoHash {
            parts.append("videoHash=\(queryValue(hash))")
        }
        if let size = hints?.videoSize, size.isFinite {
            parts.append("videoSize=\(Int64(size))")
        }
        if let filename = hints?.filename {
            parts.append("filename=\(queryValue(filename))")
        }
        let extra = parts.isEmpty ? "" : "/" + parts.joined(separator: "&")
        return try await fetch(SubtitlesResponse.self, "\(base)/subtitles/\(segment(type))/\(segment(videoID))\(extra).json", timeout: 8).subtitles
    }

    /// Tells an addon that keeps a library that a movie or episode was watched, or no longer is.
    /// The event names the series or the movie, and the episode's video id when it is one.
    static func library(base: String, type: String, id: String, videoID: String?, watched: Bool) async throws {
        var extra = ["action=\(watched ? "watched" : "unwatched")"]
        if let videoID {
            extra.append("videoId=\(queryValue(videoID))")
        }
        try await send("\(base)/library/\(segment(type))/\(segment(id))/\(extra.joined(separator: "&")).json")
    }

    private static func fetch<T: Decodable>(_ type: T.Type, _ urlString: String, timeout: TimeInterval = 60) async throws -> T {
        guard let url = URL(string: urlString) else { throw AddonError.invalidAddress }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: timeout))
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AddonError.badStatus(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Sends a request whose answer the app doesn't read, such as a library event.
    private static func send(_ urlString: String, timeout: TimeInterval = 20) async throws {
        guard let url = URL(string: urlString) else { throw AddonError.invalidAddress }
        let (_, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: timeout))
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AddonError.badStatus(http.statusCode)
        }
    }

    private static func segment(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }

    private static func queryValue(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
