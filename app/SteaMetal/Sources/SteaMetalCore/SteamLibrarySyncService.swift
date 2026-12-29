import Foundation

// MARK: - Steam Library Sync Service (Local VDF/ACF + IPlayerService Cloud Merge + Artwork Cache)

public struct SteamOwnedGameRecord: Codable, Sendable, Equatable {
    public let appID: String
    public let name: String
    public let playtimeMinutes: Int
    public let lastPlayedEpoch: TimeInterval

    public init(
        appID: String,
        name: String,
        playtimeMinutes: Int = 0,
        lastPlayedEpoch: TimeInterval = 0
    ) {
        self.appID = appID
        self.name = name
        self.playtimeMinutes = playtimeMinutes
        self.lastPlayedEpoch = lastPlayedEpoch
    }
}

public enum SteamLibrarySyncError: Error, Sendable, Equatable {
    case unauthorized
    case httpStatus(Int)
}

/// Persists the last successful `IPlayerService/GetOwnedGames` snapshot to disk so offline launches
/// or transient Steam API failures never wipe owned non-installed games from the library.
public struct SteamOwnedLibraryCacheStore: Sendable {
    public struct CachedAccountSnapshot: Codable, Sendable, Equatable {
        public let steamID: String
        public let games: [SteamOwnedGameRecord]
        public let updatedAt: Date

        public init(steamID: String, games: [SteamOwnedGameRecord], updatedAt: Date = Date()) {
            self.steamID = steamID
            self.games = games
            self.updatedAt = updatedAt
        }
    }

    public let cacheURL: URL?

    public init(cacheURL: URL? = SteamOwnedLibraryCacheStore.defaultCacheURL()) {
        self.cacheURL = cacheURL
    }

    public static func defaultCacheURL(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory
            .appendingPathComponent("Library/Application Support/SteaMetal", isDirectory: true)
            .appendingPathComponent("owned-library-cache.json")
    }

    public func load(steamID: String?) -> [SteamOwnedGameRecord] {
        guard let cacheURL,
              let data = try? Data(contentsOf: cacheURL),
              let decoded = try? JSONDecoder().decode([String: CachedAccountSnapshot].self, from: data) else {
            return []
        }
        if let steamID, !steamID.isEmpty, let match = decoded[steamID] {
            return match.games
        }
        if let latest = decoded.values.sorted(by: { $0.updatedAt > $1.updatedAt }).first {
            return latest.games
        }
        return []
    }

    public func save(steamID: String, games: [SteamOwnedGameRecord]) {
        guard let cacheURL, !steamID.isEmpty, !games.isEmpty else { return }
        var map: [String: CachedAccountSnapshot] = [:]
        if let existing = try? Data(contentsOf: cacheURL),
           let decoded = try? JSONDecoder().decode([String: CachedAccountSnapshot].self, from: existing) {
            map = decoded
        }
        map[steamID] = CachedAccountSnapshot(steamID: steamID, games: games, updatedAt: Date())
        let dir = cacheURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let encoded = try? JSONEncoder().encode(map) {
            try? encoded.write(to: cacheURL, options: .atomic)
        }
    }

    public func clear(steamID: String? = nil) {
        guard let cacheURL else { return }
        if let steamID, !steamID.isEmpty {
            guard let existing = try? Data(contentsOf: cacheURL),
                  var decoded = try? JSONDecoder().decode([String: CachedAccountSnapshot].self, from: existing) else {
                return
            }
            decoded.removeValue(forKey: steamID)
            if decoded.isEmpty {
                try? FileManager.default.removeItem(at: cacheURL)
            } else if let encoded = try? JSONEncoder().encode(decoded) {
                try? encoded.write(to: cacheURL, options: .atomic)
            }
            return
        }
        try? FileManager.default.removeItem(at: cacheURL)
    }
}

public struct SteamLibrarySyncResult: Sendable, Equatable {
    public let games: [GameLibraryItem]
    public let updatedSession: SteamAuthSession?
    public let localAccountName: String?
    public let syncedFromCloud: Bool
    public let usedCachedCloudLibrary: Bool
    public let needsReauthentication: Bool
    public let localInstalledCount: Int
    public let cloudOwnedCount: Int
    public let cloudSyncNote: String?

    public init(
        games: [GameLibraryItem],
        updatedSession: SteamAuthSession? = nil,
        localAccountName: String? = nil,
        syncedFromCloud: Bool = false,
        usedCachedCloudLibrary: Bool = false,
        needsReauthentication: Bool = false,
        localInstalledCount: Int = 0,
        cloudOwnedCount: Int = 0,
        cloudSyncNote: String? = nil
    ) {
        self.games = games
        self.updatedSession = updatedSession
        self.localAccountName = localAccountName
        self.syncedFromCloud = syncedFromCloud
        self.usedCachedCloudLibrary = usedCachedCloudLibrary
        self.needsReauthentication = needsReauthentication
        self.localInstalledCount = localInstalledCount
        self.cloudOwnedCount = cloudOwnedCount
        self.cloudSyncNote = cloudSyncNote
    }
}

public protocol SteamLibrarySyncing: Sendable {
    func syncLibrary(
        session: SteamAuthSession?,
        authService: any SteamAuthServicing,
        hardware: MacHardwareSpec
    ) async -> SteamLibrarySyncResult
    func clearOwnedCache()
}

public extension SteamLibrarySyncing {
    func clearOwnedCache() {}
}

/// Deterministic offline sync service used by unit tests and snapshots.
public struct PreviewSteamLibrarySyncService: SteamLibrarySyncing {
    public let delayMs: Int
    public let fixedGames: [GameLibraryItem]?

    public init(delayMs: Int = 880, fixedGames: [GameLibraryItem]? = nil) {
        self.delayMs = delayMs
        self.fixedGames = fixedGames
    }

    public func syncLibrary(
        session: SteamAuthSession?,
        authService: any SteamAuthServicing,
        hardware: MacHardwareSpec
    ) async -> SteamLibrarySyncResult {
        if delayMs > 0 {
            try? await Task.sleep(for: .milliseconds(delayMs))
        }
        return SteamLibrarySyncResult(
            games: fixedGames ?? [],
            updatedSession: session,
            localAccountName: session?.accountName,
            syncedFromCloud: false
        )
    }
}

public struct LiveSteamLibrarySyncService: SteamLibrarySyncing {
    public static let ownedGamesEndpoint = URL(
        string: "https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/"
    )!

    public let homeDirectory: URL
    public let ownedCacheStore: SteamOwnedLibraryCacheStore
    private let session: URLSession

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        session: URLSession = .shared,
        ownedCacheStore: SteamOwnedLibraryCacheStore? = nil
    ) {
        self.homeDirectory = homeDirectory
        self.session = session
        self.ownedCacheStore = ownedCacheStore ?? SteamOwnedLibraryCacheStore(
            cacheURL: SteamOwnedLibraryCacheStore.defaultCacheURL(homeDirectory: homeDirectory)
        )
    }

    public func clearOwnedCache() {
        ownedCacheStore.clear()
    }

    public func syncLibrary(
        session authSession: SteamAuthSession?,
        authService: any SteamAuthServicing,
        hardware: MacHardwareSpec
    ) async -> SteamLibrarySyncResult {
        let paths = SteaMetalRuntimePaths.discover(homeDirectory: homeDirectory)
        let macSteamapps = homeDirectory.appendingPathComponent("Library/Application Support/Steam/steamapps")

        // 1. Discover local Windows (m4run), native macOS Steam, and external /Volumes/*/SteamLibrary installs
        let windowsManifests = scanAllSteamapps(rootSteamapps: paths.sharedSteamapps)
        var macManifests = scanAllSteamapps(rootSteamapps: macSteamapps)
        let externalDirs = discoverExternalSteamapps(excluding: [paths.sharedSteamapps, macSteamapps])
        for dir in externalDirs {
            macManifests.append(contentsOf: SteamVDFParser.scanManifests(in: dir))
        }

        // 1b. Read local Steam userdata `localconfig.vdf` for accurate offline LastPlayed & Playtime
        let localUsage = discoverLocalConfigUsage(paths: paths)

        // 2. Discover offline local Steam account if signed out
        let localUser = discoverLocalSteamUser(paths: paths)
        var effectiveSession = authSession
        var cloudGames: [SteamOwnedGameRecord] = []
        var syncedFromCloud = false
        var usedCachedCloudLibrary = false
        var needsReauthentication = false
        var cloudSyncNote: String? = nil

        // 3. Query IPlayerService/GetOwnedGames when a Steam session is present (with automatic 401 refresh retry)
        if var activeSession = authSession, !activeSession.steamID.isEmpty {
            var attemptedRefresh = false
            var refreshFailed = false

            if (activeSession.isAccessTokenExpired() || activeSession.accessToken.isEmpty),
               !activeSession.refreshToken.isEmpty {
                attemptedRefresh = true
                do {
                    let refreshed = try await authService.refreshAccessToken(
                        refreshToken: activeSession.refreshToken,
                        steamID: activeSession.steamID
                    )
                    if !refreshed.isEmpty {
                        activeSession = activeSession.withUpdatedAccessToken(refreshed)
                        effectiveSession = activeSession
                    } else {
                        refreshFailed = true
                    }
                } catch {
                    refreshFailed = true
                }
            }

            if !activeSession.accessToken.isEmpty {
                do {
                    cloudGames = try await fetchOwnedGames(
                        steamID: activeSession.steamID,
                        accessToken: activeSession.accessToken
                    )
                    syncedFromCloud = true
                } catch SteamLibrarySyncError.unauthorized {
                    if !attemptedRefresh, !activeSession.refreshToken.isEmpty {
                        do {
                            let refreshed = try await authService.refreshAccessToken(
                                refreshToken: activeSession.refreshToken,
                                steamID: activeSession.steamID
                            )
                            if !refreshed.isEmpty {
                                activeSession = activeSession.withUpdatedAccessToken(refreshed)
                                effectiveSession = activeSession
                                cloudGames = try await fetchOwnedGames(
                                    steamID: activeSession.steamID,
                                    accessToken: activeSession.accessToken
                                )
                                syncedFromCloud = true
                            } else {
                                needsReauthentication = true
                                cloudSyncNote = "Steam session expired; sign in again to refresh owned games."
                            }
                        } catch {
                            needsReauthentication = true
                            cloudSyncNote = "Steam session expired; sign in again to refresh owned games."
                        }
                    } else {
                        needsReauthentication = true
                        cloudSyncNote = "Steam session expired; sign in again to refresh owned games."
                    }
                } catch {
                    if refreshFailed {
                        needsReauthentication = true
                    }
                    cloudSyncNote = "Cloud sync skipped (\(error.localizedDescription)); using local Steam manifests."
                }
            } else {
                needsReauthentication = true
                cloudSyncNote = "Steam session expired; sign in again to refresh owned games."
            }

            if syncedFromCloud {
                if !cloudGames.isEmpty {
                    ownedCacheStore.save(steamID: activeSession.steamID, games: cloudGames)
                }
            } else {
                let cached = ownedCacheStore.load(steamID: activeSession.steamID)
                if !cached.isEmpty {
                    cloudGames = cached
                    usedCachedCloudLibrary = true
                    if needsReauthentication {
                        cloudSyncNote = "Steam session expired; showing \(cached.count) cached owned games until you sign in again."
                    } else {
                        cloudSyncNote = "Cloud sync unavailable; showing \(cached.count) cached owned games."
                    }
                }
            }
        } else {
            let cached = ownedCacheStore.load(steamID: localUser?.steamID)
            if !cached.isEmpty {
                cloudGames = cached
                usedCachedCloudLibrary = true
            }
        }

        let merged = Self.mergeAndSort(
            windowsManifests: windowsManifests,
            macManifests: macManifests,
            cloudGames: cloudGames,
            localUsage: localUsage,
            hardware: hardware,
            homeDirectory: homeDirectory
        )

        let installedCount = merged.filter(\.installed).count
        return SteamLibrarySyncResult(
            games: merged,
            updatedSession: effectiveSession,
            localAccountName: effectiveSession?.accountName ?? localUser?.personaName ?? localUser?.accountName,
            syncedFromCloud: syncedFromCloud,
            usedCachedCloudLibrary: usedCachedCloudLibrary,
            needsReauthentication: needsReauthentication,
            localInstalledCount: installedCount,
            cloudOwnedCount: cloudGames.count,
            cloudSyncNote: cloudSyncNote
        )
    }

    public func fetchOwnedGames(steamID: String, accessToken: String) async throws -> [SteamOwnedGameRecord] {
        var comps = URLComponents(url: Self.ownedGamesEndpoint, resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "access_token", value: accessToken),
            URLQueryItem(name: "steamid", value: steamID),
            URLQueryItem(name: "include_appinfo", value: "true"),
            URLQueryItem(name: "include_played_free_games", value: "true"),
            URLQueryItem(name: "format", value: "json")
        ]

        var req = URLRequest(url: comps.url!)
        req.httpMethod = "GET"
        req.timeoutInterval = 12.0

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw SteamLibrarySyncError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            throw SteamLibrarySyncError.httpStatus(http.statusCode)
        }

        struct OwnedPayload: Decodable {
            struct GameDTO: Decodable {
                let appid: Int
                let name: String?
                let playtime_forever: Int?
                let rtime_last_played: TimeInterval?
            }
            struct Body: Decodable {
                let games: [GameDTO]?
            }
            let response: Body
        }

        let decoded = try JSONDecoder().decode(OwnedPayload.self, from: data)
        return (decoded.response.games ?? []).compactMap { dto in
            let id = String(dto.appid)
            let name = (dto.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !SteamAppFilter.isNonGameTool(appID: id, name: name) else {
                return nil
            }
            return SteamOwnedGameRecord(
                appID: id,
                name: name,
                playtimeMinutes: dto.playtime_forever ?? 0,
                lastPlayedEpoch: dto.rtime_last_played ?? 0
            )
        }
    }

    /// Deterministic merge, playability scoring, and sorting across Windows Metal, native macOS, and Cloud libraries.
    public static func mergeAndSort(
        windowsManifests: [SteamAppManifest],
        macManifests: [SteamAppManifest],
        cloudGames: [SteamOwnedGameRecord],
        localUsage: [String: SteamLocalAppUsage] = [:],
        hardware: MacHardwareSpec,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        now: Date = Date()
    ) -> [GameLibraryItem] {
        var winByID: [String: SteamAppManifest] = [:]
        for m in windowsManifests where m.isFullyInstalled && !SteamAppFilter.isNonGameTool(appID: m.appID, name: m.name) {
            winByID[m.appID] = m
        }

        var macByID: [String: SteamAppManifest] = [:]
        for m in macManifests where m.isFullyInstalled && !SteamAppFilter.isNonGameTool(appID: m.appID, name: m.name) {
            macByID[m.appID] = m
        }

        var cloudByID: [String: SteamOwnedGameRecord] = [:]
        for c in cloudGames where !SteamAppFilter.isNonGameTool(appID: c.appID, name: c.name) {
            cloudByID[c.appID] = c
        }

        let allIDs = Set(winByID.keys).union(macByID.keys).union(cloudByID.keys)
        let catalogLookup = Dictionary(
            uniqueKeysWithValues: GameLibraryCatalog.defaultGames(resolveLocalArt: false).map { ($0.id, $0) }
        )

        var items: [GameLibraryItem] = []
        items.reserveCapacity(allIDs.count)

        for appID in allIDs {
            let win = winByID[appID]
            let mac = macByID[appID]
            let cloud = cloudByID[appID]
            let known = catalogLookup[appID]

            let title = win?.name ?? mac?.name ?? cloud?.name ?? known?.title ?? "Steam App \(appID)"
            let platform: GameInstallPlatform
            let manifest: SteamAppManifest?
            if let win {
                platform = .windowsMetal
                manifest = win
            } else if let mac {
                platform = .macOSNative
                manifest = mac
            } else {
                platform = .cloudOnly
                manifest = nil
            }
            let installed = platform != .cloudOnly

            let usage = localUsage[appID]
            let lastPlayed = max(
                win?.lastPlayedEpoch ?? 0,
                mac?.lastPlayedEpoch ?? 0,
                cloud?.lastPlayedEpoch ?? 0,
                usage?.lastPlayedEpoch ?? 0
            )
            let playtimeMinutes = max(cloud?.playtimeMinutes ?? 0, usage?.playtimeMinutes ?? 0)

            let knownOrCachedProfile = PlayabilityEngine.knownProfile(for: appID)
                ?? SteamStoreSpecService.shared.cachedProfile(for: appID)

            let sizeLabel: String = {
                if let bytes = manifest?.sizeOnDiskBytes, bytes > 0 {
                    return formatByteSize(bytes)
                }
                if let known { return known.sizeLabel }
                if let profile = knownOrCachedProfile, profile.installSizeGB > 0 {
                    return formatSizeGB(profile.installSizeGB)
                }
                return "Steam Library"
            }()

            let cover = known?.cover ?? syntheticCoverSpec(forAppID: appID)

            // Evaluate playability on real Apple Silicon hardware for accurate engine/FPS/resolution labels
            let probeItem = GameLibraryItem(
                id: appID,
                title: title,
                installed: installed,
                tag: installed ? "Installed" : "Owned",
                fpsLabel: known?.fpsLabel ?? "60 FPS",
                engineLabel: platform == .macOSNative ? "Native Metal" : (known?.engineLabel ?? "DXMT + MSync"),
                resolutionLabel: known?.resolutionLabel ?? "1080p",
                sizeLabel: sizeLabel,
                playedDetail: "",
                metaSummary: "",
                cover: cover,
                installPlatform: platform
            )
            let report = PlayabilityEngine.evaluate(
                game: probeItem,
                hardware: hardware,
                cachedStoreProfile: knownOrCachedProfile
            )

            let resolvedEngine = report.verdict == .unsupported
                ? "Blocked"
                : (platform == .macOSNative ? "Native Metal" : report.recommendedBackend)
            let resolvedFPS = report.verdict == .unsupported
                ? "Not Supported"
                : (report.predictedAvgFPS > 0 ? "\(report.predictedAvgFPS) FPS" : "60 FPS")
            let resolvedRes = report.recommendedResolution == "N/A" ? "1080p" : report.recommendedResolution
            let recency = formatRecency(lastPlayedEpoch: lastPlayed, installed: installed, playtimeMinutes: playtimeMinutes, now: now)
            let hasConcreteSize = GameLibraryItem.isConcreteSizeLabel(sizeLabel)
            let metaSummary = installed
                ? "\(resolvedEngine) · \(resolvedFPS)"
                : (hasConcreteSize ? sizeLabel : "")
            let tag = platform == .macOSNative ? "Native" : (installed ? "Metal" : "Owned")

            let heroURL = GameLibraryCatalog.discoverLocalArtworkURL(appId: appID, homeDirectory: homeDirectory)
            let logoURL = GameLibraryCatalog.discoverLocalLogoURL(appId: appID, homeDirectory: homeDirectory)
            let headerURL = GameLibraryCatalog.discoverLocalHeaderURL(appId: appID, homeDirectory: homeDirectory)

            items.append(GameLibraryItem(
                id: appID,
                title: title,
                installed: installed,
                tag: tag,
                fpsLabel: resolvedFPS,
                engineLabel: resolvedEngine,
                resolutionLabel: resolvedRes,
                sizeLabel: sizeLabel,
                playedDetail: recency,
                metaSummary: metaSummary,
                cover: cover,
                localArtworkURL: heroURL,
                localLogoURL: logoURL,
                localHeaderURL: headerURL,
                installPlatform: platform,
                installDirName: manifest?.installDir,
                installLibraryPath: manifest?.steamappsURL,
                lastPlayedEpoch: lastPlayed,
                playtimeMinutes: playtimeMinutes
            ))
        }

        // Deterministic sort:
        // 1. Installed & recently played (desc)
        // 2. Installed alphabetically
        // 3. Cloud recently played (desc)
        // 4. Cloud alphabetically
        return items.sorted { lhs, rhs in
            if lhs.installed != rhs.installed {
                return lhs.installed && !rhs.installed
            }
            let lhsPlayed = lhs.lastPlayedEpoch > 0
            let rhsPlayed = rhs.lastPlayedEpoch > 0
            if lhsPlayed != rhsPlayed {
                return lhsPlayed && !rhsPlayed
            }
            if lhsPlayed && lhs.lastPlayedEpoch != rhs.lastPlayedEpoch {
                return lhs.lastPlayedEpoch > rhs.lastPlayedEpoch
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    // MARK: - Helpers

    private func scanAllSteamapps(rootSteamapps: URL) -> [SteamAppManifest] {
        var directories: [URL] = [rootSteamapps]
        let vdfURL = rootSteamapps.appendingPathComponent("libraryfolders.vdf")
        if let raw = try? String(contentsOf: vdfURL, encoding: .utf8) {
            for entry in SteamVDFParser.parseLibraryFolders(raw) {
                let candidate = entry.steamappsURL
                if !directories.contains(candidate) {
                    directories.append(candidate)
                }
            }
        }
        var results: [SteamAppManifest] = []
        for dir in directories {
            results.append(contentsOf: SteamVDFParser.scanManifests(in: dir))
        }
        return results
    }

    private func discoverLocalSteamUser(paths: SteaMetalRuntimePaths) -> SteamLocalUserRecord? {
        let candidates = [
            paths.steamClientDir.appendingPathComponent("config/loginusers.vdf"),
            homeDirectory.appendingPathComponent("Library/Application Support/Steam/config/loginusers.vdf")
        ]
        for url in candidates {
            if let raw = try? String(contentsOf: url, encoding: .utf8),
               let first = SteamVDFParser.parseLoginUsers(raw).first {
                return first
            }
        }
        return nil
    }

    private func discoverLocalConfigUsage(paths: SteaMetalRuntimePaths) -> [String: SteamLocalAppUsage] {
        let fm = FileManager.default
        let userdataRoots = [
            homeDirectory.appendingPathComponent("Library/Application Support/Steam/userdata"),
            paths.steamClientDir.appendingPathComponent("userdata")
        ]
        var merged: [String: SteamLocalAppUsage] = [:]
        for root in userdataRoots {
            guard let userDirs = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for dir in userDirs {
                let cfgURL = dir.appendingPathComponent("config/localconfig.vdf")
                guard let raw = try? String(contentsOf: cfgURL, encoding: .utf8) else { continue }
                for (appID, entry) in SteamVDFParser.parseLocalConfigApps(raw) {
                    if let existing = merged[appID] {
                        merged[appID] = SteamLocalAppUsage(
                            appID: appID,
                            lastPlayedEpoch: max(existing.lastPlayedEpoch, entry.lastPlayedEpoch),
                            playtimeMinutes: max(existing.playtimeMinutes, entry.playtimeMinutes)
                        )
                    } else {
                        merged[appID] = entry
                    }
                }
            }
        }
        return merged
    }

    private func discoverExternalSteamapps(excluding existing: [URL]) -> [URL] {
        let fm = FileManager.default
        let volumesRoot = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        guard let vols = try? fm.contentsOfDirectory(
            at: volumesRoot,
            includingPropertiesForKeys: [.volumeIsLocalKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        let excludedPaths = Set(existing.map { $0.standardizedFileURL.path })
        var found: [URL] = []
        for vol in vols {
            let isLocal = (try? vol.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) ?? true
            guard isLocal else { continue }
            let candidates = [
                vol.appendingPathComponent("SteamLibrary/steamapps"),
                vol.appendingPathComponent("Steam/steamapps")
            ]
            for dir in candidates {
                let norm = dir.standardizedFileURL.path
                if !excludedPaths.contains(norm), fm.fileExists(atPath: norm) {
                    found.append(dir)
                }
            }
        }
        return found
    }

    /// Returns all readable local `steamapps` directories for live filesystem watching.
    public static func discoverWatchableSteamappsDirectories(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        let fm = FileManager.default
        let paths = SteaMetalRuntimePaths.discover(homeDirectory: homeDirectory)
        let roots = [
            paths.sharedSteamapps,
            homeDirectory.appendingPathComponent("Library/Application Support/Steam/steamapps")
        ]
        var dirs: [URL] = []
        var seen: Set<String> = []
        for root in roots {
            let norm = root.standardizedFileURL.path
            if fm.fileExists(atPath: norm), seen.insert(norm).inserted {
                dirs.append(root)
            }
            let vdfURL = root.appendingPathComponent("libraryfolders.vdf")
            if let raw = try? String(contentsOf: vdfURL, encoding: .utf8) {
                for entry in SteamVDFParser.parseLibraryFolders(raw) {
                    let sub = entry.steamappsURL
                    let subNorm = sub.standardizedFileURL.path
                    if fm.fileExists(atPath: subNorm), seen.insert(subNorm).inserted {
                        dirs.append(sub)
                    }
                }
            }
        }
        return dirs
    }

    public static func formatByteSize(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_073_741_824.0
        return formatSizeGB(gb)
    }

    public static func formatSizeGB(_ gb: Double) -> String {
        if gb >= 1.0 {
            return String(format: "%.1f GB", gb)
        }
        let mb = max(1.0, gb * 1024.0)
        return String(format: "%.0f MB", mb)
    }

    public static func formatRecency(
        lastPlayedEpoch: TimeInterval,
        installed: Bool,
        playtimeMinutes: Int,
        now: Date = Date()
    ) -> String {
        guard lastPlayedEpoch > 0 else {
            return installed ? "Not played yet" : "Not installed"
        }
        let elapsed = max(0, now.timeIntervalSince1970 - lastPlayedEpoch)
        let hours = Int(elapsed / 3600.0)
        let days = Int(elapsed / 86_400.0)
        let base: String
        if hours < 1 {
            base = "Last played just now"
        } else if hours < 24 {
            base = "Last played \(hours)h ago"
        } else if days == 1 {
            base = "Last played yesterday"
        } else if days < 14 {
            base = "Last played \(days) days ago"
        } else {
            let weeks = max(2, days / 7)
            base = "Last played \(weeks) weeks ago"
        }

        if playtimeMinutes >= 60 {
            let hrs = Double(playtimeMinutes) / 60.0
            return "\(base) · \(String(format: "%.1f hrs", hrs))"
        }
        return base
    }

    private static func syntheticCoverSpec(forAppID appID: String) -> GameCoverSpec {
        let motifs = GameCoverMotif.allCases
        let hash = abs(appID.hashValue)
        let motif = motifs[hash % motifs.count]
        let palettes: [(UInt32, UInt32, UInt32, UInt32)] = [
            (0x162238, 0x0A0E17, 0x4EA1FF, 0x34D399),
            (0x281726, 0x0E0A12, 0xF59E0B, 0xC084FC),
            (0x132620, 0x090F0D, 0x34D399, 0x60A5FA),
            (0x1E1B2E, 0x0B0B14, 0x818CF8, 0xF472B6),
            (0x231A16, 0x0E0B0A, 0xFB923C, 0x38BDF8)
        ]
        let p = palettes[hash % palettes.count]
        return GameCoverSpec(
            bgTopHex: p.0,
            bgBottomHex: p.1,
            accentPrimaryHex: p.2,
            accentSecondaryHex: p.3,
            motif: motif
        )
    }
}

// MARK: - Bounded-Concurrency Official Steam Artwork Disk Cache

public struct CachedSteamArtworkSet: Sendable, Equatable {
    public let appID: String
    public let heroURL: URL?
    public let logoURL: URL?
    public let headerURL: URL?
}

public actor SteamArtworkCache {
    public static let shared = SteamArtworkCache()
    public static let maxConcurrentDownloads = 4

    private let cacheDir: URL
    private let homeDirectory: URL
    private let session: URLSession
    private var inFlight: Set<String> = []

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        session: URLSession = .shared
    ) {
        self.homeDirectory = homeDirectory
        self.cacheDir = homeDirectory.appendingPathComponent(".m4run/art", isDirectory: true)
        self.session = session
    }

    public func ensureArtwork(
        for appIDs: [String],
        onCached: @escaping @Sendable (CachedSteamArtworkSet) -> Void
    ) async {
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        var pending: [String] = []
        for id in appIDs where !id.isEmpty && !inFlight.contains(id) {
            inFlight.insert(id)
            pending.append(id)
        }
        guard !pending.isEmpty else { return }

        let dir = cacheDir
        let home = homeDirectory
        let urlSession = session

        await withTaskGroup(of: (String, CachedSteamArtworkSet?).self) { group in
            var nextIdx = 0

            func enqueueNext() {
                guard nextIdx < pending.count else { return }
                let appID = pending[nextIdx]
                nextIdx += 1
                group.addTask(priority: .utility) {
                    let result = await Self.fetchOrResolveArtwork(
                        appID: appID,
                        cacheDir: dir,
                        homeDirectory: home,
                        session: urlSession
                    )
                    return (appID, result)
                }
            }

            for _ in 0..<min(Self.maxConcurrentDownloads, pending.count) {
                enqueueNext()
            }

            for await (finishedID, result) in group {
                inFlight.remove(finishedID)
                if let result {
                    onCached(result)
                }
                enqueueNext()
            }
        }
    }

    private static func fetchOrResolveArtwork(
        appID: String,
        cacheDir: URL,
        homeDirectory: URL,
        session: URLSession
    ) async -> CachedSteamArtworkSet? {
        let hero = await resolveOrDownload(
            appID: appID,
            remoteFile: "library_hero.jpg",
            existing: GameLibraryCatalog.discoverLocalArtworkURL(appId: appID, homeDirectory: homeDirectory),
            cacheDir: cacheDir,
            session: session
        )
        let logo = await resolveOrDownload(
            appID: appID,
            remoteFile: "logo.png",
            existing: GameLibraryCatalog.discoverLocalLogoURL(appId: appID, homeDirectory: homeDirectory),
            cacheDir: cacheDir,
            session: session
        )
        let header = await resolveOrDownload(
            appID: appID,
            remoteFile: "header.jpg",
            existing: GameLibraryCatalog.discoverLocalHeaderURL(appId: appID, homeDirectory: homeDirectory),
            cacheDir: cacheDir,
            session: session
        )

        guard hero != nil || logo != nil || header != nil else { return nil }
        return CachedSteamArtworkSet(appID: appID, heroURL: hero, logoURL: logo, headerURL: header)
    }

    private static func resolveOrDownload(
        appID: String,
        remoteFile: String,
        existing: URL?,
        cacheDir: URL,
        session: URLSession
    ) async -> URL? {
        if let existing, FileManager.default.isReadableFile(atPath: existing.path) {
            return existing
        }
        let dest = cacheDir.appendingPathComponent("\(appID)_\(remoteFile)")
        if FileManager.default.isReadableFile(atPath: dest.path) {
            return dest
        }

        let urlStr = "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/\(appID)/\(remoteFile)"
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10.0

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  data.count > 256 else {
                return nil
            }
            try data.write(to: dest, options: .atomic)
            return dest
        } catch {
            return nil
        }
    }
}

// MARK: - Live Steamapps Directory Watcher (Debounced Auto-Sync)

@MainActor
public final class SteamLibraryWatcher {
    private let homeDirectory: URL
    private let debounceMs: Int
    private let queue = DispatchQueue(label: "in.airaai.steametal.library-watcher", qos: .utility)
    private var sources: [DispatchSourceFileSystemObject] = []
    private var debounceTask: Task<Void, Never>?

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        debounceMs: Int = 1200
    ) {
        self.homeDirectory = homeDirectory
        self.debounceMs = max(100, debounceMs)
    }

    public func start(onChange: @escaping @MainActor () -> Void) {
        stop()
        let dirs = LiveSteamLibrarySyncService.discoverWatchableSteamappsDirectories(homeDirectory: homeDirectory)
        for dir in dirs {
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete, .extend],
                queue: queue
            )
            source.setEventHandler { [weak self] in
                Task { @MainActor [weak self] in
                    self?.scheduleDebounced(onChange: onChange)
                }
            }
            source.setCancelHandler {
                close(fd)
            }
            source.resume()
            sources.append(source)
        }
    }

    public func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        for source in sources {
            source.cancel()
        }
        sources.removeAll()
    }

    private func scheduleDebounced(onChange: @escaping @MainActor () -> Void) {
        debounceTask?.cancel()
        let delay = debounceMs
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard self != nil, !Task.isCancelled else { return }
            onChange()
        }
    }
}
