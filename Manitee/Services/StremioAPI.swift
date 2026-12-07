//
//  StremioAPI.swift
//  Manitee
//

import Foundation

/// The Stremio account and library API.
enum StremioAPI {
    struct Account: Codable, Equatable {
        let email: String
        let authKey: String
    }

    struct LibraryItem: Decodable {
        let id: String?
        let name: String?
        let type: String?
        let poster: String?
        let year: String?
        let removed: Bool?
        let temp: Bool?

        private enum CodingKeys: String, CodingKey {
            case id = "_id", name, type, poster, year, removed, temp
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try? container.decodeIfPresent(String.self, forKey: .id)
            name = try? container.decodeIfPresent(String.self, forKey: .name)
            type = try? container.decodeIfPresent(String.self, forKey: .type)
            poster = try? container.decodeIfPresent(String.self, forKey: .poster)
            if let text = try? container.decodeIfPresent(String.self, forKey: .year) {
                year = text
            } else if let number = try? container.decodeIfPresent(Int.self, forKey: .year) {
                year = String(number)
            } else {
                year = nil
            }
            removed = try? container.decodeIfPresent(Bool.self, forKey: .removed)
            temp = try? container.decodeIfPresent(Bool.self, forKey: .temp)
        }

        var preview: MetaPreview? {
            guard let id, let name, let type, !id.isEmpty, !name.isEmpty,
                  !(removed ?? false), !(temp ?? false),
                  type == "movie" || type == "series" else {
                return nil
            }
            let image = poster?.isEmpty == false ? poster : nil
            return MetaPreview(
                id: id,
                type: type,
                name: name,
                poster: image,
                description: nil,
                releaseInfo: year,
                imdbRating: nil
            )
        }
    }

    static func login(email: String, password: String) async throws -> Account {
        let body = LoginBody(email: email, password: password)
        let auth: AuthResult = try await post("login", body: body)
        guard !auth.authKey.isEmpty else {
            throw StremioError.message("Stremio did not return a session.")
        }
        return Account(email: auth.user?.email ?? email, authKey: auth.authKey)
    }

    static func library(authKey: String) async throws -> [LibraryItem] {
        let body = LibraryBody(authKey: authKey)
        let items: [LibraryItem] = try await post("datastoreGet", body: body)
        return items
    }

    private struct LoginBody: Encodable {
        let type = "Login"
        let email: String
        let password: String
        let facebook = false
    }

    private struct LibraryBody: Encodable {
        let authKey: String
        let collection = "libraryItem"
        let ids: [String] = []
        let all = true
    }

    private struct AuthResult: Decodable {
        let authKey: String
        let user: User?

        struct User: Decodable {
            let email: String?
        }
    }

    private struct ErrorBody: Decodable {
        let message: String?
        let code: Int?
    }

    private struct Envelope<Value: Decodable>: Decodable {
        let result: Value?
        let error: ErrorBody?
    }

    private enum StremioError: LocalizedError {
        case message(String)

        var errorDescription: String? {
            switch self {
            case .message(let message):
                return message
            }
        }
    }

    private static func post<Body: Encodable, Value: Decodable>(_ method: String, body: Body) async throws -> Value {
        guard let url = URL(string: "https://api.strem.io/api/\(method)") else {
            throw StremioError.message("Stremio's address is not valid.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let envelope = try? JSONDecoder().decode(Envelope<Value>.self, from: data)
        if let message = envelope?.error?.message, !message.isEmpty {
            throw StremioError.message(message)
        }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw StremioError.message("Stremio could not be reached.")
        }
        guard let result = envelope?.result else {
            throw StremioError.message("Stremio sent an unexpected reply.")
        }
        return result
    }
}
