import SwiftUI
import Observation

// MARK: - Application Onboarding & Flow State

public enum AppFlowBeat: Sendable, Equatable {
    case splash
    case welcome
    case signIn
    case earlyProgress
    case connected
    case home
}

@MainActor
@Observable
public final class AppFlowModel {
    public var beat: AppFlowBeat = .welcome
    public var appearance: SteaMetalAppearance = .dark
    public var appearancePreference: SteaMetalAppearancePreference = .dark
    public var accountName: String = ""
    public var password: String = ""
    public var steamGuardCode: String = ""
    public var qrChallengeURL: String? = nil
    public var currentSession: SteamAuthSession? = nil
    public var syncedAccountName: String? = nil
    public var isPasswordVisible: Bool = false
    public var authState: SteamAuthState = .idle
    public var shakeProgress: CGFloat = 0
    public var games: [GameLibraryItem]
    public var activeGameIndex: Int = 0
    public var isHeroInfoExpanded: Bool = false
    public var isAllGamesOpen: Bool = false
    public var isControllersPanelOpen: Bool = false
    public var isNotificationsPanelOpen: Bool = false
    public var notificationActivities: [NotificationActivityItem] = []
    public var hasUnreadNotifications: Bool = false
    public var isControllerDrawerOpen: Bool {
        get { isControllersPanelOpen }
        set { isControllersPanelOpen = newValue }
    }
    public var isLibrarySyncing: Bool = false
    public var installingGameID: String? = nil
    public var installingGameProgress: Double = 0.0
    public var isInstallPaused: Bool = false
    public var installingSpeedMBs: Int = 118
    public var completedInstallGame: GameLibraryItem? = nil
    public var showInstallCompletionBanner: Bool = false
    public var libraryFilter: GameLibraryFilter = .all
    public var librarySearchQuery: String = ""
    public var activeTab: HomeNavTab = .library
    public var consoleMode: ConsoleModeState = ConsoleModeState()
    public var isGpuGuardEnabled: Bool = true
    public var playabilitySheetGame: GameLibraryItem? = nil
    public var playabilitySheetReport: PlayabilityReport? = nil
    public var playabilitySheetBenchmark: RecordedGameBenchmark? = nil
    public let playabilitySheetControl = PlayabilitySheetControlState()
    public var activeTesterTab: ControllerTesterSubTab = .test
    public var focusedTuneRow: ControllerTuneFocusRow = .deadzone
    @ObservationIgnored private var tuneSliderAccum: Double = 0
    @ObservationIgnored private var hasNotifiedSessionExpired: Bool = false
    public var telemetrySnapshot: SystemTelemetrySnapshot = .zero
    public var frametimesMs: [Double] = []
    public var frametimeMetrics: FrametimeMetrics = .empty
    public var backgroundTasks: [BackgroundTaskUsage] = []

    public let setup: SetupCoordinator
    public let toastCenter: PopupToastCenter
    public let hardwareSpec: MacHardwareSpec
    public let benchmarkStore: RecordedBenchmarkStore
    public let logStore: SteaMetalLogStore
    public let frametimeProfiler: FrametimeRingProfiler
    public let telemetrySampler: AppleSiliconTelemetrySampler
    public let updateChecker: AutoUpdateChecker
    public let controllerHub: ControllerHubModel
    public let sessionStore: any SteamSessionStoring
    public let librarySyncService: any SteamLibrarySyncing
    public let gameLauncher: any GameLaunching
    @ObservationIgnored private let artworkCache: SteamArtworkCache?
    @ObservationIgnored private let storeSpecService: SteamStoreSpecService
    @ObservationIgnored private let runNativeSetupOnSignIn: Bool
    @ObservationIgnored private let enableLiveLibraryWatch: Bool
    @ObservationIgnored private let authService: any SteamAuthServicing
    @ObservationIgnored private let bluetoothSettingsHandler: @MainActor () -> Void
    @ObservationIgnored private var libraryWatcher: SteamLibraryWatcher?
    @ObservationIgnored private var periodicSyncTask: Task<Void, Never>?
    @ObservationIgnored private var watchSetupTask: Task<Void, Never>?
    @ObservationIgnored private var transitionTask: Task<Void, Never>?
    @ObservationIgnored private var librarySyncTask: Task<Void, Never>?
    @ObservationIgnored private var telemetryLoopTask: Task<Void, Never>?
    @ObservationIgnored private var consoleToastTask: Task<Void, Never>?
    @ObservationIgnored private var consoleUpdateTask: Task<Void, Never>?
    @ObservationIgnored private var qrPollTask: Task<Void, Never>?
    @ObservationIgnored private var activeLaunchTask: Task<Void, Never>?
    @ObservationIgnored private var activeInstallTask: Task<Void, Never>?
    @ObservationIgnored private var pausedInstallGame: GameLibraryItem?
    @ObservationIgnored private var lastInstallSampleAt: Date?
    @ObservationIgnored private var lastInstallSampleProgress: Double = 0.0
    @ObservationIgnored private var installBannerDismissTask: Task<Void, Never>?
    @ObservationIgnored private var artworkCacheTask: Task<Void, Never>?
    @ObservationIgnored private var specPrefetchTask: Task<Void, Never>?
    @ObservationIgnored private var playabilityEnrichTask: Task<Void, Never>?
    @ObservationIgnored private var hasStartedBackgroundServices: Bool = false

    public var signedInAccountName: String? {
        if let name = currentSession?.accountName, !name.isEmpty {
            return name
        }
        if case .authenticated(let name) = authState, !name.isEmpty {
            return name
        }
        return syncedAccountName
    }

    /// Zero Disturbance Guarantee: while full-screen Console Mode is active, no Desktop popups or
    /// modal prompts may interrupt the viewport. Updates surface quietly inside System -> Updates.
    public var canInterruptWithDesktopNotifications: Bool {
        !consoleMode.isActive
    }

    public var hasNotificationBadge: Bool {
        if hasUnreadNotifications { return true }
        switch updateChecker.status {
        case .updateAvailable, .downloading, .verifying, .staged:
            return true
        default:
            if case .available = consoleMode.systemUpdateStage { return true }
            if case .installed = consoleMode.systemUpdateStage { return true }
            return false
        }
    }

    public var isUpdateReadyBadge: Bool {
        if case .staged = updateChecker.status { return true }
        if case .installed = consoleMode.systemUpdateStage { return true }
        return false
    }

    public var activeInstallSnapshot: ActiveInstallSnapshot? {
        if let id = installingGameID,
           let match = games.first(where: { $0.id == id }) ?? pausedInstallGame {
            return ActiveInstallSnapshot(
                game: match,
                progress: installingGameProgress,
                isPaused: isInstallPaused,
                isCompleted: false,
                speedMBs: installingSpeedMBs
            )
        }
        if let doneGame = completedInstallGame {
            return ActiveInstallSnapshot(
                game: doneGame,
                progress: 1.0,
                isPaused: false,
                isCompleted: true,
                speedMBs: 0
            )
        }
        return nil
    }

    public init(
        setup: SetupCoordinator? = nil,
        authService: any SteamAuthServicing = PreviewSteamAuthService(),
        sessionStore: any SteamSessionStoring = InMemorySteamSessionStore(),
        librarySyncService: any SteamLibrarySyncing = PreviewSteamLibrarySyncService(),
        gameLauncher: any GameLaunching = PreviewGameLauncherService(),
        artworkCache: SteamArtworkCache? = nil,
        storeSpecService: SteamStoreSpecService = .shared,
        runNativeSetupOnSignIn: Bool = false,
        enableLiveLibraryWatch: Bool = false,
        games: [GameLibraryItem]? = nil,
        toastCenter: PopupToastCenter? = nil,
        initialBeat: AppFlowBeat = .welcome,
        appearance: SteaMetalAppearance = .dark,
        hardwareSpec: MacHardwareSpec? = nil,
        benchmarkStore: RecordedBenchmarkStore? = nil,
        updateChecker: AutoUpdateChecker? = nil,
        updateInstaller: (any UpdateInstalling)? = nil,
        autoStageUpdates: Bool = false,
        persistUpdatePreferences: Bool = false,
        controllerHub: ControllerHubModel? = nil,
        onOpenBluetoothSettings: (@MainActor () -> Void)? = nil
    ) {
        // Loop 01: Pure Native Swift executor eliminates the 66.94 ms Rust CLI subprocess hop
        self.setup = setup ?? SetupCoordinator(executor: NativeSwiftSteaMetalExecutor())
        self.authService = authService
        self.sessionStore = sessionStore
        self.librarySyncService = librarySyncService
        self.gameLauncher = gameLauncher
        self.artworkCache = artworkCache
        self.storeSpecService = storeSpecService
        self.runNativeSetupOnSignIn = runNativeSetupOnSignIn
        self.enableLiveLibraryWatch = enableLiveLibraryWatch
        self.games = games ?? GameLibraryCatalog.defaultGames()
        self.toastCenter = toastCenter ?? PopupToastCenter()
        self.beat = initialBeat
        self.appearance = appearance
        self.appearancePreference = (appearance == .dark) ? .dark : .light
        if let saved = sessionStore.load() {
            self.currentSession = saved
            self.syncedAccountName = saved.accountName
        }

        let resolvedHardware = hardwareSpec ?? MacHardwareSpec.detectCurrent()
        self.hardwareSpec = resolvedHardware
        self.benchmarkStore = benchmarkStore ?? RecordedBenchmarkStore()
        let logs = SteaMetalLogStore()
        logs.seedInitialRuntimeEntries(chipName: resolvedHardware.chipName, memoryGB: resolvedHardware.unifiedMemoryGB)
        self.logStore = logs
        self.frametimeProfiler = FrametimeRingProfiler()
        self.telemetrySampler = AppleSiliconTelemetrySampler()
        self.updateChecker = updateChecker ?? AutoUpdateChecker(
            installer: updateInstaller,
            autoStageOnDiscovery: autoStageUpdates,
            persistPreferences: persistUpdatePreferences,
            logStore: logs
        )
        self.controllerHub = controllerHub ?? ControllerHubModel(logStore: logs)
        self.bluetoothSettingsHandler = onOpenBluetoothSettings ?? {
            ControllersDrawerSpec.openSystemBluetoothSettings()
        }
        self.consoleMode.systemUpdateStage = ConsoleSystemUpdateStage.from(checkerStatus: self.updateChecker.status)

        self.backgroundTasks = Self.buildBackgroundTasks(
            isSyncing: false,
            updateStatus: self.updateChecker.status,
            controllerCount: self.controllerHub.devices.count,
            telemetry: .zero
        )

        self.controllerHub.onNavCommand = { [weak self] cmd in
            self?.handleControllerCommand(cmd)
        }
        self.controllerHub.onContinuousHorizontalSlide = { [weak self] delta in
            self?.handleContinuousHorizontalSlide(delta: delta)
        }
        self.controllerHub.onDeviceConnected = { [weak self] device in
            guard let self else { return }
            self.notifyControllerConnected(
                controller: device.kind,
                batteryPercent: device.batteryPercent,
                connection: device.connection
            )
        }
    }

    /// Factory creating the live production app model wired to Valve auth, Keychain, VDF/Web sync, artwork cache, native launcher, and manual DMG updater.
    public static func makeLiveProductionModel(initialBeat: AppFlowBeat = .splash) -> AppFlowModel {
        AppFlowModel(
            authService: LiveSteamAuthService(),
            sessionStore: SteamKeychainStore(),
            librarySyncService: LiveSteamLibrarySyncService(),
            gameLauncher: LiveGameLauncherService(),
            artworkCache: SteamArtworkCache.shared,
            runNativeSetupOnSignIn: true,
            enableLiveLibraryWatch: true,
            games: [],
            initialBeat: initialBeat,
            updateInstaller: LiveAutoUpdateInstaller(),
            autoStageUpdates: false,
            persistUpdatePreferences: true
        )
    }

    /// Restores a saved Steam session seamlessly after Splash completes, bypassing onboarding.
    public func handleSplashCompleted() {
        let saved = currentSession ?? sessionStore.load()
        if let saved {
            currentSession = saved
            syncedAccountName = saved.accountName
            authState = .authenticated(accountName: saved.accountName)
            logStore.append(
                level: .notice,
                category: .engine,
                message: "Restored Steam session for \(saved.accountName)."
            )
            withAnimation(SteaMetalTheme.Motion.glide) {
                beat = .home
            }
            if !isLibrarySyncing && games.isEmpty {
                triggerLibrarySync(durationMs: 0, showToast: false)
            }
        } else {
            withAnimation(SteaMetalTheme.Motion.glide) {
                beat = .welcome
            }
        }
    }

    public func signOut() {
        qrPollTask?.cancel()
        librarySyncTask?.cancel()
        artworkCacheTask?.cancel()
        specPrefetchTask?.cancel()
        playabilityEnrichTask?.cancel()
        try? sessionStore.clear()
        librarySyncService.clearOwnedCache()
        currentSession = nil
        syncedAccountName = nil
        hasNotifiedSessionExpired = false
        accountName = ""
        password = ""
        steamGuardCode = ""
        qrChallengeURL = nil
        authState = .idle
        if consoleMode.isActive {
            exitConsoleMode()
        }
        logStore.append(level: .info, category: .engine, message: "Signed out of Steam and cleared Keychain session.")
        withAnimation(SteaMetalTheme.Motion.glide) {
            beat = .welcome
        }
    }

    /// Starts non-blocking background auto-update engine, Steam library watcher, GameController daemon, and live telemetry loop.
    /// Idempotent so macOS window re-activation never spawns duplicate watchers or duplicate startup syncs.
    public func startBackgroundServices() {
        guard !hasStartedBackgroundServices else { return }
        hasStartedBackgroundServices = true

        controllerHub.startHardwareMonitoring()
        updateChecker.scheduleStartupCheck(
            delayMs: 900,
            onUpdateAvailable: { [weak self] release in
                self?.handleBackgroundUpdateDiscovered(release)
            },
            onUpdateStaged: { [weak self] release in
                self?.handleBackgroundUpdateStaged(release)
            }
        )
        startTelemetryPolling()

        if enableLiveLibraryWatch {
            if !isLibrarySyncing {
                triggerLibrarySync(durationMs: 0, showToast: false)
            }
            startLiveLibraryWatcher()
            startPeriodicLibrarySync()
        }
    }

    private func startLiveLibraryWatcher() {
        let watcher = SteamLibraryWatcher()
        watcher.start { [weak self] in
            guard let self else { return }
            self.logStore.append(level: .info, category: .engine, message: "Detected Steam library change on disk; syncing...")
            self.triggerLibrarySync(durationMs: 0, showToast: self.beat == .home)
        }
        self.libraryWatcher = watcher
    }

    private func startPeriodicLibrarySync() {
        periodicSyncTask?.cancel()
        periodicSyncTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                guard let self, !Task.isCancelled else { return }
                if !self.isLibrarySyncing {
                    self.triggerLibrarySync(durationMs: 0, showToast: false)
                }
            }
        }
    }

    /// Processes a background update discovery while strictly honoring the Console Mode Zero Disturbance Guarantee.
    public func handleBackgroundUpdateDiscovered(_ release: ReleaseUpdateInfo) {
        consoleMode.systemUpdateStage = .available(version: release.version.description)
        guard canInterruptWithDesktopNotifications else { return }
        let progress = updateChecker.autoStageOnDiscovery ? 0.05 : 1.0
        notifyProgress(
            task: .update,
            subject: "SteaMetal \(release.version)",
            progress: progress
        )
    }

    /// Processes a verified, silently staged update while honoring the Console Mode Zero Disturbance Guarantee.
    public func handleBackgroundUpdateStaged(_ release: ReleaseUpdateInfo) {
        consoleMode.systemUpdateStage = .installed(version: release.version.description)
        guard canInterruptWithDesktopNotifications else { return }
        notifyProgress(
            task: .update,
            subject: "SteaMetal \(release.version)",
            progress: 1.0
        ) { [weak self] in
            _ = self?.updateChecker.applyStagedUpdateOnQuit(relaunch: true, terminateApp: true)
        }
    }

    public func syncConsoleUpdateStageFromChecker() {
        if case .installing = consoleMode.systemUpdateStage { return }
        if case .installed = consoleMode.systemUpdateStage { return }
        consoleMode.systemUpdateStage = ConsoleSystemUpdateStage.from(checkerStatus: updateChecker.status)
    }

    public func showConsoleToast(_ message: String, durationMs: Int = 2200) {
        consoleToastTask?.cancel()
        withAnimation(.easeOut(duration: 0.20)) {
            consoleMode.toastMessage = message
        }
        guard durationMs > 0 else { return }
        consoleToastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(durationMs))
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.20)) {
                if self.consoleMode.toastMessage == message {
                    self.consoleMode.toastMessage = nil
                }
            }
        }
    }

    public func activateConsoleSystemRow(_ explicitRow: ConsoleSystemRow? = nil, silentDelayMs: Int = 650) {
        let row = explicitRow ?? consoleMode.focusedSystemRow
        consoleMode.systemFocusIndex = row.rawValue

        switch row {
        case .steamAccount:
            triggerLibrarySync()
        case .updates:
            triggerConsoleUpdateRow(silentDelayMs: silentDelayMs)
        case .gpuGuard:
            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                isGpuGuardEnabled.toggle()
            }
            showConsoleToast("GPU Guard \(isGpuGuardEnabled ? "On" : "Off")")
        case .graphicsEngine:
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                consoleMode.cycleGraphicsEngine(delta: 1)
            }
            showConsoleToast("Graphics Engine \(consoleMode.graphicsEngine.rawValue)")
        case .shaderCache:
            consoleMode.toggleShaderCacheCleared()
            let msg = consoleMode.shaderCacheCleared
                ? "Cleared \(consoleMode.shaderCacheSizeLabel) shader cache"
                : "Pre-warmed \(consoleMode.shaderCacheSizeLabel) shader cache"
            showConsoleToast(msg)
        }
    }

    public func selectGraphicsEngine(_ engine: ConsoleGraphicsEngine) {
        guard consoleMode.graphicsEngine != engine else { return }
        consoleMode.graphicsEngine = engine
        logStore.append(
            level: .info,
            category: .metal,
            message: "Graphics engine set to \(engine.rawValue)."
        )
    }

    public func triggerConsoleUpdateRow(silentDelayMs: Int = 650) {
        let currentStage: ConsoleSystemUpdateStage = {
            if consoleMode.systemUpdateStage != .current {
                return consoleMode.systemUpdateStage
            }
            return ConsoleSystemUpdateStage.from(checkerStatus: updateChecker.status)
        }()

        switch currentStage {
        case .current:
            consoleMode.systemUpdateStage = .checking
            consoleUpdateTask?.cancel()
            consoleUpdateTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let result = await self.updateChecker.checkNow(silentIfOffline: self.consoleMode.isActive)
                guard !Task.isCancelled else { return }
                switch result {
                case .updateAvailable(let info):
                    self.consoleMode.systemUpdateStage = .available(version: info.version.description)
                    self.showConsoleToast("SteaMetal v\(info.version) available")
                case .staged(let info, _):
                    self.consoleMode.systemUpdateStage = .installed(version: info.version.description)
                    self.showConsoleToast("SteaMetal v\(info.version) ready to restart")
                default:
                    self.consoleMode.systemUpdateStage = .current
                    self.showConsoleToast("SteaMetal v\(self.updateChecker.currentVersion) is up to date")
                }
            }

        case .available(let version):
            consoleMode.systemUpdateStage = .installing(version: version)
            consoleUpdateTask?.cancel()
            if updateChecker.installer != nil, let release = updateChecker.pendingRelease {
                let toastID = UUID()
                consoleUpdateTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    let record = await self.updateChecker.downloadAndStage(release) { [weak self] frac in
                        guard let self, self.canInterruptWithDesktopNotifications else { return }
                        self.notifyProgress(id: toastID, task: .update, subject: "SteaMetal \(release.version)", progress: frac)
                    }
                    guard !Task.isCancelled else { return }
                    if let record {
                        self.consoleMode.systemUpdateStage = .installed(version: record.release.version.description)
                        self.showConsoleToast("SteaMetal v\(record.release.version) ready, restart to apply")
                        if self.canInterruptWithDesktopNotifications {
                            self.notifyProgress(id: toastID, task: .update, subject: "SteaMetal \(record.release.version)", progress: 1.0) { [weak self] in
                                _ = self?.updateChecker.applyStagedUpdateOnQuit(relaunch: true, terminateApp: true)
                            }
                        }
                    } else {
                        self.consoleMode.systemUpdateStage = .available(version: version)
                        self.showConsoleToast("Update download failed, try again later")
                    }
                }
            } else {
                consoleUpdateTask = Task { @MainActor [weak self] in
                    if silentDelayMs > 0 {
                        try? await Task.sleep(for: .milliseconds(silentDelayMs))
                    }
                    guard let self, !Task.isCancelled else { return }
                    self.consoleMode.systemUpdateStage = .installed(version: version)
                    self.logStore.append(
                        level: .notice,
                        category: .updater,
                        message: "Staged SteaMetal v\(version) silently in background for next launch."
                    )
                    self.showConsoleToast("SteaMetal v\(version) ready for next launch")
                }
            }

        case .installed(let version):
            if updateChecker.applyStagedUpdateOnQuit(relaunch: true, terminateApp: true) {
                return
            }
            showConsoleToast("v\(version) staged, applies automatically on relaunch")

        case .checking, .installing:
            break
        }
    }

    public func startTelemetryPolling() {
        telemetryLoopTask?.cancel()
        telemetryLoopTask = Task { @MainActor [weak self] in
            var hasInitialSample = false
            while !Task.isCancelled {
                guard let self else { return }
                let needsLiveTelemetry =
                    !hasInitialSample
                    || self.activeTab == .performance
                    || (self.consoleMode.isActive && self.consoleMode.activeTab == .performance)
                    || self.activeLaunchTask != nil
                if !needsLiveTelemetry {
                    try? await Task.sleep(for: .milliseconds(1500))
                    continue
                }
                hasInitialSample = true
                let includeWineScan = self.activeLaunchTask != nil || self.activeTab == .performance || self.consoleMode.activeTab == .performance
                let sampler = self.telemetrySampler
                let snap = await Task.detached(priority: .utility) {
                    sampler.sample(includeWineProcessScan: includeWineScan)
                }.value
                self.telemetrySnapshot = snap
                self.frametimesMs = self.frametimeProfiler.recentFrametimesMs(maxPoints: 90)
                self.frametimeMetrics = self.frametimeProfiler.computeMetrics()
                self.backgroundTasks = Self.buildBackgroundTasks(
                    isSyncing: self.isLibrarySyncing,
                    updateStatus: self.updateChecker.status,
                    controllerCount: self.controllerHub.devices.count,
                    telemetry: snap
                )
                try? await Task.sleep(for: .milliseconds(1200))
            }
        }
    }

    public func openPlayabilityReport(for game: GameLibraryItem) {
        let cached = storeSpecService.cachedProfile(for: game.id)
        let report = PlayabilityEngine.evaluate(
            game: game,
            hardware: hardwareSpec,
            cachedStoreProfile: cached
        )
        let recorded = benchmarkStore.benchmark(for: game.id)
        logStore.append(
            level: .info,
            category: .playability,
            message: "Checked \(game.title): \(report.verdict.displayBadgeTitle) (\(report.predictedAvgFPS) FPS, \(report.recommendedBackend))."
        )
        withAnimation(SteaMetalTheme.Motion.glide) {
            playabilitySheetGame = game
            playabilitySheetReport = report
            playabilitySheetBenchmark = recorded
            playabilitySheetControl.reset(to: report)
        }

        guard !PlayabilityEngine.hasKnownProfile(appID: game.id),
              cached == nil,
              !(librarySyncService is PreviewSteamLibrarySyncService) else {
            return
        }

        let specSvc = storeSpecService
        playabilityEnrichTask?.cancel()
        playabilityEnrichTask = Task { @MainActor [weak self] in
            guard let fetched = await specSvc.fetchProfile(for: game) else { return }
            guard let self, !Task.isCancelled else { return }
            self.applyFetchedStoreSpec(fetched, fallbackGame: game)
        }
    }

    private func applyFetchedStoreSpec(
        _ profile: GameHardwareRequirementProfile,
        fallbackGame: GameLibraryItem? = nil
    ) {
        let currentIdx = games.firstIndex(where: { $0.id == profile.appID })
        guard let baseGame = currentIdx.map({ games[$0] }) ?? fallbackGame else { return }

        let report = PlayabilityEngine.evaluate(
            game: baseGame,
            hardware: hardwareSpec,
            cachedStoreProfile: profile
        )
        let resolvedEngine = report.verdict == .unsupported
            ? "Blocked"
            : (baseGame.installPlatform == .macOSNative ? "Native Metal" : report.recommendedBackend)
        let resolvedFPS = report.verdict == .unsupported
            ? "Not Supported"
            : (report.predictedAvgFPS > 0 ? "\(report.predictedAvgFPS) FPS" : baseGame.fpsLabel)
        let resolvedRes = report.recommendedResolution == "N/A"
            ? baseGame.resolutionLabel
            : report.recommendedResolution
        let updatedSize: String? = (!baseGame.installed && !GameLibraryItem.isConcreteSizeLabel(baseGame.sizeLabel) && profile.installSizeGB > 0)
            ? LiveSteamLibrarySyncService.formatSizeGB(profile.installSizeGB)
            : nil

        let enrichedGame = baseGame.withPlayabilityEnrichment(
            fpsLabel: resolvedFPS,
            engineLabel: resolvedEngine,
            resolutionLabel: resolvedRes,
            sizeLabel: updatedSize
        )

        if let idx = currentIdx {
            games[idx] = enrichedGame
        }
        if playabilitySheetGame?.id == profile.appID {
            withAnimation(SteaMetalTheme.Motion.glide) {
                playabilitySheetGame = enrichedGame
                playabilitySheetReport = report
                if !playabilitySheetControl.hasCustomPreset {
                    playabilitySheetControl.selectedResolution = report.targetResolution
                    playabilitySheetControl.selectedQuality = report.targetQuality
                }
            }
        }
    }

    public func closePlayabilityReport() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            playabilitySheetGame = nil
            playabilitySheetReport = nil
            playabilitySheetBenchmark = nil
        }
    }

    /// Unified keyboard and gamepad command router inside `PlayabilityReportSheetView`
    /// (Expected/Benchmark tabs, 3D cover flip, Resolution/Quality tubes, Reset, Done, Launch, Close).
    public func handlePlayabilitySheetCommand(_ command: ControllerNavCommand) {
        guard let game = playabilitySheetGame, let baseReport = playabilitySheetReport else { return }
        let canFlip = baseReport.verdict != .unsupported

        switch command {
        case .previousTab:
            withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                playabilitySheetControl.switchTab(delta: -1)
            }
        case .nextTab:
            withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                playabilitySheetControl.switchTab(delta: 1)
            }
        case .tune:
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.62)) {
                playabilitySheetControl.toggleFlip(canFlip: canFlip)
            }
        case .moveUp:
            if playabilitySheetControl.isPresetFlipped {
                playabilitySheetControl.movePresetFocus(delta: -1)
            }
        case .moveDown:
            if playabilitySheetControl.isPresetFlipped {
                playabilitySheetControl.movePresetFocus(delta: 1)
            }
        case .moveLeft:
            if playabilitySheetControl.isPresetFlipped {
                playabilitySheetControl.stepFocusedPreset(delta: -1)
            }
        case .moveRight:
            if playabilitySheetControl.isPresetFlipped {
                playabilitySheetControl.stepFocusedPreset(delta: 1)
            }
        case .controllers:
            if playabilitySheetControl.isPresetFlipped {
                playabilitySheetControl.resetPreset(to: baseReport)
            }
        case .back:
            if playabilitySheetControl.isPresetFlipped {
                withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.62)) {
                    playabilitySheetControl.isPresetFlipped = false
                }
            } else {
                closePlayabilityReport()
            }
        case .confirm:
            if playabilitySheetControl.isPresetFlipped {
                withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.62)) {
                    playabilitySheetControl.isPresetFlipped = false
                }
            } else if game.installed || playabilitySheetBenchmark != nil || baseReport.verdict.isInstallRecommended {
                closePlayabilityReport()
                launchGame(game)
            }
        default:
            break
        }
    }

    public func toggleConsoleMode() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            consoleMode.toggleConsoleMode()
            if consoleMode.isActive {
                isControllersPanelOpen = false
                isNotificationsPanelOpen = false
                isAllGamesOpen = false
                syncConsoleUpdateStageFromChecker()
                SteamImageCache.shared.prewarm(games: games, focusIndex: activeGameIndex)
            }
        }
        ConsoleWindowManager.shared.syncConsoleModeFullScreen(isActive: consoleMode.isActive)
    }

    public func enterConsoleMode() {
        guard !consoleMode.isActive else { return }
        toggleConsoleMode()
    }

    public func exitConsoleMode() {
        guard consoleMode.isActive else { return }
        toggleConsoleMode()
    }

    /// Full Gamepad Navigation Layer: lets the user navigate both Desktop and Console Mode strictly with a controller.
    public func handleControllerCommand(_ command: ControllerNavCommand) {
        if beat == .splash || beat == .welcome {
            if command == .confirm {
                beginParallelSignIn()
            }
            return
        }
        guard beat == .home else { return }

        if consoleMode.isActive {
            ConsoleWindowManager.shared.setCursorHiddenUntilMouseMoves(true)
        }

        // Physical controller Guide / PS / Home button seamlessly toggles Console Mode anywhere on Home
        if command == .toggleConsoleMode {
            if playabilitySheetGame != nil {
                closePlayabilityReport()
            }
            toggleConsoleMode()
            return
        }

        if playabilitySheetGame != nil {
            handlePlayabilitySheetCommand(command)
            return
        }

        if controllerHub.isTesterWindowOpen {
            handleTesterCommand(command)
            return
        }

        if isNotificationsPanelOpen {
            if command == .back {
                closeNotificationsPanel()
            } else if command == .confirm {
                triggerConsoleUpdateRow()
            } else if command == .tune {
                clearNotifications()
            }
            return
        }

        if isControllersPanelOpen {
            if command == .back || command == .controllers {
                closeControllersPanel()
            } else if command == .confirm {
                if let dev = controllerHub.activeDevice {
                    controllerHub.openConfigureTester(for: dev.id)
                } else {
                    openBluetoothSettings()
                }
            }
            return
        }

        if isAllGamesOpen && consoleMode.isActive {
            if command == .back {
                withAnimation(SteaMetalTheme.Motion.glide) {
                    isAllGamesOpen = false
                }
            }
            return
        }

            if consoleMode.isActive {
                // Full Console Mode (Cinema Shelf + Shelf-Down Grid + [M]enu 03 Split Header) Gamepad Routing
                if consoleMode.isMenuOpen {
                    let hasDownloadRow = activeInstallSnapshot != nil
                    switch command {
                    case .moveUp:
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                            consoleMode.moveMenuFocus(delta: -1, includeDownload: hasDownloadRow)
                        }
                        syncControllerHubInputModes()
                    case .moveDown:
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                            consoleMode.moveMenuFocus(delta: 1, includeDownload: hasDownloadRow)
                        }
                        syncControllerHubInputModes()
                    case .moveLeft:
                        if consoleMode.focusedRow == .volume {
                            consoleMode.nudgeVolumeContinuous(delta: -0.025)
                        } else {
                            consoleMode.stepFocusedMenuSetting(delta: -1)
                        }
                    case .moveRight:
                        if consoleMode.focusedRow == .volume {
                            consoleMode.nudgeVolumeContinuous(delta: 0.025)
                        } else {
                            consoleMode.stepFocusedMenuSetting(delta: 1)
                        }
                    case .tune:
                        if consoleMode.focusedRow == .download, let inst = activeInstallSnapshot, !inst.isCompleted {
                            cancelInstall()
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                                consoleMode.menuFocusIndex = ConsoleMenuRow.controller.rawValue
                            }
                            syncControllerHubInputModes()
                        }
                    case .confirm:
                        let outcome = consoleMode.activateFocusedMenuRow()
                        if outcome == .toggleDownload, let inst = activeInstallSnapshot {
                            if inst.isCompleted {
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                                    consoleMode.isMenuOpen = false
                                    consoleMode.menuFocusIndex = ConsoleMenuRow.controller.rawValue
                                }
                                playCompletedInstall()
                            } else {
                                togglePauseInstall()
                            }
                        } else if outcome == .openControllerTune {
                            if let dev = controllerHub.activeDevice {
                                activeTesterTab = .test
                                controllerHub.openConfigureTester(for: dev.id)
                            } else {
                                withAnimation(SteaMetalTheme.Motion.glide) {
                                    isControllersPanelOpen = true
                                }
                            }
                        }
                        syncControllerHubInputModes()
                    case .back, .controllers, .info:
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            consoleMode.isMenuOpen = false
                        }
                        syncControllerHubInputModes()
                    default:
                        break
                    }
                    return
                }

                if consoleMode.activeTab == .library && consoleMode.isAllGamesOpen {
                    let filtered = GameLibrarySearchEngine.filter(
                        games: games,
                        filter: consoleMode.allGamesFilter,
                        query: consoleMode.allGamesSearchQuery
                    )
                    let cols = max(1, consoleMode.allGamesColumns)
                    switch command {
                    case .previousFilter:
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            consoleMode.cycleAllGamesFilter(delta: -1)
                        }
                    case .nextFilter:
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            consoleMode.cycleAllGamesFilter(delta: 1)
                        }
                    case .previousTab:
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            consoleMode.closeAllGames()
                            consoleMode.switchTab(delta: -1)
                        }
                    case .nextTab:
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            consoleMode.closeAllGames()
                            consoleMode.switchTab(delta: 1)
                        }
                    case .moveLeft:
                        withAnimation(.easeOut(duration: 0.16)) {
                            _ = consoleMode.moveAllGamesFocus(deltaRow: 0, deltaCol: -1, columns: cols, itemCount: filtered.count)
                        }
                    case .moveRight:
                        withAnimation(.easeOut(duration: 0.16)) {
                            _ = consoleMode.moveAllGamesFocus(deltaRow: 0, deltaCol: 1, columns: cols, itemCount: filtered.count)
                        }
                    case .moveUp:
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            _ = consoleMode.moveAllGamesFocus(deltaRow: -1, deltaCol: 0, columns: cols, itemCount: filtered.count)
                        }
                    case .moveDown:
                        withAnimation(.easeOut(duration: 0.16)) {
                            _ = consoleMode.moveAllGamesFocus(deltaRow: 1, deltaCol: 0, columns: cols, itemCount: filtered.count)
                        }
                    case .confirm:
                        let idx = filtered.isEmpty ? 0 : max(0, min(filtered.count - 1, consoleMode.allGamesFocusIndex))
                        if filtered.indices.contains(idx) {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                                activeGameIndex = filtered[idx].index
                                consoleMode.closeAllGames()
                            }
                        }
                    case .back:
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            consoleMode.closeAllGames()
                        }
                    case .controllers:
                        // (Y) / Triangle in All Games focuses the live Search bar cleanly
                        consoleMode.allGamesSearchRequestID += 1
                    case .info:
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            consoleMode.isMenuOpen = true
                        }
                        syncControllerHubInputModes()
                    default:
                        break
                    }
                    return
                }

                switch command {
                case .previousTab:
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        consoleMode.switchTab(delta: -1)
                    }
                case .nextTab:
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        consoleMode.switchTab(delta: 1)
                    }
                case .moveUp:
                    if consoleMode.activeTab == .system {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                            consoleMode.moveSystemFocus(delta: -1)
                        }
                    }
                case .moveDown:
                    if consoleMode.activeTab == .system {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                            consoleMode.moveSystemFocus(delta: 1)
                        }
                    } else if consoleMode.activeTab == .library && !games.isEmpty {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                            consoleMode.openAllGames(focusedIndex: activeGameIndex)
                        }
                    }
                case .moveLeft:
                    if consoleMode.activeTab == .performance {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            consoleMode.stepPerformanceSubTab(delta: -1)
                        }
                        return
                    }
                    if consoleMode.activeTab == .system {
                        if consoleMode.focusedSystemRow == .gpuGuard {
                            activateConsoleSystemRow(.gpuGuard)
                        } else if consoleMode.focusedSystemRow == .graphicsEngine {
                            consoleMode.cycleGraphicsEngine(delta: -1)
                            showConsoleToast("Graphics Engine \(consoleMode.graphicsEngine.rawValue)")
                        }
                        return
                    }
                    let shelfCount = games.count
                    guard consoleMode.activeTab == .library, shelfCount > 0 else { return }
                    consoleMode.heroDirection = -1
                    withAnimation(.easeOut(duration: 0.22)) {
                        activeGameIndex = (activeGameIndex - 1 + shelfCount) % shelfCount
                    }
                case .moveRight:
                    if consoleMode.activeTab == .performance {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            consoleMode.stepPerformanceSubTab(delta: 1)
                        }
                        return
                    }
                    if consoleMode.activeTab == .system {
                        if consoleMode.focusedSystemRow == .gpuGuard {
                            activateConsoleSystemRow(.gpuGuard)
                        } else if consoleMode.focusedSystemRow == .graphicsEngine {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                consoleMode.cycleGraphicsEngine(delta: 1)
                            }
                            showConsoleToast("Graphics Engine \(consoleMode.graphicsEngine.rawValue)")
                        }
                        return
                    }
                    let shelfCount = games.count
                    guard consoleMode.activeTab == .library, shelfCount > 0 else { return }
                    consoleMode.heroDirection = 1
                    withAnimation(.easeOut(duration: 0.22)) {
                        activeGameIndex = (activeGameIndex + 1) % shelfCount
                    }
                case .confirm:
                    if consoleMode.activeTab == .system {
                        activateConsoleSystemRow(consoleMode.focusedSystemRow)
                    } else if consoleMode.activeTab == .library, games.indices.contains(activeGameIndex) {
                        let focused = games[activeGameIndex]
                        if installingGameID == focused.id {
                            togglePauseInstall()
                        } else {
                            launchGame(focused)
                        }
                    }
                case .tune:
                    if consoleMode.activeTab == .library, games.indices.contains(activeGameIndex) {
                        let focused = games[activeGameIndex]
                        if installingGameID == focused.id {
                            cancelInstall()
                        } else {
                            openPlayabilityReport(for: focused)
                        }
                    } else if consoleMode.activeTab == .system {
                        triggerLibrarySync()
                    }
                case .controllers, .info:
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        consoleMode.isMenuOpen = true
                    }
                    syncControllerHubInputModes()
                case .back:
                    if consoleMode.activeTab == .performance && consoleMode.performanceSubTab != .live {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            consoleMode.performanceSubTab = .live
                        }
                    } else if consoleMode.activeTab != .library {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            consoleMode.activeTab = .library
                        }
                    }
                case .previousFilter, .nextFilter, .toggleConsoleMode, .testerToggleTab, .testerClose, .testerResetCircularity:
                    break
                }
                return
            }

        if isNotificationsPanelOpen {
            if command == .back {
                closeNotificationsPanel()
            }
            return
        }

        if isControllersPanelOpen {
            if command == .back || command == .controllers {
                closeControllersPanel()
            } else if command == .confirm, let dev = controllerHub.activeDevice {
                controllerHub.openConfigureTester(for: dev.id)
            }
            return
        }

        switch command {
        case .previousTab:
            let tabs = HomeNavTab.allCases
            if let idx = tabs.firstIndex(of: activeTab) {
                let prev = (idx - 1 + tabs.count) % tabs.count
                withAnimation(SteaMetalTheme.Motion.glide) { activeTab = tabs[prev] }
            }
        case .nextTab:
            let tabs = HomeNavTab.allCases
            if let idx = tabs.firstIndex(of: activeTab) {
                let next = (idx + 1) % tabs.count
                withAnimation(SteaMetalTheme.Motion.glide) { activeTab = tabs[next] }
            }
        case .moveLeft:
            guard activeTab == .library, !games.isEmpty else { return }
            let step = CarouselLayoutEngine.resolveStep(current: activeGameIndex, delta: -1, count: games.count)
            if !step.hitBoundary {
                withAnimation(SteaMetalTheme.Motion.carouselGlide) { activeGameIndex = step.nextIndex }
            }
        case .moveRight:
            guard activeTab == .library, !games.isEmpty else { return }
            let step = CarouselLayoutEngine.resolveStep(current: activeGameIndex, delta: 1, count: games.count)
            if !step.hitBoundary {
                withAnimation(SteaMetalTheme.Motion.carouselGlide) { activeGameIndex = step.nextIndex }
            }
        case .moveUp, .moveDown:
            if activeTab == .library && !isAllGamesOpen && !games.isEmpty {
                openAllGames()
            }
        case .confirm:
            if activeTab == .library, games.indices.contains(activeGameIndex) {
                let game = games[activeGameIndex]
                if game.installed {
                    launchGame(game)
                } else {
                    openPlayabilityReport(for: game)
                }
            }
        case .back:
            if isAllGamesOpen { closeAllGames() }
            else if activeTab != .library {
                withAnimation(SteaMetalTheme.Motion.glide) { activeTab = .library }
            }
        case .tune:
            if activeTab == .library, games.indices.contains(activeGameIndex) {
                openPlayabilityReport(for: games[activeGameIndex])
            }
        case .controllers:
            toggleControllersPanel()
        case .info:
            toggleHeroInfo()
        case .toggleConsoleMode:
            toggleConsoleMode()
        case .previousFilter, .nextFilter, .testerToggleTab, .testerClose, .testerResetCircularity:
            break
        }
    }

    private static func buildBackgroundTasks(
        isSyncing: Bool,
        updateStatus: UpdateCheckStatus,
        controllerCount: Int,
        telemetry: SystemTelemetrySnapshot
    ) -> [BackgroundTaskUsage] {
        [
            BackgroundTaskUsage(
                id: "steametal-ui",
                name: "SteaMetal Native Core",
                detail: "Metal UI, telemetry & launcher",
                stateLabel: "Active",
                cpuPercent: max(0.3, min(12.0, telemetry.cpuPercent * 0.08)),
                memoryMB: max(48.0, telemetry.appMemoryMB),
                isActive: true
            ),
            BackgroundTaskUsage(
                id: "controller-daemon",
                name: "GameController Hub",
                detail: controllerCount == 0 ? "Listening for Bluetooth & USB-C" : "\(controllerCount) controller(s) active",
                stateLabel: controllerCount > 0 ? "Connected" : "Idle",
                cpuPercent: controllerCount > 0 ? 0.2 : 0.0,
                memoryMB: 6.4,
                isActive: controllerCount > 0
            ),
            BackgroundTaskUsage(
                id: "auto-updater",
                name: "Background Update Check",
                detail: updateStatus.shortLabel,
                stateLabel: updateStatus == .checking ? "Checking" : "Standby",
                cpuPercent: updateStatus == .checking ? 0.4 : 0.0,
                memoryMB: 2.1,
                isActive: updateStatus == .checking
            ),
            BackgroundTaskUsage(
                id: "library-sync",
                name: "Steam Library & Shader Cache",
                detail: isSyncing ? "Syncing Steam manifests" : "DXMT cache ready",
                stateLabel: isSyncing ? "Syncing" : "Ready",
                cpuPercent: isSyncing ? 1.8 : 0.0,
                memoryMB: max(12.0, telemetry.wineMemoryMB),
                isActive: isSyncing || telemetry.wineProcessCount > 0
            )
        ]
    }

    public var theme: SteaMetalTheme {
        SteaMetalTheme(appearance: appearance)
    }

    public func selectAppearancePreference(
        _ preference: SteaMetalAppearancePreference,
        systemIsDark: Bool? = nil
    ) {
        let osIsDark = systemIsDark ?? SteaMetalSystemAppearance.currentOSIsDarkMode()
        withAnimation(SteaMetalTheme.Motion.expand) {
            appearancePreference = preference
            appearance = preference.resolvedAppearance(systemIsDark: osIsDark)
        }
    }

    public func toggleAppearance() {
        let next: SteaMetalAppearance = (appearance == .dark) ? .light : .dark
        selectAppearancePreference(next == .dark ? .dark : .light)
    }

    public func replayFromWelcome() {
        watchSetupTask?.cancel()
        transitionTask?.cancel()
        setup.reset()
        authState = .idle
        shakeProgress = 0
        withAnimation(SteaMetalTheme.Motion.glide) {
            beat = .welcome
        }
    }

    public func openHome() {
        watchSetupTask?.cancel()
        transitionTask?.cancel()
        withAnimation(SteaMetalTheme.Motion.glide) {
            beat = .home
        }
    }

    public func toggleHeroInfo() {
        guard !games.isEmpty else { return }
        withAnimation(SteaMetalTheme.Motion.glide) {
            isHeroInfoExpanded.toggle()
        }
    }

    public func setHeroInfoExpanded(_ expanded: Bool) {
        withAnimation(SteaMetalTheme.Motion.glide) {
            isHeroInfoExpanded = games.isEmpty ? false : expanded
        }
    }

    public func openAllGames() {
        guard !games.isEmpty else { return }
        withAnimation(SteaMetalTheme.Motion.glide) {
            isAllGamesOpen = true
        }
    }

    public func closeAllGames() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            isAllGamesOpen = false
        }
    }

    public func syncControllerHubInputModes() {
        controllerHub.isTesterOnTestTab = (activeTesterTab == .test)
        let menuVolumeFocused = consoleMode.isActive && consoleMode.isMenuOpen && consoleMode.focusedRow == .volume
        let tuneSliderFocused = controllerHub.isTesterWindowOpen
            && activeTesterTab == .tune
            && (focusedTuneRow == .deadzone || focusedTuneRow == .intensity)
        controllerHub.isContinuousHorizontalSliderActive = menuVolumeFocused || tuneSliderFocused
    }

    public func handleContinuousHorizontalSlide(delta: Double) {
        if consoleMode.isActive && consoleMode.isMenuOpen && consoleMode.focusedRow == .volume {
            consoleMode.nudgeVolumeContinuous(delta: delta)
            return
        }
        guard controllerHub.isTesterWindowOpen,
              activeTesterTab == .tune,
              let dev = controllerHub.activeDevice else {
            return
        }
        switch focusedTuneRow {
        case .deadzone:
            tuneSliderAccum += delta * 26.0
            let whole = Int(tuneSliderAccum.rounded(.towardZero))
            if whole != 0 {
                tuneSliderAccum -= Double(whole)
                controllerHub.updateDeadzone(for: dev.id, percent: dev.deadzonePercent + whole)
            }
        case .intensity:
            tuneSliderAccum += delta * 100.0
            let whole = Int(tuneSliderAccum.rounded(.towardZero))
            if whole != 0 {
                tuneSliderAccum -= Double(whole)
                controllerHub.updateVibrationIntensity(for: dev.id, percent: dev.vibrationIntensity + whole)
            }
        default:
            tuneSliderAccum = 0
        }
    }

    public func handleTesterCommand(_ command: ControllerNavCommand) {
        switch command {
        case .testerToggleTab:
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                activeTesterTab = (activeTesterTab == .test) ? .tune : .test
            }
            tuneSliderAccum = 0
            syncControllerHubInputModes()
            return
        case .testerClose:
            controllerHub.closeConfigureTester()
            syncControllerHubInputModes()
            return
        case .testerResetCircularity:
            controllerHub.resetCircularityTraces()
            return
        default:
            break
        }

        // Single-button navigation is active ONLY on the Tune tab (Test tab reserves all solo buttons for live testing).
        guard activeTesterTab == .tune else { return }

        switch command {
        case .previousTab, .nextTab:
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                activeTesterTab = .test
            }
            tuneSliderAccum = 0
            syncControllerHubInputModes()
        case .back:
            controllerHub.closeConfigureTester()
            syncControllerHubInputModes()
        case .moveUp:
            let rows = ControllerTuneFocusRow.allCases
            let next = ((focusedTuneRow.rawValue - 1) % rows.count + rows.count) % rows.count
            focusedTuneRow = ControllerTuneFocusRow(rawValue: next) ?? .deadzone
            tuneSliderAccum = 0
            syncControllerHubInputModes()
        case .moveDown:
            let rows = ControllerTuneFocusRow.allCases
            let next = ((focusedTuneRow.rawValue + 1) % rows.count + rows.count) % rows.count
            focusedTuneRow = ControllerTuneFocusRow(rawValue: next) ?? .deadzone
            tuneSliderAccum = 0
            syncControllerHubInputModes()
        case .moveLeft, .moveRight:
            guard let dev = controllerHub.activeDevice else { return }
            let step = (command == .moveRight) ? 1 : -1
            switch focusedTuneRow {
            case .deadzone:
                controllerHub.updateDeadzone(for: dev.id, percent: dev.deadzonePercent + step)
            case .responseCurve:
                let curves = StickResponseCurve.allCases
                if let idx = curves.firstIndex(of: dev.responseCurve) {
                    let next = ((idx + step) % curves.count + curves.count) % curves.count
                    controllerHub.updateResponseCurve(for: dev.id, curve: curves[next])
                }
            case .vibration:
                controllerHub.toggleVibration(for: dev.id)
            case .intensity:
                controllerHub.updateVibrationIntensity(for: dev.id, percent: dev.vibrationIntensity + step * 5)
            case .buttonIcons:
                let styles = ControllerPromptStyle.allCases
                if let idx = styles.firstIndex(of: dev.promptStyle) {
                    let next = ((idx + step) % styles.count + styles.count) % styles.count
                    controllerHub.updatePromptStyle(for: dev.id, style: styles[next])
                }
            case .recenterSticks, .resetDefaults:
                break
            }
        case .confirm:
            guard let dev = controllerHub.activeDevice else { return }
            switch focusedTuneRow {
            case .vibration:
                controllerHub.toggleVibration(for: dev.id)
            case .recenterSticks:
                controllerHub.resetCircularityTraces()
            case .resetDefaults:
                controllerHub.resetTuningDefaults(for: dev.id)
            case .responseCurve:
                let curves = StickResponseCurve.allCases
                if let idx = curves.firstIndex(of: dev.responseCurve) {
                    controllerHub.updateResponseCurve(for: dev.id, curve: curves[(idx + 1) % curves.count])
                }
            case .buttonIcons:
                let styles = ControllerPromptStyle.allCases
                if let idx = styles.firstIndex(of: dev.promptStyle) {
                    controllerHub.updatePromptStyle(for: dev.id, style: styles[(idx + 1) % styles.count])
                }
            case .deadzone, .intensity:
                break
            }
        case .controllers:
            if let dev = controllerHub.activeDevice {
                controllerHub.resetTuningDefaults(for: dev.id)
            }
        default:
            break
        }
    }

    public func toggleControllersPanel() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            let next = !isControllersPanelOpen
            isControllersPanelOpen = next
            if next {
                isNotificationsPanelOpen = false
            }
        }
    }

    public func closeControllersPanel() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            isControllersPanelOpen = false
        }
    }

    public func toggleNotificationsPanel() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            let next = !isNotificationsPanelOpen
            isNotificationsPanelOpen = next
            if next {
                isControllersPanelOpen = false
                hasUnreadNotifications = false
            }
        }
    }

    public func closeNotificationsPanel() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            isNotificationsPanelOpen = false
        }
    }

    public func clearNotifications() {
        withAnimation(SteaMetalTheme.Motion.glide) {
            notificationActivities.removeAll()
            hasUnreadNotifications = false
        }
    }

    public func recordNotificationActivity(
        kind: NotificationActivityKind,
        title: String,
        subtitle: String,
        markUnread: Bool = true
    ) {
        let item = NotificationActivityItem(
            kind: kind,
            title: title,
            subtitle: subtitle
        )
        notificationActivities.insert(item, at: 0)
        if notificationActivities.count > NotificationsDrawerSpec.maxStoredItems {
            notificationActivities = Array(notificationActivities.prefix(NotificationsDrawerSpec.maxStoredItems))
        }
        if markUnread && !isNotificationsPanelOpen {
            hasUnreadNotifications = true
        }
    }

    public func openBluetoothSettings() {
        bluetoothSettingsHandler()
    }

    public func browseSteamStore() {
        toastCenter.enqueue(
            kind: .store,
            title: "Opening Steam Store",
            subtitle: "store.steampowered.com"
        )
        if ConsoleWindowManager.shared.isInteractiveDesktopProcess,
           let url = URL(string: "https://store.steampowered.com") {
            NSWorkspace.shared.open(url)
        }
    }

    public func notifyControllerConnected(
        controller: HardwareControllerKind,
        batteryPercent: Int? = nil,
        connection: ControllerConnectionType,
        separator: ControllerMetaSeparator = .besideTitle
    ) {
        let meta = connection == .bluetooth
            ? (batteryPercent.map { "Bluetooth \($0)%" } ?? "Bluetooth")
            : "USB-C"
        recordNotificationActivity(
            kind: .controller,
            title: "\(controller.displayName) connected",
            subtitle: meta,
            markUnread: false
        )
        toastCenter.enqueueController(
            controller: controller,
            batteryPercent: batteryPercent,
            connection: connection,
            separator: separator,
            actionLabel: "Setup"
        ) { [weak self] in
            self?.isControllersPanelOpen = true
        }
    }

    @discardableResult
    public func notifyControllerBatteryLow(
        controller: HardwareControllerKind,
        batteryPercent: Int
    ) -> PopupToastItem {
        toastCenter.presentBatteryLowToast(
            controller: controller,
            batteryPercent: batteryPercent
        )
    }

    @discardableResult
    public func notifySteamOffline(
        reason: OfflineToastReason = .connection,
        onRetry: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let retryHandler: @MainActor () -> Void
        if let onRetry {
            retryHandler = onRetry
        } else {
            retryHandler = { [weak self] in
                self?.triggerLibrarySync()
            }
        }
        return toastCenter.presentOfflineToast(
            reason: reason,
            onRetry: retryHandler
        )
    }

    @discardableResult
    public func notifyLaunchFailed(
        game: GameLibraryItem,
        reason: LaunchFailureReason = .couldNotLaunch,
        onRetry: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let retryHandler: @MainActor () -> Void
        if let onRetry {
            retryHandler = onRetry
        } else {
            retryHandler = { [weak self] in
                self?.launchGame(game)
            }
        }
        return toastCenter.presentLaunchFailedToast(
            gameTitle: game.title,
            gameID: Int(game.id) ?? 0,
            reason: reason,
            gameCover: game.cover,
            localArtworkURL: game.localArtworkURL,
            onRetry: retryHandler
        )
    }

    @discardableResult
    public func notifyLaunchFailed(
        gameTitle: String,
        gameID: Int,
        reason: LaunchFailureReason = .couldNotLaunch,
        gameCover: GameCoverSpec? = nil,
        onRetry: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        toastCenter.presentLaunchFailedToast(
            gameTitle: gameTitle,
            gameID: gameID,
            reason: reason,
            gameCover: gameCover,
            onRetry: onRetry
        )
    }

    @discardableResult
    public func notifySessionExpired(
        reason: SessionExpiredReason = .expired,
        onSignIn: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let signInHandler: @MainActor () -> Void
        if let onSignIn {
            signInHandler = onSignIn
        } else {
            signInHandler = { [weak self] in
                self?.beginParallelSignIn()
            }
        }
        return toastCenter.presentSessionExpiredToast(
            reason: reason,
            onSignIn: signInHandler
        )
    }

    @discardableResult
    public func notifyProgress(
        id: UUID = UUID(),
        task: ProgressToastTask,
        subject: String,
        progress: Double,
        gameCover: GameCoverSpec? = nil,
        localArtworkURL: URL? = nil,
        onAction: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let metadata = ProgressToastMetadata(
            task: task,
            subject: subject,
            progress: progress,
            gameCover: gameCover,
            localArtworkURL: localArtworkURL
        )
        return toastCenter.upsertProgressToast(
            id: id,
            metadata: metadata,
            onAction: onAction
        )
    }

    @discardableResult
    public func notifyProgress(
        id: UUID = UUID(),
        task: ProgressToastTask,
        game: GameLibraryItem,
        progress: Double,
        onAction: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let resolvedAction: (@MainActor () -> Void)?
        if let onAction {
            resolvedAction = onAction
        } else if task == .update {
            resolvedAction = nil
        } else {
            resolvedAction = { [weak self] in
                self?.launchGame(game)
            }
        }
        return notifyProgress(
            id: id,
            task: task,
            subject: game.title,
            progress: progress,
            gameCover: game.cover,
            localArtworkURL: game.localArtworkURL,
            onAction: resolvedAction
        )
    }

    @discardableResult
    public func notifyGameLaunching(
        id: UUID = UUID(),
        game: GameLibraryItem,
        phase: LaunchPhase = .starting,
        onStop: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let metadata = LaunchToastMetadata(game: game, phase: phase)
        return toastCenter.upsertLaunchToast(
            id: id,
            metadata: metadata,
            onStop: onStop
        )
    }

    @discardableResult
    public func notifyGameLaunching(
        id: UUID = UUID(),
        gameTitle: String,
        gameID: Int,
        phase: LaunchPhase = .starting,
        gameCover: GameCoverSpec? = nil,
        onStop: (@MainActor () -> Void)? = nil
    ) -> PopupToastItem {
        let metadata = LaunchToastMetadata(
            gameTitle: gameTitle,
            gameID: gameID,
            phase: phase,
            gameCover: gameCover
        )
        return toastCenter.upsertLaunchToast(
            id: id,
            metadata: metadata,
            onStop: onStop
        )
    }

    public func launchGame(_ game: GameLibraryItem) {
        if completedInstallGame?.id == game.id {
            dismissInstallCompletionBanner()
            completedInstallGame = nil
        }

        if gameLauncher is PreviewGameLauncherService {
            if game.installed {
                notifyGameLaunching(game: game, phase: .starting)
            } else {
                notifyProgress(task: .install, game: game, progress: 0.0)
            }
            return
        }

        if game.installed {
            activeLaunchTask?.cancel()
            let launchToastID = UUID()
            notifyGameLaunching(id: launchToastID, game: game, phase: .starting) { [weak self] in
                self?.stopActiveGame()
            }

            let request = GameLaunchRequest(
                game: game,
                hardware: hardwareSpec,
                graphicsEngine: consoleMode.graphicsEngine,
                enableGpuGuard: isGpuGuardEnabled,
                enableHUD: consoleMode.isPerformanceHUDEnabled,
                frameLimit: consoleMode.frameLimit
            )

            activeLaunchTask = gameLauncher.launchGame(request) { [weak self] event in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch event {
                    case .started:
                        self.logStore.append(
                            level: .notice,
                            category: .metal,
                            message: "Launched \(game.title) (\(request.graphicsEngine.rawValue))."
                        )
                        self.notifyGameLaunching(id: launchToastID, game: game, phase: .running) { [weak self] in
                            self?.stopActiveGame()
                        }

                    case .frametimeSample(let ms, let width, let height):
                        self.frametimeProfiler.record(frametimeMs: ms, width: width, height: height)

                    case .exited(let benchmark):
                        self.toastCenter.dismiss(id: launchToastID)
                        if let benchmark {
                            self.benchmarkStore.save(benchmark)
                            self.recordNotificationActivity(
                                kind: .game,
                                title: "\(game.title) benchmark saved",
                                subtitle: "\(benchmark.averageFPS) FPS avg, \(benchmark.stutterLabel)",
                                markUnread: true
                            )
                            self.logStore.append(
                                level: .notice,
                                category: .metal,
                                message: "Recorded real benchmark for \(game.title): \(benchmark.averageFPS) FPS avg, \(benchmark.stutterLabel)."
                            )
                        }

                    case .failed(let reason, let message):
                        self.toastCenter.dismiss(id: launchToastID)
                        self.logStore.append(level: .warning, category: .metal, message: message)
                        self.notifyLaunchFailed(game: game, reason: reason)
                    }
                }
            }
        } else {
            installGame(game)
        }
    }

    public func stopActiveGame() {
        activeLaunchTask?.cancel()
        activeLaunchTask = nil
        gameLauncher.stopActiveGame()
    }

    public func installGame(_ game: GameLibraryItem, initialProgress: Double = 0.01) {
        activeInstallTask?.cancel()
        installBannerDismissTask?.cancel()
        completedInstallGame = nil
        showInstallCompletionBanner = false
        pausedInstallGame = game
        isInstallPaused = false
        installingGameID = game.id
        installingGameProgress = max(0.01, min(0.99, initialProgress))
        lastInstallSampleAt = Date()
        lastInstallSampleProgress = installingGameProgress
        let installToastID = UUID()

        activeInstallTask = gameLauncher.installGame(
            game,
            hardware: hardwareSpec,
            session: currentSession
        ) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch event {
                case .progress(let fraction):
                    guard !self.isInstallPaused else { return }
                    let now = Date()
                    if let prevAt = self.lastInstallSampleAt {
                        let dt = now.timeIntervalSince(prevAt)
                        let dp = fraction - self.lastInstallSampleProgress
                        if dt >= 0.4 && dp > 0.0005 {
                            let totalGB = ActiveInstallSnapshot.parseTotalGB(from: game.sizeLabel) ?? 48.0
                            let mbPerSec = Int(((dp * totalGB * 1024.0) / dt).rounded())
                            if mbPerSec >= 1 {
                                self.installingSpeedMBs = min(999, mbPerSec)
                            }
                            self.lastInstallSampleAt = now
                            self.lastInstallSampleProgress = fraction
                        }
                    }
                    self.installingGameID = game.id
                    self.installingGameProgress = max(self.installingGameProgress, min(0.995, fraction))
                case .completed:
                    self.installingGameID = nil
                    self.installingGameProgress = 0.0
                    self.isInstallPaused = false
                    self.pausedInstallGame = nil
                    self.lastInstallSampleAt = nil

                    let installedVersion = GameLibraryItem(
                        id: game.id,
                        title: game.title,
                        installed: true,
                        tag: game.tag,
                        fpsLabel: game.fpsLabel,
                        engineLabel: game.engineLabel,
                        resolutionLabel: game.resolutionLabel,
                        sizeLabel: game.sizeLabel,
                        playedDetail: "Installed just now",
                        metaSummary: "\(game.engineLabel) \(game.fpsLabel)",
                        cover: game.cover,
                        localArtworkURL: game.localArtworkURL,
                        localLogoURL: game.localLogoURL,
                        localHeaderURL: game.localHeaderURL,
                        installPlatform: game.installPlatform == .cloudOnly ? .windowsMetal : game.installPlatform,
                        installDirName: game.installDirName,
                        installLibraryPath: game.installLibraryPath,
                        lastPlayedEpoch: game.lastPlayedEpoch,
                        playtimeMinutes: game.playtimeMinutes
                    )
                    if let idx = self.games.firstIndex(where: { $0.id == game.id }) {
                        self.games[idx] = installedVersion
                    }
                    self.completedInstallGame = installedVersion

                    let viewingInstalledCard: Bool = {
                        guard self.games.indices.contains(self.activeGameIndex),
                              self.games[self.activeGameIndex].id == game.id else {
                            return false
                        }
                        if self.consoleMode.isActive {
                            return self.consoleMode.activeTab == .library
                                && !self.consoleMode.isAllGamesOpen
                                && !self.consoleMode.isMenuOpen
                        }
                        return self.activeTab == .library && !self.isAllGamesOpen
                    }()

                    if !viewingInstalledCard {
                        self.presentInstallCompletionBanner()
                    }
                    self.recordNotificationActivity(
                        kind: .game,
                        title: "\(game.title) installed",
                        subtitle: "Ready with \(self.hardwareSpec.chipName) preset",
                        markUnread: !viewingInstalledCard
                    )
                    self.logStore.append(level: .notice, category: .engine, message: "Installed \(game.title) with optimal Apple Silicon preset.")
                    self.triggerLibrarySync(durationMs: 0, showToast: false)
                case .failed(let msg):
                    self.installingGameID = nil
                    self.installingGameProgress = 0.0
                    self.isInstallPaused = false
                    self.pausedInstallGame = nil
                    self.lastInstallSampleAt = nil
                    self.toastCenter.dismiss(id: installToastID)
                    self.logStore.append(level: .warning, category: .engine, message: msg)
                    if self.canInterruptWithDesktopNotifications {
                        self.toastCenter.enqueue(
                            kind: .warning,
                            title: "Could not install \(game.title)",
                            subtitle: msg
                        )
                    } else {
                        self.showConsoleToast("Install failed \(msg)")
                    }
                }
            }
        }
    }

    public func togglePauseInstall() {
        guard let id = installingGameID else { return }
        if isInstallPaused {
            let resumeGame = games.first(where: { $0.id == id }) ?? pausedInstallGame
            guard let resumeGame else { return }
            let savedProgress = installingGameProgress
            logStore.append(level: .info, category: .engine, message: "Resumed install for \(resumeGame.title).")
            installGame(resumeGame, initialProgress: savedProgress)
        } else {
            activeInstallTask?.cancel()
            activeInstallTask = nil
            withAnimation(.easeInOut(duration: 0.18)) {
                isInstallPaused = true
            }
            if let g = games.first(where: { $0.id == id }) ?? pausedInstallGame {
                logStore.append(level: .info, category: .engine, message: "Paused install for \(g.title).")
            }
        }
    }

    public func cancelInstall() {
        let cancelledTitle = installingGameID.flatMap { id in
            games.first(where: { $0.id == id })?.title ?? pausedInstallGame?.title
        }
        activeInstallTask?.cancel()
        activeInstallTask = nil
        installBannerDismissTask?.cancel()
        withAnimation(SteaMetalTheme.Motion.glide) {
            installingGameID = nil
            installingGameProgress = 0.0
            isInstallPaused = false
            pausedInstallGame = nil
            completedInstallGame = nil
            showInstallCompletionBanner = false
            lastInstallSampleAt = nil
        }
        if let cancelledTitle {
            logStore.append(level: .info, category: .engine, message: "Cancelled install for \(cancelledTitle).")
        }
    }

    public func presentInstallCompletionBanner(autoDismissMs: Int = 6500) {
        installBannerDismissTask?.cancel()
        withAnimation(SteaMetalTheme.Motion.glide) {
            showInstallCompletionBanner = true
        }
        guard autoDismissMs > 0 else { return }
        installBannerDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(autoDismissMs))
            guard let self, !Task.isCancelled else { return }
            withAnimation(SteaMetalTheme.Motion.glide) {
                self.showInstallCompletionBanner = false
            }
        }
    }

    public func dismissInstallCompletionBanner() {
        installBannerDismissTask?.cancel()
        withAnimation(SteaMetalTheme.Motion.glide) {
            showInstallCompletionBanner = false
        }
    }

    public func playCompletedInstall() {
        guard let doneGame = completedInstallGame else { return }
        dismissInstallCompletionBanner()
        if let idx = games.firstIndex(where: { $0.id == doneGame.id }) {
            activeGameIndex = idx
            let target = games[idx]
            completedInstallGame = nil
            launchGame(target)
        } else {
            completedInstallGame = nil
            launchGame(doneGame)
        }
    }

    @discardableResult
    public func notifyLibrarySynced(event: SyncToastEvent) -> PopupToastItem {
        toastCenter.enqueueSync(event: event)
    }

    @discardableResult
    public func notifyLibrarySynced(gameCount: Int? = nil) -> PopupToastItem {
        notifyLibrarySynced(event: .library(gameCount: gameCount ?? games.count))
    }

    public func triggerLibrarySync(durationMs: Int = 880, showToast: Bool = true) {
        librarySyncTask?.cancel()
        isLibrarySyncing = true

        if librarySyncService is PreviewSteamLibrarySyncService {
            librarySyncTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(durationMs))
                guard let self, !Task.isCancelled else { return }
                self.isLibrarySyncing = false
                if showToast && self.canInterruptWithDesktopNotifications {
                    self.notifyLibrarySynced(event: .library(gameCount: self.games.count))
                }
            }
            return
        }

        let syncSvc = librarySyncService
        let authSvc = authService
        let hw = hardwareSpec
        let sessionSnapshot = currentSession
        let replaceWhenEmpty = enableLiveLibraryWatch

        librarySyncTask = Task { @MainActor [weak self] in
            let result = await syncSvc.syncLibrary(
                session: sessionSnapshot,
                authService: authSvc,
                hardware: hw
            )
            guard let self, !Task.isCancelled else { return }
            self.isLibrarySyncing = false

            if let updated = result.updatedSession, updated != self.currentSession {
                self.currentSession = updated
                try? self.sessionStore.save(updated)
            }
            if let localName = result.localAccountName, !localName.isEmpty {
                self.syncedAccountName = localName
            }
            if !result.games.isEmpty || replaceWhenEmpty {
                self.games = result.games
                self.activeGameIndex = self.games.isEmpty ? 0 : max(0, min(self.games.count - 1, self.activeGameIndex))
                if !result.games.isEmpty {
                    SteamImageCache.shared.prewarm(games: result.games, focusIndex: self.activeGameIndex)
                    self.prefetchMissingArtwork(for: result.games)
                    self.prefetchUnprofiledStoreSpecs(for: result.games)
                }
            }

            let ownedSuffix: String = {
                if result.syncedFromCloud {
                    return ", \(result.cloudOwnedCount) owned"
                }
                if result.usedCachedCloudLibrary {
                    return ", \(result.cloudOwnedCount) cached owned"
                }
                return ""
            }()
            self.logStore.append(
                level: .info,
                category: .engine,
                message: "Synced \(result.games.count) Steam games (\(result.localInstalledCount) installed\(ownedSuffix))."
            )
            if let note = result.cloudSyncNote {
                self.logStore.append(level: result.needsReauthentication ? .warning : .info, category: .engine, message: note)
            }
            if result.syncedFromCloud {
                self.hasNotifiedSessionExpired = false
            } else if result.needsReauthentication && !self.hasNotifiedSessionExpired {
                self.hasNotifiedSessionExpired = true
                if self.canInterruptWithDesktopNotifications {
                    self.notifySessionExpired(reason: .expired)
                }
            }
            self.recordNotificationActivity(
                kind: .sync,
                title: "Library synced",
                subtitle: "\(self.games.count) \(self.games.count == 1 ? "game" : "games") ready on \(self.hardwareSpec.chipName)",
                markUnread: showToast
            )

            if showToast && self.canInterruptWithDesktopNotifications {
                self.notifyLibrarySynced(event: .library(gameCount: self.games.count))
            }
        }
    }

    private func prefetchMissingArtwork(for items: [GameLibraryItem]) {
        guard let cache = artworkCache else { return }
        let missingIDs = items
            .filter { $0.localArtworkURL == nil || $0.localLogoURL == nil || $0.localHeaderURL == nil }
            .map(\.id)
        guard !missingIDs.isEmpty else { return }

        artworkCacheTask?.cancel()
        artworkCacheTask = Task { [weak self] in
            await cache.ensureArtwork(for: missingIDs) { [weak self] cached in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let idx = self.games.firstIndex(where: { $0.id == cached.appID }) {
                        self.games[idx] = self.games[idx].withArtworkURLs(
                            hero: cached.heroURL,
                            logo: cached.logoURL,
                            header: cached.headerURL
                        )
                    }
                }
            }
        }
    }

    private func prefetchUnprofiledStoreSpecs(for items: [GameLibraryItem]) {
        guard !(librarySyncService is PreviewSteamLibrarySyncService) else { return }
        let specSvc = storeSpecService
        let unprofiled = items.filter { item in
            !PlayabilityEngine.hasKnownProfile(appID: item.id) && specSvc.cachedProfile(for: item.id) == nil
        }
        let batch = Array(unprofiled.prefix(16))
        guard !batch.isEmpty else { return }

        specPrefetchTask?.cancel()
        specPrefetchTask = Task(priority: .utility) { [weak self] in
            for (offset, item) in batch.enumerated() {
                if Task.isCancelled { return }
                if offset > 0 {
                    try? await Task.sleep(for: .milliseconds(200))
                }
                if Task.isCancelled { return }
                if let fetched = await specSvc.fetchProfile(for: item) {
                    await MainActor.run { [weak self] in
                        self?.applyFetchedStoreSpec(fetched, fallbackGame: item)
                    }
                }
            }
        }
    }

    public func cancelLibrarySync() {
        librarySyncTask?.cancel()
        librarySyncTask = nil
        specPrefetchTask?.cancel()
        specPrefetchTask = nil
        isLibrarySyncing = false
    }

    public func pickGameFromAllGames(at index: Int) {
        guard games.indices.contains(index) else { return }
        withAnimation(SteaMetalTheme.Motion.glide) {
            activeGameIndex = index
            isAllGamesOpen = false
        }
    }

    public func beginParallelSignIn(runNativeProcess: Bool? = nil) {
        watchSetupTask?.cancel()
        transitionTask?.cancel()
        qrPollTask?.cancel()
        authState = .idle
        steamGuardCode = ""
        qrChallengeURL = nil
        shakeProgress = 0
        setup.startParallelSetup(runNativeProcess: runNativeProcess ?? runNativeSetupOnSignIn)
        withAnimation(SteaMetalTheme.Motion.glide) {
            beat = .signIn
        }
        if !(authService is PreviewSteamAuthService) {
            startLiveQRSession()
        }
    }

    public func startLiveQRSession() {
        qrPollTask?.cancel()
        let service = authService
        qrPollTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let initial = try await service.beginQRSession()
                guard !Task.isCancelled else { return }
                var clientID = initial.clientID
                let requestID = initial.requestID
                let pollInterval = max(1.0, initial.pollIntervalSeconds)
                self.qrChallengeURL = initial.challengeURL
                if !self.authState.isAuthenticated && self.authState.activeGuardChallenge == nil {
                    self.authState = .awaitingQRScan(challengeURL: initial.challengeURL)
                }

                while !Task.isCancelled && self.beat == .signIn && !self.authState.isAuthenticated {
                    try? await Task.sleep(for: .milliseconds(Int(pollInterval * 1000)))
                    guard !Task.isCancelled, self.beat == .signIn else { return }
                    let outcome = try await service.pollAuthSession(clientID: clientID, requestID: requestID)
                    switch outcome {
                    case .completed(let session):
                        self.completeAuthentication(session: session)
                        return
                    case .pending(let newClientID, let newChallengeURL, _):
                        if let newClientID, !newClientID.isEmpty { clientID = newClientID }
                        if let newChallengeURL, !newChallengeURL.isEmpty {
                            self.qrChallengeURL = newChallengeURL
                            if case .awaitingQRScan = self.authState {
                                self.authState = .awaitingQRScan(challengeURL: newChallengeURL)
                            }
                        }
                    case .expired:
                        let refreshed = try await service.beginQRSession()
                        clientID = refreshed.clientID
                        self.qrChallengeURL = refreshed.challengeURL
                    }
                }
            } catch {
                // Keep manual credentials sign-in smoothly usable when offline
            }
        }
    }

    public func clearCredentialsError() {
        if case .invalidCredentials = authState {
            authState = .idle
        }
    }

    public func togglePasswordVisibility() {
        withAnimation(SteaMetalTheme.Motion.eyeMorph) {
            isPasswordVisible.toggle()
        }
    }

    public func triggerInvalidCredentials(message: String = "Incorrect account name or password.") {
        authState = .invalidCredentials(message: message)
        shakeProgress = 0
        withAnimation(.linear(duration: SpringShakeMath.defaultDuration)) {
            shakeProgress = 1.0
        }
    }

    public func submitCredentials() {
        clearCredentialsError()
        let user = accountName
        let pass = password
        authState = .authenticating

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.authService.signInWithCredentials(
                    accountName: user,
                    password: pass
                )
                if let challenge = result.challenge {
                    if challenge.codeType == .deviceConfirmation {
                        self.authState = .awaitingDeviceConfirmation(challenge: challenge)
                        self.pollCredentialsChallenge(challenge)
                    } else {
                        self.steamGuardCode = ""
                        self.authState = .awaitingGuardCode(
                            challenge: challenge,
                            message: challenge.codeType.promptLabel
                        )
                        if challenge.codeType == .deviceCode {
                            self.pollCredentialsChallenge(challenge)
                        }
                    }
                    return
                }
                if let session = result.session {
                    self.completeAuthentication(session: session)
                } else {
                    self.completeAuthentication(accountName: result.accountName)
                }
            } catch SteamAuthError.invalidCredentials {
                self.triggerInvalidCredentials()
            } catch {
                self.triggerInvalidCredentials(message: "Could not sign in. Check your credentials.")
            }
        }
    }

    public func switchGuardToCodeEntry() {
        guard case .awaitingDeviceConfirmation(let challenge) = authState else { return }
        let codeChallenge = SteamAuthChallenge(
            clientID: challenge.clientID,
            steamID: challenge.steamID,
            requestID: challenge.requestID,
            accountName: challenge.accountName,
            codeType: .deviceCode,
            pollIntervalSeconds: challenge.pollIntervalSeconds,
            allowsCodeFallback: true
        )
        steamGuardCode = ""
        authState = .awaitingGuardCode(
            challenge: codeChallenge,
            message: SteamGuardCodeType.deviceCode.promptLabel
        )
    }

    public func submitSteamGuardCode() {
        guard let challenge = authState.activeGuardChallenge else { return }
        let code = steamGuardCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty else {
            triggerInvalidCredentials(message: "Enter your 5-character Steam Guard code.")
            return
        }
        let submitType: SteamGuardCodeType = (challenge.codeType == .deviceConfirmation) ? .deviceCode : challenge.codeType
        authState = .authenticating

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.authService.submitSteamGuardCode(
                    clientID: challenge.clientID,
                    steamID: challenge.steamID,
                    code: code,
                    codeType: submitType
                )
                self.pollCredentialsChallenge(challenge)
            } catch {
                self.authState = .awaitingGuardCode(
                    challenge: challenge,
                    message: "Code not accepted. Please try again."
                )
                self.shakeProgress = 0
                withAnimation(.linear(duration: SpringShakeMath.defaultDuration)) {
                    self.shakeProgress = 1.0
                }
            }
        }
    }

    private func pollCredentialsChallenge(_ challenge: SteamAuthChallenge) {
        qrPollTask?.cancel()
        let service = authService
        qrPollTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let intervalMs = max(1000, Int(challenge.pollIntervalSeconds * 1000))
            var activeClientID = String(challenge.clientID)
            for _ in 0..<60 {
                if Task.isCancelled { return }
                do {
                    let outcome = try await service.pollAuthSession(
                        clientID: activeClientID,
                        requestID: challenge.requestID
                    )
                    switch outcome {
                    case .completed(let session):
                        self.completeAuthentication(session: session)
                        return
                    case .expired:
                        self.triggerInvalidCredentials(message: "Sign-in approval expired. Please try again.")
                        return
                    case .pending(let newClientID, _, _):
                        if let newClientID, !newClientID.isEmpty {
                            activeClientID = newClientID
                        }
                        try? await Task.sleep(for: .milliseconds(intervalMs))
                    }
                } catch {
                    try? await Task.sleep(for: .milliseconds(intervalMs))
                }
            }
        }
    }

    public func approveQRScan() {
        clearCredentialsError()
        completeAuthentication(accountName: accountName.isEmpty ? "Steam Player" : accountName)
    }

    private func completeAuthentication(session: SteamAuthSession) {
        qrPollTask?.cancel()
        currentSession = session
        syncedAccountName = session.accountName
        hasNotifiedSessionExpired = false
        try? sessionStore.save(session)
        completeAuthentication(accountName: session.accountName)
        if !(librarySyncService is PreviewSteamLibrarySyncService) {
            triggerLibrarySync(durationMs: 0)
        }
    }

    private func completeAuthentication(accountName: String) {
        qrPollTask?.cancel()
        syncedAccountName = accountName
        authState = .authenticated(accountName: accountName)
        if !setup.isComplete {
            withAnimation(SteaMetalTheme.Motion.glide) {
                beat = .earlyProgress
            }
            watchEarlyProgressCompletion()
        } else {
            withAnimation(SteaMetalTheme.Motion.glide) {
                beat = .connected
            }
            transitionTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(780))
                guard let self, !Task.isCancelled else { return }
                withAnimation(SteaMetalTheme.Motion.glide) {
                    self.beat = .home
                }
            }
        }
    }

    private func watchEarlyProgressCompletion() {
        watchSetupTask?.cancel()
        watchSetupTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                if self.setup.isComplete {
                    try? await Task.sleep(for: .milliseconds(580))
                    guard !Task.isCancelled else { return }
                    withAnimation(SteaMetalTheme.Motion.glide) {
                        self.beat = .home
                    }
                    return
                }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }
}

// MARK: - Root Flow View

public struct RootFlowView: View {
    @Bindable public var model: AppFlowModel
    @State private var osIsDarkMode: Bool = SteaMetalSystemAppearance.currentOSIsDarkMode()

    public init(model: AppFlowModel) {
        self.model = model
    }

    public var body: some View {
        let resolvedAppearance = model.appearancePreference.resolvedAppearance(
            systemIsDark: osIsDarkMode
        )
        let activeTheme = SteaMetalTheme(appearance: resolvedAppearance)

        GeometryReader { proxy in
            let viewport = SteaMetalViewport(size: proxy.size)

            ZStack {
                activeTheme.canvasBackground
                    .ignoresSafeArea()

                switch model.beat {
                case .splash:
                    SplashScreenView {
                        model.handleSplashCompleted()
                    }
                    .transition(.opacity)

                case .welcome:
                    WelcomeView {
                        model.beginParallelSignIn()
                    }
                    .transition(.opacity)

                case .signIn:
                    SignInView(
                        accountName: Binding(
                            get: { model.accountName },
                            set: {
                                model.accountName = $0
                                model.clearCredentialsError()
                            }
                        ),
                        password: Binding(
                            get: { model.password },
                            set: {
                                model.password = $0
                                model.clearCredentialsError()
                            }
                        ),
                        guardCode: $model.steamGuardCode,
                        isPasswordVisible: model.isPasswordVisible,
                        qrChallengeURL: model.qrChallengeURL,
                        guardCodePrompt: {
                            if case .awaitingGuardCode(_, let msg) = model.authState { return msg }
                            if case .awaitingDeviceConfirmation(let ch) = model.authState { return ch.codeType.promptLabel }
                            return nil
                        }(),
                        isAwaitingDeviceConfirmation: {
                            if case .awaitingDeviceConfirmation = model.authState { return true }
                            return false
                        }(),
                        canSwitchToGuardCode: {
                            if case .awaitingDeviceConfirmation(let ch) = model.authState { return ch.allowsCodeFallback }
                            return false
                        }(),
                        isAuthenticating: model.authState == .authenticating,
                        errorMessage: model.authState.errorMessage,
                        shakeProgress: model.shakeProgress,
                        setupSample: model.setup.sample,
                        railPhase: model.setup.railPhase,
                        thugalgalParticles: model.setup.thugalgalParticles,
                        dissolveStartTime: model.setup.dissolveStartTime,
                        onTogglePasswordVisibility: {
                            model.togglePasswordVisibility()
                        },
                        onQRScan: {
                            if model.qrChallengeURL != nil {
                                model.startLiveQRSession()
                            } else {
                                model.approveQRScan()
                            }
                        },
                        onSubmit: {
                            model.submitCredentials()
                        },
                        onSubmitGuardCode: {
                            model.submitSteamGuardCode()
                        },
                        onSwitchToGuardCode: {
                            model.switchGuardToCodeEntry()
                        },
                        onBackToWelcome: {
                            model.replayFromWelcome()
                        }
                    )
                    .transition(.opacity)

                case .earlyProgress:
                    EarlyProgressView(sample: model.setup.sample)
                        .transition(.opacity)

                case .connected:
                    ConnectedBeatView()
                        .transition(.opacity)

                case .home:
                    HomeStageView(
                        games: model.games,
                        activeGameIndex: $model.activeGameIndex,
                        isInfoExpanded: $model.isHeroInfoExpanded,
                        isAllGamesOpen: $model.isAllGamesOpen,
                        isControllersPanelOpen: $model.isControllersPanelOpen,
                        isNotificationsPanelOpen: $model.isNotificationsPanelOpen,
                        notificationActivities: model.notificationActivities,
                        hasNotificationBadge: model.hasNotificationBadge,
                        isUpdateReadyBadge: model.isUpdateReadyBadge,
                        libraryFilter: $model.libraryFilter,
                        librarySearchQuery: $model.librarySearchQuery,
                        isLibrarySyncing: model.isLibrarySyncing,
                        installingGameID: model.installingGameID,
                        installingGameProgress: model.installingGameProgress,
                        activeInstall: model.activeInstallSnapshot,
                        showInstallCompletionBanner: model.showInstallCompletionBanner,
                        toastCenter: model.toastCenter,
                        activeTab: $model.activeTab,
                        consoleMode: $model.consoleMode,
                        connectedDevices: model.controllerHub.devices,
                        testerDevice: model.controllerHub.isTesterWindowOpen ? model.controllerHub.activeDevice : nil,
                        gamepadDiagnostics: model.controllerHub.isTesterWindowOpen ? model.controllerHub.diagnostics : LiveGamepadDiagnosticState(),
                        hardwareSpec: model.hardwareSpec,
                        telemetrySnapshot: model.telemetrySnapshot,
                        frametimesMs: model.frametimesMs,
                        frametimeMetrics: model.frametimeMetrics,
                        backgroundTasks: model.backgroundTasks,
                        logStore: model.logStore,
                        updateChecker: model.updateChecker,
                        playabilitySheetGame: model.playabilitySheetGame,
                        playabilitySheetReport: model.playabilitySheetReport,
                        playabilitySheetBenchmark: model.playabilitySheetBenchmark,
                        playabilitySheetControl: model.playabilitySheetControl,
                        isGpuGuardEnabled: model.isGpuGuardEnabled,
                        appearancePreference: model.appearancePreference,
                        signedInAccountName: model.signedInAccountName,
                        showControllerNavHint: false,
                        controllerPromptStyle: model.controllerHub.activePromptStyle,
                        onPlayGame: { game in model.launchGame(game) },
                        onTuneGame: { game in model.openPlayabilityReport(for: game) },
                        onTogglePauseInstall: { model.togglePauseInstall() },
                        onCancelInstall: { model.cancelInstall() },
                        onPlayCompletedInstall: { model.playCompletedInstall() },
                        onDismissInstallCompletionBanner: { model.dismissInstallCompletionBanner() },
                        onBrowseSteam: { model.browseSteamStore() },
                        onSyncLibrary: { model.triggerLibrarySync() },
                        onOpenBluetoothSettings: { model.openBluetoothSettings() },
                        onConfigureController: { dev in model.controllerHub.openConfigureTester(for: dev.id) },
                        onCloseControllerTester: { model.controllerHub.closeConfigureTester() },
                        onResetCircularity: { model.controllerHub.resetCircularityTraces() },
                        onTestRumble: { l, r in model.controllerHub.testRumble(leftMotor: l, rightMotor: r) },
                        onUpdateDeadzone: { dz in
                            if let id = model.controllerHub.activeDevice?.id {
                                model.controllerHub.updateDeadzone(for: id, percent: dz)
                            }
                        },
                        onUpdateResponseCurve: { curve in
                            if let id = model.controllerHub.activeDevice?.id {
                                model.controllerHub.updateResponseCurve(for: id, curve: curve)
                            }
                        },
                        onUpdateVibrationIntensity: { val in
                            if let id = model.controllerHub.activeDevice?.id {
                                model.controllerHub.updateVibrationIntensity(for: id, percent: val)
                            }
                        },
                        onUpdatePromptStyle: { style in
                            if let id = model.controllerHub.activeDevice?.id {
                                model.controllerHub.updatePromptStyle(for: id, style: style)
                            }
                        },
                        onToggleVibration: {
                            if let id = model.controllerHub.activeDevice?.id {
                                model.controllerHub.toggleVibration(for: id)
                            }
                        },
                        onResetTuneDefaults: {
                            if let id = model.controllerHub.activeDevice?.id {
                                model.controllerHub.resetTuningDefaults(for: id)
                            }
                        },
                        testerTabBinding: $model.activeTesterTab,
                        focusedTuneRow: model.focusedTuneRow,
                        onTesterCommand: { cmd in model.handleTesterCommand(cmd) },
                        onClosePlayabilitySheet: { model.closePlayabilityReport() },
                        onPlayabilitySheetCommand: { cmd in model.handlePlayabilitySheetCommand(cmd) },
                        onCheckUpdatesNow: {
                            model.triggerConsoleUpdateRow()
                        },
                        onToggleAutoUpdate: { model.updateChecker.isAutoCheckEnabled.toggle() },
                        onToggleGpuGuard: { model.isGpuGuardEnabled.toggle() },
                        onSelectGraphicsEngine: { engine in model.selectGraphicsEngine(engine) },
                        onToggleAppearance: { model.toggleAppearance() },
                        onSelectAppearancePreference: { pref in
                            let liveDark = SteaMetalSystemAppearance.currentOSIsDarkMode()
                            osIsDarkMode = liveDark
                            SteaMetalSystemAppearance.applyToAppKit(preference: pref)
                            model.selectAppearancePreference(pref, systemIsDark: liveDark)
                        },
                        onActivateConsoleSystemRow: { row in model.activateConsoleSystemRow(row) },
                        onSignOutOrSignIn: {
                            if model.signedInAccountName != nil {
                                model.signOut()
                            } else {
                                model.beginParallelSignIn()
                            }
                        },
                        onToggleNotifications: { model.toggleNotificationsPanel() },
                        onClearNotifications: { model.clearNotifications() },
                        onNotificationUpdateAction: { model.triggerConsoleUpdateRow() }
                    )
                    .transition(.opacity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .environment(\.steametalViewport, viewport)
        }
        .background(ConsoleWindowBridgeView(isConsoleModeActive: model.consoleMode.isActive))
        .environment(\.steametalTheme, activeTheme)
        .preferredColorScheme(resolvedAppearance == .dark ? .dark : .light)
        .onAppear {
            let liveDark = SteaMetalSystemAppearance.currentOSIsDarkMode()
            osIsDarkMode = liveDark
            SteaMetalSystemAppearance.applyToAppKit(preference: model.appearancePreference)
            if model.appearancePreference == .system {
                model.appearance = liveDark ? .dark : .light
            }
        }
        .onChange(of: model.activeTesterTab) { _, _ in
            model.syncControllerHubInputModes()
        }
        .onChange(of: model.controllerHub.isTesterWindowOpen) { _, _ in
            model.syncControllerHubInputModes()
        }
        .onChange(of: model.consoleMode.isMenuOpen) { _, _ in
            model.syncControllerHubInputModes()
        }
        .onChange(of: model.consoleMode.menuFocusIndex) { _, _ in
            model.syncControllerHubInputModes()
        }
        .onChange(of: model.appearancePreference) { _, nextPref in
            let liveDark = SteaMetalSystemAppearance.currentOSIsDarkMode()
            osIsDarkMode = liveDark
            SteaMetalSystemAppearance.applyToAppKit(preference: nextPref)
            model.appearance = nextPref.resolvedAppearance(systemIsDark: liveDark)
        }
        .onReceive(DistributedNotificationCenter.default().publisher(for: SteaMetalSystemAppearance.themeChangedNotification)) { _ in
            let liveDark = SteaMetalSystemAppearance.currentOSIsDarkMode()
            osIsDarkMode = liveDark
            if model.appearancePreference == .system {
                withAnimation(SteaMetalTheme.Motion.expand) {
                    model.appearance = liveDark ? .dark : .light
                }
            }
        }
    }
}

/// Serene flat Connected confirmation micro-beat shown when setup already finished before sign-in.
public struct ConnectedBeatView: View {
    @Environment(\.steametalTheme) private var theme
    @State private var tickProgress: CGFloat = 0

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            ZStack {
                Circle()
                    .stroke(theme.primaryInk.opacity(0.18), lineWidth: 1.5)
                    .frame(width: 41, height: 41)
                ConnectedCheckShape()
                    .trim(from: 0, to: tickProgress)
                    .stroke(
                        theme.primaryInk,
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 44, height: 44)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Connected.")
                    .font(.system(size: 52, weight: .semibold))
                    .tracking(-2.34)
                    .foregroundStyle(theme.primaryInk)
                Text("Opening your library")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(theme.mutedInk)
            }
            Spacer()
        }
        .frame(maxWidth: 1024, alignment: .leading)
        .padding(.horizontal, 56)
        .onAppear {
            withAnimation(SteaMetalTheme.Motion.glide.delay(0.12)) {
                tickProgress = 1.0
            }
        }
    }
}

private struct ConnectedCheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 44.0
        let sy = rect.height / 44.0
        var path = Path()
        path.move(to: CGPoint(x: 13.5 * sx, y: 22.5 * sy))
        path.addLine(to: CGPoint(x: 19.5 * sx, y: 28.5 * sy))
        path.addLine(to: CGPoint(x: 31.0 * sx, y: 16.5 * sy))
        return path
    }
}
