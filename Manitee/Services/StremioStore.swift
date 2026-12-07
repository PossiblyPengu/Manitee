//
//  StremioStore.swift
//  Manitee
//

import Foundation
import Security

/// The signed-in Stremio account and the library it syncs into Manitee.
@MainActor
final class StremioStore: ObservableObject {
    @Published private(set) var account: StremioAPI.Account?
    @Published private(set) var library: [MetaPreview] = []
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSynced: Date?
    @Published private(set) var errorMessage: String?

    private static let syncDateKey = "stremioLastSynced"
    private static let itemKey = "account"
    private let service: String

    init() {
        service = (Bundle.main.bundleIdentifier ?? "com.organizationName.Manitee") + ".stremio"
        account = Self.load(service: service)
        lastSynced = UserDefaults.standard.object(forKey: Self.syncDateKey) as? Date
    }

    var isSignedIn: Bool {
        account != nil
    }

    func signIn(email: String, password: String) async throws {
        let account = try await StremioAPI.login(email: email, password: password)
        try Self.save(account, service: service)
        self.account = account
        errorMessage = nil
        await sync()
    }

    func syncIfSignedIn() async {
        guard isSignedIn else { return }
        await sync()
    }

    func sync() async {
        guard let account, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let items = try await StremioAPI.library(authKey: account.authKey)
            library = items.compactMap(\.preview)
            lastSynced = Date()
            UserDefaults.standard.set(lastSynced, forKey: Self.syncDateKey)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        Self.clear(service: service)
        account = nil
        library = []
        lastSynced = nil
        errorMessage = nil
        UserDefaults.standard.removeObject(forKey: Self.syncDateKey)
    }

    private static func keychainQuery(service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemKey
        ]
    }

    private static func load(service: String) -> StremioAPI.Account? {
        var query = keychainQuery(service: service)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(StremioAPI.Account.self, from: data)
    }

    private static func save(_ account: StremioAPI.Account, service: String) throws {
        let data = try JSONEncoder().encode(account)
        SecItemDelete(keychainQuery(service: service) as CFDictionary)
        var attributes = keychainQuery(service: service)
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else {
            throw StremioKeychainError.saveFailed
        }
    }

    private static func clear(service: String) {
        SecItemDelete(keychainQuery(service: service) as CFDictionary)
    }
}

private enum StremioKeychainError: LocalizedError {
    case saveFailed

    var errorDescription: String? {
        "The Stremio session could not be saved in the iOS Keychain."
    }
}
