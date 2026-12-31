import SwiftUI
import AppKit

// MARK: - Zero-Click Keyboard Command Mapping

/// Pure, testable keyboard command mapping for Desktop and Console Mode navigation.
public enum HomeKeyAction: Sendable, Equatable {
    case leftArrow
    case rightArrow
    case upArrow
    case downArrow
    case returnKey
    case escape
    case toggleConsoleMode
    case previousConsoleTab
    case nextConsoleTab
    case previousFilter
    case nextFilter
    case openAllGames
    case openCheck
    case openConsoleMenu
    case toggleControllers
    case toggleNotifications
    case flipPreset
    case resetPreset

    /// Translates a macOS `NSEvent` key press into a SteaMetal navigation action.
    /// Ignores `.function`, `.numericPad`, and `.capsLock` flags so hardware arrow keys
    /// and numpad Enter work reliably with zero prior cursor clicks.
    public static func from(
        keyCode: UInt16,
        characters: String? = nil,
        charactersIgnoringModifiers: String?,
        modifierFlags: NSEvent.ModifierFlags,
        isEditingText: Bool
    ) -> HomeKeyAction? {
        let significant = modifierFlags.intersection([.command, .control, .option, .shift])
        let lowerUnmodified = charactersIgnoringModifiers?.lowercased() ?? ""

        // Preserve typing and cursor movement inside text fields (All Games Search, etc.); allow Escape only.
        if isEditingText {
            if keyCode == 53 && significant.isEmpty {
                return .escape
            }
            return nil
        }

        // Global shortcut: Shift+Cmd+C toggles Console Mode seamlessly.
        if significant == [.command, .shift] && (lowerUnmodified == "c" || keyCode == 8) {
            return .toggleConsoleMode
        }

        // Never hijack standard macOS Command, Control, or Option shortcuts (Cmd+Q, Cmd+W, Cmd+C, etc.).
        if !significant.intersection([.command, .control, .option]).isEmpty {
            return nil
        }

        // Support literal `<` and `>` keys (Shift+, / Shift+.) in addition to arrow keys.
        if let chars = characters, significant == [.shift] || significant.isEmpty {
            if chars == "<" { return .leftArrow }
            if chars == ">" { return .rightArrow }
        }

        guard significant.isEmpty else {
            return nil
        }

        switch keyCode {
        case 53: return .escape
        case 123: return .leftArrow
        case 124: return .rightArrow
        case 125: return .downArrow
        case 126: return .upArrow
        case 36, 76: return .returnKey
        default: break
        }

        switch lowerUnmodified {
        case "[": return .previousConsoleTab
        case "]": return .nextConsoleTab
        case "q": return .previousFilter
        case "e": return .nextFilter
        case "/": return .openAllGames
        case "i", "x": return .openCheck
        case "m": return .openConsoleMenu
        case "c": return .toggleControllers
        case "n": return .toggleNotifications
        case "f": return .flipPreset
        case "r": return .resetPreset
        default: return nil
        }
    }
}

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
    public let installingGameID: String?
    public let installingGameProgress: Double
    public let activeInstall: ActiveInstallSnapshot?
    public let showInstallCompletionBanner: Bool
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
    public let playabilitySheetControl: PlayabilitySheetControlState?
    public let initialPlayabilityTab: PlayabilitySheetTab
    public let initialPerformanceSubTab: PerformanceSubTab
    public let isGpuGuardEnabled: Bool
    public let appearancePreference: SteaMetalAppearancePreference?
    public let signedInAccountName: String?
    public let showControllerNavHint: Bool
    public let controllerPromptStyle: ControllerPromptStyle
    public var onPlayGame: ((GameLibraryItem) -> Void)?
    public var onTuneGame: ((GameLibraryItem) -> Void)?
    public var onTogglePauseInstall: (() -> Void)?
    public var onCancelInstall: (() -> Void)?
    public var onPlayCompletedInstall: (() -> Void)?
    public var onDismissInstallCompletionBanner: (() -> Void)?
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
    public var externalTesterTabBinding: Binding<ControllerTesterSubTab>?
    public var focusedTuneRow: ControllerTuneFocusRow?
    public var onTesterCommand: ((ControllerNavCommand) -> Void)?
    public var onClosePlayabilitySheet: (() -> Void)?
    public var onPlayabilitySheetCommand: ((ControllerNavCommand) -> Void)?
    public var onCheckUpdatesNow: (() -> Void)?
    public var onToggleAutoUpdate: (() -> Void)?
    public var onToggleGpuGuard: (() -> Void)?
    public var onSelectGraphicsEngine: ((ConsoleGraphicsEngine) -> Void)?
    public var onToggleAppearance: (() -> Void)?
    public var onSelectAppearancePreference: ((SteaMetalAppearancePreference) -> Void)?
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
    @State private var internalTesterTab: ControllerTesterSubTab = .test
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
        installingGameID: String? = nil,
        installingGameProgress: Double = 0.0,
        activeInstall: ActiveInstallSnapshot? = nil,
        showInstallCompletionBanner: Bool = false,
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
        playabilitySheetControl: PlayabilitySheetControlState? = nil,
        initialPlayabilityTab: PlayabilitySheetTab = .expected,
        initialPerformanceSubTab: PerformanceSubTab = .live,
        isGpuGuardEnabled: Bool = true,
        appearancePreference: SteaMetalAppearancePreference? = nil,
        signedInAccountName: String? = nil,
        showControllerNavHint: Bool = false,
        controllerPromptStyle: ControllerPromptStyle = .xbox,
        onPlayGame: ((GameLibraryItem) -> Void)? = nil,
        onTuneGame: ((GameLibraryItem) -> Void)? = nil,
        onTogglePauseInstall: (() -> Void)? = nil,
        onCancelInstall: (() -> Void)? = nil,
        onPlayCompletedInstall: (() -> Void)? = nil,
        onDismissInstallCompletionBanner: (() -> Void)? = nil,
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
        testerTabBinding: Binding<ControllerTesterSubTab>? = nil,
        focusedTuneRow: ControllerTuneFocusRow? = nil,
        onTesterCommand: ((ControllerNavCommand) -> Void)? = nil,
        onClosePlayabilitySheet: (() -> Void)? = nil,
        onPlayabilitySheetCommand: ((ControllerNavCommand) -> Void)? = nil,
        onCheckUpdatesNow: (() -> Void)? = nil,
        onToggleAutoUpdate: (() -> Void)? = nil,
        onToggleGpuGuard: (() -> Void)? = nil,
        onSelectGraphicsEngine: ((ConsoleGraphicsEngine) -> Void)? = nil,
        onToggleAppearance: (() -> Void)? = nil,
        onSelectAppearancePreference: ((SteaMetalAppearancePreference) -> Void)? = nil,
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
        self.installingGameID = installingGameID
        self.installingGameProgress = installingGameProgress
        self.activeInstall = activeInstall
        self.showInstallCompletionBanner = showInstallCompletionBanner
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
        self.playabilitySheetControl = playabilitySheetControl
        self.initialPlayabilityTab = initialPlayabilityTab
        self.initialPerformanceSubTab = initialPerformanceSubTab
        self.isGpuGuardEnabled = isGpuGuardEnabled
        self.appearancePreference = appearancePreference
        self.signedInAccountName = signedInAccountName
        self.showControllerNavHint = showControllerNavHint
        self.controllerPromptStyle = controllerPromptStyle
        self.onPlayGame = onPlayGame
        self.onTuneGame = onTuneGame
        self.onTogglePauseInstall = onTogglePauseInstall
        self.onCancelInstall = onCancelInstall
        self.onPlayCompletedInstall = onPlayCompletedInstall
        self.onDismissInstallCompletionBanner = onDismissInstallCompletionBanner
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
        self.externalTesterTabBinding = testerTabBinding
        self.focusedTuneRow = focusedTuneRow
        self.onTesterCommand = onTesterCommand
        self.onClosePlayabilitySheet = onClosePlayabilitySheet
        self.onPlayabilitySheetCommand = onPlayabilitySheetCommand
        self.onCheckUpdatesNow = onCheckUpdatesNow
        self.onToggleAutoUpdate = onToggleAutoUpdate
        self.onToggleGpuGuard = onToggleGpuGuard
        self.onSelectGraphicsEngine = onSelectGraphicsEngine
        self.onToggleAppearance = onToggleAppearance
        self.onSelectAppearancePreference = onSelectAppearancePreference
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

    private var resolvedActiveInstall: ActiveInstallSnapshot? {
        if let activeInstall { return activeInstall }
        if let id = installingGameID, let match = games.first(where: { $0.id == id }) {
            return ActiveInstallSnapshot(
                game: match,
                progress: installingGameProgress,
                isPaused: false,
                isCompleted: false
            )
        }
        return nil
    }

    private var bellInstallProgress: Double? {
        guard let inst = resolvedActiveInstall, !inst.isCompleted else { return nil }
        return inst.progress
    }

    private var effectiveAllGamesOpen: Bool {
        isAllGamesOpen && !games.isEmpty
    }

    private var testerTabBindingResolved: Binding<ControllerTesterSubTab> {
        externalTesterTabBinding ?? $internalTesterTab
    }

    public var body: some View {
        GeometryReader { windowProxy in
            let viewport = SteaMetalViewport(size: windowProxy.size)
            let isAnyDrawerOpen = isControllersPanelOpen || isNotificationsPanelOpen
            let isDesktopDrawerOpen = isAnyDrawerOpen && !isConsoleModeActive
            let hasModalOverlay = testerDevice != nil || playabilitySheetGame != nil
            let hasConsoleOverlay = hasModalOverlay || isAnyDrawerOpen
            let hasDesktopOverlay = isDesktopDrawerOpen || hasModalOverlay
            let isDrawerOnlyOverlay = isDesktopDrawerOpen && !hasModalOverlay
            let headerEdgePadding = max(28, min(44, viewport.horizontalPadding))
            let topScale = min(viewport.scale, 1.08)
            let consoleInputMode: ConsolePromptInputMode = connectedDevices.first != nil
                ? .gamepad(connectedDevices.first?.effectivePromptStyle ?? controllerPromptStyle)
                : .keyboard

            ZStack {
                theme.canvasBackground
                    .ignoresSafeArea()

                if !isConsoleModeActive {
                    desktopModeLayer(
                        viewport: viewport,
                        hideRightHeaderActions: isDrawerOnlyOverlay
                    )
                    .environment(\.steametalAnimationsSuspended, hasDesktopOverlay)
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
                        signedInAccountName: signedInAccountName,
                        isLibrarySyncing: isLibrarySyncing,
                        activeInstall: resolvedActiveInstall,
                        showInstallCompletionBanner: showInstallCompletionBanner,
                        onPlayGame: { game in onPlayGame?(game) },
                        onCheckGame: { game in onTuneGame?(game) },
                        onTogglePauseInstall: { onTogglePauseInstall?() },
                        onCancelInstall: { onCancelInstall?() },
                        onPlayCompletedInstall: {
                            if let onPlayCompletedInstall {
                                onPlayCompletedInstall()
                            } else if let doneGame = resolvedActiveInstall?.game {
                                onPlayGame?(doneGame)
                            }
                        },
                        onDismissInstallCompletionBanner: { onDismissInstallCompletionBanner?() },
                        onOpenControllerTune: {
                            if let dev = connectedDevices.first {
                                onConfigureController?(dev)
                            } else {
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
                        onSelectGraphicsEngine: { engine in
                            if let onSelectGraphicsEngine {
                                onSelectGraphicsEngine(engine)
                            } else {
                                consoleModeBinding.wrappedValue.graphicsEngine = engine
                            }
                        },
                        onSyncLibrary: {
                            onSyncLibrary?()
                        },
                        onExitConsoleMode: {
                            setConsoleModeActive(false)
                        }
                    )
                    .environment(\.steametalAnimationsSuspended, hasConsoleOverlay)
                    .blur(radius: hasConsoleOverlay ? 18 : 0)
                    .allowsHitTesting(!hasConsoleOverlay)
                    .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: hasConsoleOverlay)
                    .transition(Self.consoleModeTransition)
                    .zIndex(40)
                }

                if !isConsoleModeActive,
                   showInstallCompletionBanner,
                   !hasDesktopOverlay,
                   let completed = resolvedActiveInstall,
                   completed.isCompleted {
                    InstallCompletionBannerView(
                        game: completed.game,
                        forceDark: false,
                        onPlay: {
                            if let onPlayCompletedInstall {
                                onPlayCompletedInstall()
                            } else {
                                onPlayGame?(completed.game)
                            }
                        },
                        onDismiss: {
                            onDismissInstallCompletionBanner?()
                        }
                    )
                    .padding(.top, NotificationsDrawerSpec.topInset)
                    .padding(.trailing, headerEdgePadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .zIndex(48)
                }

                if isNotificationsPanelOpen {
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
                        activeInstall: resolvedActiveInstall,
                        consolePromptInputMode: isConsoleModeActive ? consoleInputMode : nil,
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
                        },
                        onTogglePauseInstall: {
                            onTogglePauseInstall?()
                        },
                        onCancelInstall: {
                            onCancelInstall?()
                        },
                        onPlayInstalledGame: {
                            setNotificationsPanelOpen(false)
                            if let onPlayCompletedInstall {
                                onPlayCompletedInstall()
                            } else if let doneGame = resolvedActiveInstall?.game {
                                onPlayGame?(doneGame)
                            }
                        }
                    )
                    .environment(\.steametalTheme, isConsoleModeActive ? SteaMetalTheme(appearance: .dark) : theme)
                    .padding(.top, NotificationsDrawerSpec.topInset)
                    .padding(.trailing, 20)
                    .padding(.bottom, NotificationsDrawerSpec.bottomInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(Self.drawerTransition)
                    .zIndex(60)
                }

                if isControllersPanelOpen {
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
                        consolePromptInputMode: isConsoleModeActive ? consoleInputMode : nil,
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
                    .environment(\.steametalTheme, isConsoleModeActive ? SteaMetalTheme(appearance: .dark) : theme)
                    .padding(.top, ControllersDrawerSpec.topInset)
                    .padding(.trailing, 20)
                    .padding(.bottom, ControllersDrawerSpec.bottomInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(Self.drawerTransition)
                    .zIndex(60)
                }

                if isDrawerOnlyOverlay {
                    // Keep top-right header controls crisp and interactive directly above the drawer scrim
                    HomeHeaderRightActionsView(
                        isAllGamesOpen: effectiveAllGamesOpen,
                        isNotificationsPanelOpen: isNotificationsPanelOpen,
                        hasNotificationBadge: hasNotificationBadge,
                        isUpdateReadyBadge: isUpdateReadyBadge,
                        activeInstallProgress: bellInstallProgress,
                        isControllersPanelOpen: isControllersPanelOpen,
                        gameCount: currentTab == .library ? games.count : 0,
                        isControllerConnected: !connectedDevices.isEmpty,
                        controllerPromptStyle: connectedDevices.first?.effectivePromptStyle ?? controllerPromptStyle,
                        onEnterConsoleMode: {
                            setNotificationsPanelOpen(false)
                            setControllersPanelOpen(false)
                            setConsoleModeActive(true)
                        },
                        onToggleNotifications: { toggleNotificationsPanel() },
                        onToggleControllers: { toggleControllersPanel() },
                        onOpenAllGames: {
                            setNotificationsPanelOpen(false)
                            setControllersPanelOpen(false)
                            setAllGamesOpen(true)
                        }
                    )
                    .frame(height: 44)
                    .padding(.top, (30.0 * topScale).rounded())
                    .padding(.trailing, headerEdgePadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .zIndex(62)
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
                        selectedTab: testerTabBindingResolved,
                        consolePromptInputMode: isConsoleModeActive ? consoleInputMode : nil,
                        focusedTuneRow: focusedTuneRow,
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
                    .environment(\.steametalTheme, isConsoleModeActive ? SteaMetalTheme(appearance: .dark) : theme)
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
                        controlState: playabilitySheetControl,
                        consolePromptInputMode: isConsoleModeActive ? consoleInputMode : nil,
                        onClose: { onClosePlayabilitySheet?() },
                        onProceedInstallOrPlay: {
                            onClosePlayabilitySheet?()
                            onPlayGame?(playabilitySheetGame)
                        }
                    )
                    .environment(\.steametalTheme, isConsoleModeActive ? SteaMetalTheme(appearance: .dark) : theme)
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
        .background {
            if !isSnapshot {
                HomeKeyMonitorBridgeView { action in
                    handleHomeKeyAction(action)
                }
            }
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

    private func desktopModeLayer(
        viewport: SteaMetalViewport,
        hideRightHeaderActions: Bool = false
    ) -> some View {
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
                activeInstallProgress: bellInstallProgress,
                isControllersPanelOpen: isControllersPanelOpen,
                gameCount: currentTab == .library ? games.count : 0,
                isControllerConnected: !connectedDevices.isEmpty,
                controllerPromptStyle: connectedDevices.first?.effectivePromptStyle ?? controllerPromptStyle,
                hideRightActions: hideRightHeaderActions,
                onEnterConsoleMode: {
                    setNotificationsPanelOpen(false)
                    setControllersPanelOpen(false)
                    setConsoleModeActive(true)
                },
                onSelectLibraryCarousel: { setAllGamesOpen(false) },
                onToggleNotifications: { toggleNotificationsPanel() },
                onToggleControllers: { toggleControllersPanel() },
                onOpenAllGames: {
                    setNotificationsPanelOpen(false)
                    setControllersPanelOpen(false)
                    setAllGamesOpen(true)
                }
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
                        appearancePreference: appearancePreference,
                        isGpuGuardEnabled: isGpuGuardEnabled,
                        graphicsEngine: consoleModeBinding.wrappedValue.graphicsEngine,
                        shaderCacheLabel: consoleModeBinding.wrappedValue.displayShaderCacheLabel,
                        signedInAccountName: signedInAccountName,
                        gameCount: games.count,
                        isLibrarySyncing: isLibrarySyncing,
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
                        onSelectGraphicsEngine: { engine in
                            if let onSelectGraphicsEngine {
                                onSelectGraphicsEngine(engine)
                            } else {
                                var cur = consoleModeBinding.wrappedValue
                                cur.graphicsEngine = engine
                                consoleModeBinding.wrappedValue = cur
                            }
                        },
                        onClearShaderCache: {
                            if let onActivateConsoleSystemRow {
                                onActivateConsoleSystemRow(.shaderCache)
                            } else {
                                activateConsoleSystemRowLocally(.shaderCache)
                            }
                        },
                        onToggleAppearance: { onToggleAppearance?() },
                        onSelectAppearancePreference: onSelectAppearancePreference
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
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            var cur = consoleModeBinding.wrappedValue
            cur.systemFocusIndex = row.rawValue
            switch row {
            case .steamAccount:
                onSyncLibrary?()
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
    }

    private func handleHomeKeyAction(_ action: HomeKeyAction) -> Bool {
        if action == .toggleConsoleMode {
            setConsoleModeActive(!isConsoleModeActive)
            return true
        }

        if isConsoleModeActive {
            ConsoleWindowManager.shared.setCursorHiddenUntilMouseMoves(true)
        }

        // Full keyboard navigation inside PlayabilityReportSheetView (Expected/Benchmark, 3D Cover Flip, Resolution/Quality, Reset, Done)
        if playabilitySheetGame != nil {
            switch action {
            case .escape:
                if let onPlayabilitySheetCommand {
                    onPlayabilitySheetCommand(.back)
                } else {
                    onClosePlayabilitySheet?()
                }
                return true
            case .previousConsoleTab:
                onPlayabilitySheetCommand?(.previousTab)
                return true
            case .nextConsoleTab:
                onPlayabilitySheetCommand?(.nextTab)
                return true
            case .openCheck, .flipPreset:
                onPlayabilitySheetCommand?(.tune)
                return true
            case .upArrow:
                onPlayabilitySheetCommand?(.moveUp)
                return true
            case .downArrow:
                onPlayabilitySheetCommand?(.moveDown)
                return true
            case .leftArrow:
                onPlayabilitySheetCommand?(.moveLeft)
                return true
            case .rightArrow:
                onPlayabilitySheetCommand?(.moveRight)
                return true
            case .resetPreset:
                onPlayabilitySheetCommand?(.controllers)
                return true
            case .returnKey:
                onPlayabilitySheetCommand?(.confirm)
                return true
            default:
                return false
            }
        }

        // Full keyboard navigation inside ControllerTesterWindowView (Test <-> Tune, Tune row controls, Escape)
        if testerDevice != nil {
            switch action {
            case .escape:
                onCloseControllerTester?()
                return true
            case .previousConsoleTab, .nextConsoleTab:
                if let onTesterCommand {
                    onTesterCommand(.testerToggleTab)
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        testerTabBindingResolved.wrappedValue = (testerTabBindingResolved.wrappedValue == .test) ? .tune : .test
                    }
                }
                return true
            case .upArrow:
                onTesterCommand?(.moveUp)
                return true
            case .downArrow:
                onTesterCommand?(.moveDown)
                return true
            case .leftArrow:
                onTesterCommand?(.moveLeft)
                return true
            case .rightArrow:
                onTesterCommand?(.moveRight)
                return true
            case .returnKey:
                onTesterCommand?(.confirm)
                return true
            case .resetPreset:
                onTesterCommand?(.controllers)
                return true
            default:
                return false
            }
        }

        if isConsoleModeActive {
            return handleConsoleKeyAction(action)
        }

        if action == .escape {
            if isNotificationsPanelOpen {
                setNotificationsPanelOpen(false)
                return true
            }
            if isControllersPanelOpen {
                setControllersPanelOpen(false)
                return true
            }
            if effectiveAllGamesOpen {
                setAllGamesOpen(false)
                return true
            }
            return false
        }

        if action == .toggleNotifications && !effectiveAllGamesOpen {
            toggleNotificationsPanel()
            return true
        }

        if action == .toggleControllers && !effectiveAllGamesOpen {
            toggleControllersPanel()
            return true
        }

        if !isNotificationsPanelOpen && !isControllersPanelOpen && !effectiveAllGamesOpen {
            if action == .previousConsoleTab || action == .nextConsoleTab {
                let tabs = HomeNavTab.allCases
                if let idx = tabs.firstIndex(of: currentTab) {
                    let delta = action == .nextConsoleTab ? 1 : -1
                    let next = ((idx + delta) % tabs.count + tabs.count) % tabs.count
                    withAnimation(SteaMetalTheme.Motion.glide) {
                        activeTabBinding.wrappedValue = tabs[next]
                    }
                    return true
                }
            }
        }

        guard !isNotificationsPanelOpen,
              !isControllersPanelOpen,
              !effectiveAllGamesOpen,
              currentTab == .library,
              !games.isEmpty else {
            return false
        }

        switch action {
        case .leftArrow:
            stepGame(-1)
            return true
        case .rightArrow:
            stepGame(1)
            return true
        case .returnKey:
            if let game = activeGame {
                if let inst = resolvedActiveInstall, !inst.isCompleted, inst.game.id == game.id {
                    onTogglePauseInstall?()
                } else {
                    onPlayGame?(game)
                }
            }
            return true
        case .openAllGames:
            setAllGamesOpen(true)
            return true
        case .openCheck:
            if let game = activeGame {
                onTuneGame?(game)
            }
            return true
        default:
            return false
        }
    }

    private func handleConsoleKeyAction(_ action: HomeKeyAction) -> Bool {
        var cur = consoleModeBinding.wrappedValue
        if action == .escape {
            if isNotificationsPanelOpen {
                setNotificationsPanelOpen(false)
            } else if isControllersPanelOpen {
                setControllersPanelOpen(false)
            } else if cur.isMenuOpen {
                cur.isMenuOpen = false
                consoleModeBinding.wrappedValue = cur
            } else if cur.isAllGamesOpen {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    cur.closeAllGames()
                    consoleModeBinding.wrappedValue = cur
                }
            } else if cur.activeTab == .performance && cur.performanceSubTab != .live {
                cur.performanceSubTab = .live
                consoleModeBinding.wrappedValue = cur
            } else if cur.activeTab != .library {
                cur.activeTab = .library
                consoleModeBinding.wrappedValue = cur
            } else {
                setConsoleModeActive(false)
            }
            return true
        }

        if action == .toggleNotifications {
            cur.isMenuOpen = false
            consoleModeBinding.wrappedValue = cur
            toggleNotificationsPanel()
            return true
        }

        if action == .toggleControllers {
            cur.isMenuOpen = false
            consoleModeBinding.wrappedValue = cur
            toggleControllersPanel()
            return true
        }

        if isNotificationsPanelOpen {
            if action == .returnKey {
                if let onNotificationUpdateAction {
                    onNotificationUpdateAction()
                } else {
                    onCheckUpdatesNow?()
                }
                return true
            }
            return false
        }

        if isControllersPanelOpen {
            if action == .returnKey {
                if let dev = connectedDevices.first {
                    onConfigureController?(dev)
                } else if let onOpenBluetoothSettings {
                    onOpenBluetoothSettings()
                } else {
                    ControllersDrawerSpec.openSystemBluetoothSettings()
                }
                return true
            }
            return false
        }

        if cur.isMenuOpen {
            let hasDownloadRow = resolvedActiveInstall != nil
            switch action {
            case .openConsoleMenu:
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    cur.isMenuOpen = false
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .upArrow:
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    cur.moveMenuFocus(delta: -1, includeDownload: hasDownloadRow)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .downArrow:
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    cur.moveMenuFocus(delta: 1, includeDownload: hasDownloadRow)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .leftArrow:
                if cur.focusedRow == .volume {
                    cur.nudgeVolumeContinuous(delta: -0.025)
                    consoleModeBinding.wrappedValue = cur
                } else {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        cur.stepFocusedMenuSetting(delta: -1)
                        consoleModeBinding.wrappedValue = cur
                    }
                }
                return true
            case .rightArrow:
                if cur.focusedRow == .volume {
                    cur.nudgeVolumeContinuous(delta: 0.025)
                    consoleModeBinding.wrappedValue = cur
                } else {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        cur.stepFocusedMenuSetting(delta: 1)
                        consoleModeBinding.wrappedValue = cur
                    }
                }
                return true
            case .openCheck:
                if cur.focusedRow == .download, let inst = resolvedActiveInstall, !inst.isCompleted {
                    onCancelInstall?()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        cur.menuFocusIndex = ConsoleMenuRow.controller.rawValue
                        consoleModeBinding.wrappedValue = cur
                    }
                    return true
                }
                return false
            case .returnKey:
                let outcome = cur.activateFocusedMenuRow()
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    consoleModeBinding.wrappedValue = cur
                }
                if outcome == .toggleDownload, let inst = resolvedActiveInstall {
                    if inst.isCompleted {
                        cur.isMenuOpen = false
                        cur.menuFocusIndex = ConsoleMenuRow.controller.rawValue
                        consoleModeBinding.wrappedValue = cur
                        if let onPlayCompletedInstall {
                            onPlayCompletedInstall()
                        } else {
                            onPlayGame?(inst.game)
                        }
                    } else {
                        onTogglePauseInstall?()
                    }
                } else if outcome == .openControllerTune {
                    if let dev = connectedDevices.first {
                        onConfigureController?(dev)
                    } else {
                        setControllersPanelOpen(true)
                    }
                }
                return true
            default:
                return false
            }
        }

        // Locked 01 Shelf-Down Grid: Full 2D keyboard navigation inside Console Mode All Games
        if cur.activeTab == .library && cur.isAllGamesOpen {
            let filtered = GameLibrarySearchEngine.filter(
                games: games,
                filter: cur.allGamesFilter,
                query: cur.allGamesSearchQuery
            )
            let cols = max(1, cur.allGamesColumns)
            switch action {
            case .openConsoleMenu:
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    cur.isMenuOpen = true
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .openAllGames:
                cur.allGamesSearchRequestID += 1
                consoleModeBinding.wrappedValue = cur
                return true
            case .previousFilter:
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    cur.cycleAllGamesFilter(delta: -1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .nextFilter:
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    cur.cycleAllGamesFilter(delta: 1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .previousConsoleTab:
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    cur.closeAllGames()
                    cur.switchTab(delta: -1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .nextConsoleTab:
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    cur.closeAllGames()
                    cur.switchTab(delta: 1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .leftArrow:
                withAnimation(.easeOut(duration: 0.16)) {
                    _ = cur.moveAllGamesFocus(deltaRow: 0, deltaCol: -1, columns: cols, itemCount: filtered.count)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .rightArrow:
                withAnimation(.easeOut(duration: 0.16)) {
                    _ = cur.moveAllGamesFocus(deltaRow: 0, deltaCol: 1, columns: cols, itemCount: filtered.count)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .upArrow:
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    _ = cur.moveAllGamesFocus(deltaRow: -1, deltaCol: 0, columns: cols, itemCount: filtered.count)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .downArrow:
                withAnimation(.easeOut(duration: 0.16)) {
                    _ = cur.moveAllGamesFocus(deltaRow: 1, deltaCol: 0, columns: cols, itemCount: filtered.count)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            case .returnKey:
                let clamped = filtered.isEmpty ? 0 : max(0, min(filtered.count - 1, cur.allGamesFocusIndex))
                if filtered.indices.contains(clamped) {
                    let chosen = filtered[clamped].index
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                        activeGameIndex = chosen
                        cur.closeAllGames()
                        consoleModeBinding.wrappedValue = cur
                    }
                }
                return true
            default:
                return false
            }
        }

        if action == .openAllGames && !games.isEmpty {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                cur.openAllGames(focusedIndex: clampedActiveIndex)
                consoleModeBinding.wrappedValue = cur
            }
            return true
        }

        if action == .previousConsoleTab {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                cur.switchTab(delta: -1)
                consoleModeBinding.wrappedValue = cur
            }
            return true
        }
        if action == .nextConsoleTab {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                cur.switchTab(delta: 1)
                consoleModeBinding.wrappedValue = cur
            }
            return true
        }
        if action == .openConsoleMenu {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                cur.isMenuOpen = true
                consoleModeBinding.wrappedValue = cur
            }
            return true
        }

        if cur.activeTab == .performance {
            if action == .leftArrow {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    cur.stepPerformanceSubTab(delta: -1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            }
            if action == .rightArrow {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    cur.stepPerformanceSubTab(delta: 1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            }
        } else if cur.activeTab == .system {
            if action == .openCheck {
                onSyncLibrary?()
                return true
            }
            if action == .upArrow {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    cur.moveSystemFocus(delta: -1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            }
            if action == .downArrow {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    cur.moveSystemFocus(delta: 1)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            }
            if action == .leftArrow || action == .rightArrow {
                let delta = action == .rightArrow ? 1 : -1
                if cur.focusedSystemRow == .gpuGuard {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        if let onActivateConsoleSystemRow {
                            onActivateConsoleSystemRow(.gpuGuard)
                        } else {
                            onToggleGpuGuard?()
                        }
                    }
                    return true
                }
                if cur.focusedSystemRow == .graphicsEngine {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        cur.cycleGraphicsEngine(delta: delta)
                        consoleModeBinding.wrappedValue = cur
                    }
                    return true
                }
            }
            if action == .returnKey {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    if let onActivateConsoleSystemRow {
                        onActivateConsoleSystemRow(cur.focusedSystemRow)
                    } else {
                        activateConsoleSystemRowLocally(cur.focusedSystemRow)
                    }
                }
                return true
            }
        }

        if cur.activeTab == .library {
            if action == .downArrow && !games.isEmpty {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                    cur.openAllGames(focusedIndex: clampedActiveIndex)
                    consoleModeBinding.wrappedValue = cur
                }
                return true
            }
            if action == .leftArrow {
                let count = games.count
                guard count > 0 else { return true }
                cur.heroDirection = -1
                consoleModeBinding.wrappedValue = cur
                withAnimation(.easeOut(duration: 0.22)) {
                    activeGameIndex = (clampedActiveIndex - 1 + count) % count
                }
                return true
            }
            if action == .rightArrow {
                let count = games.count
                guard count > 0 else { return true }
                cur.heroDirection = 1
                consoleModeBinding.wrappedValue = cur
                withAnimation(.easeOut(duration: 0.22)) {
                    activeGameIndex = (clampedActiveIndex + 1) % count
                }
                return true
            }
            if action == .returnKey {
                if let game = activeGame {
                    if let inst = resolvedActiveInstall, !inst.isCompleted, inst.game.id == game.id {
                        onTogglePauseInstall?()
                    } else {
                        onPlayGame?(game)
                    }
                }
                return true
            }
            if action == .openCheck {
                if let game = activeGame {
                    if let inst = resolvedActiveInstall, !inst.isCompleted, inst.game.id == game.id {
                        onCancelInstall?()
                    } else {
                        onTuneGame?(game)
                    }
                }
                return true
            }
        }
        return false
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
                        activeInstall: resolvedActiveInstall,
                        onSelectActiveCard: { selected in
                            if let inst = resolvedActiveInstall, !inst.isCompleted, inst.game.id == selected.id {
                                onTogglePauseInstall?()
                            } else {
                                onPlayGame?(selected)
                            }
                        }
                    )
                    .padding(.horizontal, viewport.horizontalPadding)

                    // Element 02 (LOCKED): Dead-Center Primary CTA Hero Bar
                    MinimalSymmetricHeroBarView(
                        game: game,
                        activeIndex: clampedActiveIndex,
                        gameCount: games.count,
                        installProgress: (resolvedActiveInstall?.game.id == game.id && resolvedActiveInstall?.isCompleted != true)
                            ? resolvedActiveInstall?.progress
                            : nil,
                        isInstallPaused: resolvedActiveInstall?.isPaused ?? false,
                        isInfoExpanded: $isInfoExpanded,
                        onStepPrevious: { stepGame(-1) },
                        onStepNext: { stepGame(1) },
                        onPlay: { onPlayGame?(game) },
                        onTune: { onTuneGame?(game) },
                        onTogglePauseInstall: { onTogglePauseInstall?() },
                        onCancelInstall: { onCancelInstall?() }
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

// MARK: - Window-Scoped Zero-Click AppKit Keyboard Monitor Bridge

private struct HomeKeyMonitorBridgeView: NSViewRepresentable {
    let onKeyAction: (HomeKeyAction) -> Bool

    func makeNSView(context: Context) -> KeyDownReceiverView {
        let view = KeyDownReceiverView()
        view.onKeyAction = onKeyAction
        return view
    }

    func updateNSView(_ nsView: KeyDownReceiverView, context: Context) {
        nsView.onKeyAction = onKeyAction
    }

    static func dismantleNSView(_ nsView: KeyDownReceiverView, coordinator: ()) {
        nsView.removeMonitor()
    }
}

private final class KeyDownReceiverView: NSView {
    var onKeyAction: ((HomeKeyAction) -> Bool)?
    private var monitor: Any?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            removeMonitor()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeMonitor()
        guard window != nil, ConsoleWindowManager.shared.isInteractiveDesktopProcess else {
            return
        }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard Thread.isMainThread else { return event }
            let eventWindowNumber = event.windowNumber
            let keyCode = event.keyCode
            let characters = event.characters
            let charactersIgnoringModifiers = event.charactersIgnoringModifiers
            let modifierRawValue = event.modifierFlags.rawValue

            let shouldConsume: Bool = MainActor.assumeIsolated {
                guard let self, let window = self.window, window.windowNumber == eventWindowNumber else {
                    return false
                }
                let isEditingText = (window.firstResponder is NSTextView)
                let modifierFlags = NSEvent.ModifierFlags(rawValue: modifierRawValue)
                guard let action = HomeKeyAction.from(
                    keyCode: keyCode,
                    characters: characters,
                    charactersIgnoringModifiers: charactersIgnoringModifiers,
                    modifierFlags: modifierFlags,
                    isEditingText: isEditingText
                ) else {
                    return false
                }
                return self.onKeyAction?(action) ?? false
            }
            return shouldConsume ? nil : event
        }
    }

    func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
