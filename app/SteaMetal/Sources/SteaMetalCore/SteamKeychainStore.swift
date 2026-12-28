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

/// Persists the signed-in Steam session securely in the macOS Keychain (`kSecClassGenericPassword`).
public struct SteamKeychainStore: SteamSessionStoring {
    public static let defaultService = "in.airaai.steametal.steam-session"
    public static let defaultAccount = "primary"

    public let service: String
    public let account: String

    public init(
        service: String = SteamKeychainStore.defaultService,
        account: String = SteamKeychainStore.defaultAccount
    ) {
        self.service = service
        self.account = account
    }

    public func load() -> SteamAuthSession? {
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

    public func save(_ session: SteamAuthSession) throws {
        guard let data = try? JSONEncoder().encode(session) else {
            throw SteamKeychainError.encodingFailed
        }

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
            if addStatus != errSecSuccess {
                throw SteamKeychainError.osStatus(addStatus)
            }
            return
        }
        throw SteamKeychainError.osStatus(updateStatus)
    }

    public func clear() throws {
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
