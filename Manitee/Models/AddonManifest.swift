//
//  AddonManifest.swift
//  Manitee
//

import Foundation

struct AddonManifest: Decodable {
    let id: String
    let name: String
    let description: String?
    let version: String?
    let types: [String]?
    let idPrefixes: [String]?
    let catalogs: [CatalogDefinition]
    let resources: [ResourceDefinition]
    let behaviorHints: BehaviorHints?
    let config: [ConfigField]?

    struct BehaviorHints: Decodable {
        let configurable: Bool?
    }

    /// A field an addon asks for on its own settings page.
    struct ConfigField: Decodable {
        let key: String?
    }

    struct CatalogDefinition: Decodable {
        struct Extra: Decodable {
            let name: String
            let isRequired: Bool?
        }

        let type: String
        let id: String
        let name: String?
        let extra: [Extra]?
        let extraRequired: [String]?
        let extraSupported: [String]?

        /// A catalog can be listed on its own when it needs no required arguments such as a genre.
        var canBrowseWithoutArguments: Bool {
            (extraRequired ?? []).isEmpty && !(extra ?? []).contains(where: { $0.isRequired == true })
        }

        var supportsSearch: Bool {
            (extraSupported ?? []).contains("search") || (extra ?? []).contains(where: { $0.name == "search" })
        }
    }

    /// A resource is either a plain name ("catalog") or an object with its own types and id prefixes.
    struct ResourceDefinition: Decodable {
        let name: String
        let types: [String]?
        let idPrefixes: [String]?

        init(from decoder: Decoder) throws {
            if let short = try? decoder.singleValueContainer().decode(String.self) {
                name = short
                types = nil
                idPrefixes = nil
            } else {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                name = try container.decode(String.self, forKey: .name)
                types = try container.decodeIfPresent([String].self, forKey: .types)
                idPrefixes = try container.decodeIfPresent([String].self, forKey: .idPrefixes)
            }
        }

        private enum CodingKeys: String, CodingKey {
            case name, types, idPrefixes
        }
    }

    func handles(_ resource: String, type: String, id: String) -> Bool {
        resources.contains { definition in
            guard definition.name == resource else { return false }
            guard (definition.types ?? types ?? []).contains(type) else { return false }
            guard let prefixes = definition.idPrefixes ?? idPrefixes else { return true }
            return prefixes.contains { id.hasPrefix($0) }
        }
    }

    /// What the addon gives the app, in the words its page shows, in a fixed order.
    var provides: [String] {
        var given = Set<String>()
        if !catalogs.isEmpty {
            given.insert("Catalogs")
        }
        for resource in resources {
            switch resource.name {
            case "catalog": given.insert("Catalogs")
            case "meta": given.insert("Details")
            case "stream": given.insert("Streams")
            case "subtitles": given.insert("Subtitles")
            case "library": given.insert("Watched status")
            default: given.insert(resource.name.capitalized)
            }
        }
        return ["Catalogs", "Details", "Streams", "Subtitles", "Watched status"].filter(given.contains)
    }

    /// Whether the addon keeps its own settings on its site, which its page opens.
    var hasSettings: Bool {
        behaviorHints?.configurable == true || !(config ?? []).isEmpty
    }
}
