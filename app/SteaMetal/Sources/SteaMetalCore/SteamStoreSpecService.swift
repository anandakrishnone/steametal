import Foundation

// MARK: - Persistent Steam Store Spec Cache Model

public struct CachedSteamStoreSpec: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 2
    public let profile: GameHardwareRequirementProfile
    public let fetchedAt: Date
    public let schemaVersion: Int?

    public init(
        profile: GameHardwareRequirementProfile,
        fetchedAt: Date = Date(),
        schemaVersion: Int = CachedSteamStoreSpec.currentSchemaVersion
    ) {
        self.profile = profile
        self.fetchedAt = fetchedAt
        self.schemaVersion = schemaVersion
    }
}

// MARK: - Steam Store Spec Service (Public Unauthenticated AppDetails + 30-Day JSON Cache)

/// Fetches real hardware requirements from Valve's public `store.steampowered.com/api/appdetails`
/// endpoint and persists parsed `GameHardwareRequirementProfile` records to disk with a 30-day TTL.
public final class SteamStoreSpecService: @unchecked Sendable {
    public static let shared = SteamStoreSpecService()
    public static let defaultTTLSeconds: TimeInterval = 30.0 * 86_400.0

    private let lock = NSLock()
    private let cacheURL: URL?
    private let session: URLSession
    private let ttlSeconds: TimeInterval
    private let nowProvider: @Sendable () -> Date
    private var entries: [String: CachedSteamStoreSpec]

    public init(
        cacheURL: URL? = SteamStoreSpecService.defaultCacheURL(),
        session: URLSession = .shared,
        ttlSeconds: TimeInterval = SteamStoreSpecService.defaultTTLSeconds,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.cacheURL = cacheURL
        self.session = session
        self.ttlSeconds = ttlSeconds
        self.nowProvider = now
        self.entries = [:]

        if let cacheURL,
           let data = try? Data(contentsOf: cacheURL),
           let decoded = try? JSONDecoder().decode([String: CachedSteamStoreSpec].self, from: data) {
            self.entries = decoded
        }
    }

    public static func defaultCacheURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("SteaMetal", isDirectory: true).appendingPathComponent("store-specs.json")
    }

    public static func appDetailsURL(for appID: String) -> URL? {
        var comps = URLComponents(string: "https://store.steampowered.com/api/appdetails")
        comps?.queryItems = [
            URLQueryItem(name: "appids", value: appID),
            URLQueryItem(name: "l", value: "english")
        ]
        return comps?.url
    }

    /// Returns a cached Store hardware profile if present, schema-current, and within the 30-day TTL.
    public func cachedProfile(for appID: String) -> GameHardwareRequirementProfile? {
        let now = nowProvider()
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[appID] else { return nil }
        if (entry.schemaVersion ?? 1) < CachedSteamStoreSpec.currentSchemaVersion {
            entries.removeValue(forKey: appID)
            return nil
        }
        if now.timeIntervalSince(entry.fetchedAt) >= ttlSeconds {
            entries.removeValue(forKey: appID)
            return nil
        }
        return entry.profile
    }

    /// Stores a parsed hardware profile in memory and atomically persists to disk when `cacheURL != nil`.
    public func store(_ profile: GameHardwareRequirementProfile) {
        let now = nowProvider()
        lock.lock()
        entries[profile.appID] = CachedSteamStoreSpec(profile: profile, fetchedAt: now)
        let snapshot = entries
        lock.unlock()

        persist(snapshot)
    }

    public func clearCache() {
        lock.lock()
        entries.removeAll()
        lock.unlock()

        guard let cacheURL else { return }
        try? FileManager.default.removeItem(at: cacheURL)
    }

    /// Fetches and caches real Steam Store hardware requirements for a `GameLibraryItem`.
    public func fetchProfile(for game: GameLibraryItem) async -> GameHardwareRequirementProfile? {
        let localSize = game.installed ? PlayabilityEngine.parseOptionalSizeGB(from: game.sizeLabel) : nil
        return await fetchProfile(
            appID: game.id,
            fallbackTitle: game.title,
            localSizeGB: localSize
        )
    }

    /// Fetches and caches real Steam Store hardware requirements by Steam AppID.
    public func fetchProfile(
        appID: String,
        fallbackTitle: String,
        localSizeGB: Double? = nil
    ) async -> GameHardwareRequirementProfile? {
        if let cached = cachedProfile(for: appID) {
            if let localSizeGB, localSizeGB > 0, abs(cached.installSizeGB - localSizeGB) > 0.2 {
                return GameHardwareRequirementProfile(
                    appID: cached.appID,
                    title: cached.title,
                    graphicsAPI: cached.graphicsAPI,
                    antiCheat: cached.antiCheat,
                    installSizeGB: localSizeGB,
                    estimatedWorkingSetGB: cached.estimatedWorkingSetGB,
                    gpuComputeDemand1080p60: cached.gpuComputeDemand1080p60,
                    bandwidthDemand1080p60GBs: cached.bandwidthDemand1080p60GBs,
                    shaderWarmupHeavy: cached.shaderWarmupHeavy,
                    verifiedOnM4: cached.verifiedOnM4
                )
            }
            return cached
        }

        guard let url = Self.appDetailsURL(for: appID) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 10.0
        req.setValue("SteaMetal/1.0 (macOS; Apple Silicon)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  !data.isEmpty else {
                return nil
            }
            guard let parsed = SteamStoreSpecParser.parseProfile(
                appID: appID,
                fallbackTitle: fallbackTitle,
                data: data,
                localSizeGB: localSizeGB
            ) else {
                return nil
            }
            store(parsed)
            return parsed
        } catch {
            return nil
        }
    }

    private func persist(_ snapshot: [String: CachedSteamStoreSpec]) {
        guard let cacheURL else { return }
        let dir = cacheURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let encoded = try? JSONEncoder().encode(snapshot) {
            try? encoded.write(to: cacheURL, options: .atomic)
        }
    }
}

// MARK: - Pure Steam Store AppDetails Hardware Spec Parser

public enum SteamStoreSpecParser {
    private struct GPUTierEntry {
        let token: String
        let computeDemand: Double
        let bandwidthGBs: Double
    }

    /// Ordered longest/most-specific token first so `rtx 4070 ti super` matches before `rtx 4070`,
    /// `gtx 1660 super` matches before `gtx 1660`, and `rx 7900 xtx` matches before `rx 7900`.
    private static let gpuTierTable: [GPUTierEntry] = [
        // NVIDIA RTX 50 / 40 / 30 / 20 series
        GPUTierEntry(token: "rtx 5090", computeDemand: 1.55, bandwidthGBs: 165.0),
        GPUTierEntry(token: "rtx 5080", computeDemand: 1.52, bandwidthGBs: 162.0),
        GPUTierEntry(token: "rtx 4090", computeDemand: 1.55, bandwidthGBs: 165.0),
        GPUTierEntry(token: "rtx 4080 super", computeDemand: 1.48, bandwidthGBs: 158.0),
        GPUTierEntry(token: "rtx 4080", computeDemand: 1.45, bandwidthGBs: 155.0),
        GPUTierEntry(token: "rtx 5070 ti", computeDemand: 1.44, bandwidthGBs: 154.0),
        GPUTierEntry(token: "rtx 3090 ti", computeDemand: 1.46, bandwidthGBs: 156.0),
        GPUTierEntry(token: "rtx 3090", computeDemand: 1.42, bandwidthGBs: 152.0),
        GPUTierEntry(token: "rtx 4070 ti super", computeDemand: 1.40, bandwidthGBs: 150.0),
        GPUTierEntry(token: "rtx 4070 ti", computeDemand: 1.36, bandwidthGBs: 145.0),
        GPUTierEntry(token: "rtx 5070", computeDemand: 1.35, bandwidthGBs: 144.0),
        GPUTierEntry(token: "rtx 3080 ti", computeDemand: 1.38, bandwidthGBs: 148.0),
        GPUTierEntry(token: "rtx 3080", computeDemand: 1.34, bandwidthGBs: 144.0),
        GPUTierEntry(token: "rtx 4070 super", computeDemand: 1.30, bandwidthGBs: 138.0),
        GPUTierEntry(token: "rtx 4070", computeDemand: 1.26, bandwidthGBs: 134.0),
        GPUTierEntry(token: "rtx 3070 ti", computeDemand: 1.26, bandwidthGBs: 134.0),
        GPUTierEntry(token: "rtx 3070", computeDemand: 1.22, bandwidthGBs: 130.0),
        GPUTierEntry(token: "rtx 2080 ti", computeDemand: 1.24, bandwidthGBs: 132.0),
        GPUTierEntry(token: "rtx 4060 ti", computeDemand: 1.18, bandwidthGBs: 126.0),
        GPUTierEntry(token: "rtx 5060 ti", computeDemand: 1.24, bandwidthGBs: 132.0),
        GPUTierEntry(token: "rtx 5060", computeDemand: 1.14, bandwidthGBs: 122.0),
        GPUTierEntry(token: "rtx 3060 ti", computeDemand: 1.16, bandwidthGBs: 124.0),
        GPUTierEntry(token: "rtx 2080 super", computeDemand: 1.18, bandwidthGBs: 126.0),
        GPUTierEntry(token: "rtx 2080", computeDemand: 1.14, bandwidthGBs: 122.0),
        GPUTierEntry(token: "rtx 4060", computeDemand: 1.08, bandwidthGBs: 116.0),
        GPUTierEntry(token: "rtx 3060", computeDemand: 1.06, bandwidthGBs: 114.0),
        GPUTierEntry(token: "rtx 2070 super", computeDemand: 1.08, bandwidthGBs: 116.0),
        GPUTierEntry(token: "rtx 2070", computeDemand: 1.04, bandwidthGBs: 112.0),
        GPUTierEntry(token: "rtx 2060 super", computeDemand: 1.00, bandwidthGBs: 108.0),
        GPUTierEntry(token: "rtx 2060", computeDemand: 0.96, bandwidthGBs: 106.0),
        GPUTierEntry(token: "rtx 3050", computeDemand: 0.88, bandwidthGBs: 96.0),

        // NVIDIA GTX 16 / 10 / 9 / 7 / 6 / 5 / 4 & GT series
        GPUTierEntry(token: "gtx 1080 ti", computeDemand: 1.02, bandwidthGBs: 112.0),
        GPUTierEntry(token: "titan xp", computeDemand: 1.04, bandwidthGBs: 114.0),
        GPUTierEntry(token: "titan x", computeDemand: 0.96, bandwidthGBs: 104.0),
        GPUTierEntry(token: "gtx 1080", computeDemand: 0.92, bandwidthGBs: 100.0),
        GPUTierEntry(token: "gtx 1660 ti", computeDemand: 0.88, bandwidthGBs: 96.0),
        GPUTierEntry(token: "gtx 1660 super", computeDemand: 0.88, bandwidthGBs: 96.0),
        GPUTierEntry(token: "gtx 1070 ti", computeDemand: 0.86, bandwidthGBs: 94.0),
        GPUTierEntry(token: "gtx 1070", computeDemand: 0.82, bandwidthGBs: 90.0),
        GPUTierEntry(token: "gtx 1660", computeDemand: 0.80, bandwidthGBs: 88.0),
        GPUTierEntry(token: "gtx 1650 super", computeDemand: 0.70, bandwidthGBs: 78.0),
        GPUTierEntry(token: "gtx 1060", computeDemand: 0.68, bandwidthGBs: 76.0),
        GPUTierEntry(token: "gtx 980 ti", computeDemand: 0.74, bandwidthGBs: 82.0),
        GPUTierEntry(token: "gtx 980", computeDemand: 0.66, bandwidthGBs: 74.0),
        GPUTierEntry(token: "gtx 1650", computeDemand: 0.58, bandwidthGBs: 66.0),
        GPUTierEntry(token: "gtx 970", computeDemand: 0.58, bandwidthGBs: 66.0),
        GPUTierEntry(token: "gtx 780 ti", computeDemand: 0.60, bandwidthGBs: 68.0),
        GPUTierEntry(token: "gtx 780", computeDemand: 0.56, bandwidthGBs: 64.0),
        GPUTierEntry(token: "gtx 1050 ti", computeDemand: 0.48, bandwidthGBs: 56.0),
        GPUTierEntry(token: "gtx 960", computeDemand: 0.46, bandwidthGBs: 54.0),
        GPUTierEntry(token: "gtx 770", computeDemand: 0.48, bandwidthGBs: 56.0),
        GPUTierEntry(token: "gtx 680", computeDemand: 0.44, bandwidthGBs: 52.0),
        GPUTierEntry(token: "gtx 1050", computeDemand: 0.42, bandwidthGBs: 50.0),
        GPUTierEntry(token: "gtx 950", computeDemand: 0.38, bandwidthGBs: 46.0),
        GPUTierEntry(token: "gtx 760", computeDemand: 0.38, bandwidthGBs: 46.0),
        GPUTierEntry(token: "gtx 670", computeDemand: 0.38, bandwidthGBs: 46.0),
        GPUTierEntry(token: "gtx 660 ti", computeDemand: 0.36, bandwidthGBs: 44.0),
        GPUTierEntry(token: "gtx 660", computeDemand: 0.34, bandwidthGBs: 42.0),
        GPUTierEntry(token: "gtx 750 ti", computeDemand: 0.30, bandwidthGBs: 38.0),
        GPUTierEntry(token: "gtx 750", computeDemand: 0.28, bandwidthGBs: 36.0),
        GPUTierEntry(token: "gtx 650 ti", computeDemand: 0.26, bandwidthGBs: 34.0),
        GPUTierEntry(token: "gtx 650", computeDemand: 0.24, bandwidthGBs: 32.0),
        GPUTierEntry(token: "gt 1030", computeDemand: 0.24, bandwidthGBs: 32.0),
        GPUTierEntry(token: "gtx 560", computeDemand: 0.26, bandwidthGBs: 34.0),
        GPUTierEntry(token: "gtx 550", computeDemand: 0.22, bandwidthGBs: 30.0),
        GPUTierEntry(token: "gtx 460", computeDemand: 0.22, bandwidthGBs: 30.0),
        GPUTierEntry(token: "gtx 630", computeDemand: 0.16, bandwidthGBs: 24.0),
        GPUTierEntry(token: "gt 730", computeDemand: 0.16, bandwidthGBs: 24.0),
        GPUTierEntry(token: "gt 710", computeDemand: 0.12, bandwidthGBs: 20.0),
        GPUTierEntry(token: "gt 640", computeDemand: 0.16, bandwidthGBs: 24.0),
        GPUTierEntry(token: "gt 630", computeDemand: 0.14, bandwidthGBs: 22.0),
        GPUTierEntry(token: "gt 440", computeDemand: 0.12, bandwidthGBs: 18.0),
        GPUTierEntry(token: "9800 gt", computeDemand: 0.10, bandwidthGBs: 16.0),
        GPUTierEntry(token: "8800 gt", computeDemand: 0.10, bandwidthGBs: 16.0),

        // AMD Radeon RX 9000 / 7000 / 6000 / 5000 / Vega / 500 / 400 / R9 / R7 / HD
        GPUTierEntry(token: "rx 7900 xtx", computeDemand: 1.50, bandwidthGBs: 160.0),
        GPUTierEntry(token: "rx 7900 xt", computeDemand: 1.44, bandwidthGBs: 154.0),
        GPUTierEntry(token: "rx 9070 xt", computeDemand: 1.44, bandwidthGBs: 154.0),
        GPUTierEntry(token: "rx 9070", computeDemand: 1.36, bandwidthGBs: 146.0),
        GPUTierEntry(token: "rx 9060 xt", computeDemand: 1.14, bandwidthGBs: 122.0),
        GPUTierEntry(token: "rx 7900 gre", computeDemand: 1.36, bandwidthGBs: 146.0),
        GPUTierEntry(token: "rx 7800 xt", computeDemand: 1.32, bandwidthGBs: 142.0),
        GPUTierEntry(token: "rx 6950 xt", computeDemand: 1.38, bandwidthGBs: 148.0),
        GPUTierEntry(token: "rx 6900 xt", computeDemand: 1.34, bandwidthGBs: 144.0),
        GPUTierEntry(token: "rx 6800 xt", computeDemand: 1.30, bandwidthGBs: 140.0),
        GPUTierEntry(token: "rx 7700 xt", computeDemand: 1.22, bandwidthGBs: 130.0),
        GPUTierEntry(token: "rx 6800", computeDemand: 1.20, bandwidthGBs: 128.0),
        GPUTierEntry(token: "rx 6750 xt", computeDemand: 1.18, bandwidthGBs: 126.0),
        GPUTierEntry(token: "rx 6700 xt", computeDemand: 1.14, bandwidthGBs: 122.0),
        GPUTierEntry(token: "rx 7600 xt", computeDemand: 1.08, bandwidthGBs: 116.0),
        GPUTierEntry(token: "rx 7600", computeDemand: 1.04, bandwidthGBs: 112.0),
        GPUTierEntry(token: "rx 6700", computeDemand: 1.06, bandwidthGBs: 114.0),
        GPUTierEntry(token: "rx 6650 xt", computeDemand: 1.04, bandwidthGBs: 112.0),
        GPUTierEntry(token: "rx 6600 xt", computeDemand: 1.02, bandwidthGBs: 110.0),
        GPUTierEntry(token: "rx 5700 xt", computeDemand: 1.02, bandwidthGBs: 110.0),
        GPUTierEntry(token: "rx 6600", computeDemand: 0.94, bandwidthGBs: 102.0),
        GPUTierEntry(token: "rx 5700", computeDemand: 0.94, bandwidthGBs: 102.0),
        GPUTierEntry(token: "rx 5600 xt", computeDemand: 0.90, bandwidthGBs: 98.0),
        GPUTierEntry(token: "vega 64", computeDemand: 0.92, bandwidthGBs: 100.0),
        GPUTierEntry(token: "vega 56", computeDemand: 0.86, bandwidthGBs: 94.0),
        GPUTierEntry(token: "radeon vii", computeDemand: 0.96, bandwidthGBs: 104.0),
        GPUTierEntry(token: "rx 6500 xt", computeDemand: 0.72, bandwidthGBs: 80.0),
        GPUTierEntry(token: "rx 5500 xt", computeDemand: 0.70, bandwidthGBs: 78.0),
        GPUTierEntry(token: "rx 590", computeDemand: 0.72, bandwidthGBs: 80.0),
        GPUTierEntry(token: "rx 580", computeDemand: 0.68, bandwidthGBs: 76.0),
        GPUTierEntry(token: "rx 480", computeDemand: 0.66, bandwidthGBs: 74.0),
        GPUTierEntry(token: "r9 fury", computeDemand: 0.72, bandwidthGBs: 80.0),
        GPUTierEntry(token: "r9 390x", computeDemand: 0.68, bandwidthGBs: 76.0),
        GPUTierEntry(token: "r9 390", computeDemand: 0.64, bandwidthGBs: 72.0),
        GPUTierEntry(token: "rx 570", computeDemand: 0.58, bandwidthGBs: 66.0),
        GPUTierEntry(token: "rx 470", computeDemand: 0.56, bandwidthGBs: 64.0),
        GPUTierEntry(token: "r9 380x", computeDemand: 0.54, bandwidthGBs: 62.0),
        GPUTierEntry(token: "r9 380", computeDemand: 0.50, bandwidthGBs: 58.0),
        GPUTierEntry(token: "r9 290x", computeDemand: 0.60, bandwidthGBs: 68.0),
        GPUTierEntry(token: "r9 290", computeDemand: 0.56, bandwidthGBs: 64.0),
        GPUTierEntry(token: "r9 280x", computeDemand: 0.48, bandwidthGBs: 56.0),
        GPUTierEntry(token: "r9 280", computeDemand: 0.46, bandwidthGBs: 54.0),
        GPUTierEntry(token: "rx 560", computeDemand: 0.42, bandwidthGBs: 50.0),
        GPUTierEntry(token: "rx 460", computeDemand: 0.38, bandwidthGBs: 46.0),
        GPUTierEntry(token: "r9 270x", computeDemand: 0.40, bandwidthGBs: 48.0),
        GPUTierEntry(token: "r9 270", computeDemand: 0.38, bandwidthGBs: 46.0),
        GPUTierEntry(token: "r7 370", computeDemand: 0.34, bandwidthGBs: 42.0),
        GPUTierEntry(token: "r7 265", computeDemand: 0.32, bandwidthGBs: 40.0),
        GPUTierEntry(token: "hd 7970", computeDemand: 0.44, bandwidthGBs: 52.0),
        GPUTierEntry(token: "hd 7950", computeDemand: 0.40, bandwidthGBs: 48.0),
        GPUTierEntry(token: "hd 7870", computeDemand: 0.36, bandwidthGBs: 44.0),
        GPUTierEntry(token: "hd 7850", computeDemand: 0.32, bandwidthGBs: 40.0),
        GPUTierEntry(token: "r7 260x", computeDemand: 0.28, bandwidthGBs: 36.0),
        GPUTierEntry(token: "r7 260", computeDemand: 0.26, bandwidthGBs: 34.0),
        GPUTierEntry(token: "r7 250", computeDemand: 0.20, bandwidthGBs: 28.0),
        GPUTierEntry(token: "r7 240", computeDemand: 0.16, bandwidthGBs: 22.0),
        GPUTierEntry(token: "hd 7770", computeDemand: 0.24, bandwidthGBs: 32.0),
        GPUTierEntry(token: "hd 7750", computeDemand: 0.20, bandwidthGBs: 26.0),
        GPUTierEntry(token: "hd 6950", computeDemand: 0.26, bandwidthGBs: 34.0),
        GPUTierEntry(token: "hd 6850", computeDemand: 0.22, bandwidthGBs: 28.0),
        GPUTierEntry(token: "hd 5770", computeDemand: 0.16, bandwidthGBs: 22.0),
        GPUTierEntry(token: "hd 4850", computeDemand: 0.12, bandwidthGBs: 18.0),

        // Intel Arc / Iris / UHD / HD
        GPUTierEntry(token: "arc b580", computeDemand: 1.00, bandwidthGBs: 108.0),
        GPUTierEntry(token: "arc b570", computeDemand: 0.94, bandwidthGBs: 102.0),
        GPUTierEntry(token: "radeon 780m", computeDemand: 0.42, bandwidthGBs: 50.0),
        GPUTierEntry(token: "radeon 680m", computeDemand: 0.36, bandwidthGBs: 44.0),
        GPUTierEntry(token: "vega 11", computeDemand: 0.24, bandwidthGBs: 32.0),
        GPUTierEntry(token: "vega 8", computeDemand: 0.20, bandwidthGBs: 26.0),
        GPUTierEntry(token: "mx450", computeDemand: 0.28, bandwidthGBs: 36.0),
        GPUTierEntry(token: "mx350", computeDemand: 0.24, bandwidthGBs: 30.0),
        GPUTierEntry(token: "mx250", computeDemand: 0.20, bandwidthGBs: 26.0),
        GPUTierEntry(token: "mx150", computeDemand: 0.18, bandwidthGBs: 24.0),
        GPUTierEntry(token: "arc a770", computeDemand: 0.98, bandwidthGBs: 106.0),
        GPUTierEntry(token: "arc a750", computeDemand: 0.94, bandwidthGBs: 102.0),
        GPUTierEntry(token: "arc a580", computeDemand: 0.84, bandwidthGBs: 92.0),
        GPUTierEntry(token: "arc a380", computeDemand: 0.52, bandwidthGBs: 60.0),
        GPUTierEntry(token: "arc a310", computeDemand: 0.42, bandwidthGBs: 50.0),
        GPUTierEntry(token: "iris xe", computeDemand: 0.22, bandwidthGBs: 28.0),
        GPUTierEntry(token: "iris plus", computeDemand: 0.18, bandwidthGBs: 24.0),
        GPUTierEntry(token: "iris pro", computeDemand: 0.20, bandwidthGBs: 26.0),
        GPUTierEntry(token: "uhd 770", computeDemand: 0.18, bandwidthGBs: 24.0),
        GPUTierEntry(token: "uhd 730", computeDemand: 0.16, bandwidthGBs: 22.0),
        GPUTierEntry(token: "uhd 630", computeDemand: 0.15, bandwidthGBs: 20.0),
        GPUTierEntry(token: "uhd 620", computeDemand: 0.14, bandwidthGBs: 19.0),
        GPUTierEntry(token: "uhd graphics", computeDemand: 0.15, bandwidthGBs: 20.0),
        GPUTierEntry(token: "hd 630", computeDemand: 0.14, bandwidthGBs: 19.0),
        GPUTierEntry(token: "hd 620", computeDemand: 0.13, bandwidthGBs: 18.0),
        GPUTierEntry(token: "hd 530", computeDemand: 0.13, bandwidthGBs: 18.0),
        GPUTierEntry(token: "hd 520", computeDemand: 0.12, bandwidthGBs: 17.0),
        GPUTierEntry(token: "hd 4600", computeDemand: 0.12, bandwidthGBs: 17.0),
        GPUTierEntry(token: "hd 4000", computeDemand: 0.10, bandwidthGBs: 16.0),
        GPUTierEntry(token: "hd 3000", computeDemand: 0.08, bandwidthGBs: 14.0),
        GPUTierEntry(token: "hd graphics", computeDemand: 0.12, bandwidthGBs: 17.0),

        // Apple Silicon
        GPUTierEntry(token: "apple m5 max", computeDemand: 1.32, bandwidthGBs: 144.0),
        GPUTierEntry(token: "apple m5 pro", computeDemand: 0.96, bandwidthGBs: 106.0),
        GPUTierEntry(token: "apple m5", computeDemand: 0.42, bandwidthGBs: 50.0),
        GPUTierEntry(token: "apple m4 max", computeDemand: 1.24, bandwidthGBs: 134.0),
        GPUTierEntry(token: "apple m3 max", computeDemand: 1.20, bandwidthGBs: 130.0),
        GPUTierEntry(token: "apple m2 max", computeDemand: 1.14, bandwidthGBs: 124.0),
        GPUTierEntry(token: "apple m1 max", computeDemand: 1.08, bandwidthGBs: 118.0),
        GPUTierEntry(token: "apple m4 pro", computeDemand: 0.88, bandwidthGBs: 96.0),
        GPUTierEntry(token: "apple m3 pro", computeDemand: 0.84, bandwidthGBs: 92.0),
        GPUTierEntry(token: "apple m2 pro", computeDemand: 0.80, bandwidthGBs: 88.0),
        GPUTierEntry(token: "apple m1 pro", computeDemand: 0.74, bandwidthGBs: 82.0),
        GPUTierEntry(token: "apple m4", computeDemand: 0.36, bandwidthGBs: 44.0),
        GPUTierEntry(token: "apple m3", computeDemand: 0.30, bandwidthGBs: 38.0),
        GPUTierEntry(token: "apple m2", computeDemand: 0.24, bandwidthGBs: 32.0),
        GPUTierEntry(token: "apple m1", computeDemand: 0.20, bandwidthGBs: 26.0)
    ]

    /// Parses Valve's `store.steampowered.com/api/appdetails?appids=<appID>&l=english` JSON response
    /// into a calibrated `GameHardwareRequirementProfile`.
    public static func parseProfile(
        appID: String,
        fallbackTitle: String,
        data: Data,
        localSizeGB: Double? = nil
    ) -> GameHardwareRequirementProfile? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = root[appID] as? [String: Any],
              (entry["success"] as? Bool) == true,
              let appData = entry["data"] as? [String: Any] else {
            return nil
        }

        let title = (appData["name"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nonEmpty ?? fallbackTitle

        let platforms = appData["platforms"] as? [String: Any] ?? [:]
        let supportsMac = (platforms["mac"] as? Bool) ?? false

        let pcReq = appData["pc_requirements"] as? [String: Any] ?? [:]
        let pcMinText = stripHTML(pcReq["minimum"] as? String ?? "")
        let pcRecText = stripHTML(pcReq["recommended"] as? String ?? "")

        let macReq = appData["mac_requirements"] as? [String: Any] ?? [:]
        let macMinText = stripHTML(macReq["minimum"] as? String ?? "")
        let macRecText = stripHTML(macReq["recommended"] as? String ?? "")

        let drmNotice = stripHTML(appData["drm_notice"] as? String ?? "")
        let extAccountNotice = stripHTML(appData["ext_user_account_notice"] as? String ?? "")
        let aboutGame = stripHTML(appData["about_the_game"] as? String ?? "")

        let releaseDateDict = appData["release_date"] as? [String: Any] ?? [:]
        let releaseYear = parseReleaseYear(from: releaseDateDict["date"] as? String ?? "")

        let categories = (appData["categories"] as? [[String: Any]] ?? [])
            .compactMap { ($0["description"] as? String)?.lowercased() }
        let isVROnly = categories.contains("vr only")
            || (!supportsMac && (pcMinText.lowercased().contains("vr headset required") || aboutGame.lowercased().contains("requires a virtual reality headset")))

        // 1. Kernel Anti-Cheat & PCVR Hard Gate (skip Windows kernel block when game ships native macOS build)
        let combinedAntiCheatText = [drmNotice, extAccountNotice, pcMinText, pcRecText]
            .joined(separator: "\n")
        var antiCheat: GameAntiCheatKind = .none
        if isVROnly {
            antiCheat = .vrHeadsetOnly
        } else if !supportsMac {
            let directMatch = detectAntiCheat(in: combinedAntiCheatText)
            if directMatch != .none {
                antiCheat = directMatch
            } else {
                let aboutMatch = detectAntiCheat(in: aboutGame)
                if aboutMatch != .none && !aboutGame.lowercased().contains("no kernel anti-cheat") && !aboutGame.lowercased().contains("without anti-cheat") {
                    antiCheat = aboutMatch
                }
            }
        }

        // 2. Storage Size (prefer local installed size when > 0, else parsed Store GB)
        let parsedStoreStorageGB = parseStorageGB(in: pcRecText)
            ?? parseStorageGB(in: pcMinText)
            ?? parseStorageGB(in: macRecText)
            ?? parseStorageGB(in: macMinText)

        // 3. RAM Requirement (GB)
        let parsedMinRAMGB = parseRAMGB(in: pcMinText) ?? parseRAMGB(in: macMinText)
        let parsedRAMGB = parseRAMGB(in: pcRecText)
            ?? parseRAMGB(in: macRecText)
            ?? parsedMinRAMGB

        // 4. GPU Tier Parsing (cross-checking Recommended + Minimum + explicit VRAM declarations)
        let pcCombined = pcRecText + "\n" + pcMinText
        let macCombined = macRecText + "\n" + macMinText
        let mentionsAppleSilicon = macTextMentionsAppleSilicon(macCombined)

        let pcRecGPU = matchGPUTier(in: pcRecText)
        let pcMinGPU = matchGPUTier(in: pcMinText)
        let macRecGPU = matchGPUTier(in: macRecText)
        let macMinGPU = matchGPUTier(in: macMinText)
        let parsedVRAMGB = parseVRAMGB(in: pcRecText) ?? parseVRAMGB(in: pcMinText) ?? parseVRAMGB(in: macRecText)

        var gpuMatch: (compute: Double, bandwidth: Double)?
        var matchedMinimumOnly = false

        if let recGPU = pcRecGPU {
            // Prevent small 2D/indie games with an inflated placeholder recommended GPU (e.g. Intel HD min + GTX 970 rec
            // on a <=4 GB install) from being scored like heavyweight AAA titles.
            let effectiveSize = (localSizeGB ?? parsedStoreStorageGB) ?? 8.0
            if let minGPU = pcMinGPU, minGPU.compute <= 0.24, recGPU.compute >= 0.55,
               effectiveSize <= 4.0, (parsedMinRAMGB ?? 8.0) <= 4.0 {
                gpuMatch = (
                    compute: min(0.36, minGPU.compute * 0.55 + recGPU.compute * 0.45),
                    bandwidth: min(44.0, minGPU.bandwidth * 0.55 + recGPU.bandwidth * 0.45)
                )
            } else {
                gpuMatch = recGPU
            }
        } else if let minGPU = pcMinGPU {
            gpuMatch = minGPU
            matchedMinimumOnly = true
        } else if let macRecGPU {
            gpuMatch = macRecGPU
        } else if let macMinGPU {
            gpuMatch = macMinGPU
            matchedMinimumOnly = true
        } else if let vramGB = parsedVRAMGB {
            gpuMatch = vramTierFallback(vramGB: vramGB)
        }

        var computeDemand: Double
        var bandwidthDemand: Double

        if let matched = gpuMatch {
            computeDemand = matched.compute
            bandwidthDemand = matched.bandwidth
            if matchedMinimumOnly {
                computeDemand *= 1.15
                bandwidthDemand *= 1.12
            }
        } else {
            // Release-year + size + RAM fallback when no recognizable GPU string is published
            let yearBase: Double
            if let year = releaseYear {
                if year <= 2013 { yearBase = 0.16 }
                else if year <= 2017 { yearBase = 0.28 }
                else if year <= 2020 { yearBase = 0.44 }
                else if year <= 2022 { yearBase = 0.60 }
                else { yearBase = 0.74 }
            } else {
                yearBase = 0.36
            }

            let sizeGBForScale = (localSizeGB ?? parsedStoreStorageGB) ?? 8.0
            let sizeFactor: Double
            if sizeGBForScale <= 1.5 { sizeFactor = 0.45 }
            else if sizeGBForScale <= 6.0 { sizeFactor = 0.65 }
            else if sizeGBForScale <= 20.0 { sizeFactor = 0.88 }
            else if sizeGBForScale <= 50.0 { sizeFactor = 1.08 }
            else { sizeFactor = 1.28 }

            let ramFactor: Double = {
                guard let ram = parsedRAMGB else { return 1.0 }
                if ram <= 4.0 { return 0.72 }
                if ram <= 8.0 { return 0.92 }
                if ram <= 16.0 { return 1.12 }
                return 1.28
            }()

            computeDemand = yearBase * sizeFactor * ramFactor
            bandwidthDemand = 14.0 + computeDemand * 102.0
        }

        // Upscaling adjustment (DLSS / FSR / XeSS / frame generation implies heavier native render load)
        if textMentionsUpscaling(pcCombined) {
            computeDemand += 0.18
            bandwidthDemand += 16.0
        }

        // Older Intel-only macOS builds run via Rosetta 2 rather than native Apple Silicon Metal
        if supportsMac && !mentionsAppleSilicon && !macCombined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            computeDemand += 0.10
            bandwidthDemand += 12.0
        }

        computeDemand = min(1.55, max(0.08, (computeDemand * 100.0).rounded() / 100.0))
        bandwidthDemand = min(165.0, max(14.0, bandwidthDemand.rounded()))

        // 5. Graphics API Resolution
        let graphicsAPI: GameGraphicsAPI
        if supportsMac {
            graphicsAPI = .nativeMetal
        } else {
            graphicsAPI = detectPCGraphicsAPI(
                in: pcCombined,
                computeDemand: computeDemand,
                releaseYear: releaseYear
            )
        }

        // 6. Install Size Resolution
        let resolvedInstallSizeGB: Double = {
            if let local = localSizeGB, local > 0 {
                return (local * 10.0).rounded() / 10.0
            }
            if let storeGB = parsedStoreStorageGB, storeGB > 0 {
                return (storeGB * 10.0).rounded() / 10.0
            }
            return max(0.5, ((computeDemand * 38.0) * 10.0).rounded() / 10.0)
        }()

        // 7. Calibrated macOS UMA Working Set (GB) from RAM + GPU demand + storage scale
        let estimatedWorkingSetGB = calibrateWorkingSetGB(
            declaredRAMGB: parsedRAMGB,
            computeDemand: computeDemand,
            installSizeGB: resolvedInstallSizeGB
        )

        let shaderWarmupHeavy = resolvedInstallSizeGB >= 25.0 || computeDemand >= 0.78 || graphicsAPI == .dx12

        return GameHardwareRequirementProfile(
            appID: appID,
            title: title,
            graphicsAPI: graphicsAPI,
            antiCheat: antiCheat,
            installSizeGB: resolvedInstallSizeGB,
            estimatedWorkingSetGB: estimatedWorkingSetGB,
            gpuComputeDemand1080p60: computeDemand,
            bandwidthDemand1080p60GBs: bandwidthDemand,
            shaderWarmupHeavy: shaderWarmupHeavy,
            verifiedOnM4: false
        )
    }

    // MARK: - Sub-Parsers

    public static func stripHTML(_ html: String) -> String {
        guard !html.isEmpty else { return "" }
        var text = html
            .replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "(?i)</(li|p|div|tr)>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)

        let entities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&reg;", ""),
            ("&trade;", "")
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        return text
    }

    public static func detectAntiCheat(in text: String) -> GameAntiCheatKind {
        let lower = text.lowercased()
        if lower.contains("riot vanguard") || lower.contains("vanguard anti-cheat") {
            return .kernelVanguard
        }
        if lower.contains("ricochet anti-cheat") || lower.contains("ricochet kernel") {
            return .kernelRicochet
        }
        if lower.contains("battleye") || lower.contains("battleeye") {
            return .kernelBattlEye
        }
        if lower.contains("ea anticheat") || lower.contains("ea anti-cheat") || lower.contains("ea javelin") {
            return .kernelEA
        }
        if lower.contains("nprotect gameguard") || lower.contains("gameguard") {
            return .kernelGameGuard
        }
        if lower.contains("anti-cheat expert") || lower.contains("anticheat expert") {
            return .kernelACE
        }
        if lower.contains("xigncode3") || lower.contains("xigncode") {
            return .kernelXigncode
        }
        if lower.contains("easy anti-cheat") || lower.contains("easyanticheat") {
            return .kernelEAC
        }
        if lower.contains("valve anti-cheat") {
            return .vacOrServerSide
        }
        return .none
    }

    private static func extractGraphicsSegment(from text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        let matching = lines.filter { line in
            let lower = line.lowercased()
            return lower.contains("graphics") || lower.contains("video card") || lower.contains("gpu")
        }
        if !matching.isEmpty {
            return matching.joined(separator: " ")
        }
        return text
    }

    private static func matchGPUTier(in text: String) -> (compute: Double, bandwidth: Double)? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let segment = extractGraphicsSegment(from: text).lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)

        var matchedEntries: [GPUTierEntry] = []
        var consumedMask = segment

        for entry in gpuTierTable {
            if containsTokenBoundary(consumedMask, token: entry.token) {
                matchedEntries.append(entry)
                consumedMask = consumedMask.replacingOccurrences(of: entry.token, with: " ")
            }
        }

        guard !matchedEntries.isEmpty else { return nil }
        let avgCompute = matchedEntries.map(\.computeDemand).reduce(0.0, +) / Double(matchedEntries.count)
        let avgBandwidth = matchedEntries.map(\.bandwidthGBs).reduce(0.0, +) / Double(matchedEntries.count)
        return (avgCompute, avgBandwidth)
    }

    private static func containsTokenBoundary(_ text: String, token: String) -> Bool {
        guard let range = text.range(of: token) else { return false }
        let beforeOK: Bool = {
            if range.lowerBound == text.startIndex { return true }
            let ch = text[text.index(before: range.lowerBound)]
            return !ch.isLetter && !ch.isNumber
        }()
        let afterOK: Bool = {
            if range.upperBound == text.endIndex { return true }
            let ch = text[range.upperBound]
            return !ch.isLetter && !ch.isNumber
        }()
        return beforeOK && afterOK
    }

    private static func textMentionsUpscaling(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("dlss")
            || lower.contains("fsr")
            || lower.contains("xess")
            || lower.contains("upscaling")
            || lower.contains("super resolution")
            || lower.contains("frame generation")
    }

    private static func macTextMentionsAppleSilicon(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("apple silicon")
            || containsTokenBoundary(lower, token: "apple m1")
            || containsTokenBoundary(lower, token: "apple m2")
            || containsTokenBoundary(lower, token: "apple m3")
            || containsTokenBoundary(lower, token: "apple m4")
            || containsTokenBoundary(lower, token: "apple m5")
            || containsTokenBoundary(lower, token: "m1")
            || containsTokenBoundary(lower, token: "m2")
            || containsTokenBoundary(lower, token: "m3")
            || containsTokenBoundary(lower, token: "m4")
            || containsTokenBoundary(lower, token: "m5")
    }

    public static func parseVRAMGB(in text: String) -> Double? {
        guard !text.isEmpty else { return nil }
        let segment = extractGraphicsSegment(from: text)
        let patterns = [
            "(?i)(\\d+(?:\\.\\d+)?)\\s*(gb|mb)\\s*(?:vram|video\\s*ram|video\\s*memory|dedicated)",
            "(?i)(?:vram|video\\s*ram|video\\s*memory)\\s*:?\\s*(\\d+(?:\\.\\d+)?)\\s*(gb|mb)"
        ]
        for pattern in patterns {
            if let match = firstRegexCapture(pattern: pattern, in: segment, groups: 2),
               let value = Double(match[0]) {
                let unit = match[1].lowercased()
                return unit == "mb" ? max(0.25, value / 1024.0) : value
            }
        }
        return nil
    }

    private static func vramTierFallback(vramGB: Double) -> (compute: Double, bandwidth: Double) {
        if vramGB <= 1.0 { return (0.16, 22.0) }
        if vramGB <= 2.0 { return (0.30, 38.0) }
        if vramGB <= 4.0 { return (0.56, 64.0) }
        if vramGB <= 6.0 { return (0.76, 86.0) }
        if vramGB <= 8.0 { return (0.98, 108.0) }
        if vramGB <= 12.0 { return (1.24, 134.0) }
        return (1.42, 152.0)
    }

    private static func parseRAMGB(in text: String) -> Double? {
        guard !text.isEmpty else { return nil }
        let patterns = [
            "(?i)memory\\s*:\\s*(\\d+(?:\\.\\d+)?)\\s*(gb|mb)",
            "(?i)(\\d+(?:\\.\\d+)?)\\s*(gb|mb)\\s*ram"
        ]
        for pattern in patterns {
            if let match = firstRegexCapture(pattern: pattern, in: text, groups: 2),
               let value = Double(match[0]) {
                let unit = match[1].lowercased()
                return unit == "mb" ? max(0.5, value / 1024.0) : value
            }
        }
        return nil
    }

    private static func parseStorageGB(in text: String) -> Double? {
        guard !text.isEmpty else { return nil }
        let pattern = "(?i)(?:storage|hard\\s*drive|disk\\s*space)\\s*:?[^0-9\\n]{0,24}(\\d+(?:\\.\\d+)?)\\s*(tb|gb|mb)"
        guard let match = firstRegexCapture(pattern: pattern, in: text, groups: 2),
              let value = Double(match[0]) else {
            return nil
        }
        switch match[1].lowercased() {
        case "tb": return value * 1024.0
        case "mb": return max(0.1, value / 1024.0)
        default: return value
        }
    }

    private static func detectPCGraphicsAPI(
        in text: String,
        computeDemand: Double,
        releaseYear: Int?
    ) -> GameGraphicsAPI {
        let lower = text.lowercased()
        if lower.contains("directx: version 12")
            || lower.contains("directx 12")
            || lower.contains("dx12")
            || lower.contains("version 12") {
            return .dx12
        }
        if lower.contains("directx: version 11")
            || lower.contains("directx 11")
            || lower.contains("dx11")
            || lower.contains("version 11") {
            return .dx11
        }
        if lower.contains("vulkan") {
            return .vulkan
        }
        if lower.contains("directx: version 10")
            || lower.contains("directx 10")
            || lower.contains("directx: version 9")
            || lower.contains("directx 9") {
            return .dx11
        }
        if lower.contains("opengl") {
            return .opengl
        }
        if computeDemand >= 0.96 || (releaseYear ?? 0) >= 2023 && computeDemand >= 0.80 {
            return .dx12
        }
        return .dx11
    }

    private static func parseReleaseYear(from dateString: String) -> Int? {
        guard let match = firstRegexCapture(pattern: "(199\\d|20[0-3]\\d)", in: dateString, groups: 1) else {
            return nil
        }
        return Int(match[0])
    }

    private static func calibrateWorkingSetGB(
        declaredRAMGB: Double?,
        computeDemand: Double,
        installSizeGB: Double
    ) -> Double {
        let demandBaseline = 1.2 + computeDemand * 7.4
        let sizeBoost = installSizeGB >= 80.0 ? 1.0 : (installSizeGB >= 40.0 ? 0.4 : 0.0)
        let raw: Double
        if let ram = declaredRAMGB {
            let ramScaled = ram * 0.56
            // Blend declared system RAM with GPU demand so lightweight indies listing "8 GB RAM"
            // stay realistic while 16-32 GB AAA titles reflect true macOS UMA pressure.
            raw = (ramScaled * 0.55) + ((demandBaseline + sizeBoost) * 0.45)
        } else {
            raw = demandBaseline + sizeBoost
        }
        let clamped = min(13.5, max(0.8, raw))
        return (clamped * 10.0).rounded() / 10.0
    }

    private static func firstRegexCapture(pattern: String, in text: String, groups: Int) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges > groups else {
            return nil
        }
        var results: [String] = []
        for idx in 1...groups {
            let r = match.range(at: idx)
            guard r.location != NSNotFound, let swiftRange = Range(r, in: text) else {
                return nil
            }
            results.append(String(text[swiftRange]))
        }
        return results
    }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
