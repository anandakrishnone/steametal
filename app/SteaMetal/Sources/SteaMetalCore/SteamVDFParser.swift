import Foundation

// MARK: - Pure-Swift Valve KeyValues (VDF / ACF) Recursive Parser

public indirect enum SteamVDFNode: Sendable, Equatable {
    case string(String)
    case object([String: SteamVDFNode])

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: SteamVDFNode]? {
        if case .object(let dict) = self { return dict }
        return nil
    }

    /// Case-insensitive child lookup matching Valve's KeyValues semantics.
    public subscript(ci key: String) -> SteamVDFNode? {
        guard case .object(let dict) = self else { return nil }
        if let direct = dict[key] { return direct }
        let target = key.lowercased()
        for (k, v) in dict where k.lowercased() == target {
            return v
        }
        return nil
    }
}

public struct SteamLibraryFolderEntry: Sendable, Equatable {
    public let path: URL
    public let mountedAppIDs: Set<String>

    public init(path: URL, mountedAppIDs: Set<String> = []) {
        self.path = path
        self.mountedAppIDs = mountedAppIDs
    }

    public var steamappsURL: URL {
        if path.lastPathComponent.lowercased() == "steamapps" {
            return path
        }
        return path.appendingPathComponent("steamapps")
    }
}

public struct SteamAppManifest: Sendable, Equatable {
    public let appID: String
    public let name: String
    public let stateFlags: Int
    public let installDir: String
    public let sizeOnDiskBytes: UInt64
    public let bytesDownloaded: UInt64
    public let bytesToDownload: UInt64
    public let lastPlayedEpoch: TimeInterval
    public let lastOwnerSteamID: String?
    public let steamappsURL: URL

    public init(
        appID: String,
        name: String,
        stateFlags: Int,
        installDir: String,
        sizeOnDiskBytes: UInt64,
        bytesDownloaded: UInt64 = 0,
        bytesToDownload: UInt64 = 0,
        lastPlayedEpoch: TimeInterval = 0,
        lastOwnerSteamID: String? = nil,
        steamappsURL: URL
    ) {
        self.appID = appID
        self.name = name
        self.stateFlags = stateFlags
        self.installDir = installDir
        self.sizeOnDiskBytes = sizeOnDiskBytes
        self.bytesDownloaded = bytesDownloaded
        self.bytesToDownload = bytesToDownload
        self.lastPlayedEpoch = lastPlayedEpoch
        self.lastOwnerSteamID = lastOwnerSteamID
        self.steamappsURL = steamappsURL
    }

    /// Steam StateFlags bit 4 indicates StateFullyInstalled.
    public var isFullyInstalled: Bool {
        (stateFlags & 4) != 0
    }

    /// Steam StateFlags bit 2 (UpdateRequired) or bit 1024/2048 (UpdateRunning/Downloading).
    public var isDownloadingOrUpdating: Bool {
        (stateFlags & (2 | 1024 | 2048)) != 0 || (bytesToDownload > 0 && bytesDownloaded < bytesToDownload)
    }

    public var downloadProgress: Double {
        if bytesToDownload > 0 {
            return max(0.0, min(1.0, Double(bytesDownloaded) / Double(bytesToDownload)))
        }
        return isFullyInstalled ? 1.0 : 0.0
    }
}

public struct SteamLocalUserRecord: Sendable, Equatable {
    public let steamID: String
    public let accountName: String
    public let personaName: String
    public let mostRecent: Bool
    public let timestamp: TimeInterval

    public init(
        steamID: String,
        accountName: String,
        personaName: String,
        mostRecent: Bool,
        timestamp: TimeInterval
    ) {
        self.steamID = steamID
        self.accountName = accountName
        self.personaName = personaName
        self.mostRecent = mostRecent
        self.timestamp = timestamp
    }
}

public struct SteamLocalAppUsage: Sendable, Equatable {
    public let appID: String
    public let lastPlayedEpoch: TimeInterval
    public let playtimeMinutes: Int

    public init(appID: String, lastPlayedEpoch: TimeInterval, playtimeMinutes: Int = 0) {
        self.appID = appID
        self.lastPlayedEpoch = lastPlayedEpoch
        self.playtimeMinutes = playtimeMinutes
    }
}

public enum SteamAppFilter {
    /// Non-game Steam runtimes, Proton compatibility tools, and common redistributables.
    public static let excludedToolAppIDs: Set<String> = [
        "228980",  // Steamworks Common Redistributables
        "1070560", // Steam Linux Runtime 1.0 (scout)
        "1391110", // Steam Linux Runtime 2.0 (soldier)
        "1628350", // Steam Linux Runtime 3.0 (sniper)
        "1493710", // Proton Experimental
        "1887720", // Proton 7.0
        "250820",  // SteamVR
        "1007"     // Steamworks SDK Redist
    ]

    public static func isNonGameTool(appID: String, name: String) -> Bool {
        if excludedToolAppIDs.contains(appID) {
            return true
        }
        let lower = name.lowercased()
        let blockedKeywords = [
            "redistributables",
            "steam linux runtime",
            "steamworks common",
            "steamvr",
            "proton "
        ]
        for keyword in blockedKeywords {
            if lower.contains(keyword) {
                return true
            }
        }
        return lower == "proton"
    }
}

public enum SteamVDFParser {
    private enum Token {
        case text(String)
        case openBrace
        case closeBrace
    }

    public static func parse(_ raw: String) -> SteamVDFNode {
        let tokens = tokenize(raw)
        var index = 0
        let root = parseObject(tokens: tokens, index: &index, untilClosingBrace: false)
        return .object(root)
    }

    public static func parseLibraryFolders(_ raw: String) -> [SteamLibraryFolderEntry] {
        let root = parse(raw)
        let container = root[ci: "libraryfolders"]?.objectValue ?? root.objectValue ?? [:]
        var entries: [SteamLibraryFolderEntry] = []

        for (key, node) in container.sorted(by: { $0.key < $1.key }) {
            if let directPath = node.stringValue, Int(key) != nil {
                entries.append(SteamLibraryFolderEntry(path: normalizeSteamPath(directPath)))
                continue
            }
            guard let dict = node.objectValue else { continue }
            guard let pathVal = SteamVDFNode.object(dict)[ci: "path"]?.stringValue, !pathVal.isEmpty else {
                continue
            }
            let appIDs = Set(SteamVDFNode.object(dict)[ci: "apps"]?.objectValue?.keys.map { String($0) } ?? [])
            entries.append(SteamLibraryFolderEntry(path: normalizeSteamPath(pathVal), mountedAppIDs: appIDs))
        }
        return entries
    }

    public static func parseAppManifest(_ raw: String, steamappsURL: URL) -> SteamAppManifest? {
        let root = parse(raw)
        guard let state = root[ci: "AppState"] ?? (root.objectValue?.isEmpty == false ? root : nil) else {
            return nil
        }
        guard let appID = state[ci: "appid"]?.stringValue, !appID.isEmpty else {
            return nil
        }
        let name = state[ci: "name"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Steam App \(appID)"
        let flags = Int(state[ci: "StateFlags"]?.stringValue ?? "") ?? 0
        let installDir = state[ci: "installdir"]?.stringValue ?? ""
        let sizeBytes = UInt64(state[ci: "SizeOnDisk"]?.stringValue ?? "") ?? 0
        let downloaded = UInt64(state[ci: "BytesDownloaded"]?.stringValue ?? "") ?? 0
        let toDownload = UInt64(state[ci: "BytesToDownload"]?.stringValue ?? "") ?? 0
        let lastPlayed = TimeInterval(state[ci: "LastPlayed"]?.stringValue ?? "") ?? 0
        let lastOwner = state[ci: "LastOwner"]?.stringValue

        return SteamAppManifest(
            appID: appID,
            name: name,
            stateFlags: flags,
            installDir: installDir,
            sizeOnDiskBytes: sizeBytes,
            bytesDownloaded: downloaded,
            bytesToDownload: toDownload,
            lastPlayedEpoch: lastPlayed,
            lastOwnerSteamID: lastOwner,
            steamappsURL: steamappsURL
        )
    }

    public static func parseLoginUsers(_ raw: String) -> [SteamLocalUserRecord] {
        let root = parse(raw)
        let users = root[ci: "users"]?.objectValue ?? root.objectValue ?? [:]
        var records: [SteamLocalUserRecord] = []

        for (steamID, node) in users {
            guard steamID.allSatisfy(\.isNumber), !steamID.isEmpty else { continue }
            let account = node[ci: "AccountName"]?.stringValue ?? ""
            let persona = node[ci: "PersonaName"]?.stringValue ?? account
            let mostRecent = (node[ci: "MostRecent"]?.stringValue ?? "0") == "1"
            let ts = TimeInterval(node[ci: "Timestamp"]?.stringValue ?? "") ?? 0
            records.append(SteamLocalUserRecord(
                steamID: steamID,
                accountName: account,
                personaName: persona,
                mostRecent: mostRecent,
                timestamp: ts
            ))
        }

        return records.sorted { lhs, rhs in
            if lhs.mostRecent != rhs.mostRecent { return lhs.mostRecent }
            return lhs.timestamp > rhs.timestamp
        }
    }

    /// Extracts local Steam `LastPlayed` and `Playtime` records from `userdata/<id>/config/localconfig.vdf`.
    public static func parseLocalConfigApps(_ raw: String) -> [String: SteamLocalAppUsage] {
        let root = parse(raw)
        let store = root[ci: "UserLocalConfigStore"] ?? root
        guard let appsNode = store[ci: "Software"]?[ci: "Valve"]?[ci: "Steam"]?[ci: "apps"]?.objectValue else {
            return [:]
        }
        var result: [String: SteamLocalAppUsage] = [:]
        for (appID, node) in appsNode {
            guard appID.allSatisfy(\.isNumber), !appID.isEmpty else { continue }
            let lastPlayed = TimeInterval(node[ci: "LastPlayed"]?.stringValue ?? "") ?? 0
            let playtime = Int(node[ci: "Playtime"]?.stringValue ?? "") ?? 0
            if lastPlayed > 0 || playtime > 0 {
                result[appID] = SteamLocalAppUsage(
                    appID: appID,
                    lastPlayedEpoch: lastPlayed,
                    playtimeMinutes: playtime
                )
            }
        }
        return result
    }

    /// Scans all `appmanifest_*.acf` files in a `steamapps` folder cleanly.
    public static func scanManifests(in steamappsURL: URL) -> [SteamAppManifest] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: steamappsURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var manifests: [SteamAppManifest] = []
        for url in items {
            let file = url.lastPathComponent
            guard file.hasPrefix("appmanifest_") && file.hasSuffix(".acf") else { continue }
            guard let text = try? String(contentsOf: url, encoding: .utf8),
                  let parsed = parseAppManifest(text, steamappsURL: steamappsURL) else {
                continue
            }
            manifests.append(parsed)
        }
        return manifests
    }

    // MARK: - Zero-Copy UTF-8 Byte Tokenizer & Recursive Descent

    private static func tokenize(_ raw: String) -> [Token] {
        let bytes = Array(raw.utf8)
        let count = bytes.count
        var idx = 0
        var tokens: [Token] = []
        tokens.reserveCapacity(max(16, count / 16))

        let space: UInt8 = 0x20
        let tab: UInt8 = 0x09
        let cr: UInt8 = 0x0D
        let lf: UInt8 = 0x0A
        let slash: UInt8 = 0x2F
        let openBrace: UInt8 = 0x7B
        let closeBrace: UInt8 = 0x7D
        let quote: UInt8 = 0x22
        let backslash: UInt8 = 0x5C
        let letterN: UInt8 = 0x6E
        let letterT: UInt8 = 0x74

        while idx < count {
            let b = bytes[idx]

            // Whitespace
            if b == space || b == tab || b == cr || b == lf {
                idx &+= 1
                continue
            }

            // Line comment `// ...`
            if b == slash && idx &+ 1 < count && bytes[idx &+ 1] == slash {
                idx &+= 2
                while idx < count && bytes[idx] != lf {
                    idx &+= 1
                }
                continue
            }

            if b == openBrace {
                tokens.append(.openBrace)
                idx &+= 1
                continue
            }
            if b == closeBrace {
                tokens.append(.closeBrace)
                idx &+= 1
                continue
            }

            if b == quote {
                idx &+= 1
                let start = idx
                var hasEscape = false
                while idx < count {
                    let ch = bytes[idx]
                    if ch == backslash && idx &+ 1 < count {
                        hasEscape = true
                        idx &+= 2
                        continue
                    }
                    if ch == quote {
                        break
                    }
                    idx &+= 1
                }
                let end = idx
                if idx < count && bytes[idx] == quote {
                    idx &+= 1
                }

                if !hasEscape {
                    tokens.append(.text(String(decoding: bytes[start..<end], as: UTF8.self)))
                } else {
                    var unescaped: [UInt8] = []
                    unescaped.reserveCapacity(end - start)
                    var j = start
                    while j < end {
                        let ch = bytes[j]
                        if ch == backslash && j &+ 1 < end {
                            let esc = bytes[j &+ 1]
                            switch esc {
                            case quote: unescaped.append(quote)
                            case backslash: unescaped.append(backslash)
                            case letterN: unescaped.append(lf)
                            case letterT: unescaped.append(tab)
                            default: unescaped.append(esc)
                            }
                            j &+= 2
                            continue
                        }
                        unescaped.append(ch)
                        j &+= 1
                    }
                    tokens.append(.text(String(decoding: unescaped, as: UTF8.self)))
                }
                continue
            }

            // Unquoted token
            let start = idx
            while idx < count {
                let ch = bytes[idx]
                if ch == space || ch == tab || ch == cr || ch == lf || ch == openBrace || ch == closeBrace || ch == quote {
                    break
                }
                idx &+= 1
            }
            if idx > start {
                tokens.append(.text(String(decoding: bytes[start..<idx], as: UTF8.self)))
            }
        }
        return tokens
    }

    private static func parseObject(
        tokens: [Token],
        index: inout Int,
        untilClosingBrace: Bool
    ) -> [String: SteamVDFNode] {
        var result: [String: SteamVDFNode] = [:]
        while index < tokens.count {
            switch tokens[index] {
            case .closeBrace:
                if untilClosingBrace {
                    index += 1
                }
                return result

            case .openBrace:
                index += 1
                _ = parseObject(tokens: tokens, index: &index, untilClosingBrace: true)

            case .text(let key):
                index += 1
                guard index < tokens.count else { return result }
                switch tokens[index] {
                case .text(let value):
                    index += 1
                    result[key] = .string(value)
                case .openBrace:
                    index += 1
                    let child = parseObject(tokens: tokens, index: &index, untilClosingBrace: true)
                    result[key] = .object(child)
                case .closeBrace:
                    return result
                }
            }
        }
        return result
    }

    private static func normalizeSteamPath(_ rawPath: String) -> URL {
        let cleaned = rawPath.replacingOccurrences(of: "\\\\", with: "/")
            .replacingOccurrences(of: "\\", with: "/")
        return URL(fileURLWithPath: cleaned)
    }
}
