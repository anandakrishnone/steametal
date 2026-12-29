import Foundation
import Security
import os

// MARK: - Persistent Steam Auth Session & macOS Keychain Storage

public struct SteamAuthSession: Sendable, Equatable, Codable {
    public let steamID: String
    public let accountName: String
    public let refreshToken: String
    public let accessToken: String
    public let savedAt: Date

    public init(
        steamID: String,
        accountName: String,
        refreshToken: String,
        accessToken: String,
        savedAt: Date = Date()
    ) {
        self.steamID = steamID
        self.accountName = accountName
        self.refreshToken = refreshToken
        self.accessToken = accessToken
        self.savedAt = savedAt
    }

    public func isAccessTokenExpired(now: Date = Date(), leewaySeconds: TimeInterval = 120) -> Bool {
        guard !accessToken.isEmpty else { return true }
        guard let payload = SteamJWTPayload.decode(token: accessToken),
              let exp = payload.exp else {
            return false
        }
        return now.timeIntervalSince1970 >= (exp - leewaySeconds)
    }

    public func withUpdatedAccessToken(_ newAccessToken: String) -> SteamAuthSession {
        SteamAuthSession(
            steamID: steamID,
            accountName: accountName,
            refreshToken: refreshToken,
            accessToken: newAccessToken,
            savedAt: Date()
        )
    }
}

public protocol SteamSessionStoring: Sendable {
    func load() -> SteamAuthSession?
    func save(_ session: SteamAuthSession) throws
    func clear() throws
}

public enum SteamKeychainError: Error, Sendable, Equatable {
    case encodingFailed
    case osStatus(Int32)
}

/// Persists the signed-in Steam session securely in the macOS Keychain (`kSecClassGenericPassword`)
/// with an owner-only (`0600`) Application Support fallback so ad-hoc beta upgrades never drop sessions.
public struct SteamKeychainStore: SteamSessionStoring {
    public static let defaultService = "in.airaai.steametal.steam-session"
    public static let defaultAccount = "primary"

    public let service: String
    public let account: String
    public let fallbackFileURL: URL?

    public init(
        service: String = SteamKeychainStore.defaultService,
        account: String = SteamKeychainStore.defaultAccount,
        fallbackFileURL: URL? = SteamKeychainStore.defaultFallbackFileURL()
    ) {
        self.service = service
        self.account = account
        self.fallbackFileURL = fallbackFileURL
    }

    public static func defaultFallbackFileURL(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory
            .appendingPathComponent("Library/Application Support/SteaMetal", isDirectory: true)
            .appendingPathComponent("session.json")
    }

    public func load() -> SteamAuthSession? {
        // Prefer the owner-only (0600) local session file when present so ad-hoc beta upgrades
        // never trigger a macOS SecurityAgent Keychain password prompt on CDHash changes.
        if let fileSession = loadFromFallbackFile() {
            return fileSession
        }
        guard let keychainSession = loadFromKeychain() else {
            return nil
        }
        // One-time seamless migration from legacy Keychain-only beta installs to 0600 local store.
        if let data = try? JSONEncoder().encode(keychainSession) {
            _ = saveToFallbackFile(data)
        }
        return keychainSession
    }

    public func save(_ session: SteamAuthSession) throws {
        guard let data = try? JSONEncoder().encode(session) else {
            throw SteamKeychainError.encodingFailed
        }

        let wroteFallback = saveToFallbackFile(data)

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let updateAttrs: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttrs as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecSuccess || wroteFallback {
                return
            }
            throw SteamKeychainError.osStatus(addStatus)
        }

        // Ad-hoc rebuild CDHash ACL mismatch on update: recreate the Keychain item cleanly
        _ = SecItemDelete(baseQuery as CFDictionary)
        var recreateQuery = baseQuery
        recreateQuery[kSecValueData as String] = data
        recreateQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let recreateStatus = SecItemAdd(recreateQuery as CFDictionary, nil)
        if recreateStatus == errSecSuccess || wroteFallback {
            return
        }
        throw SteamKeychainError.osStatus(updateStatus)
    }

    public func clear() throws {
        if let fallbackFileURL {
            try? FileManager.default.removeItem(at: fallbackFileURL)
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw SteamKeychainError.osStatus(status)
        }
    }

    private func loadFromKeychain() -> SteamAuthSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(SteamAuthSession.self, from: data)
    }

    private func loadFromFallbackFile() -> SteamAuthSession? {
        guard let fallbackFileURL,
              let data = try? Data(contentsOf: fallbackFileURL) else {
            return nil
        }
        return try? JSONDecoder().decode(SteamAuthSession.self, from: data)
    }

    @discardableResult
    private func saveToFallbackFile(_ data: Data) -> Bool {
        guard let fallbackFileURL else { return false }
        let dir = fallbackFileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: fallbackFileURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fallbackFileURL.path)
            var mutableURL = fallbackFileURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? mutableURL.setResourceValues(values)
            return true
        } catch {
            return false
        }
    }
}

/// Deterministic in-memory session store used by unit tests and offline Retina snapshots.
public final class InMemorySteamSessionStore: SteamSessionStoring {
    private let state: OSAllocatedUnfairLock<SteamAuthSession?>

    public init(initialSession: SteamAuthSession? = nil) {
        self.state = OSAllocatedUnfairLock(initialState: initialSession)
    }

    public func load() -> SteamAuthSession? {
        state.withLock { $0 }
    }

    public func save(_ session: SteamAuthSession) throws {
        state.withLock { $0 = session }
    }

    public func clear() throws {
        state.withLock { $0 = nil }
    }
}
