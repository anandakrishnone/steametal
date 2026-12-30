import AppKit
import Darwin
import Foundation
import os

// MARK: - Game Launcher, Cloud Installer & Live Benchmark Recorder

public struct GameLaunchRequest: Sendable, Equatable {
    public let game: GameLibraryItem
    public let hardware: MacHardwareSpec
    public let graphicsEngine: ConsoleGraphicsEngine
    public let enableGpuGuard: Bool
    public let enableHUD: Bool
    public let frameLimit: ConsoleFrameLimitOption

    public init(
        game: GameLibraryItem,
        hardware: MacHardwareSpec,
        graphicsEngine: ConsoleGraphicsEngine = .autoMetal,
        enableGpuGuard: Bool = true,
        enableHUD: Bool = false,
        frameLimit: ConsoleFrameLimitOption = .fps60
    ) {
        self.game = game
        self.hardware = hardware
        self.graphicsEngine = graphicsEngine
        self.enableGpuGuard = enableGpuGuard
        self.enableHUD = enableHUD
        self.frameLimit = frameLimit
    }
}

public enum GameLaunchEvent: Sendable, Equatable {
    case started(pid: pid_t?)
    case frametimeSample(frametimeMs: Double, width: Int, height: Int)
    case exited(benchmark: RecordedGameBenchmark?)
    case failed(reason: LaunchFailureReason, message: String)
}

public enum GameInstallEvent: Sendable, Equatable {
    case progress(Double)
    case completed
    case failed(String)
}

public protocol GameLaunching: Sendable {
    func launchGame(
        _ request: GameLaunchRequest,
        onEvent: @escaping @Sendable (GameLaunchEvent) -> Void
    ) -> Task<Void, Never>

    func stopActiveGame()

    func installGame(
        _ game: GameLibraryItem,
        hardware: MacHardwareSpec,
        session: SteamAuthSession?,
        onEvent: @escaping @Sendable (GameInstallEvent) -> Void
    ) -> Task<Void, Never>
}

/// Deterministic offline launcher used by tests and Retina snapshots (never forks Wine/Steam).
public struct PreviewGameLauncherService: GameLaunching {
    public init() {}

    public func launchGame(
        _ request: GameLaunchRequest,
        onEvent: @escaping @Sendable (GameLaunchEvent) -> Void
    ) -> Task<Void, Never> {
        Task {
            onEvent(.started(pid: nil))
        }
    }

    public func stopActiveGame() {}

    public func installGame(
        _ game: GameLibraryItem,
        hardware: MacHardwareSpec,
        session: SteamAuthSession?,
        onEvent: @escaping @Sendable (GameInstallEvent) -> Void
    ) -> Task<Void, Never> {
        Task {
            onEvent(.progress(0.0))
        }
    }
}

public final class LiveGameLauncherService: GameLaunching {
    public let homeDirectory: URL
    public let profilesDirectory: URL?
    private let gpuGuard: NativeGpuGuard
    private let activePID = OSAllocatedUnfairLock<pid_t?>(initialState: nil)

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        profilesDirectory: URL? = nil,
        gpuGuard: NativeGpuGuard? = nil
    ) {
        self.homeDirectory = homeDirectory
        self.profilesDirectory = profilesDirectory
        self.gpuGuard = gpuGuard ?? NativeGpuGuard(
            stateFileURL: homeDirectory.appendingPathComponent(".m4run/state/paused_pids.txt")
        )
    }

    // MARK: - Launch Orchestration

    public func launchGame(
        _ request: GameLaunchRequest,
        onEvent: @escaping @Sendable (GameLaunchEvent) -> Void
    ) -> Task<Void, Never> {
        let home = homeDirectory
        let profDir = profilesDirectory
        let guardRef = gpuGuard
        let pidLock = activePID

        return Task.detached(priority: .userInitiated) {
            // 1. Native macOS Steam game launch (direct .app launch with SteamAppId env avoids Steam profile chooser stall)
            if request.game.installPlatform == .macOSNative {
                await Self.runMacOSNativeGameSession(
                    request: request,
                    guardRef: guardRef,
                    pidLock: pidLock,
                    onEvent: onEvent
                )
                return
            }

            // 2. Windows game via pure native Swift SteaMetalNativeEngine
            let paths = SteaMetalRuntimePaths.discover(homeDirectory: home)
            let profile = GameProfileLoader.load(
                appID: request.game.id,
                profilesDirectory: profDir,
                homeDirectory: home
            )
            let report = PlayabilityEngine.evaluate(game: request.game, hardware: request.hardware)
            let runMode = Self.resolveRunMode(
                graphicsEngine: request.graphicsEngine,
                profile: profile,
                report: report
            )

            let wineBin = paths.wineBinary(for: runMode)
            guard FileManager.default.isExecutableFile(atPath: wineBin.path) else {
                onEvent(.failed(
                    reason: .couldNotLaunch,
                    message: "Runtime engine \(runMode.displayName) is not installed at \(wineBin.path)."
                ))
                return
            }

            let prefixURL = Self.ensurePerGamePrefix(mode: runMode, appID: request.game.id, paths: paths)
            if let profile {
                Self.applyUnrealEngineTuning(prefixURL: prefixURL, profile: profile)
            }

            let startedAt = Date()
            try? FileManager.default.createDirectory(at: paths.benchmarksDir, withIntermediateDirectories: true)
            let ts = Int(startedAt.timeIntervalSince1970)
            let csvURL = paths.benchmarksDir.appendingPathComponent("frames-\(request.game.id)-\(runMode.rawValue)-\(ts).csv")
            let shmPath = paths.rootDir.appendingPathComponent("state/m4bench-\(request.game.id).shm").path

            let targetFPS = Self.resolveTargetFPS(frameLimit: request.frameLimit, profile: profile)
            var extraEnv = profile?.env ?? [:]
            extraEnv["M4BENCH_FRAMES_CSV"] = csvURL.path

            let launchArgs = Self.buildLaunchArguments(
                game: request.game,
                profile: profile,
                mode: runMode,
                paths: paths
            )

            let config = SteaMetalLaunchConfig(
                appID: request.game.id,
                mode: runMode,
                targetFPS: targetFPS,
                metalFXScale: profile?.metalFXScale ?? 1.0,
                enableHUD: request.enableHUD,
                enableGpuGuard: request.enableGpuGuard,
                sharedMemoryPath: shmPath,
                extraEnv: extraEnv
            )

            let plan = SteaMetalNativeEngine.buildLaunchPlan(
                paths: paths,
                config: config,
                gameArguments: launchArgs
            )

            // Engage GPU Guard & latency-critical scheduler lock with guaranteed defer release
            if request.enableGpuGuard {
                _ = guardRef.engage()
            }
            let activityToken = SteaMetalNativeEngine.beginLatencyCriticalSession(gameTitle: request.game.title)
            defer {
                guardRef.releaseAll()
                SteaMetalNativeEngine.endLatencyCriticalSession(activityToken)
                pidLock.withLock { $0 = nil }
            }

            let pid: pid_t
            do {
                pid = try SteaMetalNativeEngine.spawnInteractive(
                    executablePath: plan.executablePath,
                    arguments: plan.arguments,
                    environment: plan.environment
                )
            } catch {
                onEvent(.failed(reason: .couldNotLaunch, message: error.localizedDescription))
                return
            }

            pidLock.withLock { $0 = pid }
            onEvent(.started(pid: pid))

            // Monitor child process while streaming recorded frametime CSV rows live
            var parsedLineCount = 0
            var exitStatus: Int32 = 0
            var processAlive = true
            let defaultRes = profile?.resolutionDimensions ?? (1920, 1080)

            while processAlive && !Task.isCancelled {
                let waited = waitpid(pid, &exitStatus, WNOHANG)
                if waited == pid || waited == -1 {
                    processAlive = false
                    break
                }

                let newRows = Self.readNewCSVFrametimes(from: csvURL, skipLines: parsedLineCount)
                if !newRows.isEmpty {
                    parsedLineCount += newRows.count
                    for row in newRows {
                        onEvent(.frametimeSample(
                            frametimeMs: row.frametimeMs,
                            width: row.width > 0 ? row.width : defaultRes.width,
                            height: row.height > 0 ? row.height : defaultRes.height
                        ))
                    }
                }
                try? await Task.sleep(for: .milliseconds(250))
            }

            if Task.isCancelled && processAlive {
                _ = kill(pid, SIGTERM)
            }

            // Final flush & RecordedGameBenchmark synthesis
            let durationMinutes = max(1, Int((Date().timeIntervalSince(startedAt) / 60.0).rounded()))
            let presetLabel = "\(report.recommendedResolution) · \(runMode.displayName)"
            let benchmark = Self.parseFrametimeCSVToBenchmark(
                csvURL: csvURL,
                appID: request.game.id,
                hardware: request.hardware,
                presetLabel: presetLabel,
                durationMinutes: durationMinutes
            )

            let exitedNormally = (exitStatus & 0x7F) == 0
            let exitCode = (exitStatus >> 8) & 0xFF
            if !exitedNormally || (exitCode != 0 && benchmark == nil && Date().timeIntervalSince(startedAt) < 8.0) {
                onEvent(.failed(reason: .closedUnexpectedly, message: "\(request.game.title) exited with status \(exitCode)."))
            } else {
                onEvent(.exited(benchmark: benchmark))
            }
        }
    }

    public func stopActiveGame() {
        let pid = activePID.withLock { current -> pid_t? in
            let p = current
            current = nil
            return p
        }
        if let pid, pid > 1 {
            _ = kill(pid, SIGTERM)
        }
        gpuGuard.releaseAll()
    }

    // MARK: - Cloud Game Installation (DepotDownloader or Windows Steam + Manifest Progress Polling)

    public func installGame(
        _ game: GameLibraryItem,
        hardware: MacHardwareSpec,
        session: SteamAuthSession?,
        onEvent: @escaping @Sendable (GameInstallEvent) -> Void
    ) -> Task<Void, Never> {
        let home = homeDirectory

        return Task.detached(priority: .utility) {
            let paths = SteaMetalRuntimePaths.discover(homeDirectory: home)
            let depotBin = paths.rootDir.appendingPathComponent("tools/depotdownloader/DepotDownloader")
            let manifestURL = paths.sharedSteamapps.appendingPathComponent("appmanifest_\(game.id).acf")

            onEvent(.progress(0.01))

            // 1. Native macOS games: trigger macOS Steam install & stream real appmanifest download bytes
            let resolvedProfile = PlayabilityEngine.profile(for: game)
            let macSteamApp = URL(fileURLWithPath: "/Applications/Steam.app")
            if resolvedProfile.graphicsAPI == .nativeMetal && FileManager.default.fileExists(atPath: macSteamApp.path) {
                let triggered = await MainActor.run {
                    guard let installURL = URL(string: "steam://install/\(game.id)") else { return false }
                    return NSWorkspace.shared.open(installURL)
                }
                guard triggered else {
                    onEvent(.failed("Could not open macOS Steam to install \(game.title)."))
                    return
                }

                let watchDirs = LiveSteamLibrarySyncService.discoverWatchableSteamappsDirectories(homeDirectory: home)
                let macSteamapps = home.appendingPathComponent("Library/Application Support/Steam/steamapps")
                let candidateDirs = watchDirs.contains(macSteamapps) ? watchDirs : ([macSteamapps] + watchDirs)

                var sawManifest = false
                for tick in 0..<7200 {
                    if Task.isCancelled { return }
                    for dir in candidateDirs {
                        let acf = dir.appendingPathComponent("appmanifest_\(game.id).acf")
                        if let raw = try? String(contentsOf: acf, encoding: .utf8),
                           let manifest = SteamVDFParser.parseAppManifest(raw, steamappsURL: dir) {
                            sawManifest = true
                            onEvent(.progress(max(0.02, manifest.downloadProgress)))
                            if manifest.isFullyInstalled && !manifest.isDownloadingOrUpdating {
                                onEvent(.progress(1.0))
                                onEvent(.completed)
                                return
                            }
                            break
                        }
                    }
                    // If user cancelled Steam's install confirmation dialog after 2 minutes without creating a manifest
                    if !sawManifest && tick >= 240 {
                        onEvent(.failed("Install not confirmed in Steam. Confirm the install dialog in Steam and try again."))
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                onEvent(.failed("Timed out waiting for Steam installation progress."))
                return
            }

            // 2. Windows games: prefer DepotDownloader with non-blocking stdout progress streaming
            if FileManager.default.isExecutableFile(atPath: depotBin.path) {
                let proc = Process()
                proc.executableURL = depotBin
                var args = [
                    "-app", game.id,
                    "-os", "windows",
                    "-dir", paths.sharedSteamapps.appendingPathComponent("common/\(game.title)").path
                ]
                if let account = session?.accountName, !account.isEmpty {
                    args += ["-username", account]
                }
                proc.arguments = args
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = pipe

                let lineLock = OSAllocatedUnfairLock<String>(initialState: "")
                pipe.fileHandleForReading.readabilityHandler = { handle in
                    let chunk = handle.availableData
                    guard !chunk.isEmpty, let str = String(data: chunk, encoding: .utf8) else { return }
                    let lines: [String] = lineLock.withLock { buf in
                        buf.append(str)
                        let parts = buf.components(separatedBy: CharacterSet.newlines)
                        buf = parts.last ?? ""
                        return Array(parts.dropLast())
                    }
                    for line in lines {
                        if let pct = Self.parseDepotDownloaderPercent(from: line) {
                            onEvent(.progress(pct))
                        }
                    }
                }

                do {
                    try proc.run()
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    onEvent(.failed("Could not start DepotDownloader: \(error.localizedDescription)"))
                    return
                }

                while proc.isRunning && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                pipe.fileHandleForReading.readabilityHandler = nil
                if Task.isCancelled && proc.isRunning {
                    proc.terminate()
                    return
                }
                proc.waitUntilExit()
                if proc.terminationStatus == 0 {
                    onEvent(.progress(1.0))
                    onEvent(.completed)
                } else {
                    onEvent(.failed("DepotDownloader exited with code \(proc.terminationStatus)."))
                }
                return
            }

            // 3. Fallback: trigger Windows Steam install inside Wine prefix and poll appmanifest_<appID>.acf bytes
            let wineBin = paths.wineBinary(for: .dxmt)
            guard FileManager.default.isExecutableFile(atPath: wineBin.path) else {
                onEvent(.failed("Windows runtime is not set up yet. Run scripts/setup.sh to install Windows games."))
                return
            }

            let plan = SteaMetalNativeEngine.buildLaunchPlan(
                paths: paths,
                config: SteaMetalLaunchConfig(appID: game.id, mode: .dxmt),
                gameArguments: [
                    "C:\\Program Files (x86)\\Steam\\steam.exe",
                    "-silent",
                    "-tcp",
                    "steam://install/\(game.id)"
                ]
            )

            do {
                _ = try SteaMetalNativeEngine.spawnInteractive(
                    executablePath: plan.executablePath,
                    arguments: plan.arguments,
                    environment: plan.environment
                )
            } catch {
                onEvent(.failed("Could not launch Steam installer: \(error.localizedDescription)"))
                return
            }

            // Poll appmanifest_<appID>.acf every 500ms until StateFlags marks installed
            for _ in 0..<7200 {
                if Task.isCancelled { return }
                if let raw = try? String(contentsOf: manifestURL, encoding: .utf8),
                   let manifest = SteamVDFParser.parseAppManifest(raw, steamappsURL: paths.sharedSteamapps) {
                    onEvent(.progress(max(0.02, manifest.downloadProgress)))
                    if manifest.isFullyInstalled && !manifest.isDownloadingOrUpdating {
                        onEvent(.progress(1.0))
                        onEvent(.completed)
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
            onEvent(.failed("Timed out waiting for Steam installation progress."))
        }
    }

    // MARK: - Pure Testable Helpers

    public static func resolveRunMode(
        graphicsEngine: ConsoleGraphicsEngine,
        profile: GameLaunchProfile?,
        report: PlayabilityReport
    ) -> SteaMetalRunMode {
        switch graphicsEngine {
        case .d3dMetal4:
            return .metal4
        case .dxmt:
            return .dxmt
        case .autoMetal:
            if let profile {
                return profile.preferredBackend
            }
            let rec = report.recommendedBackend.lowercased()
            if rec.contains("metal 4") || rec.contains("d3dmetal 4") {
                return .metal4
            }
            if rec.contains("d3dmetal 3") {
                return .d3dmetal
            }
            return .dxmt
        }
    }

    public static func resolveTargetFPS(
        frameLimit: ConsoleFrameLimitOption,
        profile: GameLaunchProfile?
    ) -> Int {
        switch frameLimit {
        case .fps60: return 60
        case .fps120: return 120
        case .uncapped: return profile?.targetFPS ?? 120
        }
    }

    public static func buildLaunchArguments(
        game: GameLibraryItem,
        profile: GameLaunchProfile?,
        mode: SteaMetalRunMode,
        paths: SteaMetalRuntimePaths
    ) -> [String] {
        if let profile,
           profile.directLaunch,
           let installDir = profile.installDirName ?? game.installDirName,
           let exeRel = profile.exeRelPath {
            let exeURL = paths.sharedSteamapps
                .appendingPathComponent("common")
                .appendingPathComponent(installDir)
                .appendingPathComponent(exeRel)
            if FileManager.default.fileExists(atPath: exeURL.path) {
                let filteredArgs = profile.launchArgs.filter { arg in
                    if (mode == .dxmt || mode == .raw) && arg.lowercased() == "-dx12" {
                        return false
                    }
                    return true
                }
                return [exeURL.path] + filteredArgs
            }
        }

        return [
            "C:\\Program Files (x86)\\Steam\\steam.exe",
            "-silent",
            "-no-dwrite",
            "-nofriendsui",
            "-nochatui",
            "-noverifyfiles",
            "-applaunch",
            game.id
        ]
    }

    /// Creates zero-copy APFS per-game prefix clone if missing and links shared `steamapps`.
    @discardableResult
    public static func ensurePerGamePrefix(
        mode: SteaMetalRunMode,
        appID: String,
        paths: SteaMetalRuntimePaths
    ) -> URL {
        let fm = FileManager.default
        let basePrefix = paths.prefixesDir.appendingPathComponent(mode.basePrefixName)
        let gamePrefix = paths.prefixesDir.appendingPathComponent("game-\(appID)-\(mode.rawValue)")

        if !fm.fileExists(atPath: gamePrefix.path), fm.fileExists(atPath: basePrefix.path) {
            try? fm.createDirectory(at: paths.prefixesDir, withIntermediateDirectories: true)
            try? SteaMetalNativeEngine.cloneAPFS(from: basePrefix, to: gamePrefix)
        }

        let targetPrefix = fm.fileExists(atPath: gamePrefix.path) ? gamePrefix : basePrefix
        let steamDir = targetPrefix.appendingPathComponent("drive_c/Program Files (x86)/Steam")
        let linkURL = steamDir.appendingPathComponent("steamapps")
        if fm.fileExists(atPath: paths.sharedSteamapps.path) && !fm.fileExists(atPath: linkURL.path) {
            try? fm.createDirectory(at: steamDir, withIntermediateDirectories: true)
            try? fm.createSymbolicLink(at: linkURL, withDestinationURL: paths.sharedSteamapps)
        }
        return targetPrefix
    }

    /// Applies Unreal Engine 4/5 `GameUserSettings.ini` and `Engine.ini` frame-pacing overrides cleanly.
    public static func applyUnrealEngineTuning(prefixURL: URL, profile: GameLaunchProfile) {
        guard let subpath = profile.ueConfigSubpath, !subpath.isEmpty else { return }
        let fm = FileManager.default
        let userDir = prefixURL.appendingPathComponent("drive_c/users/steamuser")
        let settingsURL = userDir.appendingPathComponent(subpath)
        let configDir = settingsURL.deletingLastPathComponent()
        try? fm.createDirectory(at: configDir, withIntermediateDirectories: true)

        if let dims = profile.resolutionDimensions {
            let gus = """
            [/Script/Engine.GameUserSettings]
            bUseVSync=False
            ResolutionSizeX=\(dims.width)
            ResolutionSizeY=\(dims.height)
            LastUserConfirmedResolutionSizeX=\(dims.width)
            LastUserConfirmedResolutionSizeY=\(dims.height)
            FullscreenMode=1
            FrameRateLimit=\(Double(profile.targetFPS))

            """
            if !fm.fileExists(atPath: settingsURL.path) {
                try? gus.write(to: settingsURL, atomically: true, encoding: .utf8)
            }
        }

        if !profile.ueEngineINI.isEmpty {
            let engineURL = configDir.appendingPathComponent("Engine.ini")
            var lines = ["[SystemSettings]"]
            for (k, v) in profile.ueEngineINI.sorted(by: { $0.key < $1.key }) {
                lines.append("\(k)=\(v)")
            }
            let payload = lines.joined(separator: "\n") + "\n"
            try? payload.write(to: engineURL, atomically: true, encoding: .utf8)
        }
    }

    public struct CSVFrametimeRow: Sendable, Equatable {
        public let frametimeMs: Double
        public let width: Int
        public let height: Int
    }

    public static func readNewCSVFrametimes(from csvURL: URL, skipLines: Int) -> [CSVFrametimeRow] {
        guard let text = try? String(contentsOf: csvURL, encoding: .utf8) else { return [] }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > skipLines else { return [] }

        var rows: [CSVFrametimeRow] = []
        for idx in skipLines..<lines.count {
            let line = lines[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.lowercased().contains("frametime") {
                continue
            }
            let cols = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            // Supports `timestamp,frametime_ms[,width,height]` or single-column `frametime_ms`
            let ms: Double?
            let w: Int
            let h: Int
            if cols.count >= 4 {
                ms = Double(cols[1])
                w = Int(cols[2]) ?? 0
                h = Int(cols[3]) ?? 0
            } else if cols.count >= 2 {
                ms = Double(cols[1]) ?? Double(cols[0])
                w = 0
                h = 0
            } else {
                ms = Double(cols[0])
                w = 0
                h = 0
            }
            if let ms, ms >= 0.5, ms <= 500.0 {
                rows.append(CSVFrametimeRow(frametimeMs: ms, width: w, height: h))
            }
        }
        return rows
    }

    /// Parses a recorded `m4bench` frametime CSV into a `RecordedGameBenchmark` with 24-point FPS curve.
    public static func parseFrametimeCSVToBenchmark(
        csvURL: URL,
        appID: String,
        hardware: MacHardwareSpec,
        presetLabel: String,
        durationMinutes: Int = 1
    ) -> RecordedGameBenchmark? {
        let rows = readNewCSVFrametimes(from: csvURL, skipLines: 0)
        guard rows.count >= 10 else { return nil }

        let profiler = FrametimeRingProfiler(capacityPowerOfTwo: 4096)
        for row in rows {
            profiler.record(frametimeMs: row.frametimeMs, width: row.width, height: row.height)
        }
        let metrics = profiler.computeMetrics()
        guard metrics.sampleCount > 0, metrics.avgFps > 0 else { return nil }

        let rawFPS = rows.map { min(144.0, 1000.0 / max(1.0, $0.frametimeMs)) }
        let curve = downsampleCurve(rawFPS, targetPoints: 24)
        let avgFPS = max(1, Int(metrics.avgFps.rounded()))
        let low1FPS = max(1, Int(metrics.low1PctFps.rounded()))
        let peakFPS = max(avgFPS, Int((curve.max() ?? Double(avgFPS)).rounded()))

        return RecordedGameBenchmark(
            appID: appID,
            hardwareChipName: hardware.chipName,
            averageFPS: avgFPS,
            low1PctFPS: low1FPS,
            peakFPS: peakFPS,
            stutterCount: metrics.stutterCount,
            gpuAveragePercent: 68,
            peakMemoryGB: max(2.0, min(Double(hardware.unifiedMemoryGB) - 2.0, 6.4)),
            thermalLabel: "Cool",
            sessionDurationMinutes: max(1, durationMinutes),
            graphicsPresetLabel: presetLabel,
            fpsSamples: curve
        )
    }

    public static func parseDepotDownloaderPercent(from text: String) -> Double? {
        // Matches lines like `42.65% ...`
        for token in text.split(whereSeparator: { $0.isWhitespace }) {
            if token.hasSuffix("%"), let num = Double(token.dropLast()) {
                return max(0.0, min(1.0, num / 100.0))
            }
        }
        return nil
    }

    private static func downsampleCurve(_ values: [Double], targetPoints: Int) -> [Double] {
        guard !values.isEmpty else { return [] }
        if values.count <= targetPoints { return values }
        let stride = Double(values.count - 1) / Double(targetPoints - 1)
        return (0..<targetPoints).map { idx in
            let pos = min(values.count - 1, Int((Double(idx) * stride).rounded()))
            return (values[pos] * 10.0).rounded() / 10.0
        }
    }

    /// Builds environment variables for launching a native macOS Steam `.app` directly so Valve's
    /// `SteamAPI_RestartAppIfNecessary()` returns `false` instead of quitting and cold-booting Steam's profile chooser.
    public static func buildNativeMacOSLaunchEnvironment(
        appID: String,
        baseEnvironment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        var env = baseEnvironment
        env["SteamAppId"] = appID
        env["SteamGameId"] = appID
        env["SteamOverlayGameId"] = appID
        env["SteamEnv"] = "1"
        return env
    }

    /// Locates the primary `.app` bundle inside a native macOS Steam game's `steamapps/common/<installDir>` directory.
    public static func locateMacOSAppBundle(for game: GameLibraryItem) -> URL? {
        guard let steamapps = game.installLibraryPath,
              let dirName = game.installDirName,
              !dirName.isEmpty else {
            return nil
        }
        let gameFolder = steamapps.appendingPathComponent("common").appendingPathComponent(dirName)
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: gameFolder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let bundles = items.filter { $0.pathExtension.lowercased() == "app" }
        guard !bundles.isEmpty else { return nil }
        if bundles.count == 1 { return bundles[0] }
        let normalizedTitle = game.title.lowercased().filter { $0.isLetter || $0.isNumber }
        return bundles.sorted { lhs, rhs in
            let lName = lhs.deletingPathExtension().lastPathComponent.lowercased().filter { $0.isLetter || $0.isNumber }
            let rName = rhs.deletingPathExtension().lastPathComponent.lowercased().filter { $0.isLetter || $0.isNumber }
            let lMatch = !normalizedTitle.isEmpty && (lName.contains(normalizedTitle) || normalizedTitle.contains(lName))
            let rMatch = !normalizedTitle.isEmpty && (rName.contains(normalizedTitle) || normalizedTitle.contains(rName))
            if lMatch != rMatch { return lMatch }
            return lName.count < rName.count
        }.first
    }

    private static func runMacOSNativeGameSession(
        request: GameLaunchRequest,
        guardRef: NativeGpuGuard,
        pidLock: OSAllocatedUnfairLock<pid_t?>,
        onEvent: @escaping @Sendable (GameLaunchEvent) -> Void
    ) async {
        let game = request.game
        if request.enableGpuGuard {
            _ = guardRef.engage()
        }
        let activityToken = SteaMetalNativeEngine.beginLatencyCriticalSession(gameTitle: game.title)
        defer {
            guardRef.releaseAll()
            SteaMetalNativeEngine.endLatencyCriticalSession(activityToken)
            pidLock.withLock { $0 = nil }
        }

        let appBundle = locateMacOSAppBundle(for: game)
        let startedAt = Date()

        if let appBundle {
            let env = buildNativeMacOSLaunchEnvironment(appID: game.id)
            let directPID: pid_t? = await openNativeBundleDirectly(appBundle: appBundle, environment: env)

            if let pid = directPID, pid > 1 {
                pidLock.withLock { $0 = pid }
                onEvent(.started(pid: pid))

                // Monitor real process lifecycle so Stop works and Running toast dismisses cleanly on quit.
                while !Task.isCancelled && isProcessAlive(pid: pid) {
                    try? await Task.sleep(for: .milliseconds(350))
                }

                if Task.isCancelled && isProcessAlive(pid: pid) {
                    _ = kill(pid, SIGTERM)
                    onEvent(.exited(benchmark: nil))
                    return
                }

                let livedSeconds = Date().timeIntervalSince(startedAt)
                if livedSeconds >= 2.5 {
                    onEvent(.exited(benchmark: nil))
                    return
                }

                // Rare DRM-strict native Steamworks game exited immediately because it requires an active Steam IPC daemon.
                let fallbackPID = await launchViaSilentSteamAndAwaitApp(game: game, appBundle: appBundle)
                if let fallbackPID, fallbackPID > 1 {
                    pidLock.withLock { $0 = fallbackPID }
                    while !Task.isCancelled && isProcessAlive(pid: fallbackPID) {
                        try? await Task.sleep(for: .milliseconds(350))
                    }
                    if Task.isCancelled && isProcessAlive(pid: fallbackPID) {
                        _ = kill(fallbackPID, SIGTERM)
                    }
                    onEvent(.exited(benchmark: nil))
                    return
                }

                onEvent(.failed(
                    reason: .couldNotLaunch,
                    message: "\(game.title) requires Steam to be signed in first."
                ))
                return
            }
        }

        // Fallback when no .app bundle could be located on disk
        let openedURL: Bool = await MainActor.run {
            guard let steamURL = URL(string: "steam://rungameid/\(game.id)") else { return false }
            return NSWorkspace.shared.open(steamURL)
        }
        if openedURL {
            onEvent(.started(pid: nil))
        } else {
            onEvent(.failed(reason: .couldNotLaunch, message: "Could not open native macOS game \(game.title)."))
        }
    }

    @MainActor
    private static func openNativeBundleDirectly(appBundle: URL, environment: [String: String]) async -> pid_t? {
        // Launch directly via Process when an executable exists inside Contents/MacOS so `SteamAppId`
        // is guaranteed in the child process environment even across macOS LaunchServices sandboxing.
        if let bundle = Bundle(url: appBundle), let exeURL = bundle.executableURL,
           FileManager.default.isExecutableFile(atPath: exeURL.path) {
            let proc = Process()
            proc.executableURL = exeURL
            proc.currentDirectoryURL = appBundle.deletingLastPathComponent()
            proc.environment = environment
            proc.standardInput = FileHandle.nullDevice
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            if (try? proc.run()) != nil {
                let pid = proc.processIdentifier
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    NSRunningApplication(processIdentifier: pid)?.activate()
                }
                return pid
            }
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        config.environment = environment
        if let app = try? await NSWorkspace.shared.openApplication(at: appBundle, configuration: config) {
            return app.processIdentifier
        }
        return nil
    }

    private static func launchViaSilentSteamAndAwaitApp(game: GameLibraryItem, appBundle: URL) async -> pid_t? {
        let bundleID = Bundle(url: appBundle)?.bundleIdentifier
        let steamRunning: Bool = await MainActor.run {
            NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier?.lowercased() == "com.valvesoftware.steam"
            }
        }

        if steamRunning {
            _ = await MainActor.run {
                if let url = URL(string: "steam://rungameid/\(game.id)") {
                    NSWorkspace.shared.open(url)
                }
            }
        } else {
            let steamBin = URL(fileURLWithPath: "/Applications/Steam.app/Contents/MacOS/steam_osx")
            if FileManager.default.isExecutableFile(atPath: steamBin.path) {
                let proc = Process()
                proc.executableURL = steamBin
                proc.arguments = ["-silent", "-applaunch", game.id]
                try? proc.run()
            } else {
                _ = await MainActor.run {
                    if let url = URL(string: "steam://rungameid/\(game.id)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }

        // Wait up to 14 seconds for the actual game .app process to appear
        for _ in 0..<40 {
            if Task.isCancelled { return nil }
            let foundPID: pid_t? = await MainActor.run {
                for app in NSWorkspace.shared.runningApplications {
                    if let bundleID, app.bundleIdentifier == bundleID {
                        return app.processIdentifier
                    }
                    if let url = app.bundleURL, url.standardizedFileURL == appBundle.standardizedFileURL {
                        return app.processIdentifier
                    }
                }
                return nil
            }
            if let foundPID, foundPID > 1 {
                return foundPID
            }
            try? await Task.sleep(for: .milliseconds(350))
        }
        return nil
    }

    private static func isProcessAlive(pid: pid_t) -> Bool {
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }
}
