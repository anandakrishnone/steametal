import SwiftUI

// MARK: - Home Stage Shell (Locked Adaptive Count Physics, Deep Cast, Hero Bar, Editorial Header & All Games)

/// Home stage hosting all locked elements:
/// - Element 01 (LOCKED): Center Stage + Soft Focus + Deep Cast Carousel (adaptive 1 / 2..4 linear / 5+ circular)
/// - Element 02 (LOCKED): Minimal Symmetric Hero Bar + On-Demand Info Whisper Pill (collapses `<`/`>` for <= 1)
/// - Element 03 (LOCKED): Open Editorial Top Header (`Left Back` flow) + `Bootstrap Sculpt` Controller Icon Circle
/// - Bottom Bar (LOCKED): Pure centered hairline progress segments ONLY (hidden cleanly when count <= 1)
/// - All Games View (LOCKED): Scrollable & searchable 4-column grid with `Left Back` pill beside Search
public struct HomeStageView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let games: [GameLibraryItem]
    @Binding public var activeGameIndex: Int
    @Binding public var isInfoExpanded: Bool
    @Binding public var isAllGamesOpen: Bool
    @Binding public var isControllersPanelOpen: Bool
    @Binding public var libraryFilter: GameLibraryFilter
    @Binding public var librarySearchQuery: String
    public let isLibrarySyncing: Bool
    public let notificationActivities: [NotificationActivityItem]
    public let hasNotificationBadge: Bool
    public let isUpdateReadyBadge: Bool
    public let toastCenter: PopupToastCenter?
    public let connectedDevices: [ConnectedControllerDevice]
    public let testerDevice: ConnectedControllerDevice?
    public let gamepadDiagnostics: LiveGamepadDiagnosticState
    public let hardwareSpec: MacHardwareSpec
    public let deviceIdentity: MacDeviceIdentity?
    public let telemetrySnapshot: SystemTelemetrySnapshot
    public let frametimesMs: [Double]
    public let frametimeMetrics: FrametimeMetrics
    public let backgroundTasks: [BackgroundTaskUsage]
    public let logStore: SteaMetalLogStore?
    public let updateChecker: AutoUpdateChecker?
    public let playabilitySheetGame: GameLibraryItem?
    public let playabilitySheetReport: PlayabilityReport?
    public let playabilitySheetBenchmark: RecordedGameBenchmark?
    public let initialPlayabilityTab: PlayabilitySheetTab
    public let initialPerformanceSubTab: PerformanceSubTab
    public let isGpuGuardEnabled: Bool
    public let signedInAccountName: String?
    public let showControllerNavHint: Bool
    public let controllerPromptStyle: ControllerPromptStyle
    public var onPlayGame: ((GameLibraryItem) -> Void)?
    public var onTuneGame: ((GameLibraryItem) -> Void)?
    public var onBrowseSteam: (() -> Void)?
    public var onSyncLibrary: (() -> Void)?
    public var onOpenBluetoothSettings: (() -> Void)?
    public var onConfigureController: ((ConnectedControllerDevice) -> Void)?
    public var onCloseControllerTester: (() -> Void)?
    public var onResetCircularity: (() -> Void)?
    public var onTestRumble: ((Bool, Bool) -> Void)?
    public var onUpdateDeadzone: ((Int) -> Void)?
    public var onUpdateResponseCurve: ((StickResponseCurve) -> Void)?
    public var onUpdateVibrationIntensity: ((Int) -> Void)?
    public var onUpdatePromptStyle: ((ControllerPromptStyle) -> Void)?
    public var onToggleVibration: (() -> Void)?
    public var onResetTuneDefaults: (() -> Void)?
    public var initialTesterTab: ControllerTesterSubTab
    public var onClosePlayabilitySheet: (() -> Void)?
    public var onCheckUpdatesNow: (() -> Void)?
    public var onToggleAutoUpdate: (() -> Void)?
    public var onToggleGpuGuard: (() -> Void)?
    public var onToggleAppearance: (() -> Void)?
    public var onActivateConsoleSystemRow: ((ConsoleSystemRow) -> Void)?
    public var onSignOutOrSignIn: (() -> Void)?
    public var onToggleNotifications: (() -> Void)?
    public var onClearNotifications: (() -> Void)?
    public var onNotificationUpdateAction: (() -> Void)?
    public var externalTabBinding: Binding<HomeNavTab>?
    public var externalConsoleModeBinding: Binding<ConsoleModeState>?
    public var externalNotificationsPanelBinding: Binding<Bool>?

    @State private var internalActiveTab: HomeNavTab = .library
    @State private var internalConsoleMode = ConsoleModeState()
    @State private var internalNotificationsPanelOpen: Bool = false
    @State private var stageBounceOffset: CGFloat = 0
    @State private var stageBounceResetTask: Task<Void, Never>?

    public init(
        games: [GameLibraryItem],
        activeGameIndex: Binding<Int>,
        isInfoExpanded: Binding<Bool> = .constant(false),
        isAllGamesOpen: Binding<Bool> = .constant(false),
        isControllersPanelOpen: Binding<Bool> = .constant(false),
        isNotificationsPanelOpen: Binding<Bool>? = nil,
        notificationActivities: [NotificationActivityItem] = [],
        hasNotificationBadge: Bool = false,
        isUpdateReadyBadge: Bool = false,
        libraryFilter: Binding<GameLibraryFilter> = .constant(.all),
        librarySearchQuery: Binding<String> = .constant(""),
        isLibrarySyncing: Bool = false,
        toastCenter: PopupToastCenter? = nil,
        activeTab: Binding<HomeNavTab>? = nil,
        consoleMode: Binding<ConsoleModeState>? = nil,
        connectedDevices: [ConnectedControllerDevice] = [],
        testerDevice: ConnectedControllerDevice? = nil,
        gamepadDiagnostics: LiveGamepadDiagnosticState = .init(),
        hardwareSpec: MacHardwareSpec = .presetM4Base16GB(),
        deviceIdentity: MacDeviceIdentity? = nil,
        telemetrySnapshot: SystemTelemetrySnapshot = .zero,
        frametimesMs: [Double] = [],
        frametimeMetrics: FrametimeMetrics = .empty,
        backgroundTasks: [BackgroundTaskUsage] = [],
        logStore: SteaMetalLogStore? = nil,
        updateChecker: AutoUpdateChecker? = nil,
        playabilitySheetGame: GameLibraryItem? = nil,
        playabilitySheetReport: PlayabilityReport? = nil,
        playabilitySheetBenchmark: RecordedGameBenchmark? = nil,
        initialPlayabilityTab: PlayabilitySheetTab = .expected,
        initialPerformanceSubTab: PerformanceSubTab = .live,
        isGpuGuardEnabled: Bool = true,
        signedInAccountName: String? = nil,
        showControllerNavHint: Bool = false,
        controllerPromptStyle: ControllerPromptStyle = .xbox,
        onPlayGame: ((GameLibraryItem) -> Void)? = nil,
        onTuneGame: ((GameLibraryItem) -> Void)? = nil,
        onBrowseSteam: (() -> Void)? = nil,
        onSyncLibrary: (() -> Void)? = nil,
        onOpenBluetoothSettings: (() -> Void)? = nil,
        onConfigureController: ((ConnectedControllerDevice) -> Void)? = nil,
        onCloseControllerTester: (() -> Void)? = nil,
        onResetCircularity: (() -> Void)? = nil,
        onTestRumble: ((Bool, Bool) -> Void)? = nil,
        onUpdateDeadzone: ((Int) -> Void)? = nil,
        onUpdateResponseCurve: ((StickResponseCurve) -> Void)? = nil,
        onUpdateVibrationIntensity: ((Int) -> Void)? = nil,
        onUpdatePromptStyle: ((ControllerPromptStyle) -> Void)? = nil,
        onToggleVibration: (() -> Void)? = nil,
        onResetTuneDefaults: (() -> Void)? = nil,
        initialTesterTab: ControllerTesterSubTab = .test,
        onClosePlayabilitySheet: (() -> Void)? = nil,
        onCheckUpdatesNow: (() -> Void)? = nil,
        onToggleAutoUpdate: (() -> Void)? = nil,
        onToggleGpuGuard: (() -> Void)? = nil,
        onToggleAppearance: (() -> Void)? = nil,
        onActivateConsoleSystemRow: ((ConsoleSystemRow) -> Void)? = nil,
        onSignOutOrSignIn: (() -> Void)? = nil,
        onToggleNotifications: (() -> Void)? = nil,
        onClearNotifications: (() -> Void)? = nil,
        onNotificationUpdateAction: (() -> Void)? = nil
    ) {
        self.games = games
        self._activeGameIndex = activeGameIndex
        self._isInfoExpanded = isInfoExpanded
        self._isAllGamesOpen = isAllGamesOpen
        self._isControllersPanelOpen = isControllersPanelOpen
        self.externalNotificationsPanelBinding = isNotificationsPanelOpen
        self.notificationActivities = notificationActivities
        self.hasNotificationBadge = hasNotificationBadge
        self.isUpdateReadyBadge = isUpdateReadyBadge
        self._libraryFilter = libraryFilter
        self._librarySearchQuery = librarySearchQuery
        self.isLibrarySyncing = isLibrarySyncing
        self.toastCenter = toastCenter
        self.externalTabBinding = activeTab
        self.externalConsoleModeBinding = consoleMode
        self.connectedDevices = connectedDevices
        self.testerDevice = testerDevice
        self.gamepadDiagnostics = gamepadDiagnostics
        self.hardwareSpec = hardwareSpec
        self.deviceIdentity = deviceIdentity
        self.telemetrySnapshot = telemetrySnapshot
        self.frametimesMs = frametimesMs
        self.frametimeMetrics = frametimeMetrics
        self.backgroundTasks = backgroundTasks
        self.logStore = logStore
        self.updateChecker = updateChecker
        self.playabilitySheetGame = playabilitySheetGame
        self.playabilitySheetReport = playabilitySheetReport
        self.playabilitySheetBenchmark = playabilitySheetBenchmark
        self.initialPlayabilityTab = initialPlayabilityTab
        self.initialPerformanceSubTab = initialPerformanceSubTab
        self.isGpuGuardEnabled = isGpuGuardEnabled
        self.signedInAccountName = signedInAccountName
        self.showControllerNavHint = showControllerNavHint
        self.controllerPromptStyle = controllerPromptStyle
        self.onPlayGame = onPlayGame
        self.onTuneGame = onTuneGame
        self.onBrowseSteam = onBrowseSteam
        self.onSyncLibrary = onSyncLibrary
        self.onOpenBluetoothSettings = onOpenBluetoothSettings
        self.onConfigureController = onConfigureController
        self.onCloseControllerTester = onCloseControllerTester
        self.onResetCircularity = onResetCircularity
        self.onTestRumble = onTestRumble
        self.onUpdateDeadzone = onUpdateDeadzone
        self.onUpdateResponseCurve = onUpdateResponseCurve
        self.onUpdateVibrationIntensity = onUpdateVibrationIntensity
        self.onUpdatePromptStyle = onUpdatePromptStyle
        self.onToggleVibration = onToggleVibration
        self.onResetTuneDefaults = onResetTuneDefaults
        self.initialTesterTab = initialTesterTab
        self.onClosePlayabilitySheet = onClosePlayabilitySheet
        self.onCheckUpdatesNow = onCheckUpdatesNow
        self.onToggleAutoUpdate = onToggleAutoUpdate
        self.onToggleGpuGuard = onToggleGpuGuard
        self.onToggleAppearance = onToggleAppearance
        self.onActivateConsoleSystemRow = onActivateConsoleSystemRow
        self.onSignOutOrSignIn = onSignOutOrSignIn
        self.onToggleNotifications = onToggleNotifications
        self.onClearNotifications = onClearNotifications
        self.onNotificationUpdateAction = onNotificationUpdateAction
    }

    private var activeTabBinding: Binding<HomeNavTab> {
        externalTabBinding ?? $internalActiveTab
    }

    private var consoleModeBinding: Binding<ConsoleModeState> {
        externalConsoleModeBinding ?? $internalConsoleMode
    }

    private var notificationsPanelBinding: Binding<Bool> {
        externalNotificationsPanelBinding ?? $internalNotificationsPanelOpen
    }

    private var isNotificationsPanelOpen: Bool {
        notificationsPanelBinding.wrappedValue
    }

    private var isConsoleModeActive: Bool {
        consoleModeBinding.wrappedValue.isActive
    }

    private var currentTab: HomeNavTab {
        activeTabBinding.wrappedValue
    }

    private var clampedActiveIndex: Int {
        guard !games.isEmpty else { return 0 }
        return max(0, min(games.count - 1, activeGameIndex))
    }

    private var activeGame: GameLibraryItem? {
        guard games.indices.contains(clampedActiveIndex) else { return nil }
        return games[clampedActiveIndex]
    }

    private var effectiveAllGamesOpen: Bool {
        isAllGamesOpen && !games.isEmpty
    }

    public var body: some View {
        GeometryReader { windowProxy in
            let viewport = SteaMetalViewport(size: windowProxy.size)
            let hasDesktopOverlay = isControllersPanelOpen
                || isNotificationsPanelOpen
                || testerDevice != nil
                || playabilitySheetGame != nil
            let hasModalOverlay = testerDevice != nil || playabilitySheetGame != nil

            ZStack {
                theme.canvasBackground
                    .ignoresSafeArea()

                if !isConsoleModeActive {
                    desktopModeLayer(viewport: viewport)
                        .blur(radius: hasDesktopOverlay ? 18 : 0)
                        .allowsHitTesting(!hasDesktopOverlay)
                        .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: hasDesktopOverlay)
                        .transition(Self.desktopModeTransition)
                } else {
                    ConsoleModeView(
                        games: games,
                        activeGameIndex: $activeGameIndex,
                        state: consoleModeBinding,
                        promptStyle: connectedDevices.first?.effectivePromptStyle ?? controllerPromptStyle,
                        activeDevice: connectedDevices.first,
                        hardware: hardwareSpec,
                        deviceIdentity: deviceIdentity,
                        telemetry: telemetrySnapshot,
                        frametimesMs: frametimesMs,
                        frametimeMetrics: frametimeMetrics,
                        backgroundTasks: backgroundTasks,
                        logStore: logStore ?? SteaMetalLogStore(),
                        updateChecker: updateChecker ?? AutoUpdateChecker(),
                        toastCenter: toastCenter,
                        isGpuGuardEnabled: isGpuGuardEnabled,
                        onPlayGame: { game in onPlayGame?(game) },
                        onCheckGame: { game in onTuneGame?(game) },
                        onOpenControllerTune: {
                            if let dev = connectedDevices.first {
                                onConfigureController?(dev)
                            } else {
                                setConsoleModeActive(false)
                                setControllersPanelOpen(true)
                            }
                        },
                        onActivateSystemRow: { row in
                            if let onActivateConsoleSystemRow {
                                onActivateConsoleSystemRow(row)
                            } else {
                                activateConsoleSystemRowLocally(row)
                            }
                        },
                        onExitConsoleMode: {
                            setConsoleModeActive(false)
                        }
                    )
                    .blur(radius: hasModalOverlay ? 18 : 0)
                    .allowsHitTesting(!hasModalOverlay)
                    .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: hasModalOverlay)
                    .transition(Self.consoleModeTransition)
                    .zIndex(40)
                }

                if isNotificationsPanelOpen && !isConsoleModeActive {
                    // Dismissible frosted scrim behind the floating right Notifications Side Drawer
                    overlayBackdropScrim(isModal: false)
                        .onTapGesture {
                            setNotificationsPanelOpen(false)
                        }
                        .transition(.opacity)
                        .zIndex(50)

                    NotificationsSideDrawerView(
                        drawerWidth: viewport.drawerWidth,
                        updateChecker: updateChecker ?? AutoUpdateChecker(),
                        activities: notificationActivities,
                        onClose: {
                            setNotificationsPanelOpen(false)
                        },
                        onClearActivities: {
                            onClearNotifications?()
                        },
                        onUpdateAction: {
                            if let onNotificationUpdateAction {
                                onNotificationUpdateAction()
                            } else if let onActivateConsoleSystemRow {
                                onActivateConsoleSystemRow(.updates)
                            } else {
                                onCheckUpdatesNow?()
                            }
                        }
                    )
                    .padding(.top, NotificationsDrawerSpec.topInset)
                    .padding(.trailing, 20)
                    .padding(.bottom, NotificationsDrawerSpec.bottomInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(Self.drawerTransition)
                    .zIndex(60)
                }

                if isControllersPanelOpen && !isConsoleModeActive {
                    // Dismissible frosted scrim behind the floating right Controllers Side Drawer
                    overlayBackdropScrim(isModal: false)
                        .onTapGesture {
                            setControllersPanelOpen(false)
                        }
                        .transition(.opacity)
                        .zIndex(50)

                    ControllersSideDrawerView(
                        drawerWidth: viewport.drawerWidth,
                        devices: connectedDevices,
                        onClose: {
                            setControllersPanelOpen(false)
                        },
                        onOpenBluetoothSettings: {
                            if let onOpenBluetoothSettings {
                                onOpenBluetoothSettings()
                            } else {
                                ControllersDrawerSpec.openSystemBluetoothSettings()
                            }
                        },
                        onConfigureDevice: { device in
                            onConfigureController?(device)
                        }
                    )
                    .padding(.top, ControllersDrawerSpec.topInset)
                    .padding(.trailing, 20)
                    .padding(.bottom, ControllersDrawerSpec.bottomInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(Self.drawerTransition)
                    .zIndex(60)
                }

                if let testerDevice {
                    let testerBaseSize = CGSize(width: 960, height: 560)
                    let testerFit = viewport.modalFitScale(baseSize: testerBaseSize)

                    overlayBackdropScrim(isModal: true)
                        .onTapGesture { onCloseControllerTester?() }
                        .transition(.opacity)
                        .zIndex(65)

                    ControllerTesterWindowView(
                        device: testerDevice,
                        diagnostics: gamepadDiagnostics,
                        initialTab: initialTesterTab,
                        onClose: { onCloseControllerTester?() },
                        onResetCircularity: { onResetCircularity?() },
                        onTestRumble: { l, r in onTestRumble?(l, r) },
                        onUpdateDeadzone: { dz in onUpdateDeadzone?(dz) },
                        onUpdateResponseCurve: { curve in onUpdateResponseCurve?(curve) },
                        onUpdateVibrationIntensity: { val in onUpdateVibrationIntensity?(val) },
                        onUpdatePromptStyle: { style in onUpdatePromptStyle?(style) },
                        onToggleVibration: { onToggleVibration?() },
                        onResetTuneDefaults: { onResetTuneDefaults?() }
                    )
                    .scaleEffect(testerFit)
                    .frame(
                        width: testerBaseSize.width * testerFit,
                        height: testerBaseSize.height * testerFit
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(70)
                }

                if let playabilitySheetGame, let playabilitySheetReport {
                    let sheetBaseSize = CGSize(
                        width: PlayabilityReportSheetView.windowWidth,
                        height: PlayabilityReportSheetView.windowHeight
                    )
                    let sheetFit = viewport.modalFitScale(baseSize: sheetBaseSize)

                    overlayBackdropScrim(isModal: true)
                        .onTapGesture { onClosePlayabilitySheet?() }
                        .transition(.opacity)
                        .zIndex(65)

                    PlayabilityReportSheetView(
                        game: playabilitySheetGame,
                        hardware: hardwareSpec,
                        report: playabilitySheetReport,
                        recordedBenchmark: playabilitySheetBenchmark,
                        initialTab: initialPlayabilityTab,
                        onClose: { onClosePlayabilitySheet?() },
                        onProceedInstallOrPlay: {
                            onClosePlayabilitySheet?()
                            onPlayGame?(playabilitySheetGame)
                        }
                    )
                    .scaleEffect(sheetFit)
                    .frame(
                        width: sheetBaseSize.width * sheetFit,
                        height: sheetBaseSize.height * sheetFit
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(70)
                }

                if showControllerNavHint && !isConsoleModeActive {
                    VStack {
                        Spacer()
                        HStack {
                            ControllerNavHintBar(
                                style: controllerPromptStyle,
                                isDrawerOrModalOpen: hasDesktopOverlay
                            )
                            Spacer()
                        }
                        .padding(.leading, max(28, min(44, viewport.horizontalPadding)))
                        .padding(.bottom, 22)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(75)
                }

                if let toastCenter, !isConsoleModeActive {
                    PopupToastOverlay(center: toastCenter)
                        .zIndex(80)
                }
            }
            .environment(\.steametalViewport, viewport)
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: isControllersPanelOpen)
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: isNotificationsPanelOpen)
            .animation(isSnapshot ? nil : .spring(response: 0.42, dampingFraction: 0.86), value: isConsoleModeActive)
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in
            // Silent global shortcut Shift+Cmd+C toggles Console Mode seamlessly
            if press.characters.lowercased() == "c"
                && press.modifiers.contains(.command)
                && press.modifiers.contains(.shift) {
                setConsoleModeActive(!isConsoleModeActive)
                return .handled
            }

            if isConsoleModeActive {
                return handleConsoleKeyPress(press)
            }

            if press.key == .escape {
                if playabilitySheetGame != nil {
                    onClosePlayabilitySheet?()
                    return .handled
                }
                if testerDevice != nil {
                    onCloseControllerTester?()
                    return .handled
                }
                if isNotificationsPanelOpen {
                    setNotificationsPanelOpen(false)
                    return .handled
                }
                if isControllersPanelOpen {
                    setControllersPanelOpen(false)
                    return .handled
                }
                if effectiveAllGamesOpen {
                    setAllGamesOpen(false)
                    return .handled
                }
                return .ignored
            }

            if press.characters.lowercased() == "n" && press.modifiers.isEmpty && !effectiveAllGamesOpen {
                toggleNotificationsPanel()
                return .handled
            }

            if press.characters.lowercased() == "c" && press.modifiers.isEmpty && !effectiveAllGamesOpen {
                toggleControllersPanel()
                return .handled
            }

            guard !effectiveAllGamesOpen, !games.isEmpty else { return .ignored }

            if press.key == .leftArrow {
                stepGame(-1)
                return .handled
            }
            if press.key == .rightArrow {
                stepGame(1)
                return .handled
            }
            if press.characters == "/" && press.modifiers.isEmpty {
                setAllGamesOpen(true)
                return .handled
            }
            if press.characters.lowercased() == "i" && press.modifiers.isEmpty {
                if let game = activeGame {
                    onTuneGame?(game)
                }
                return .handled
            }
            return .ignored
        }
    }

    // MARK: - Full-Viewport Dismissible Scrim (Pairs with .blur(radius: 18) on Underlying Stage)

    private func overlayBackdropScrim(isModal: Bool) -> some View {
        let tintFill: Color = isModal
            ? Color.black.opacity(theme.isDark ? 0.56 : 0.24)
            : ControllersDrawerSpec.scrimFill(isDark: theme.isDark)

        return tintFill
            .ignoresSafeArea()
            .contentShape(Rectangle())
    }

    // MARK: - Desktop Mode Shell & Console Mode Key Routing

    private func desktopModeLayer(viewport: SteaMetalViewport) -> some View {
        let headerEdgePadding = max(28, min(44, viewport.horizontalPadding))
        let topScale = min(viewport.scale, 1.08)

        return VStack(spacing: 0) {
            // Element 03 (LOCKED): Open Editorial Top Header Bar pinned cleanly to full window edges
            HomeHeaderView(
                activeTab: activeTabBinding,
                isAllGamesOpen: effectiveAllGamesOpen,
                isNotificationsPanelOpen: isNotificationsPanelOpen,
                hasNotificationBadge: hasNotificationBadge,
                isUpdateReadyBadge: isUpdateReadyBadge,
                isControllersPanelOpen: isControllersPanelOpen,
                gameCount: currentTab == .library ? games.count : 0,
                isControllerConnected: !connectedDevices.isEmpty,
                controllerPromptStyle: connectedDevices.first?.effectivePromptStyle ?? controllerPromptStyle,
                onEnterConsoleMode: { setConsoleModeActive(true) },
                onSelectLibraryCarousel: { setAllGamesOpen(false) },
                onToggleNotifications: { toggleNotificationsPanel() },
                onToggleControllers: { toggleControllersPanel() },
                onOpenAllGames: { setAllGamesOpen(true) }
            )
            .frame(maxWidth: .infinity)
            .padding(.horizontal, headerEdgePadding)
            .padding(.top, (30.0 * topScale).rounded())

            // Main Viewport Stage: Library Carousel / All Games / Performance & Logs / System
            ZStack {
                switch currentTab {
                case .library:
                    if !effectiveAllGamesOpen {
                        carouselStage(viewport: viewport)
                            .transition(.opacity)
                    } else {
                        AllGamesLibraryView(
                            games: games,
                            activeGameIndex: clampedActiveIndex,
                            filter: $libraryFilter,
                            searchQuery: $librarySearchQuery,
                            onBack: { setAllGamesOpen(false) },
                            onPickGame: { pickedIndex in
                                pickGameFromLibrary(pickedIndex)
                            }
                        )
                        .frame(maxWidth: viewport.contentMaxWidth)
                        .padding(.horizontal, viewport.horizontalPadding)
                        .padding(.top, (20.0 * topScale).rounded())
                        .transition(.opacity)
                    }

                case .performance:
                    PerformanceStageView(
                        hardware: hardwareSpec,
                        telemetry: telemetrySnapshot,
                        frametimesMs: frametimesMs,
                        frametimeMetrics: frametimeMetrics,
                        backgroundTasks: backgroundTasks,
                        logStore: logStore ?? SteaMetalLogStore(),
                        activeGame: games.indices.contains(clampedActiveIndex) ? games[clampedActiveIndex] : nil,
                        initialSubTab: initialPerformanceSubTab
                    )
                    .frame(maxWidth: viewport.contentMaxWidth)
                    .padding(.horizontal, viewport.horizontalPadding)
                    .padding(.top, (16.0 * topScale).rounded())
                    .transition(.opacity)

                case .system:
                    SystemStageView(
                        hardware: hardwareSpec,
                        deviceIdentity: deviceIdentity,
                        updateChecker: updateChecker ?? AutoUpdateChecker(),
                        updateStageOverride: consoleModeBinding.wrappedValue.systemUpdateStage,
                        appearance: theme.appearance,
                        isGpuGuardEnabled: isGpuGuardEnabled,
                        graphicsEngine: consoleModeBinding.wrappedValue.graphicsEngine,
                        shaderCacheLabel: consoleModeBinding.wrappedValue.displayShaderCacheLabel,
                        signedInAccountName: signedInAccountName,
                        onResyncLibrary: { onSyncLibrary?() },
                        onSignOutOrSignIn: { onSignOutOrSignIn?() },
                        onCheckUpdatesNow: {
                            if let onActivateConsoleSystemRow {
                                onActivateConsoleSystemRow(.updates)
                            } else {
                                onCheckUpdatesNow?()
                            }
                        },
                        onToggleAutoUpdate: { onToggleAutoUpdate?() },
                        onToggleGpuGuard: { onToggleGpuGuard?() },
                        onCycleGraphicsEngine: {
                            if let onActivateConsoleSystemRow {
                                onActivateConsoleSystemRow(.graphicsEngine)
                            } else {
                                activateConsoleSystemRowLocally(.graphicsEngine)
                            }
                        },
                        onClearShaderCache: {
                            if let onActivateConsoleSystemRow {
                                onActivateConsoleSystemRow(.shaderCache)
                            } else {
                                activateConsoleSystemRowLocally(.shaderCache)
                            }
                        },
                        onToggleAppearance: { onToggleAppearance?() }
                    )
                    .frame(maxWidth: viewport.contentMaxWidth)
                    .padding(.horizontal, viewport.horizontalPadding)
                    .padding(.top, (14.0 * topScale).rounded())
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: effectiveAllGamesOpen)
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: currentTab)
        }
    }

    private func setConsoleModeActive(_ active: Bool) {
        let apply = {
            var next = consoleModeBinding.wrappedValue
            next.isActive = active
            if !active {
                next.isMenuOpen = false
                next.toastMessage = nil
            } else {
                isControllersPanelOpen = false
                notificationsPanelBinding.wrappedValue = false
                isAllGamesOpen = false
            }
            consoleModeBinding.wrappedValue = next
            ConsoleWindowManager.shared.syncConsoleModeFullScreen(isActive: active)
        }
        if isSnapshot {
            apply()
        } else {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                apply()
            }
        }
    }

    private func activateConsoleSystemRowLocally(_ row: ConsoleSystemRow) {
        var cur = consoleModeBinding.wrappedValue
        cur.systemFocusIndex = row.rawValue
        switch row {
        case .updates:
            onCheckUpdatesNow?()
        case .gpuGuard:
            onToggleGpuGuard?()
        case .graphicsEngine:
            cur.cycleGraphicsEngine(delta: 1)
        case .shaderCache:
            cur.toggleShaderCacheCleared()
        }
        consoleModeBinding.wrappedValue = cur
    }

    private func handleConsoleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        var cur = consoleModeBinding.wrappedValue
        if press.key == .escape {
            if cur.isMenuOpen {
                cur.isMenuOpen = false
                consoleModeBinding.wrappedValue = cur
            } else if cur.activeTab == .performance && cur.performanceSubTab != .live {
                cur.performanceSubTab = .live
                consoleModeBinding.wrappedValue = cur
            } else if cur.activeTab != .library {
                cur.activeTab = .library
                consoleModeBinding.wrappedValue = cur
            } else {
                setConsoleModeActive(false)
            }
            return .handled
        }
        if cur.isMenuOpen {
            if press.key == .upArrow {
                cur.moveMenuFocus(delta: -1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .downArrow {
                cur.moveMenuFocus(delta: 1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .leftArrow {
                cur.stepFocusedMenuSetting(delta: -1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .rightArrow {
                cur.stepFocusedMenuSetting(delta: 1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .return {
                let outcome = cur.activateFocusedMenuRow()
                consoleModeBinding.wrappedValue = cur
                if outcome == .openControllerTune {
                    if let dev = connectedDevices.first {
                        onConfigureController?(dev)
                    } else {
                        setConsoleModeActive(false)
                        setControllersPanelOpen(true)
                    }
                }
                return .handled
            }
            return .ignored
        }

        if press.characters == "[" && press.modifiers.isEmpty {
            cur.switchTab(delta: -1)
            consoleModeBinding.wrappedValue = cur
            return .handled
        }
        if press.characters == "]" && press.modifiers.isEmpty {
            cur.switchTab(delta: 1)
            consoleModeBinding.wrappedValue = cur
            return .handled
        }

        if cur.activeTab == .performance {
            if press.key == .leftArrow {
                cur.stepPerformanceSubTab(delta: -1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .rightArrow {
                cur.stepPerformanceSubTab(delta: 1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
        } else if cur.activeTab == .system {
            if press.key == .upArrow {
                cur.moveSystemFocus(delta: -1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .downArrow {
                cur.moveSystemFocus(delta: 1)
                consoleModeBinding.wrappedValue = cur
                return .handled
            }
            if press.key == .leftArrow || press.key == .rightArrow {
                let delta = press.key == .rightArrow ? 1 : -1
                if cur.focusedSystemRow == .gpuGuard {
                    if let onActivateConsoleSystemRow {
                        onActivateConsoleSystemRow(.gpuGuard)
                    } else {
                        onToggleGpuGuard?()
                    }
                    return .handled
                }
                if cur.focusedSystemRow == .graphicsEngine {
                    cur.cycleGraphicsEngine(delta: delta)
                    consoleModeBinding.wrappedValue = cur
                    return .handled
                }
            }
            if press.key == .return {
                if let onActivateConsoleSystemRow {
                    onActivateConsoleSystemRow(cur.focusedSystemRow)
                } else {
                    activateConsoleSystemRowLocally(cur.focusedSystemRow)
                }
                return .handled
            }
        }

        if press.key == .leftArrow && cur.activeTab == .library {
            let count = min(games.count, ConsoleModeSpec.shelfVisibleCount)
            guard count > 0 else { return .handled }
            cur.heroDirection = -1
            consoleModeBinding.wrappedValue = cur
            activeGameIndex = (clampedActiveIndex - 1 + count) % count
            return .handled
        }
        if press.key == .rightArrow && cur.activeTab == .library {
            let count = min(games.count, ConsoleModeSpec.shelfVisibleCount)
            guard count > 0 else { return .handled }
            cur.heroDirection = 1
            consoleModeBinding.wrappedValue = cur
            activeGameIndex = (clampedActiveIndex + 1) % count
            return .handled
        }
        if press.key == .return && cur.activeTab == .library {
            if let game = activeGame {
                onPlayGame?(game)
            }
            return .handled
        }
        if press.characters.lowercased() == "i" && press.modifiers.isEmpty && cur.activeTab == .library {
            if let game = activeGame {
                onTuneGame?(game)
            }
            return .handled
        }
        if press.characters.lowercased() == "m" && press.modifiers.isEmpty {
            cur.isMenuOpen = true
            consoleModeBinding.wrappedValue = cur
            return .handled
        }
        return .ignored
    }

    // MARK: - View A: Locked Center Stage Carousel + Symmetric Hero Bar + Adaptive Bottom Hairline

    private func carouselStage(viewport: SteaMetalViewport) -> some View {
        let stepState = CarouselLayoutEngine.stepButtonState(
            activeIndex: clampedActiveIndex,
            count: games.count
        )

        return VStack(spacing: 0) {
            Spacer(minLength: 8)

            if let game = activeGame {
                VStack(spacing: 0) {
                    // Element 01 (LOCKED): Center Stage + Soft Focus + Deep Cast Carousel
                    CenterStageCarouselView(
                        games: games,
                        activeIndex: $activeGameIndex,
                        referenceWindowWidth: viewport.size.width,
                        referenceViewportSize: viewport.size,
                        boundaryBounceOffset: stageBounceOffset,
                        onSelectActiveCard: { selected in
                            onPlayGame?(selected)
                        }
                    )
                    .padding(.horizontal, viewport.horizontalPadding)

                    // Element 02 (LOCKED): Dead-Center Primary CTA Hero Bar
                    MinimalSymmetricHeroBarView(
                        game: game,
                        activeIndex: clampedActiveIndex,
                        gameCount: games.count,
                        isInfoExpanded: $isInfoExpanded,
                        onStepPrevious: { stepGame(-1) },
                        onStepNext: { stepGame(1) },
                        onPlay: { onPlayGame?(game) },
                        onTune: { onTuneGame?(game) }
                    )
                    .padding(.top, -8)
                }
            } else {
                // Locked 0-Games Empty Library State: Crosshair + Satin Ribbon + Orbit Ring
                EmptyLibraryView(
                    isSyncing: isLibrarySyncing,
                    onBrowseSteam: { onBrowseSteam?() },
                    onSyncLibrary: { onSyncLibrary?() }
                )
            }

            Spacer(minLength: 10)

            // Locked Bottom Bar: ONLY centered hairline progress segments (hidden cleanly for 0 and 1 games)
            bottomHairlineIndex(visible: stepState.showProgressSegments)
                .padding(.bottom, (26.0 * SteaMetalViewport.clamp(viewport.scale, 0.85, 1.12)).rounded())
        }
    }

    private func bottomHairlineIndex(visible: Bool) -> some View {
        HStack(spacing: 6) {
            if visible {
                ForEach(Array(games.enumerated()), id: \.element.id) { idx, game in
                    let isSelected = idx == clampedActiveIndex
                    Button {
                        if isSnapshot {
                            activeGameIndex = idx
                        } else {
                            withAnimation(SteaMetalTheme.Motion.carouselGlide) {
                                activeGameIndex = idx
                            }
                        }
                    } label: {
                        Capsule()
                            .fill(isSelected ? theme.primaryInk : theme.segmentInactive)
                            .frame(width: isSelected ? 34 : 14, height: 2.5)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(game.title)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 18, alignment: .center)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .accessibilityHidden(!visible)
        .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: clampedActiveIndex)
        .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: visible)
    }

    // MARK: - Navigation & Bounded Rubber-Band Actions

    private func setAllGamesOpen(_ open: Bool) {
        if open && games.isEmpty { return }
        if isSnapshot {
            isAllGamesOpen = open
        } else {
            withAnimation(SteaMetalTheme.Motion.glide) {
                isAllGamesOpen = open
            }
        }
    }

    private func toggleControllersPanel() {
        setControllersPanelOpen(!isControllersPanelOpen)
    }

    private func setControllersPanelOpen(_ open: Bool) {
        if isSnapshot {
            isControllersPanelOpen = open
            if open { notificationsPanelBinding.wrappedValue = false }
        } else {
            withAnimation(SteaMetalTheme.Motion.glide) {
                isControllersPanelOpen = open
                if open { notificationsPanelBinding.wrappedValue = false }
            }
        }
    }

    private func toggleNotificationsPanel() {
        if let onToggleNotifications {
            onToggleNotifications()
        } else {
            setNotificationsPanelOpen(!isNotificationsPanelOpen)
        }
    }

    private func setNotificationsPanelOpen(_ open: Bool) {
        if isSnapshot {
            notificationsPanelBinding.wrappedValue = open
            if open { isControllersPanelOpen = false }
        } else {
            withAnimation(SteaMetalTheme.Motion.glide) {
                notificationsPanelBinding.wrappedValue = open
                if open { isControllersPanelOpen = false }
            }
        }
    }

    private func pickGameFromLibrary(_ index: Int) {
        guard games.indices.contains(index) else { return }
        if isSnapshot {
            activeGameIndex = index
            isAllGamesOpen = false
        } else {
            withAnimation(SteaMetalTheme.Motion.glide) {
                activeGameIndex = index
                isAllGamesOpen = false
            }
        }
    }

    private func stepGame(_ delta: Int) {
        guard !games.isEmpty else { return }
        let outcome = CarouselLayoutEngine.resolveStep(
            current: clampedActiveIndex,
            delta: delta,
            count: games.count
        )
        if outcome.hitBoundary {
            triggerStageBounce(outcome.bounceOffsetX)
            return
        }
        if outcome.nextIndex != activeGameIndex {
            withAnimation(SteaMetalTheme.Motion.carouselGlide) {
                activeGameIndex = outcome.nextIndex
            }
        }
    }

    private func triggerStageBounce(_ offsetX: CGFloat) {
        guard !isSnapshot else { return }
        stageBounceResetTask?.cancel()
        withAnimation(SteaMetalTheme.Motion.carouselGlide) {
            stageBounceOffset = offsetX
        }
        stageBounceResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            withAnimation(SteaMetalTheme.Motion.carouselGlide) {
                stageBounceOffset = 0
            }
        }
    }

    private static var desktopModeTransition: AnyTransition {
        .opacity.combined(with: .scale(scale: 0.96))
    }

    private static var consoleModeTransition: AnyTransition {
        .opacity.combined(with: .scale(scale: 1.03))
    }

    private static var drawerTransition: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: DrawerSlideTransitionModifier(offsetX: 28, scale: 0.985, opacity: 0),
                identity: DrawerSlideTransitionModifier(offsetX: 0, scale: 1, opacity: 1)
            ),
            removal: .modifier(
                active: DrawerSlideTransitionModifier(offsetX: 28, scale: 0.985, opacity: 0),
                identity: DrawerSlideTransitionModifier(offsetX: 0, scale: 1, opacity: 1)
            )
        )
    }
}

private struct DrawerSlideTransitionModifier: ViewModifier {
    let offsetX: CGFloat
    let scale: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .offset(x: offsetX)
            .opacity(opacity)
    }
}
