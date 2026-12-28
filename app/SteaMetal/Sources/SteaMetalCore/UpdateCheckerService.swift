import AppKit
import CryptoKit
import Foundation
import Observation

// MARK: - Semantic Versioning & Release Metadata

public struct SteaMetalVersion: Sendable, Equatable, Comparable, Codable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
    }

    public init?(parsing raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        let hyphenParts = stripped.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let coreParts = hyphenParts[0].split(separator: ".")
        guard coreParts.count >= 2,
              let maj = Int(coreParts[0]),
              let min = Int(coreParts[1]) else {
            return nil
        }
        let pat = coreParts.count >= 3 ? (Int(coreParts[2]) ?? 0) : 0
        let pre = hyphenParts.count == 2 && !hyphenParts[1].isEmpty ? String(hyphenParts[1]) : nil
        self.init(major: maj, minor: min, patch: pat, prerelease: pre)
    }

    public var description: String {
        if let prerelease {
            return "\(major).\(minor).\(patch)-\(prerelease)"
        }
        return "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: SteaMetalVersion, rhs: SteaMetalVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil): return false
        case (nil, .some): return false // release > prerelease
        case (.some, nil): return true
        case let (.some(a), .some(b)): return a < b
        }
    }
}

public struct ReleaseUpdateInfo: Sendable, Equatable, Codable {
    public let version: SteaMetalVersion
    public let tagName: String
    public let title: String
    public let releaseNotes: String
    public let downloadURL: URL
    public let expectedSHA256: String?
    public let sha256AssetURL: URL?
    public let publishedAt: String?

    public init(
        version: SteaMetalVersion,
        tagName: String,
        title: String,
        releaseNotes: String,
        downloadURL: URL,
        expectedSHA256: String? = nil,
        sha256AssetURL: URL? = nil,
        publishedAt: String? = nil
    ) {
        self.version = version
        self.tagName = tagName
        self.title = title
        self.releaseNotes = releaseNotes
        self.downloadURL = downloadURL
        self.expectedSHA256 = expectedSHA256
        self.sha256AssetURL = sha256AssetURL
        self.publishedAt = publishedAt
    }
}

public enum UpdateCheckStatus: Sendable, Equatable {
    case idle
    case checking
    case upToDate(current: SteaMetalVersion, checkedAt: Date)
    case updateAvailable(ReleaseUpdateInfo)
    case downloading(ReleaseUpdateInfo, progress: Double)
    case verifying(ReleaseUpdateInfo)
    case staged(ReleaseUpdateInfo, stagedAppURL: URL)
    case offlineSilent(checkedAt: Date)
    case failed(String)

    public var shortLabel: String {
        switch self {
        case .idle: return "Not checked yet"
        case .checking: return "Checking for updates..."
        case .upToDate(let v, _): return "Up to date (v\(v))"
        case .updateAvailable(let info): return "SteaMetal \(info.version) available"
        case .downloading(let info, let progress):
            let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
            return "Downloading v\(info.version) (\(pct)%)"
        case .verifying(let info):
            return "Verifying v\(info.version)..."
        case .staged(let info, _):
            return "v\(info.version) ready (restart to apply)"
        case .offlineSilent: return "Offline (skipped quietly)"
        case .failed(let msg): return msg
        }
    }

    public var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying:
            return true
        default:
            return false
        }
    }
}

// MARK: - Injectable Conditional ETag HTTP Transport

public struct UpdateHTTPResponse: Sendable, Equatable {
    public let statusCode: Int
    public let etag: String?
    public let body: Data

    public init(statusCode: Int, etag: String?, body: Data) {
        self.statusCode = statusCode
        self.etag = etag
        self.body = body
    }
}

public protocol UpdateHTTPTransport: Sendable {
    func fetchLatestRelease(url: URL, etag: String?) async throws -> UpdateHTTPResponse
}

public struct URLSessionUpdateTransport: UpdateHTTPTransport {
    public init() {}

    public func fetchLatestRelease(url: URL, etag: String?) async throws -> UpdateHTTPResponse {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 8.0
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("SteaMetal-macOS", forHTTPHeaderField: "User-Agent")
        if let etag, !etag.isEmpty {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return UpdateHTTPResponse(
            statusCode: http.statusCode,
            etag: http.value(forHTTPHeaderField: "ETag"),
            body: data
        )
    }
}

// MARK: - Real Background DMG/ZIP Downloader, SHA-256 Verifier & Atomic Self-Replacer

public enum AutoUpdateError: Error, LocalizedError, Sendable, Equatable {
    case invalidDownloadAsset(String)
    case httpFailure(Int)
    case checksumMismatch(expected: String, actual: String)
    case mountFailed(String)
    case appBundleNotFoundInArchive
    case codeSignatureInvalid(String)
    case notRunningFromAppBundle

    public var errorDescription: String? {
        switch self {
        case .invalidDownloadAsset(let msg): return msg
        case .httpFailure(let code): return "Update download failed (HTTP \(code))."
        case .checksumMismatch: return "Update checksum verification failed."
        case .mountFailed(let msg): return "Could not mount update image: \(msg)"
        case .appBundleNotFoundInArchive: return "SteaMetal.app was not found in the update archive."
        case .codeSignatureInvalid(let msg): return "Update signature check failed: \(msg)"
        case .notRunningFromAppBundle: return "Automatic swap requires running from SteaMetal.app."
        }
    }
}

public struct StagedUpdateRecord: Codable, Sendable, Equatable {
    public let release: ReleaseUpdateInfo
    public let stagedAppPath: String
    public let verifiedSHA256: String
    public let stagedAt: Date

    public init(release: ReleaseUpdateInfo, stagedAppPath: String, verifiedSHA256: String, stagedAt: Date = Date()) {
        self.release = release
        self.stagedAppPath = stagedAppPath
        self.verifiedSHA256 = verifiedSHA256
        self.stagedAt = stagedAt
    }

    public var stagedAppURL: URL {
        URL(fileURLWithPath: stagedAppPath)
    }
}

public protocol UpdateInstalling: Sendable {
    func loadStagedRecord() -> StagedUpdateRecord?
    func clearStagedUpdates()
    func downloadAndStage(
        release: ReleaseUpdateInfo,
        onProgress: @escaping @Sendable (Double) -> Void,
        onVerifying: @escaping @Sendable () -> Void
    ) async throws -> StagedUpdateRecord
    func scheduleInstallAndRelaunch(
        stagedAppURL: URL,
        currentAppURL: URL,
        relaunch: Bool
    ) throws
}

public struct LiveAutoUpdateInstaller: UpdateInstalling {
    public let updatesRoot: URL
    private let session: URLSession

    public init(
        updatesRoot: URL? = nil,
        session: URLSession = .shared
    ) {
        if let updatesRoot {
            self.updatesRoot = updatesRoot
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
            self.updatesRoot = appSupport.appendingPathComponent("SteaMetal/Updates", isDirectory: true)
        }
        self.session = session
    }

    private var manifestURL: URL {
        updatesRoot.appendingPathComponent("staged-release.json")
    }

    public func loadStagedRecord() -> StagedUpdateRecord? {
        guard let data = try? Data(contentsOf: manifestURL),
              let record = try? JSONDecoder().decode(StagedUpdateRecord.self, from: data),
              FileManager.default.fileExists(atPath: record.stagedAppPath) else {
            return nil
        }
        return record
    }

    public func clearStagedUpdates() {
        try? FileManager.default.removeItem(at: updatesRoot)
    }

    public func downloadAndStage(
        release: ReleaseUpdateInfo,
        onProgress: @escaping @Sendable (Double) -> Void,
        onVerifying: @escaping @Sendable () -> Void
    ) async throws -> StagedUpdateRecord {
        let filename = release.downloadURL.lastPathComponent
        let lower = filename.lowercased()
        guard lower.hasSuffix(".dmg") || lower.hasSuffix(".zip") else {
            throw AutoUpdateError.invalidDownloadAsset("Release asset is not a downloadable macOS .dmg or .zip.")
        }

        let fm = FileManager.default
        let downloadsDir = updatesRoot.appendingPathComponent("downloads", isDirectory: true)
        let stagedDir = updatesRoot.appendingPathComponent("Staged", isDirectory: true)
        try fm.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: stagedDir, withIntermediateDirectories: true)

        let partURL = downloadsDir.appendingPathComponent("\(filename).part")
        let archiveURL = downloadsDir.appendingPathComponent(filename)
        try? fm.removeItem(at: partURL)
        try? fm.removeItem(at: archiveURL)

        // 1. Stream download directly to disk while computing SHA-256 in a single pass
        var req = URLRequest(url: release.downloadURL)
        req.httpMethod = "GET"
        req.timeoutInterval = 180.0
        req.setValue("SteaMetal-macOS", forHTTPHeaderField: "User-Agent")

        let (asyncBytes, response) = try await session.bytes(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AutoUpdateError.httpFailure(http.statusCode)
        }

        let expectedBytes = max(Int64(0), http.expectedContentLength)
        fm.createFile(atPath: partURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: partURL)
        var hasher = SHA256()
        var downloadedBytes: Int64 = 0
        var buffer = Data()
        buffer.reserveCapacity(65_536)
        var lastProgressEmit = Date.distantPast

        do {
            for try await byte in asyncBytes {
                if Task.isCancelled {
                    try? handle.close()
                    try? fm.removeItem(at: partURL)
                    throw CancellationError()
                }
                buffer.append(byte)
                if buffer.count >= 65_536 {
                    try handle.write(contentsOf: buffer)
                    hasher.update(data: buffer)
                    downloadedBytes += Int64(buffer.count)
                    buffer.removeAll(keepingCapacity: true)
                    let now = Date()
                    if expectedBytes > 0 && now.timeIntervalSince(lastProgressEmit) >= 0.12 {
                        lastProgressEmit = now
                        onProgress(min(0.99, Double(downloadedBytes) / Double(expectedBytes)))
                    }
                }
            }
            if !buffer.isEmpty {
                try handle.write(contentsOf: buffer)
                hasher.update(data: buffer)
                downloadedBytes += Int64(buffer.count)
            }
            try handle.close()
        } catch {
            try? handle.close()
            try? fm.removeItem(at: partURL)
            throw error
        }

        try fm.moveItem(at: partURL, to: archiveURL)
        onProgress(1.0)
        onVerifying()

        // 2. Cryptographic SHA-256 verification against release note or companion `.sha256` asset
        let actualSHA = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        let expectedSHA = try await resolveExpectedSHA256(for: release)
        if let expectedSHA, !expectedSHA.isEmpty {
            if actualSHA.caseInsensitiveCompare(expectedSHA) != .orderedSame {
                try? fm.removeItem(at: archiveURL)
                throw AutoUpdateError.checksumMismatch(expected: expectedSHA.lowercased(), actual: actualSHA)
            }
        }

        // 3. Silently mount DMG (or extract ZIP), verify codesign, and stage SteaMetal.app
        let stagedAppURL = stagedDir.appendingPathComponent("SteaMetal.app", isDirectory: true)
        try? fm.removeItem(at: stagedAppURL)

        if lower.hasSuffix(".dmg") {
            let mountPoint = updatesRoot.appendingPathComponent("mount-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: mountPoint, withIntermediateDirectories: true)
            defer {
                _ = try? Self.runTool("/usr/bin/hdiutil", args: ["detach", mountPoint.path, "-force"])
                try? fm.removeItem(at: mountPoint)
                try? fm.removeItem(at: archiveURL)
            }

            let attach = try Self.runTool(
                "/usr/bin/hdiutil",
                args: ["attach", "-nobrowse", "-readonly", "-noverify", "-mountpoint", mountPoint.path, archiveURL.path]
            )
            guard attach.exitCode == 0 else {
                throw AutoUpdateError.mountFailed(attach.stderr.isEmpty ? "exit \(attach.exitCode)" : attach.stderr)
            }

            guard let sourceApp = Self.findAppBundle(in: mountPoint) else {
                throw AutoUpdateError.appBundleNotFoundInArchive
            }
            try Self.verifyCodeSignature(of: sourceApp)

            let copy = try Self.runTool("/usr/bin/ditto", args: [sourceApp.path, stagedAppURL.path])
            guard copy.exitCode == 0 else {
                throw AutoUpdateError.mountFailed("ditto staging failed (\(copy.exitCode))")
            }
        } else {
            let extractDir = updatesRoot.appendingPathComponent("extract-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
            defer {
                try? fm.removeItem(at: extractDir)
                try? fm.removeItem(at: archiveURL)
            }

            let unzip = try Self.runTool("/usr/bin/ditto", args: ["-xk", archiveURL.path, extractDir.path])
            guard unzip.exitCode == 0 else {
                throw AutoUpdateError.mountFailed("ZIP extraction failed (\(unzip.exitCode))")
            }
            guard let sourceApp = Self.findAppBundle(in: extractDir) else {
                throw AutoUpdateError.appBundleNotFoundInArchive
            }
            try Self.verifyCodeSignature(of: sourceApp)
            try fm.moveItem(at: sourceApp, to: stagedAppURL)
        }

        let record = StagedUpdateRecord(
            release: release,
            stagedAppPath: stagedAppURL.path,
            verifiedSHA256: actualSHA,
            stagedAt: Date()
        )
        let encoded = try JSONEncoder().encode(record)
        try encoded.write(to: manifestURL, options: .atomic)
        return record
    }

    public func scheduleInstallAndRelaunch(
        stagedAppURL: URL,
        currentAppURL: URL,
        relaunch: Bool
    ) throws {
        guard currentAppURL.pathExtension.lowercased() == "app" else {
            throw AutoUpdateError.notRunningFromAppBundle
        }
        guard FileManager.default.fileExists(atPath: stagedAppURL.path) else {
            throw AutoUpdateError.appBundleNotFoundInArchive
        }

        let scriptURL = updatesRoot.appendingPathComponent("apply-update.sh")
        let script = Self.buildAtomicSwapScript(
            pid: ProcessInfo.processInfo.processIdentifier,
            stagedAppPath: stagedAppURL.path,
            currentAppPath: currentAppURL.path,
            updatesRootPath: updatesRoot.path,
            relaunch: relaunch
        )
        try FileManager.default.createDirectory(at: updatesRoot, withIntermediateDirectories: true)
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "nohup /bin/sh '\(Self.shellEscape(scriptURL.path))' >/dev/null 2>&1 &"]
        try proc.run()
    }

    // MARK: - Pure Testable Helpers

    public static func parseSHA256Text(_ text: String) -> String? {
        for rawToken in text.split(whereSeparator: { $0.isWhitespace }) {
            let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if token.count == 64 && token.allSatisfy({ $0.isHexDigit }) {
                return token.lowercased()
            }
        }
        return nil
    }

    public static func buildAtomicSwapScript(
        pid: Int32,
        stagedAppPath: String,
        currentAppPath: String,
        updatesRootPath: String,
        relaunch: Bool
    ) -> String {
        let escapedStaged = shellEscape(stagedAppPath)
        let escapedCurrent = shellEscape(currentAppPath)
        let escapedBackup = shellEscape("\(currentAppPath).steametal-prev")
        let escapedRoot = shellEscape(updatesRootPath)
        let relaunchBlock = relaunch ? "/usr/bin/open -a '\(escapedCurrent)'" : "true"

        return """
        #!/bin/sh
        set -eu
        PID=\(pid)
        WAIT_COUNT=0
        while kill -0 "$PID" 2>/dev/null; do
          sleep 0.15
          WAIT_COUNT=$((WAIT_COUNT + 1))
          if [ "$WAIT_COUNT" -ge 200 ]; then
            break
          fi
        done

        STAGED='\(escapedStaged)'
        TARGET='\(escapedCurrent)'
        BACKUP='\(escapedBackup)'

        if [ ! -d "$STAGED" ]; then
          exit 0
        fi

        rm -rf "$BACKUP"
        if [ -d "$TARGET" ]; then
          mv "$TARGET" "$BACKUP"
        fi

        if /usr/bin/ditto "$STAGED" "$TARGET"; then
          /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
          rm -rf "$BACKUP"
          rm -rf '\(escapedRoot)'
          \(relaunchBlock)
        else
          rm -rf "$TARGET"
          if [ -d "$BACKUP" ]; then
            mv "$BACKUP" "$TARGET"
          fi
          exit 1
        fi
        """
    }

    private func resolveExpectedSHA256(for release: ReleaseUpdateInfo) async throws -> String? {
        if let inline = release.expectedSHA256, !inline.isEmpty {
            return inline.lowercased()
        }
        guard let shaURL = release.sha256AssetURL else { return nil }
        var req = URLRequest(url: shaURL)
        req.httpMethod = "GET"
        req.timeoutInterval = 15.0
        req.setValue("SteaMetal-macOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return Self.parseSHA256Text(text)
    }

    private static func findAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        let direct = directory.appendingPathComponent("SteaMetal.app")
        if fm.fileExists(atPath: direct.path) {
            return direct
        }
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        return items.first { $0.pathExtension.lowercased() == "app" }
    }

    private static func verifyCodeSignature(of appURL: URL) throws {
        let res = try runTool("/usr/bin/codesign", args: ["--verify", "--deep", "--strict", appURL.path])
        guard res.exitCode == 0 else {
            throw AutoUpdateError.codeSignatureInvalid(res.stderr.isEmpty ? "exit \(res.exitCode)" : res.stderr)
        }
    }

    private static func runTool(_ executable: String, args: [String]) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        try proc.run()
        proc.waitUntilExit()
        let outStr = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errStr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (proc.terminationStatus, outStr.trimmingCharacters(in: .whitespacesAndNewlines), errStr.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func shellEscape(_ value: String) -> String {
        value.replacingOccurrences(of: "'", with: "'\\''")
    }
}

// MARK: - Background Auto-Update Engine (Zero Launch Jank + Silent Staging + Apply on Relaunch)

@MainActor
@Observable
public final class AutoUpdateChecker {
    public static let defaultEndpoint = URL(string: "https://api.github.com/repos/anandakrishnone/steametal/releases?per_page=10")!
    public static let fallbackAppVersion = SteaMetalVersion(major: 0, minor: 3, patch: 0, prerelease: "beta")
    public static var currentAppVersion: SteaMetalVersion {
        if let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           let parsed = SteaMetalVersion(parsing: short) {
            return parsed
        }
        return fallbackAppVersion
    }
    public static let autoCheckPreferenceKey = "in.airaai.steametal.autoUpdateEnabled"

    public var isAutoCheckEnabled: Bool {
        didSet {
            if persistPreferences {
                userDefaults.set(isAutoCheckEnabled, forKey: Self.autoCheckPreferenceKey)
            }
        }
    }
    public var status: UpdateCheckStatus = .idle
    public var lastCheckedAt: Date?
    public var cachedETag: String?
    public var stagedRecord: StagedUpdateRecord?

    public let currentVersion: SteaMetalVersion
    public let installer: (any UpdateInstalling)?
    public let autoStageOnDiscovery: Bool
    private let endpointURL: URL
    private let transport: any UpdateHTTPTransport
    private let logStore: SteaMetalLogStore?
    private let userDefaults: UserDefaults
    private let persistPreferences: Bool
    private var backgroundTask: Task<Void, Never>?
    private var stageTask: Task<Void, Never>?
    private var terminateObserver: NSObjectProtocol?
    private var hasScheduledExitApply: Bool = false

    public init(
        currentVersion: SteaMetalVersion = AutoUpdateChecker.currentAppVersion,
        endpointURL: URL = AutoUpdateChecker.defaultEndpoint,
        transport: any UpdateHTTPTransport = URLSessionUpdateTransport(),
        installer: (any UpdateInstalling)? = nil,
        autoStageOnDiscovery: Bool = false,
        persistPreferences: Bool = false,
        userDefaults: UserDefaults = .standard,
        logStore: SteaMetalLogStore? = nil
    ) {
        self.currentVersion = currentVersion
        self.endpointURL = endpointURL
        self.transport = transport
        self.installer = installer
        self.autoStageOnDiscovery = autoStageOnDiscovery
        self.persistPreferences = persistPreferences
        self.userDefaults = userDefaults
        self.logStore = logStore

        if persistPreferences, userDefaults.object(forKey: Self.autoCheckPreferenceKey) != nil {
            self.isAutoCheckEnabled = userDefaults.bool(forKey: Self.autoCheckPreferenceKey)
        } else {
            self.isAutoCheckEnabled = true
        }

        // Restore an already-staged newer update, or clean up after a completed update relaunch
        if let installer, let existing = installer.loadStagedRecord() {
            if existing.release.version > currentVersion {
                self.stagedRecord = existing
                self.status = .staged(existing.release, stagedAppURL: existing.stagedAppURL)
                self.logStore?.append(
                    level: .notice,
                    category: .updater,
                    message: "Found staged update SteaMetal v\(existing.release.version) ready to apply."
                )
            } else {
                installer.clearStagedUpdates()
            }
        }
    }

    public var pendingRelease: ReleaseUpdateInfo? {
        switch status {
        case .updateAvailable(let info),
             .downloading(let info, _),
             .verifying(let info),
             .staged(let info, _):
            return info
        default:
            return stagedRecord?.release
        }
    }

    public var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    /// Registers a quiet quit-time hook so any staged update applies cleanly on normal app exit.
    public func installQuitApplyHookIfNeeded() {
        guard terminateObserver == nil, installer != nil, isRunningFromAppBundle else { return }
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.hasScheduledExitApply else { return }
                _ = self.applyStagedUpdateOnQuit(relaunch: false)
            }
        }
    }

    /// Launches a low-priority utility background update check at app startup plus periodic 6-hour checks.
    public func scheduleStartupCheck(
        delayMs: Int = 900,
        repeatIntervalSeconds: TimeInterval = 6 * 3600,
        onUpdateAvailable: (@MainActor (ReleaseUpdateInfo) -> Void)? = nil,
        onUpdateStaged: (@MainActor (ReleaseUpdateInfo) -> Void)? = nil
    ) {
        installQuitApplyHookIfNeeded()
        guard isAutoCheckEnabled else { return }
        backgroundTask?.cancel()
        backgroundTask = Task { @MainActor [weak self] in
            if delayMs > 0 {
                try? await Task.sleep(for: .milliseconds(delayMs))
            }
            while !Task.isCancelled {
                guard let self else { return }
                if self.isAutoCheckEnabled, !self.status.isBusy {
                    let result = await self.checkNow(silentIfOffline: true)
                    if case .updateAvailable(let info) = result {
                        onUpdateAvailable?(info)
                        if self.autoStageOnDiscovery, self.installer != nil {
                            if let record = await self.downloadAndStage(info) {
                                onUpdateStaged?(record.release)
                            }
                        }
                    } else if case .staged(let info, _) = result {
                        onUpdateStaged?(info)
                    }
                }
                guard repeatIntervalSeconds > 0 else { return }
                try? await Task.sleep(for: .seconds(repeatIntervalSeconds))
            }
        }
    }

    @discardableResult
    public func checkNow(silentIfOffline: Bool = false) async -> UpdateCheckStatus {
        if case .staged(let info, let appURL) = status, info.version > currentVersion {
            return .staged(info, stagedAppURL: appURL)
        }

        status = .checking
        let etagToSend = cachedETag
        let endpoint = endpointURL
        let httpTransport = transport

        // Execute network + JSON decoding strictly off the MainActor at utility QoS
        let fetched: Result<UpdateHTTPResponse, Error> = await Task.detached(priority: .utility) {
            do {
                let res = try await httpTransport.fetchLatestRelease(url: endpoint, etag: etagToSend)
                return .success(res)
            } catch {
                return .failure(error)
            }
        }.value

        let now = Date()
        lastCheckedAt = now

        switch fetched {
        case .failure(let error):
            if silentIfOffline {
                status = .offlineSilent(checkedAt: now)
                logStore?.append(level: .info, category: .updater, message: "Background update check skipped while offline.")
            } else {
                status = .failed("Unable to reach update server")
                logStore?.append(level: .warning, category: .updater, message: "Update check failed: \(error.localizedDescription)")
            }
            return status

        case .success(let response):
            if let newETag = response.etag, !newETag.isEmpty {
                cachedETag = newETag
            }
            if response.statusCode == 304 {
                status = .upToDate(current: currentVersion, checkedAt: now)
                logStore?.append(level: .info, category: .updater, message: "Update check hit 304 ETag cache (v\(currentVersion) current).")
                return status
            }
            guard (200..<300).contains(response.statusCode) else {
                status = silentIfOffline ? .offlineSilent(checkedAt: now) : .failed("Update check returned HTTP \(response.statusCode)")
                return status
            }
            guard let release = Self.parseGitHubRelease(data: response.body) else {
                status = .upToDate(current: currentVersion, checkedAt: now)
                return status
            }
            if release.version > currentVersion {
                if let existing = stagedRecord, existing.release.version == release.version {
                    status = .staged(existing.release, stagedAppURL: existing.stagedAppURL)
                } else {
                    status = .updateAvailable(release)
                    logStore?.append(level: .notice, category: .updater, message: "New release detected: SteaMetal \(release.version).")
                }
            } else {
                status = .upToDate(current: currentVersion, checkedAt: now)
                logStore?.append(level: .info, category: .updater, message: "SteaMetal v\(currentVersion) is up to date.")
            }
            return status
        }
    }

    /// Downloads, verifies SHA-256 + codesign, and silently stages `SteaMetal.app` off the MainActor.
    @discardableResult
    public func downloadAndStage(
        _ release: ReleaseUpdateInfo,
        onProgress: (@MainActor @Sendable (Double) -> Void)? = nil
    ) async -> StagedUpdateRecord? {
        guard let installer else { return nil }
        if let existing = stagedRecord, existing.release.version == release.version {
            status = .staged(existing.release, stagedAppURL: existing.stagedAppURL)
            return existing
        }

        stageTask?.cancel()
        status = .downloading(release, progress: 0.0)
        logStore?.append(level: .info, category: .updater, message: "Downloading SteaMetal v\(release.version) in background...")

        let handleProgress: @Sendable (Double) -> Void = { [weak self] frac in
            Task { @MainActor in
                guard let self else { return }
                self.status = .downloading(release, progress: frac)
                onProgress?(frac)
            }
        }
        let handleVerifying: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in
                self?.status = .verifying(release)
            }
        }

        let work = Task.detached(priority: .utility) { () -> Result<StagedUpdateRecord, Error> in
            do {
                let record = try await installer.downloadAndStage(
                    release: release,
                    onProgress: handleProgress,
                    onVerifying: handleVerifying
                )
                return .success(record)
            } catch {
                return .failure(error)
            }
        }
        stageTask = Task { _ = await work.value }

        let outcome = await work.value
        switch outcome {
        case .success(let record):
            stagedRecord = record
            status = .staged(record.release, stagedAppURL: record.stagedAppURL)
            logStore?.append(
                level: .notice,
                category: .updater,
                message: "Verified & staged SteaMetal v\(record.release.version) (SHA256 \(record.verifiedSHA256.prefix(12))...)."
            )
            return record
        case .failure(let error):
            status = .failed(error.localizedDescription)
            logStore?.append(
                level: .warning,
                category: .updater,
                message: "Auto-update staging failed: \(error.localizedDescription)"
            )
            return nil
        }
    }

    /// Schedules the atomic `.app` swap script (and terminates to relaunch when `relaunch == true` inside a `.app` bundle).
    @discardableResult
    public func applyStagedUpdateOnQuit(
        relaunch: Bool,
        currentAppURL: URL = Bundle.main.bundleURL,
        terminateApp: Bool = false
    ) -> Bool {
        guard let installer, let record = stagedRecord else { return false }
        guard currentAppURL.pathExtension.lowercased() == "app" else { return false }
        do {
            try installer.scheduleInstallAndRelaunch(
                stagedAppURL: record.stagedAppURL,
                currentAppURL: currentAppURL,
                relaunch: relaunch
            )
            hasScheduledExitApply = true
            logStore?.append(
                level: .notice,
                category: .updater,
                message: "Applying staged SteaMetal v\(record.release.version)\(relaunch ? " and relaunching..." : " on exit.")"
            )
            if terminateApp {
                NSApplication.shared.terminate(nil)
            }
            return true
        } catch {
            logStore?.append(
                level: .warning,
                category: .updater,
                message: "Could not apply staged update: \(error.localizedDescription)"
            )
            return false
        }
    }

    public static func verifySHA256(data: Data, expectedHex: String) -> Bool {
        let digest = SHA256.hash(data: data)
        let actual = digest.map { String(format: "%02x", $0) }.joined()
        return actual.caseInsensitiveCompare(expectedHex.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    public static func parseGitHubRelease(data: Data) -> ReleaseUpdateInfo? {
        guard let raw = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        if let dict = raw as? [String: Any] {
            return parseGitHubReleaseObject(dict)
        }
        if let list = raw as? [[String: Any]] {
            return list
                .compactMap { parseGitHubReleaseObject($0) }
                .max(by: { $0.version < $1.version })
        }
        return nil
    }

    private static func parseGitHubReleaseObject(_ json: [String: Any]) -> ReleaseUpdateInfo? {
        if (json["draft"] as? Bool) == true {
            return nil
        }
        guard let tag = json["tag_name"] as? String,
              let version = SteaMetalVersion(parsing: tag) else {
            return nil
        }
        let title = (json["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = (json["body"] as? String) ?? ""
        let published = json["published_at"] as? String
        let htmlURLString = (json["html_url"] as? String) ?? "https://github.com/anandakrishnone/steametal/releases"

        var assetURL = URL(string: htmlURLString)!
        var shaAssetURL: URL? = nil

        if let assets = json["assets"] as? [[String: Any]] {
            var bestDMG: URL? = nil
            var fallbackZip: URL? = nil
            for asset in assets {
                guard let name = asset["name"] as? String,
                      let dl = asset["browser_download_url"] as? String,
                      let parsed = URL(string: dl) else { continue }
                let lower = name.lowercased()
                if lower.hasSuffix(".dmg.sha256") || lower.hasSuffix(".sha256") || lower == "checksums.txt" {
                    if shaAssetURL == nil || lower.contains("dmg") {
                        shaAssetURL = parsed
                    }
                } else if lower.hasSuffix(".dmg") {
                    if bestDMG == nil || lower.contains("applesilicon") || lower.contains("arm64") {
                        bestDMG = parsed
                    }
                } else if lower.hasSuffix(".zip") && fallbackZip == nil {
                    fallbackZip = parsed
                }
            }
            if let bestDMG {
                assetURL = bestDMG
            } else if let fallbackZip {
                assetURL = fallbackZip
            }
        }

        // Optional SHA256 line extraction from release notes ("SHA256: <64 hex>")
        let sha = extractSHA256(from: body)

        return ReleaseUpdateInfo(
            version: version,
            tagName: tag,
            title: (title?.isEmpty == false) ? title! : "SteaMetal \(version)",
            releaseNotes: body,
            downloadURL: assetURL,
            expectedSHA256: sha,
            sha256AssetURL: shaAssetURL,
            publishedAt: published
        )
    }

    private static func extractSHA256(from notes: String) -> String? {
        for line in notes.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("sha256:") {
                let value = trimmed.dropFirst(7).trimmingCharacters(in: .whitespaces)
                if value.count == 64 && value.allSatisfy({ $0.isHexDigit }) {
                    return value.lowercased()
                }
            }
        }
        return nil
    }
}
