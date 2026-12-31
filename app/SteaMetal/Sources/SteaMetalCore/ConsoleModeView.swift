import SwiftUI
import AppKit

// MARK: - Locked Console Mode State Machine (`Cinema Shelf` + `Pure Floating` + `Editorial About` + `[M]enu`)

public enum ConsoleFrameLimitOption: String, CaseIterable, Sendable, Equatable, Identifiable {
    case fps60 = "60 FPS"
    case fps120 = "120 FPS"
    case uncapped = "Uncapped"

    public var id: String { rawValue }
}

public enum ConsoleMenuRow: Int, CaseIterable, Sendable, Equatable, Identifiable {
    case download = -1
    case controller = 0
    case performanceHUD = 1
    case frameLimit = 2
    case volume = 3

    public var id: Int { rawValue }

    public static let standardRows: [ConsoleMenuRow] = [.controller, .performanceHUD, .frameLimit, .volume]
    public static let allRowsWithDownload: [ConsoleMenuRow] = [.download, .controller, .performanceHUD, .frameLimit, .volume]
}

public enum ConsoleMenuActivationOutcome: Sendable, Equatable {
    case openControllerTune
    case updatedSetting
    case toggleDownload
}

public enum ConsoleGraphicsEngine: String, CaseIterable, Sendable, Equatable, Identifiable {
    case autoMetal = "Auto (Metal)"
    case d3dMetal4 = "D3DMetal 4"
    case dxmt = "DXMT"

    public var id: String { rawValue }
}

public enum ConsoleSystemRow: Int, CaseIterable, Sendable, Equatable, Identifiable {
    case steamAccount = 0
    case updates = 1
    case gpuGuard = 2
    case graphicsEngine = 3
    case shaderCache = 4

    public var id: Int { rawValue }
}

public enum ConsoleSystemValueTone: Sendable, Equatable {
    case ok
    case blue
    case plain
    case muted
}

public enum ConsoleSystemUpdateStage: Sendable, Equatable {
    case current
    case checking
    case available(version: String)
    case installing(version: String)
    case installed(version: String)

    public var valueLabel: String {
        switch self {
        case .current: return "Up to date"
        case .checking: return "Checking..."
        case .available: return "Install & Restart"
        case .installing: return "Installing..."
        case .installed: return "Ready"
        }
    }

    public var valueTone: ConsoleSystemValueTone {
        switch self {
        case .current, .installed: return .ok
        case .checking: return .muted
        case .available, .installing: return .blue
        }
    }

    public static func from(checkerStatus: UpdateCheckStatus) -> ConsoleSystemUpdateStage {
        switch checkerStatus {
        case .checking:
            return .checking
        case .updateAvailable(let info):
            return .available(version: info.version.description)
        case .downloading(let info, _), .verifying(let info):
            return .installing(version: info.version.description)
        case .staged(let info, _):
            return .installed(version: info.version.description)
        case .idle, .upToDate, .offlineSilent, .failed:
            return .current
        }
    }
}

public struct ConsoleModeState: Sendable, Equatable {
    public var isActive: Bool
    public var activeTab: HomeNavTab
    public var isAllGamesOpen: Bool
    public var allGamesFilter: GameLibraryFilter
    public var allGamesSearchQuery: String
    public var allGamesFocusIndex: Int
    public var allGamesSearchRequestID: Int
    public var allGamesColumns: Int
    public var performanceSubTab: PerformanceSubTab
    public var systemFocusIndex: Int
    public var graphicsEngine: ConsoleGraphicsEngine
    public var shaderCacheCleared: Bool
    public var shaderCacheSizeLabel: String
    public var systemUpdateStage: ConsoleSystemUpdateStage
    public var isMenuOpen: Bool
    public var menuFocusIndex: Int
    public var isPerformanceHUDEnabled: Bool
    public var frameLimit: ConsoleFrameLimitOption
    public var volumeLevel: Double
    public var volumePercent: Int {
        get { max(0, min(100, Int((volumeLevel * 100.0).rounded()))) }
        set { volumeLevel = max(0.0, min(1.0, Double(newValue) / 100.0)) }
    }
    public var heroDirection: Int
    public var toastMessage: String?

    public init(
        isActive: Bool = false,
        activeTab: HomeNavTab = .library,
        isAllGamesOpen: Bool = false,
        allGamesFilter: GameLibraryFilter = .all,
        allGamesSearchQuery: String = "",
        allGamesFocusIndex: Int = 0,
        performanceSubTab: PerformanceSubTab = .live,
        systemFocusIndex: Int = 0,
        graphicsEngine: ConsoleGraphicsEngine = .autoMetal,
        shaderCacheCleared: Bool = false,
        shaderCacheSizeLabel: String = "2.4 GB",
        systemUpdateStage: ConsoleSystemUpdateStage = .current,
        isMenuOpen: Bool = false,
        menuFocusIndex: Int = 0,
        isPerformanceHUDEnabled: Bool = true,
        frameLimit: ConsoleFrameLimitOption = .fps60,
        volumePercent: Int = 78,
        heroDirection: Int = 1,
        toastMessage: String? = nil
    ) {
        self.isActive = isActive
        self.activeTab = activeTab
        self.isAllGamesOpen = isAllGamesOpen
        self.allGamesFilter = allGamesFilter
        self.allGamesSearchQuery = allGamesSearchQuery
        self.allGamesFocusIndex = max(0, allGamesFocusIndex)
        self.allGamesSearchRequestID = 0
        self.allGamesColumns = 4
        self.performanceSubTab = performanceSubTab
        self.systemFocusIndex = max(0, min(ConsoleSystemRow.allCases.count - 1, systemFocusIndex))
        self.graphicsEngine = graphicsEngine
        self.shaderCacheCleared = shaderCacheCleared
        self.shaderCacheSizeLabel = shaderCacheSizeLabel
        self.systemUpdateStage = systemUpdateStage
        self.isMenuOpen = isMenuOpen
        self.menuFocusIndex = max(ConsoleMenuRow.download.rawValue, min(ConsoleMenuRow.volume.rawValue, menuFocusIndex))
        self.isPerformanceHUDEnabled = isPerformanceHUDEnabled
        self.frameLimit = frameLimit
        self.volumeLevel = max(0.0, min(1.0, Double(volumePercent) / 100.0))
        self.heroDirection = heroDirection >= 0 ? 1 : -1
        self.toastMessage = toastMessage
    }

    public mutating func openAllGames(focusedIndex: Int = 0) {
        activeTab = .library
        isAllGamesOpen = true
        allGamesFocusIndex = max(0, focusedIndex)
    }

    public mutating func closeAllGames() {
        isAllGamesOpen = false
        allGamesSearchQuery = ""
    }

    public mutating func cycleAllGamesFilter(delta: Int) {
        let opts = GameLibraryFilter.allCases
        guard let idx = opts.firstIndex(of: allGamesFilter), !opts.isEmpty else { return }
        let next = ((idx + delta) % opts.count + opts.count) % opts.count
        allGamesFilter = opts[next]
        allGamesFocusIndex = 0
    }

    /// Moves focus inside the 2D Shelf-Down All Games grid.
    /// Returns `false` when moving up from the top row so callers smoothly return to Cinema Shelf.
    @discardableResult
    public mutating func moveAllGamesFocus(
        deltaRow: Int,
        deltaCol: Int,
        columns: Int,
        itemCount: Int
    ) -> Bool {
        guard itemCount > 0 else { return false }
        let cols = max(1, columns)
        let current = max(0, min(itemCount - 1, allGamesFocusIndex))
        if deltaRow < 0 && current < cols {
            isAllGamesOpen = false
            return false
        }
        var next = current + deltaRow * cols + deltaCol
        next = max(0, min(itemCount - 1, next))
        allGamesFocusIndex = next
        return true
    }

    public mutating func setVolumeContinuous(_ fraction: Double) {
        volumeLevel = max(0.0, min(1.0, fraction))
    }

    public mutating func nudgeVolumeContinuous(delta: Double) {
        volumeLevel = max(0.0, min(1.0, volumeLevel + delta))
    }

    public var focusedRow: ConsoleMenuRow {
        ConsoleMenuRow(rawValue: menuFocusIndex) ?? .controller
    }

    public var focusedSystemRow: ConsoleSystemRow {
        ConsoleSystemRow(rawValue: systemFocusIndex) ?? .steamAccount
    }

    public var displayShaderCacheLabel: String {
        shaderCacheCleared ? "Clean" : shaderCacheSizeLabel
    }

    public mutating func toggleConsoleMode() {
        isActive.toggle()
        if !isActive {
            isMenuOpen = false
            isAllGamesOpen = false
            allGamesSearchQuery = ""
            toastMessage = nil
        }
    }

    public mutating func switchTab(delta: Int) {
        let tabs = HomeNavTab.allCases
        guard let idx = tabs.firstIndex(of: activeTab), !tabs.isEmpty else { return }
        let next = ((idx + delta) % tabs.count + tabs.count) % tabs.count
        activeTab = tabs[next]
        if activeTab != .library {
            isAllGamesOpen = false
        }
    }

    public mutating func stepPerformanceSubTab(delta: Int) {
        let tabs = PerformanceSubTab.allCases
        guard let idx = tabs.firstIndex(of: performanceSubTab), !tabs.isEmpty else { return }
        let next = ((idx + delta) % tabs.count + tabs.count) % tabs.count
        performanceSubTab = tabs[next]
    }

    public mutating func moveSystemFocus(delta: Int) {
        let count = ConsoleSystemRow.allCases.count
        systemFocusIndex = ((systemFocusIndex + delta) % count + count) % count
    }

    public mutating func cycleGraphicsEngine(delta: Int = 1) {
        let opts = ConsoleGraphicsEngine.allCases
        guard let idx = opts.firstIndex(of: graphicsEngine), !opts.isEmpty else { return }
        let step = delta >= 0 ? 1 : -1
        let next = ((idx + step) % opts.count + opts.count) % opts.count
        graphicsEngine = opts[next]
    }

    public mutating func toggleShaderCacheCleared() {
        shaderCacheCleared.toggle()
    }

    public mutating func moveMenuFocus(delta: Int, includeDownload: Bool = false) {
        let rows = includeDownload ? ConsoleMenuRow.allRowsWithDownload : ConsoleMenuRow.standardRows
        let currentIdx = rows.firstIndex(of: focusedRow) ?? 0
        let nextIdx = ((currentIdx + delta) % rows.count + rows.count) % rows.count
        menuFocusIndex = rows[nextIdx].rawValue
    }

    /// Steps Performance HUD (Row 1), Frame Limit (Row 2), or Volume (Row 3) horizontally via D-Pad / Stick Left-Right.
    public mutating func stepFocusedMenuSetting(delta: Int) {
        let step = delta >= 0 ? 1 : -1
        switch focusedRow {
        case .download, .controller:
            break
        case .performanceHUD:
            isPerformanceHUDEnabled.toggle()
        case .frameLimit:
            let opts = ConsoleFrameLimitOption.allCases
            if let idx = opts.firstIndex(of: frameLimit) {
                let next = ((idx + step) % opts.count + opts.count) % opts.count
                frameLimit = opts[next]
            }
        case .volume:
            volumePercent = max(0, min(100, volumePercent + step * 10))
        }
    }

    /// Activates the currently focused `[M]enu` row on A / Cross / Return press.
    @discardableResult
    public mutating func activateFocusedMenuRow() -> ConsoleMenuActivationOutcome {
        switch focusedRow {
        case .download:
            return .toggleDownload
        case .controller:
            isMenuOpen = false
            return .openControllerTune
        case .performanceHUD:
            isPerformanceHUDEnabled.toggle()
            return .updatedSetting
        case .frameLimit:
            stepFocusedMenuSetting(delta: 1)
            return .updatedSetting
        case .volume:
            volumePercent = volumePercent >= 100 ? 0 : min(100, volumePercent + 10)
            return .updatedSetting
        }
    }
}

// MARK: - Locked Console Mode Design Tokens

public enum ConsoleModeSpec {
    public static let theaterBgHex: UInt32 = 0x050609
    public static let theaterInkHex: UInt32 = 0xF5F7FB
    public static let silkWhiteFillHex: UInt32 = 0xF5F7FB
    public static let silkWhiteInkHex: UInt32 = 0x080B10
    public static let mattePillFillHex: UInt32 = 0x141720
    public static let okEmeraldHex: UInt32 = 0x34D399
    public static let okEmeraldFocusedHex: UInt32 = 0x0F7A4D
    public static let blueAccentHex: UInt32 = 0x4EA1FF
    public static let blueAccentFocusedHex: UInt32 = 0x1C72E2
    public static let amberAccentHex: UInt32 = 0xF5A623
    public static let coralAccentHex: UInt32 = 0xF26D78

    public static let theaterBg = Color(hex: theaterBgHex)
    public static let theaterInk = Color(hex: theaterInkHex)
    public static let theaterMuted = Color(hex: theaterInkHex, opacity: 0.62)
    public static let silkWhiteFill = Color(hex: silkWhiteFillHex)
    public static let silkWhiteInk = Color(hex: silkWhiteInkHex)
    public static let mattePillFill = Color(hex: mattePillFillHex)
    public static let mattePillBorder = Color.white.opacity(0.12)
    public static let menuScrimFill = Color(hex: theaterBgHex, opacity: 0.88)
    public static let ambientTabDimFill = Color(hex: theaterBgHex, opacity: 0.90)
    public static let hairline = Color.white.opacity(0.09)
    public static let menuHairline = Color.white.opacity(0.10)
    public static let okEmerald = Color(hex: okEmeraldHex)
    public static let okEmeraldFocused = Color(hex: okEmeraldFocusedHex)
    public static let blueAccent = Color(hex: blueAccentHex)
    public static let blueAccentFocused = Color(hex: blueAccentFocusedHex)
    public static let amberAccent = Color(hex: amberAccentHex)
    public static let coralAccent = Color(hex: coralAccentHex)

    public static let shelfVisibleCount: Int = 6
    public static let shelfTileHeight: CGFloat = 88.0
    public static let shelfTileRadius: CGFloat = 14.0
    public static let menuMaxWidth: CGFloat = 392.0
    public static let menuControllerRowHeight: CGFloat = 56.0
    public static let menuStandardRowHeight: CGFloat = 48.0
    public static let menuRowRadius: CGFloat = 14.0

    public static let systemColumnMaxWidth: CGFloat = 520.0
    public static let systemPortraitWidth: CGFloat = 152.0
    public static let systemRowHeight: CGFloat = 41.0
    public static let systemRowRadius: CGFloat = 16.0

    public enum PopupPlacement: Sendable, Equatable {
        case libraryFlushAboveActions(gapAboveActions: CGFloat, trailingInset: CGFloat)
        case performanceTopRight(topInset: CGFloat, trailingInset: CGFloat)
        case systemBottomRight(bottomInset: CGFloat, trailingInset: CGFloat)
    }

    public static func popupPlacement(for tab: HomeNavTab) -> PopupPlacement {
        switch tab {
        case .library:
            return .libraryFlushAboveActions(
                gapAboveActions: SteamNavyPopupSpec.consoleFlushLibraryGapAboveActions,
                trailingInset: SteamNavyPopupSpec.consoleFlushEdgeInset
            )
        case .performance:
            return .performanceTopRight(
                topInset: SteamNavyPopupSpec.consoleFlushPerfTopInset,
                trailingInset: SteamNavyPopupSpec.consoleFlushEdgeInset
            )
        case .system:
            return .systemBottomRight(
                bottomInset: SteamNavyPopupSpec.consoleFlushSystemBottomInset,
                trailingInset: SteamNavyPopupSpec.consoleFlushEdgeInset
            )
        }
    }

    /// Synthesizes a pure flat Steam Navy 38x38 ring popup from a concise inline Console feedback message.
    public static func inlineFeedbackPopupItem(message: String) -> PopupToastItem {
        let parts = message.split(separator: "·", maxSplits: 1, omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let title = parts.first ?? message
        let subtitle = parts.count > 1 ? parts[1] : "Console Mode"
        return PopupToastItem(
            kind: .sync,
            title: title,
            subtitle: subtitle,
            actionLabel: nil,
            isWarning: false,
            duration: 3.4,
            progress: 0.78
        )
    }

    /// Computes a static sliding window of `visibleCount` tiles anchored around `activeIndex`
    /// for deterministic headless snapshots while live Console Mode scrolls across the full library.
    public static func snapshotShelfWindow(
        gamesCount: Int,
        activeIndex: Int,
        visibleCount: Int = shelfVisibleCount
    ) -> Range<Int> {
        guard gamesCount > 0 else { return 0..<0 }
        let cappedVisible = max(1, visibleCount)
        guard gamesCount > cappedVisible else { return 0..<gamesCount }
        let clamped = max(0, min(gamesCount - 1, activeIndex))
        let half = cappedVisible / 2
        let start = max(0, min(gamesCount - cappedVisible, clamped - half))
        return start..<(start + cappedVisible)
    }
}

// MARK: - Full-Screen Living-Room Console Mode (`Cinema Shelf` + `Pure Floating` + `Editorial About` + `[M]enu`)

public struct ConsoleModeView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport
    @Namespace private var consoleNavNamespace
    @Namespace private var menuFocusNamespace
    @Namespace private var perfSubPillNamespace
    @Namespace private var systemFocusNamespace
    @Namespace private var consoleEngineTubeNamespace
    @Namespace private var allGamesFilterNamespace

    public let games: [GameLibraryItem]
    @Binding public var activeGameIndex: Int
    @Binding public var state: ConsoleModeState
    public let promptStyle: ControllerPromptStyle
    public let activeDevice: ConnectedControllerDevice?
    public let hardware: MacHardwareSpec
    public let deviceIdentity: MacDeviceIdentity
    public let telemetry: SystemTelemetrySnapshot
    public let frametimesMs: [Double]
    public let frametimeMetrics: FrametimeMetrics
    public let backgroundTasks: [BackgroundTaskUsage]
    public let logStore: SteaMetalLogStore
    public let updateChecker: AutoUpdateChecker
    public let toastCenter: PopupToastCenter?
    public let isGpuGuardEnabled: Bool
    public let signedInAccountName: String?
    public let isLibrarySyncing: Bool
    public let activeInstall: ActiveInstallSnapshot?
    public let showInstallCompletionBanner: Bool
    public let onPlayGame: (GameLibraryItem) -> Void
    public let onCheckGame: (GameLibraryItem) -> Void
    public let onTogglePauseInstall: () -> Void
    public let onCancelInstall: () -> Void
    public let onPlayCompletedInstall: () -> Void
    public let onDismissInstallCompletionBanner: () -> Void
    public let onOpenControllerTune: () -> Void
    public let onActivateSystemRow: (ConsoleSystemRow) -> Void
    public let onSelectGraphicsEngine: ((ConsoleGraphicsEngine) -> Void)?
    public let onSyncLibrary: (() -> Void)?
    public let onExitConsoleMode: () -> Void

    private enum ConsoleUpdateChoreoPhase {
        case idle
        case fadingOutStatus
        case tracingCheck
        case tracingUpdate
        case settlingStatus
    }

    @State private var consoleUpdateChoreoPhase: ConsoleUpdateChoreoPhase = .idle
    @State private var isConsoleUpdateStatusVisible: Bool = true
    @State private var consoleUpdateChoreoTask: Task<Void, Never>? = nil
    @State private var isConsoleClearingShaderCache: Bool = false
    @State private var consoleDisplayedShaderCacheGB: Double? = nil
    @State private var consoleClearCacheTask: Task<Void, Never>? = nil
    @FocusState private var isAllGamesSearchFocused: Bool

    public init(
        games: [GameLibraryItem],
        activeGameIndex: Binding<Int>,
        state: Binding<ConsoleModeState>,
        promptStyle: ControllerPromptStyle = .playstation,
        activeDevice: ConnectedControllerDevice? = nil,
        hardware: MacHardwareSpec = .presetM4Base16GB(),
        deviceIdentity: MacDeviceIdentity? = nil,
        telemetry: SystemTelemetrySnapshot = .zero,
        frametimesMs: [Double] = [],
        frametimeMetrics: FrametimeMetrics = .empty,
        backgroundTasks: [BackgroundTaskUsage] = [],
        logStore: SteaMetalLogStore = SteaMetalLogStore(),
        updateChecker: AutoUpdateChecker = AutoUpdateChecker(),
        toastCenter: PopupToastCenter? = nil,
        isGpuGuardEnabled: Bool = true,
        signedInAccountName: String? = nil,
        isLibrarySyncing: Bool = false,
        activeInstall: ActiveInstallSnapshot? = nil,
        showInstallCompletionBanner: Bool = false,
        onPlayGame: @escaping (GameLibraryItem) -> Void = { _ in },
        onCheckGame: @escaping (GameLibraryItem) -> Void = { _ in },
        onTogglePauseInstall: @escaping () -> Void = {},
        onCancelInstall: @escaping () -> Void = {},
        onPlayCompletedInstall: @escaping () -> Void = {},
        onDismissInstallCompletionBanner: @escaping () -> Void = {},
        onOpenControllerTune: @escaping () -> Void = {},
        onActivateSystemRow: @escaping (ConsoleSystemRow) -> Void = { _ in },
        onSelectGraphicsEngine: ((ConsoleGraphicsEngine) -> Void)? = nil,
        onSyncLibrary: (() -> Void)? = nil,
        onExitConsoleMode: @escaping () -> Void = {}
    ) {
        self.games = games
        self._activeGameIndex = activeGameIndex
        self._state = state
        self.promptStyle = promptStyle
        self.activeDevice = activeDevice
        self.hardware = hardware
        self.deviceIdentity = deviceIdentity ?? MacDeviceIdentity.detectCurrent(hardware: hardware)
        self.telemetry = telemetry
        self.frametimesMs = frametimesMs
        self.frametimeMetrics = frametimeMetrics
        self.backgroundTasks = backgroundTasks
        self.logStore = logStore
        self.updateChecker = updateChecker
        self.toastCenter = toastCenter
        self.isGpuGuardEnabled = isGpuGuardEnabled
        self.signedInAccountName = signedInAccountName
        self.isLibrarySyncing = isLibrarySyncing
        self.activeInstall = activeInstall
        self.showInstallCompletionBanner = showInstallCompletionBanner
        self.onPlayGame = onPlayGame
        self.onCheckGame = onCheckGame
        self.onTogglePauseInstall = onTogglePauseInstall
        self.onCancelInstall = onCancelInstall
        self.onPlayCompletedInstall = onPlayCompletedInstall
        self.onDismissInstallCompletionBanner = onDismissInstallCompletionBanner
        self.onOpenControllerTune = onOpenControllerTune
        self.onActivateSystemRow = onActivateSystemRow
        self.onSelectGraphicsEngine = onSelectGraphicsEngine
        self.onSyncLibrary = onSyncLibrary
        self.onExitConsoleMode = onExitConsoleMode
    }

    private var cs: CGFloat { viewport.consoleScale }
    private var edgePadding: CGFloat { viewport.consoleEdgePadding }
    private var utilityContentMaxWidth: CGFloat {
        min(max(320, viewport.size.width - edgePadding * 2), 1680)
    }

    private var shelfGames: [GameLibraryItem] {
        games
    }

    private var clampedShelfIndex: Int {
        guard !shelfGames.isEmpty else { return 0 }
        return max(0, min(shelfGames.count - 1, activeGameIndex))
    }

    private var activeGame: GameLibraryItem? {
        guard shelfGames.indices.contains(clampedShelfIndex) else { return nil }
        return shelfGames[clampedShelfIndex]
    }

    private var isUsingKeyboard: Bool {
        activeDevice == nil
    }

    private var activeInputMode: ConsolePromptInputMode {
        activeDevice != nil ? .gamepad(promptStyle) : .keyboard
    }

    private var resolvedControllerKind: HardwareControllerKind {
        if let activeDevice { return activeDevice.kind }
        switch promptStyle {
        case .playstation: return .dualsense
        case .nintendo: return .switchPro
        case .xbox, .auto: return .xbox
        }
    }

    private var resolvedControllerName: String {
        activeDevice?.name ?? "Mac Keyboard"
    }

    private var resolvedBatteryPercent: Int? {
        guard let activeDevice else { return nil }
        return activeDevice.connection == .usbC ? nil : activeDevice.batteryPercent
    }

    private var effectiveUpdateStage: ConsoleSystemUpdateStage {
        if state.systemUpdateStage != .current {
            return state.systemUpdateStage
        }
        return ConsoleSystemUpdateStage.from(checkerStatus: updateChecker.status)
    }

    // MARK: - Live Performance Telemetry Derivations

    private var hasLiveSession: Bool {
        frametimeMetrics.sampleCount > 0 && frametimeMetrics.avgFps > 0
    }

    private var liveFPS: Int {
        guard hasLiveSession else { return 0 }
        return max(1, Int(frametimeMetrics.avgFps.rounded()))
    }

    private var low1PctFPS: Int {
        guard hasLiveSession else { return 0 }
        return max(1, Int(frametimeMetrics.low1PctFps.rounded()))
    }

    private var fpsSamples: [Double] {
        guard hasLiveSession else { return [] }
        let raw = frametimesMs.compactMap { ms -> Double? in
            guard ms > 1.0 else { return nil }
            return min(144.0, 1000.0 / ms)
        }
        guard !raw.isEmpty else { return Array(repeating: Double(liveFPS), count: 22) }
        if raw.count <= 24 { return raw }
        let step = Double(raw.count - 1) / 23.0
        return (0..<24).map { idx in raw[min(raw.count - 1, Int((Double(idx) * step).rounded()))] }
    }

    private var perfAccent: Color {
        guard hasLiveSession else { return ConsoleModeSpec.theaterMuted }
        if liveFPS >= 58 { return ConsoleModeSpec.okEmerald }
        if liveFPS >= 40 { return ConsoleModeSpec.blueAccent }
        return ConsoleModeSpec.amberAccent
    }

    private var perfVerdictLabel: String {
        guard hasLiveSession else { return "STANDBY" }
        if liveFPS >= 58 { return "OPTIMAL" }
        if liveFPS >= 40 { return "PLAYABLE" }
        return "DEMANDING"
    }

    private var perfDialFill: Double {
        guard hasLiveSession else { return 0.0 }
        let bonus = liveFPS >= 58 ? 35.0 : 22.0
        let score = min(99.0, max(24.0, (Double(liveFPS) / 120.0) * 65.0 + bonus))
        return score / 100.0
    }

    private var perfStutterLabel: String {
        frametimeMetrics.stutterCount == 0 ? "0 hitches" : "\(frametimeMetrics.stutterCount) hitches"
    }

    private var perfStutterColor: Color {
        frametimeMetrics.stutterCount == 0 ? ConsoleModeSpec.okEmerald : ConsoleModeSpec.amberAccent
    }

    private var perfPresetSubtitle: String {
        guard hasLiveSession else {
            return "\(hardware.chipName) · \(hardware.unifiedMemoryGB) GB Unified"
        }
        let res = frametimeMetrics.renderHeight >= 1440
            ? "1440p"
            : (frametimeMetrics.renderHeight >= 1080 ? "1080p High" : "900p")
        let shortChip = MacDeviceIdentity.shortChipLabel(from: hardware.chipName)
        return "\(res) · \(activeGame?.engineLabel ?? "DXMT + MSync") · \(shortChip)"
    }

    private var gpuPercent: Int {
        min(100, max(0, Int(telemetry.gpuPercent.rounded())))
    }

    private var cpuPercent: Int {
        min(100, max(0, Int(telemetry.cpuPercent.rounded())))
    }

    private var gpuAccent: Color {
        gpuPercent >= 90 ? ConsoleModeSpec.amberAccent : ConsoleModeSpec.okEmerald
    }

    private var memoryTight: Bool {
        telemetry.memoryUsedGB > max(1.0, telemetry.metalWorkingSetMaxGB) * 0.96
    }

    private var memoryAccent: Color {
        memoryTight ? ConsoleModeSpec.amberAccent : ConsoleModeSpec.blueAccent
    }

    private var thermalTitle: String {
        switch telemetry.thermal {
        case .nominal, .fair: return "Cool"
        case .serious, .critical: return "Warm"
        }
    }

    private var thermalSubtitle: String {
        if !hasLiveSession && telemetry.gpuPercent < 12 { return "Fans off" }
        return thermalTitle == "Cool" ? "Quiet fans" : "Active fans"
    }

    private var thermalFill: Double {
        switch telemetry.thermal {
        case .nominal: return hasLiveSession ? 0.32 : 0.18
        case .fair: return 0.52
        case .serious: return 0.76
        case .critical: return 0.94
        }
    }

    private var thermalColor: Color {
        thermalTitle == "Cool" ? ConsoleModeSpec.okEmerald : ConsoleModeSpec.amberAccent
    }

    private var activeConsolePopupItem: PopupToastItem? {
        if let latest = toastCenter?.items.last {
            return latest
        }
        if let msg = state.toastMessage, !msg.isEmpty {
            return ConsoleModeSpec.inlineFeedbackPopupItem(message: msg)
        }
        return nil
    }

    private var filteredAllGames: [IndexedGameLibraryItem] {
        GameLibrarySearchEngine.filter(
            games: shelfGames,
            filter: state.allGamesFilter,
            query: state.allGamesSearchQuery
        )
    }

    private var focusedAllGamesItem: GameLibraryItem? {
        let items = filteredAllGames
        guard !items.isEmpty else { return activeGame }
        let idx = max(0, min(items.count - 1, state.allGamesFocusIndex))
        return items[idx].game
    }

    private var backdropGame: GameLibraryItem? {
        if state.activeTab == .library && state.isAllGamesOpen {
            return focusedAllGamesItem ?? activeGame
        }
        return activeGame
    }

    private var activeShelfInstall: ActiveInstallSnapshot? {
        guard let activeInstall,
              !activeInstall.isCompleted,
              let activeGame,
              activeInstall.game.id == activeGame.id else {
            return nil
        }
        return activeInstall
    }

    // MARK: - Root Console Mode Layout

    public var body: some View {
        let isDimmedBackdrop = state.activeTab != .library || state.isAllGamesOpen
        let showMatteCompletion = showInstallCompletionBanner && !state.isMenuOpen && activeInstall?.isCompleted == true

        return ZStack {
            ConsoleModeSpec.theaterBg
                .ignoresSafeArea()

            // Persistent active-game Cinema backdrop + smooth ambient dim/blur for All Games, Performance & System
            if let game = backdropGame {
                heroBackdropLayer(game: game, dimmedForUtilityTab: isDimmedBackdrop)
                    .environment(\.steametalAnimationsSuspended, state.isMenuOpen)
            }

            VStack(spacing: 0) {
                topConsoleHUD

                // Crossfading Console Sub-Panes (Library Shelf <-> Shelf-Down All Games | Performance | System)
                ZStack {
                    if state.activeTab == .library {
                        if state.isAllGamesOpen {
                            consoleAllGamesPane
                                .transition(.opacity.combined(with: .offset(y: 22)))
                        } else {
                            cinemaShelfPane
                                .transition(.opacity.combined(with: .offset(y: -18)))
                        }
                    } else if state.activeTab == .performance {
                        consolePerformancePane
                            .transition(Self.fastCrossfadeTransition)
                    } else {
                        consoleSystemPane
                            .transition(Self.fastCrossfadeTransition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(isSnapshot ? nil : .easeOut(duration: 0.24), value: state.activeTab)
                .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: state.isAllGamesOpen)
            }
            .environment(\.steametalAnimationsSuspended, state.isMenuOpen)

            // Matte obsidian off-game completion banner anchored directly beneath top-right Bell
            if showMatteCompletion, let completed = activeInstall {
                VStack {
                    HStack {
                        Spacer()
                        InstallCompletionBannerView(
                            game: completed.game,
                            forceDark: true,
                            onPlay: onPlayCompletedInstall,
                            onDismiss: onDismissInstallCompletionBanner
                        )
                    }
                    .padding(.top, (66.0 * cs).rounded())
                    .padding(.trailing, edgePadding)
                    Spacer()
                }
                .transition(.opacity.combined(with: .offset(y: -10)))
                .zIndex(29)
            }

            // Zero-Occlusion Flush Popups for Performance (top-right) & System (bottom-right)
            if !state.isMenuOpen, state.activeTab != .library, let popupItem = activeConsolePopupItem {
                consoleUtilityPopupHost(item: popupItem)
                    .zIndex(28)
            }

            // Locked Unified [M]enu (`03 Split Header` Center Focus Overlay + Embedded Live Download Strip)
            if state.isMenuOpen {
                consoleMenuOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(30)
            }
        }
        .environment(\.steametalTheme, SteaMetalTheme(appearance: .dark))
        .preferredColorScheme(.dark)
        .animation(isSnapshot ? nil : .spring(response: 0.36, dampingFraction: 0.84), value: state.isMenuOpen)
        .animation(isSnapshot ? nil : .easeOut(duration: 0.20), value: state.toastMessage)
        .animation(isSnapshot ? nil : .spring(response: 0.32, dampingFraction: 0.84), value: showMatteCompletion)
        .onChange(of: state.systemUpdateStage) { _, nextStage in
            guard !isSnapshot else { return }
            if (nextStage == .checking || {
                if case .installing = nextStage { return true }
                return false
            }()) && consoleUpdateChoreoPhase == .idle {
                startConsoleUpdateVisualTrace(isDownload: {
                    if case .installing = nextStage { return true }
                    return false
                }())
            }
        }
        .onChange(of: state.shaderCacheCleared) { oldVal, newVal in
            guard !isSnapshot, !oldVal, newVal, !isConsoleClearingShaderCache else { return }
            runConsoleShaderCacheDrainVisual(notifyCompletion: false)
        }
        .onAppear {
            guard !isSnapshot else { return }
            SteamImageCache.shared.prewarm(games: games)
        }
        .onDisappear {
            consoleUpdateChoreoTask?.cancel()
            consoleClearCacheTask?.cancel()
            consoleUpdateChoreoPhase = .idle
            isConsoleUpdateStatusVisible = true
            isConsoleClearingShaderCache = false
            consoleDisplayedShaderCacheGB = nil
        }
    }

    private func consoleFlushPopupCard(_ item: PopupToastItem) -> some View {
        SteamNavyPopupCardView(
            item: item,
            cardWidth: SteamNavyPopupSpec.consoleFlushWidth,
            cardCornerRadius: SteamNavyPopupSpec.consoleFlushCornerRadius,
            contentPadding: SteamNavyPopupSpec.consoleFlushPadding,
            consolePromptStyle: activeDevice != nil ? promptStyle : nil,
            consoleInputMode: activeInputMode,
            onHoverChanged: { hovering in
                toastCenter?.setPaused(hovering, for: item.id)
            },
            onAction: {
                toastCenter?.triggerAction(for: item.id)
            },
            onDismiss: {
                if toastCenter?.items.contains(where: { $0.id == item.id }) == true {
                    toastCenter?.dismiss(id: item.id)
                } else {
                    state.toastMessage = nil
                }
            }
        )
        .transition(.opacity.combined(with: .offset(y: 6)))
    }

    @ViewBuilder
    private func consoleUtilityPopupHost(item: PopupToastItem) -> some View {
        switch ConsoleModeSpec.popupPlacement(for: state.activeTab) {
        case .performanceTopRight(let topInset, let trailingInset):
            VStack {
                HStack {
                    Spacer()
                    consoleFlushPopupCard(item)
                }
                .padding(.top, topInset)
                .padding(.trailing, trailingInset)
                Spacer()
            }
        case .systemBottomRight(let bottomInset, let trailingInset):
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    consoleFlushPopupCard(item)
                }
                .padding(.bottom, bottomInset)
                .padding(.trailing, trailingInset)
            }
        case .libraryFlushAboveActions:
            EmptyView()
        }
    }

    private static var fastCrossfadeTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.22)),
            removal: .opacity.animation(.easeOut(duration: 0.11))
        )
    }

    // MARK: - Dual-Buffer Hero Key Art Backdrop + Ambient Tab Dim

    private func heroBackdropLayer(game: GameLibraryItem, dimmedForUtilityTab: Bool) -> some View {
        let backdropInstall: ActiveInstallSnapshot? = {
            guard !dimmedForUtilityTab,
                  let activeInstall,
                  !activeInstall.isCompleted,
                  activeInstall.game.id == game.id else {
                return nil
            }
            return activeInstall
        }()

        return ZStack {
            heroArtworkImage(for: game)
                .id(game.id)
                .scaleEffect(dimmedForUtilityTab ? 1.06 : 1.0)
                .blur(radius: dimmedForUtilityTab ? 22 : 0)
                .transition(.opacity)
                .animation(isSnapshot ? nil : .easeOut(duration: 0.28), value: game.id)

            if let backdropInstall {
                ProgressiveClarityFrostOverlay(
                    game: game,
                    progress: backdropInstall.progress,
                    isPaused: backdropInstall.isPaused,
                    blurRadius: 7.0
                )
                .transition(.opacity)
            }

            // Cinema theater readability gradient scrim (top HUD + rich dark shelf floor)
            LinearGradient(
                stops: [
                    .init(color: ConsoleModeSpec.theaterBg.opacity(0.66), location: 0.0),
                    .init(color: ConsoleModeSpec.theaterBg.opacity(0.08), location: 0.28),
                    .init(color: ConsoleModeSpec.theaterBg.opacity(0.56), location: 0.58),
                    .init(color: ConsoleModeSpec.theaterBg.opacity(0.96), location: 0.79),
                    .init(color: ConsoleModeSpec.theaterBg, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Smooth ambient OLED dim + soft blur for All Games, Performance & System sub-panes
            Group {
                if isSnapshot {
                    ConsoleModeSpec.ambientTabDimFill
                } else {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        ConsoleModeSpec.ambientTabDimFill
                    }
                }
            }
            .opacity(dimmedForUtilityTab ? 1.0 : 0.0)
            .animation(isSnapshot ? nil : .easeInOut(duration: 0.30), value: dimmedForUtilityTab)
        }
        .ignoresSafeArea()
        .clipped()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func heroArtworkImage(for game: GameLibraryItem) -> some View {
        if !isSnapshot, let url = game.localArtworkURL, let nsImage = SteamImageCache.shared.image(for: url) {
            Color.clear
                .overlay {
                    Image(nsImage: nsImage)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
        } else {
            GameCoverArtView(game: game)
        }
    }

    // MARK: - Top Minimal Console HUD

    private var topConsoleHUD: some View {
        let sideWidth = (240.0 * cs).rounded()
        return HStack(spacing: (16.0 * cs).rounded()) {
            // Left: SteaMetal Glyph + Wordmark
            HStack(spacing: (10.0 * cs).rounded()) {
                BrandGlyphView(
                    width: (24.0 * cs).rounded(),
                    height: (22.0 * cs).rounded(),
                    color: ConsoleModeSpec.theaterInk
                )
                Text("SteaMetal")
                    .font(.system(size: 14.0 * cs, weight: .semibold, design: .rounded))
                    .tracking(-0.28 * cs)
                    .foregroundStyle(ConsoleModeSpec.theaterInk)
            }
            .frame(width: sideWidth, alignment: .leading)

            Spacer(minLength: 12)

            // Center: [LB/L1/L] Library | Performance | System [RB/R1/R] with spring-sliding underline
            HStack(spacing: (14.0 * cs).rounded()) {
                Button {
                    stepTab(-1)
                } label: {
                    ConsoleInputPromptView(
                        glyph: .lb,
                        inputMode: activeInputMode,
                        size: (20.0 * cs).rounded(),
                        onLightSurface: false,
                        compactKeyboard: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous Tab")

                HStack(spacing: (28.0 * cs).rounded()) {
                    ForEach(HomeNavTab.allCases) { tab in
                        let isSelected = state.activeTab == tab
                        Button {
                            selectTab(tab)
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 13.5 * cs, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? ConsoleModeSpec.theaterInk : ConsoleModeSpec.theaterMuted)
                                .padding(.vertical, (6.0 * cs).rounded())
                                .overlay(alignment: .bottom) {
                                    if isSelected {
                                        Capsule()
                                            .fill(ConsoleModeSpec.theaterInk)
                                            .frame(height: 2)
                                            .matchedGeometryEffect(id: "consoleTabUnderline", in: consoleNavNamespace)
                                    }
                                }
                                .fixedSize(horizontal: true, vertical: false)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    stepTab(1)
                } label: {
                    ConsoleInputPromptView(
                        glyph: .rb,
                        inputMode: activeInputMode,
                        size: (20.0 * cs).rounded(),
                        onLightSurface: false,
                        compactKeyboard: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next Tab")
            }

            Spacer(minLength: 12)

            // Right: Active Controller (or Keyboard) + Clock + Live Bell / Gliding Download Capsule
            HStack(spacing: (14.0 * cs).rounded()) {
                Button {
                    toggleMenu(true)
                } label: {
                    HStack(spacing: (6.0 * cs).rounded()) {
                        if isUsingKeyboard {
                            ConsoleKeyboardIconView(size: (16.0 * cs).rounded())
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                            Text("Keyboard")
                                .font(.system(size: 12.5 * cs, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        } else {
                            BootstrapControllerIconView(size: (16.0 * cs).rounded())
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                            if let pct = resolvedBatteryPercent {
                                Text("\(pct)%")
                                    .font(.system(size: 12.5 * cs, weight: .medium).monospacedDigit())
                                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Console Menu")

                consoleClockText

                consoleBellStatusCapsule
            }
            .frame(width: sideWidth, alignment: .trailing)
        }
        .padding(.horizontal, edgePadding)
        .padding(.top, (26.0 * cs).rounded())
        .padding(.bottom, (10.0 * cs).rounded())
    }

    private var consoleBellStatusCapsule: some View {
        let hasActiveDownload = activeInstall != nil && activeInstall?.isCompleted == false
        let viewingActiveOnStage = activeShelfInstall != nil && state.activeTab == .library && !state.isAllGamesOpen && !state.isMenuOpen
        let showGlidingCapsule = hasActiveDownload && !viewingActiveOnStage
        let showRing = (hasActiveDownload || activeInstall?.isCompleted == true) && !showGlidingCapsule
        let ringProgress = activeInstall?.progress ?? 0.0
        let capsuleText: String = {
            guard let snap = activeInstall else { return "" }
            return snap.isPaused ? "Paused" : "\(snap.roundedPercent)%"
        }()
        let bellSize = (32.0 * cs).rounded()

        return Button {
            toggleMenu(!state.isMenuOpen)
        } label: {
            ZStack {
                HStack(spacing: showGlidingCapsule ? (6.0 * cs).rounded() : 0) {
                    NotificationBellIconView(size: (14.5 * cs).rounded())
                        .foregroundStyle(ConsoleModeSpec.theaterInk)

                    if showGlidingCapsule {
                        Text(capsuleText)
                            .font(.system(size: 12.0 * cs, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(ConsoleModeSpec.theaterInk)
                            .lineLimit(1)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, showGlidingCapsule ? (11.0 * cs).rounded() : 0)
                .frame(minWidth: bellSize, minHeight: bellSize)
                .frame(height: bellSize)
                .background(Capsule().fill(Color.white.opacity(0.10)))

                if showRing {
                    Circle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 1.8)
                        .frame(width: bellSize, height: bellSize)
                    Circle()
                        .trim(from: 0, to: CGFloat(max(0.0, min(1.0, ringProgress))))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: bellSize, height: bellSize)
                }
            }
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.94))
        .animation(isSnapshot ? nil : .spring(response: 0.32, dampingFraction: 0.84), value: showGlidingCapsule)
        .accessibilityLabel("Console Downloads and Menu")
    }

    @ViewBuilder
    private var consoleClockText: some View {
        if isSnapshot {
            Text("12:30")
                .font(.system(size: 12.5 * cs, weight: .semibold).monospacedDigit())
                .foregroundStyle(ConsoleModeSpec.theaterInk)
        } else {
            TimelineView(.periodic(from: Date(), by: 30)) { timeline in
                Text(Self.clockFormatter.string(from: timeline.date))
                    .font(.system(size: 12.5 * cs, weight: .semibold).monospacedDigit())
                    .foregroundStyle(ConsoleModeSpec.theaterInk)
            }
        }
    }

    // MARK: - Sub-Pane 0: Cinema Shelf

    private var cinemaShelfPane: some View {
        let actionPillHeight = (44.0 * cs).rounded()
        let tileWidth = viewport.consoleShelfTileWidth(forCount: shelfGames.count)
        let tileHeight = max(
            (ConsoleModeSpec.shelfTileHeight * cs).rounded(),
            min((viewport.size.height * 0.13).rounded(), (tileWidth / 2.65).rounded())
        )

        return VStack(spacing: 0) {
            Spacer(minLength: 20)

            if let game = activeGame {
                let heroInstall = activeShelfInstall
                let isInstallingFocused = heroInstall != nil
                let isPausedFocused = heroInstall?.isPaused == true
                let primaryIsSilk = !(isInstallingFocused && !isPausedFocused)
                let showSplitSize = !game.installed && !isInstallingFocused && GameLibraryItem.isConcreteSizeLabel(game.sizeLabel)

                // Hero Header Row: Locked Pure Game Logo + Compact 416pt Hero Lockup (Left) | Tight Action Pills (Right)
                HStack(alignment: .bottom, spacing: (24.0 * cs).rounded()) {
                    VStack(alignment: .leading, spacing: (8.0 * cs).rounded()) {
                        gameLogoLockup(game: game)

                        if let heroInstall {
                            consoleHeroInstallLockup(snapshot: heroInstall)
                                .transition(.opacity.combined(with: .offset(y: 6)))
                        }
                    }
                    .id(game.id)
                    .transition(.opacity)
                    .animation(isSnapshot ? nil : .easeOut(duration: 0.20), value: game.id)
                    .animation(isSnapshot ? nil : .spring(response: 0.32, dampingFraction: 0.84), value: isInstallingFocused)

                    Spacer(minLength: 20)

                    HStack(spacing: (10.0 * cs).rounded()) {
                        // Primary [A] Pill: Locked Hairline Split (Install | 64.5 GB) / Play / Pause / Resume (14pt/18pt tight padding)
                        Button {
                            if isInstallingFocused {
                                onTogglePauseInstall()
                            } else {
                                onPlayGame(game)
                            }
                        } label: {
                            HStack(spacing: (8.0 * cs).rounded()) {
                                ConsoleInputPromptView(
                                    glyph: .a,
                                    inputMode: activeInputMode,
                                    size: (19.0 * cs).rounded(),
                                    onLightSurface: primaryIsSilk
                                )
                                if isInstallingFocused {
                                    Text(isPausedFocused ? "Resume" : "Pause")
                                        .font(.system(size: 13.5 * cs, weight: primaryIsSilk ? .semibold : .medium))
                                } else if game.installed {
                                    Text("Play")
                                        .font(.system(size: 14.0 * cs, weight: .semibold, design: .rounded))
                                } else {
                                    Text("Install")
                                        .font(.system(size: 14.0 * cs, weight: .semibold, design: .rounded))
                                    if showSplitSize {
                                        Rectangle()
                                            .fill(ConsoleModeSpec.silkWhiteInk.opacity(0.16))
                                            .frame(width: 1, height: (14.0 * cs).rounded())
                                            .padding(.horizontal, 2)
                                        Text(game.sizeLabel)
                                            .font(.system(size: 12.5 * cs, weight: .medium, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(ConsoleModeSpec.silkWhiteInk.opacity(0.58))
                                    }
                                }
                            }
                            .foregroundStyle(primaryIsSilk ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk)
                            .padding(.leading, (14.0 * cs).rounded())
                            .padding(.trailing, (18.0 * cs).rounded())
                            .frame(height: actionPillHeight)
                            .background {
                                if primaryIsSilk {
                                    Capsule().fill(ConsoleModeSpec.silkWhiteFill)
                                } else {
                                    Capsule()
                                        .fill(ConsoleModeSpec.mattePillFill)
                                        .overlay(
                                            Capsule().strokeBorder(ConsoleModeSpec.mattePillBorder, lineWidth: 1)
                                        )
                                }
                            }
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))

                        // Secondary [X] Pill: Check <-> Flat Matte Monochrome Cancel (zero red hover)
                        Button {
                            if isInstallingFocused {
                                onCancelInstall()
                            } else {
                                onCheckGame(game)
                            }
                        } label: {
                            HStack(spacing: (8.0 * cs).rounded()) {
                                ConsoleInputPromptView(
                                    glyph: .x,
                                    inputMode: activeInputMode,
                                    size: (19.0 * cs).rounded(),
                                    onLightSurface: false
                                )
                                Text(isInstallingFocused ? "Cancel" : "Check")
                                    .font(.system(size: 13.5 * cs, weight: .medium))
                            }
                            .foregroundStyle(ConsoleModeSpec.theaterInk)
                            .padding(.leading, (14.0 * cs).rounded())
                            .padding(.trailing, (18.0 * cs).rounded())
                            .frame(height: actionPillHeight)
                            .background(
                                Capsule()
                                    .fill(ConsoleModeSpec.mattePillFill)
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(ConsoleModeSpec.mattePillBorder, lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))

                        // Flat matte obsidian Menu pill (opens Unified [M]enu)
                        Button {
                            toggleMenu(true)
                        } label: {
                            HStack(spacing: (8.0 * cs).rounded()) {
                                ConsoleInputPromptView(
                                    glyph: .y,
                                    inputMode: activeInputMode,
                                    size: (19.0 * cs).rounded(),
                                    onLightSurface: false
                                )
                                Text("Menu")
                                    .font(.system(size: 13.5 * cs, weight: .medium))
                            }
                            .foregroundStyle(ConsoleModeSpec.theaterInk)
                            .padding(.leading, (14.0 * cs).rounded())
                            .padding(.trailing, (18.0 * cs).rounded())
                            .frame(height: actionPillHeight)
                            .background(
                                Capsule()
                                    .fill(ConsoleModeSpec.mattePillFill)
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(ConsoleModeSpec.mattePillBorder, lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if !state.isMenuOpen, !showInstallCompletionBanner, let popupItem = activeConsolePopupItem {
                            consoleFlushPopupCard(popupItem)
                                .padding(.bottom, actionPillHeight + SteamNavyPopupSpec.consoleFlushLibraryGapAboveActions)
                        }
                    }
                    .padding(.bottom, 4)
                    .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.84), value: isInstallingFocused)
                    .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.84), value: isPausedFocused)
                }
                .padding(.bottom, (20.0 * cs).rounded())

                // Bottom Poster Shelf: exact 1/6th live display width scrolling smoothly across the full library
                if isSnapshot {
                    let windowRange = ConsoleModeSpec.snapshotShelfWindow(
                        gamesCount: shelfGames.count,
                        activeIndex: clampedShelfIndex
                    )
                    HStack(spacing: viewport.consoleShelfSpacing) {
                        ForEach(windowRange, id: \.self) { idx in
                            shelfTileColumn(
                                idx: idx,
                                item: shelfGames[idx],
                                tileWidth: tileWidth,
                                tileHeight: tileHeight
                            )
                        }
                        if windowRange.count < ConsoleModeSpec.shelfVisibleCount {
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.bottom, (16.0 * cs).rounded())
                } else {
                    ScrollViewReader { scrollProxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: viewport.consoleShelfSpacing) {
                                ForEach(Array(shelfGames.enumerated()), id: \.element.id) { idx, item in
                                    shelfTileColumn(
                                        idx: idx,
                                        item: item,
                                        tileWidth: tileWidth,
                                        tileHeight: tileHeight
                                    )
                                    .id(item.id)
                                }
                            }
                            .padding(.top, 12)
                            .padding(.bottom, 4)
                            .padding(.horizontal, 4)
                        }
                        .onChange(of: clampedShelfIndex) { _, nextIdx in
                            guard shelfGames.indices.contains(nextIdx) else { return }
                            withAnimation(.easeOut(duration: 0.22)) {
                                scrollProxy.scrollTo(shelfGames[nextIdx].id, anchor: .center)
                            }
                        }
                        .onAppear {
                            guard shelfGames.indices.contains(clampedShelfIndex) else { return }
                            scrollProxy.scrollTo(shelfGames[clampedShelfIndex].id, anchor: .center)
                        }
                    }
                    .padding(.top, -12)
                    .padding(.bottom, (12.0 * cs).rounded())
                }

                // Bottom Whisper Hints (Zero item counters, crisp 1D Browse + Push Down All Games)
                HStack {
                    HStack(spacing: (18.0 * cs).rounded()) {
                        HStack(spacing: (7.0 * cs).rounded()) {
                            ConsoleHorizontalBrowseBadge(isKeyboard: isUsingKeyboard, size: (18.0 * cs).rounded())
                            Text("Browse")
                                .font(.system(size: 11.5 * cs, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }

                        if !shelfGames.isEmpty {
                            Button {
                                openShelfDownAllGames()
                            } label: {
                                HStack(spacing: (7.0 * cs).rounded()) {
                                    ConsoleDownPromptBadge(isKeyboard: isUsingKeyboard, size: (18.0 * cs).rounded())
                                    Text("All Games")
                                        .font(.system(size: 11.5 * cs, weight: .medium))
                                        .foregroundStyle(ConsoleModeSpec.theaterMuted)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Open All Games")
                        }
                    }

                    Spacer()

                    Button(action: onExitConsoleMode) {
                        HStack(spacing: (8.0 * cs).rounded()) {
                            ConsoleInputPromptView(
                                glyph: .home,
                                inputMode: activeInputMode,
                                size: (18.0 * cs).rounded(),
                                onLightSurface: false,
                                compactKeyboard: true
                            )
                            Text("Exit Console")
                                .font(.system(size: 11.5 * cs, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, edgePadding)
        .padding(.bottom, (22.0 * cs).rounded())
    }

    // MARK: - Locked 02 Hero Lockup Telemetry (416pt Compact Bar Under Game Logo)

    private func consoleHeroInstallLockup(snapshot: ActiveInstallSnapshot) -> some View {
        VStack(spacing: (8.0 * cs).rounded()) {
            HStack(alignment: .bottom, spacing: (14.0 * cs).rounded()) {
                VStack(alignment: .leading, spacing: (2.0 * cs).rounded()) {
                    Text("\(snapshot.roundedPercent)%")
                        .font(.system(size: (28.0 * cs).rounded(), weight: .semibold, design: .rounded))
                        .tracking(-0.8 * cs)
                        .monospacedDigit()
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                        .lineLimit(1)

                    Text(snapshot.downloadedOfTotalLabel)
                        .font(.system(size: (11.5 * cs).rounded(), weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)

                FrostedSignalBarsView(
                    barCount: 20,
                    barMaxWidth: 3.6 * cs,
                    isAnimating: !snapshot.isPaused && !snapshot.isCompleted,
                    energy: (snapshot.isPaused || snapshot.isCompleted) ? 0.0 : 1.0
                )
                .frame(maxWidth: .infinity)
                .frame(height: (28.0 * cs).rounded())
                .animation(isSnapshot ? nil : .easeOut(duration: 0.28), value: snapshot.isPaused)

                VStack(alignment: .trailing, spacing: (2.0 * cs).rounded()) {
                    if snapshot.isPaused {
                        Text("Paused")
                            .font(.system(size: (13.5 * cs).rounded(), weight: .medium))
                            .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.74))
                            .lineLimit(1)
                    } else {
                        Text(snapshot.etaLabel)
                            .font(.system(size: (16.0 * cs).rounded(), weight: .medium, design: .rounded))
                            .tracking(-0.3 * cs)
                            .monospacedDigit()
                            .foregroundStyle(ConsoleModeSpec.theaterInk)
                            .lineLimit(1)

                        Text(snapshot.speedLabel)
                            .font(.system(size: (11.5 * cs).rounded(), weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(ConsoleModeSpec.theaterMuted)
                            .lineLimit(1)
                    }
                }
                .frame(minWidth: (68.0 * cs).rounded(), alignment: .trailing)
            }

            InstallSpecularTrackView(
                progress: snapshot.progress,
                isPaused: snapshot.isPaused,
                height: 2.5
            )
        }
        .frame(width: min((416.0 * cs).rounded(), max(300, viewport.size.width * 0.42)))
    }

    // MARK: - Locked 01 Shelf-Down All Games Grid (4-Column OLED Library Grid Inside Console Mode)

    private var localizedTriggerLabels: (left: String, right: String) {
        if isUsingKeyboard {
            return ("Q", "E")
        }
        let style = activeDevice?.effectivePromptStyle ?? promptStyle
        switch style {
        case .playstation:
            return ("L2", "R2")
        case .nintendo:
            return ("ZL", "ZR")
        case .xbox, .auto:
            return ("LT", "RT")
        }
    }

    private var consoleAllGamesPane: some View {
        let items = filteredAllGames
        let colCount = max(3, min(4, SteaMetalViewport.allGamesColumns(for: viewport.size.width - edgePadding * 2)))
        let columns = Array(
            repeating: GridItem(.flexible(minimum: 150), spacing: (15.0 * cs).rounded()),
            count: colCount
        )
        let clampedGridFocus = items.isEmpty ? 0 : max(0, min(items.count - 1, state.allGamesFocusIndex))
        let triggers = localizedTriggerLabels

        return VStack(spacing: 0) {
            // Top Toolbar: Gliding Filter Tube (All | Installed | Not Installed) + Flat Search Pill (Zero Item Counters)
            HStack(spacing: (16.0 * cs).rounded()) {
                HStack(spacing: (10.0 * cs).rounded()) {
                    ConsoleTriggerPromptPill(label: triggers.left, isKeyboard: isUsingKeyboard, scale: cs)

                    HStack(spacing: 2) {
                        ForEach(GameLibraryFilter.allCases) { option in
                            let isSelected = state.allGamesFilter == option
                            Button {
                                if isSnapshot {
                                    state.allGamesFilter = option
                                    state.allGamesFocusIndex = 0
                                } else {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                                        state.allGamesFilter = option
                                        state.allGamesFocusIndex = 0
                                    }
                                }
                            } label: {
                                Text(option.rawValue)
                                    .font(.system(size: 12.5 * cs, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterMuted)
                                    .padding(.horizontal, (14.0 * cs).rounded())
                                    .frame(height: (28.0 * cs).rounded())
                                    .background {
                                        if isSelected {
                                            Capsule()
                                                .fill(ConsoleModeSpec.silkWhiteFill)
                                                .matchedGeometryEffect(id: "consoleAllGamesFilterThumb", in: allGamesFilterNamespace)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.06))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                    )

                    ConsoleTriggerPromptPill(label: triggers.right, isKeyboard: isUsingKeyboard, scale: cs)
                }

                Spacer(minLength: 16)

                HStack(spacing: (9.0 * cs).rounded()) {
                    if isUsingKeyboard {
                        ConsoleTriggerPromptPill(label: "/", isKeyboard: true, scale: cs)
                    } else {
                        ConsoleInputPromptView(
                            glyph: .y,
                            inputMode: activeInputMode,
                            size: (18.0 * cs).rounded(),
                            onLightSurface: false,
                            compactKeyboard: true
                        )
                    }

                    ZStack(alignment: .leading) {
                        if state.allGamesSearchQuery.isEmpty {
                            Text("Search library")
                                .font(.system(size: 12.5 * cs, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.38))
                                .allowsHitTesting(false)
                        }
                        if !isSnapshot {
                            TextField("", text: $state.allGamesSearchQuery)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5 * cs, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterInk)
                                .focused($isAllGamesSearchFocused)
                        }
                    }

                    if !state.allGamesSearchQuery.isEmpty {
                        Button {
                            state.allGamesSearchQuery = ""
                            state.allGamesFocusIndex = 0
                        } label: {
                            Text("×")
                                .font(.system(size: 14 * cs, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, (12.0 * cs).rounded())
                .frame(width: (236.0 * cs).rounded(), height: (36.0 * cs).rounded())
                .background(
                    Capsule()
                        .fill(Color.white.opacity(isAllGamesSearchFocused ? 0.10 : 0.06))
                        .overlay(
                            Capsule().strokeBorder(
                                Color.white.opacity(isAllGamesSearchFocused ? 0.26 : 0.10),
                                lineWidth: 1
                            )
                        )
                )
                .onChange(of: state.allGamesSearchRequestID) { _, _ in
                    guard !isSnapshot else { return }
                    isAllGamesSearchFocused = true
                }
            }
            .padding(.top, (8.0 * cs).rounded())
            .padding(.bottom, (12.0 * cs).rounded())

            // 4-Column 16:10 OLED Poster Grid with Generous Inner Focus Padding + Smooth Bottom Fade Mask
            if items.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Text("No matching games in library")
                        .font(.system(size: 14 * cs, weight: .medium))
                        .foregroundStyle(ConsoleModeSpec.theaterMuted)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isSnapshot {
                snapshotConsoleAllGamesGrid(
                    items: items,
                    colCount: colCount,
                    clampedGridFocus: clampedGridFocus
                )
                .padding(.top, 10)
                .padding(.horizontal, 8)
                .padding(.bottom, 34)
                .padding(.horizontal, -8)
                .padding(.top, -6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: 0.86),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVGrid(columns: columns, spacing: (15.0 * cs).rounded()) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { gridIdx, entry in
                                consoleAllGamesCard(
                                    entry: entry,
                                    gridIdx: gridIdx,
                                    isFocused: gridIdx == clampedGridFocus
                                )
                                .id(entry.id)
                            }
                        }
                        .padding(.top, 10)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 34)
                    }
                    .padding(.horizontal, -8)
                    .padding(.top, -6)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.86),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onChange(of: clampedGridFocus) { _, nextIdx in
                        guard !isSnapshot, items.indices.contains(nextIdx) else { return }
                        withAnimation(.easeOut(duration: 0.20)) {
                            scrollProxy.scrollTo(items[nextIdx].id, anchor: .center)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Bottom Whisper Bar: Vector 4-Way Navigate + (A) Open + (B) Cinema Shelf | (Home) Exit Console
            HStack {
                HStack(spacing: (18.0 * cs).rounded()) {
                    HStack(spacing: (7.0 * cs).rounded()) {
                        ConsoleFourWayPromptBadge(isKeyboard: isUsingKeyboard, size: (19.0 * cs).rounded())
                        Text("Navigate")
                    }

                    HStack(spacing: (7.0 * cs).rounded()) {
                        ConsoleInputPromptView(
                            glyph: .a,
                            inputMode: activeInputMode,
                            size: (18.0 * cs).rounded(),
                            onLightSurface: false,
                            compactKeyboard: true
                        )
                        Text("Open")
                    }

                    Button {
                        closeShelfDownAllGames()
                    } label: {
                        HStack(spacing: (7.0 * cs).rounded()) {
                            ConsoleInputPromptView(
                                glyph: .b,
                                inputMode: activeInputMode,
                                size: (18.0 * cs).rounded(),
                                onLightSurface: false,
                                compactKeyboard: true
                            )
                            Text("Cinema Shelf")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button(action: onExitConsoleMode) {
                    HStack(spacing: (8.0 * cs).rounded()) {
                        ConsoleInputPromptView(
                            glyph: .home,
                            inputMode: activeInputMode,
                            size: (18.0 * cs).rounded(),
                            onLightSurface: false,
                            compactKeyboard: true,
                            useDesktopShortcut: true
                        )
                        Text("Exit Console")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 11.5 * cs, weight: .medium))
            .foregroundStyle(ConsoleModeSpec.theaterMuted)
            .padding(.top, (8.0 * cs).rounded())
        }
        .padding(.horizontal, edgePadding)
        .padding(.bottom, (18.0 * cs).rounded())
        .onAppear {
            if state.allGamesColumns != colCount {
                state.allGamesColumns = colCount
            }
        }
        .onChange(of: colCount) { _, nextCols in
            if state.allGamesColumns != nextCols {
                state.allGamesColumns = nextCols
            }
        }
    }

    private func snapshotConsoleAllGamesGrid(
        items: [IndexedGameLibraryItem],
        colCount: Int,
        clampedGridFocus: Int
    ) -> some View {
        let rows = stride(from: 0, to: items.count, by: colCount).map { start in
            Array(items[start..<min(start + colCount, items.count)])
        }
        return VStack(spacing: (15.0 * cs).rounded()) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, row in
                HStack(spacing: (15.0 * cs).rounded()) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { colIdx, entry in
                        let gridIdx = rowIdx * colCount + colIdx
                        consoleAllGamesCard(
                            entry: entry,
                            gridIdx: gridIdx,
                            isFocused: gridIdx == clampedGridFocus
                        )
                        .frame(maxWidth: .infinity)
                    }
                    if row.count < colCount {
                        ForEach(0..<(colCount - row.count), id: \.self) { _ in
                            Color.clear
                                .aspectRatio(16.0 / 10.0, contentMode: .fit)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    private func consoleAllGamesCard(
        entry: IndexedGameLibraryItem,
        gridIdx: Int,
        isFocused: Bool
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let cardInstall: ActiveInstallSnapshot? = {
            guard let activeInstall, !activeInstall.isCompleted, activeInstall.game.id == entry.game.id else {
                return nil
            }
            return activeInstall
        }()

        return Button {
            if isFocused {
                selectShelfGame(entry.index)
                closeShelfDownAllGames()
            } else {
                if isSnapshot {
                    state.allGamesFocusIndex = gridIdx
                } else {
                    withAnimation(.easeOut(duration: 0.18)) {
                        state.allGamesFocusIndex = gridIdx
                    }
                }
            }
        } label: {
            ZStack(alignment: .bottom) {
                heroArtworkImage(for: entry.game)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let cardInstall {
                    ProgressiveClarityFrostOverlay(
                        game: entry.game,
                        progress: cardInstall.progress,
                        isPaused: cardInstall.isPaused,
                        blurRadius: 4.5
                    )
                }

                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0x050609, opacity: 0.06), location: 0.0),
                        .init(color: Color(hex: 0x050609, opacity: 0.22), location: 0.52),
                        .init(color: Color(hex: 0x050609, opacity: 0.92), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack(spacing: 8) {
                    Text(entry.game.title)
                        .font(.system(size: 13.5 * cs, weight: .semibold, design: .rounded))
                        .tracking(-0.22 * cs)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let cardInstall {
                        Text(cardInstall.isPaused ? "Paused" : "\(cardInstall.roundedPercent)%")
                            .font(.system(size: 11 * cs, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 9)
                            .frame(height: 22)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                    }
                }
                .padding(.horizontal, 13)
                .padding(.bottom, cardInstall != nil ? 14 : 12)

                if let cardInstall {
                    InstallSpecularTrackView(
                        progress: cardInstall.progress,
                        isPaused: cardInstall.isPaused,
                        height: 2.0
                    )
                    .padding(.horizontal, 13)
                    .padding(.bottom, 6)
                }
            }
            .aspectRatio(16.0 / 10.0, contentMode: .fit)
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    isFocused ? Color.white : Color.white.opacity(0.10),
                    lineWidth: isFocused ? 2.0 : 1.5
                )
            )
            .scaleEffect(isFocused ? 1.015 : 1.0)
            .offset(y: isFocused ? -4 : 0)
            .shadow(color: Color.black.opacity(isFocused ? 0.62 : 0.0), radius: isFocused ? 16 : 0, x: 0, y: isFocused ? 10 : 0)
            .zIndex(isFocused ? 3 : 1)
            .animation(isSnapshot ? nil : .easeOut(duration: 0.20), value: isFocused)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.game.title)
    }

    private func openShelfDownAllGames() {
        if isSnapshot {
            state.openAllGames(focusedIndex: clampedShelfIndex)
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                state.openAllGames(focusedIndex: clampedShelfIndex)
            }
        }
    }

    private func closeShelfDownAllGames() {
        isAllGamesSearchFocused = false
        if isSnapshot {
            state.closeAllGames()
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                state.closeAllGames()
            }
        }
    }

    @ViewBuilder
    private func gameLogoLockup(game: GameLibraryItem) -> some View {
        if !isSnapshot,
           let logoURL = game.localLogoURL,
           let nsImage = SteamImageCache.shared.trimmedLogoImage(for: logoURL) {
            let displaySize = SteamImageCache.opticalLogoSize(
                for: nsImage.size,
                maxWidth: (440.0 * cs).rounded(),
                minHeight: (54.0 * cs).rounded(),
                maxHeight: (82.0 * cs).rounded(),
                targetArea: 19_000.0 * cs * cs
            )
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: displaySize.width, height: displaySize.height, alignment: .leading)
                .shadow(color: Color.black.opacity(0.65), radius: 12, x: 0, y: 4)
        } else {
            Text(game.title)
                .font(.system(size: 40.0 * cs, weight: .bold, design: .rounded))
                .tracking(-1.0 * cs)
                .foregroundStyle(ConsoleModeSpec.theaterInk)
                .lineLimit(1)
        }
    }

    private func shelfTileColumn(
        idx: Int,
        item: GameLibraryItem,
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> some View {
        let isFocused = idx == clampedShelfIndex
        return VStack(spacing: (6.0 * cs).rounded()) {
            Button {
                selectShelfGame(idx)
            } label: {
                shelfPosterTile(item: item, isFocused: isFocused, tileHeight: tileHeight)
            }
            .buttonStyle(.plain)

            // Thin white indicator pip underneath focused tile
            Capsule()
                .fill(Color.white)
                .frame(width: isFocused ? (24.0 * cs).rounded() : 0, height: 2.5)
                .opacity(isFocused ? 0.92 : 0)
                .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: isFocused)
        }
        .frame(width: tileWidth, alignment: .center)
    }

    private func shelfPosterTile(item: GameLibraryItem, isFocused: Bool, tileHeight: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: ConsoleModeSpec.shelfTileRadius, style: .continuous)
        let tileInstall: ActiveInstallSnapshot? = {
            guard let activeInstall, !activeInstall.isCompleted, activeInstall.game.id == item.id, !isFocused else {
                return nil
            }
            return activeInstall
        }()

        return ZStack(alignment: .bottomLeading) {
            Group {
                if !isSnapshot, let headerURL = item.localHeaderURL, let nsImage = SteamImageCache.shared.image(for: headerURL) {
                    Color.clear
                        .overlay {
                            Image(nsImage: nsImage)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipped()
                } else {
                    GameCoverArtView(game: item)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: tileHeight)
            .clipped()

            if let tileInstall {
                ProgressiveClarityFrostOverlay(
                    game: item,
                    progress: tileInstall.progress,
                    isPaused: tileInstall.isPaused,
                    blurRadius: 3.5
                )
            }

            if isFocused {
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(0.20), location: 0.0),
                        .init(color: Color.clear, location: 0.36)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            // Subtle title caption on procedural fallback tiles for instant shelf clarity
            if isSnapshot || item.localHeaderURL == nil {
                LinearGradient(
                    stops: [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color.black.opacity(0.72), location: 1.0)
                    ],
                    startPoint: .center,
                    endPoint: .bottom
                )
                Text(item.title)
                    .font(.system(size: 11 * cs, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(isFocused ? 0.96 : 0.78))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.bottom, tileInstall != nil ? 12 : 8)
            }

            if let tileInstall {
                InstallSpecularTrackView(
                    progress: tileInstall.progress,
                    isPaused: tileInstall.isPaused,
                    height: 2.0
                )
                .padding(.horizontal, 9)
                .padding(.bottom, 6)
            }
        }
        .frame(height: tileHeight)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                isFocused ? Color.white : Color.white.opacity(0.14),
                lineWidth: isFocused ? 2.0 : 1.5
            )
        )
        .opacity(isFocused ? 1.0 : 0.66)
        .scaleEffect(isFocused ? 1.04 : 0.985)
        .offset(y: isFocused ? -4 : 0)
        .zIndex(isFocused ? 4 : 1)
        .animation(isSnapshot ? nil : .easeOut(duration: 0.20), value: isFocused)
    }

    // MARK: - Sub-Pane 1: Locked Console Mode Performance (`01 Pure Floating`, Zero Card Boxes)

    private var consolePerformancePane: some View {
        VStack(spacing: 16) {
            ZStack {
                switch state.performanceSubTab {
                case .live:
                    consolePerformanceLivePane
                        .transition(Self.fastCrossfadeTransition)
                case .background:
                    consolePerformanceBackgroundPane
                        .transition(Self.fastCrossfadeTransition)
                case .logs:
                    consolePerformanceLogsPane
                        .transition(Self.fastCrossfadeTransition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(isSnapshot ? nil : .easeOut(duration: 0.22), value: state.performanceSubTab)

            // Bottom HUD Bar: D-Pad + Spring-Sliding Silk-White Sub-Tab Pill | Menu + Exit Console
            HStack(spacing: 16) {
                HStack(spacing: 10) {
                    ConsoleInputPromptView(glyph: .dpad, inputMode: activeInputMode, size: 18, onLightSurface: false, compactKeyboard: true)

                    HStack(spacing: 4) {
                        ForEach(PerformanceSubTab.allCases, id: \.self) { subTab in
                            let isSelected = state.performanceSubTab == subTab
                            Button {
                                selectPerformanceSubTab(subTab)
                            } label: {
                                Text(subTab.rawValue)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(
                                        isSelected
                                            ? ConsoleModeSpec.silkWhiteInk
                                            : ConsoleModeSpec.theaterInk.opacity(0.56)
                                    )
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background {
                                        if isSelected {
                                            Capsule()
                                                .fill(ConsoleModeSpec.silkWhiteFill)
                                                .matchedGeometryEffect(
                                                    id: "consolePerfSubThumb",
                                                    in: perfSubPillNamespace
                                                )
                                        }
                                    }
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.06))
                            .overlay(Capsule().strokeBorder(ConsoleModeSpec.hairline, lineWidth: 1))
                    )
                }

                Spacer()

                consoleUtilityRightHints
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: utilityContentMaxWidth)
        .padding(.horizontal, edgePadding)
        .padding(.top, (16.0 * cs).rounded())
        .padding(.bottom, (22.0 * cs).rounded())
    }

    private var consolePerformanceLivePane: some View {
        let trackColor = Color.white.opacity(0.11)
        return VStack(spacing: 0) {
            Spacer(minLength: 8)

            // Top Split: Left Hero Tick Dial (scaled 168x140) | Right Game Header + Living Wave
            HStack(alignment: .center, spacing: (36.0 * cs).rounded()) {
                VStack(spacing: 6) {
                    PerformanceHeroTickDialView(
                        fillFraction: perfDialFill,
                        accent: perfAccent,
                        trackColor: trackColor,
                        valueText: hasLiveSession ? "\(liveFPS)" : "00",
                        numericValue: hasLiveSession ? Double(liveFPS) : nil,
                        unitText: hasLiveSession ? "FPS" : "IDLE",
                        ink: hasLiveSession ? ConsoleModeSpec.theaterInk : ConsoleModeSpec.theaterMuted,
                        mutedInk: ConsoleModeSpec.theaterMuted,
                        dialWidth: (168.0 * cs).rounded(),
                        dialHeight: (140.0 * cs).rounded(),
                        valueSize: (48.0 * cs).rounded(),
                        unitSize: 10.5 * cs,
                        isSnapshot: isSnapshot
                    )
                    .animation(isSnapshot ? nil : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.68), value: perfDialFill)

                    Text(perfVerdictLabel)
                        .font(.system(size: 11 * max(0.92, cs), weight: .semibold, design: .rounded))
                        .tracking(1.76)
                        .foregroundStyle(perfAccent)
                }
                .frame(width: (280.0 * cs).rounded())

                VStack(alignment: .leading, spacing: (14.0 * cs).rounded()) {
                    HStack(alignment: .bottom, spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hasLiveSession ? (activeGame?.title ?? "Active Session") : "No Game Running")
                                .font(.system(size: 17 * max(0.92, cs), weight: .semibold, design: .rounded))
                                .tracking(-0.34)
                                .foregroundStyle(ConsoleModeSpec.theaterInk)
                                .lineLimit(1)

                            Text(perfPresetSubtitle)
                                .font(.system(size: 12 * max(0.92, cs), weight: .regular))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 12)

                        if hasLiveSession {
                            HStack(spacing: 0) {
                                Text("1% Low \(low1PctFPS) · ")
                                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
                                Text(perfStutterLabel)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(perfStutterColor)
                                Text(String(format: " · %.1f ms", frametimeMetrics.avgMs))
                                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
                            }
                            .font(.system(size: 12.5 * max(0.92, cs), weight: .regular).monospacedDigit())
                        } else {
                            Text("Standing by")
                                .font(.system(size: 12.5 * max(0.92, cs), weight: .regular))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }
                    }

                    PerformanceLiveWaveCanvas(
                        fpsSamples: fpsSamples,
                        averageFPS: liveFPS,
                        accent: hasLiveSession ? perfAccent : ConsoleModeSpec.okEmerald,
                        referenceLineColor: Color.white.opacity(0.13),
                        labelColor: Color.white.opacity(0.42)
                    )
                    .frame(height: (116.0 * cs).rounded())
                }
                .frame(maxWidth: .infinity)
            }

            Spacer(minLength: 12)

            Rectangle()
                .fill(ConsoleModeSpec.hairline)
                .frame(height: 1)

            // Bottom 4 Floating Open-Arc Hardware Dials (GPU, CPU, Memory, Thermal)
            HStack(spacing: (24.0 * cs).rounded()) {
                PerformanceMiniDialView(
                    label: "GPU",
                    valueText: "\(gpuPercent)%",
                    unitText: nil,
                    subtitle: "\(hardware.gpuCores)-Core \(hardware.family.rawValue)",
                    fillFraction: Double(gpuPercent) / 100.0,
                    accent: gpuAccent,
                    trackColor: trackColor,
                    valueColor: ConsoleModeSpec.theaterInk,
                    ink: ConsoleModeSpec.theaterInk,
                    mutedInk: ConsoleModeSpec.theaterMuted,
                    scale: cs
                )
                .frame(maxWidth: .infinity)

                PerformanceMiniDialView(
                    label: "CPU",
                    valueText: "\(cpuPercent)%",
                    unitText: nil,
                    subtitle: "\(hardware.performanceCores)P + \(hardware.efficiencyCores)E Cores",
                    fillFraction: Double(cpuPercent) / 100.0,
                    accent: ConsoleModeSpec.blueAccent,
                    trackColor: trackColor,
                    valueColor: ConsoleModeSpec.theaterInk,
                    ink: ConsoleModeSpec.theaterInk,
                    mutedInk: ConsoleModeSpec.theaterMuted,
                    scale: cs
                )
                .frame(maxWidth: .infinity)

                PerformanceMiniDialView(
                    label: "Memory",
                    valueText: String(format: "%.1f", telemetry.memoryUsedGB),
                    unitText: "GB",
                    subtitle: "of \(hardware.unifiedMemoryGB) GB",
                    fillFraction: telemetry.memoryUsedFraction,
                    accent: memoryAccent,
                    trackColor: trackColor,
                    valueColor: memoryTight ? ConsoleModeSpec.amberAccent : ConsoleModeSpec.theaterInk,
                    ink: ConsoleModeSpec.theaterInk,
                    mutedInk: ConsoleModeSpec.theaterMuted,
                    scale: cs
                )
                .frame(maxWidth: .infinity)

                PerformanceMiniDialView(
                    label: "Thermal",
                    valueText: thermalTitle,
                    unitText: nil,
                    subtitle: thermalSubtitle,
                    fillFraction: thermalFill,
                    accent: thermalColor,
                    trackColor: trackColor,
                    valueColor: thermalColor,
                    ink: ConsoleModeSpec.theaterInk,
                    mutedInk: ConsoleModeSpec.theaterMuted,
                    scale: cs
                )
                .frame(maxWidth: .infinity)
            }
            .padding(.top, (22.0 * cs).rounded())
            .padding(.bottom, 6)
        }
    }

    private var consolePerformanceBackgroundPane: some View {
        let activeCount = backgroundTasks.filter(\.isActive).count
        return VStack(spacing: 0) {
            Spacer(minLength: 8)

            HStack {
                Text("RUNNING SERVICES")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(1.54)
                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
                Spacer()
                Text("\(activeCount) ACTIVE · \(String(format: "%.1f", telemetry.memoryUsedGB)) GB UNIFIED")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(1.2)
                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
            }
            .padding(.bottom, 12)

            Rectangle()
                .fill(ConsoleModeSpec.hairline)
                .frame(height: 1)

            VStack(spacing: 0) {
                ForEach(Array(backgroundTasks.enumerated()), id: \.element.id) { idx, task in
                    if idx > 0 {
                        Rectangle()
                            .fill(ConsoleModeSpec.hairline)
                            .frame(height: 1)
                    }
                    HStack(spacing: 24) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(task.name)
                                .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                                .tracking(-0.23)
                                .foregroundStyle(ConsoleModeSpec.theaterInk)
                                .lineLimit(1)
                            Text(task.detail)
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 16)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(task.stateLabel.uppercased())
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(1.32)
                                .foregroundStyle(task.isActive ? ConsoleModeSpec.okEmerald : ConsoleModeSpec.theaterMuted)
                            Text(formatConsoleTaskStats(task))
                                .font(.system(size: 12.5, weight: .regular).monospacedDigit())
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }
                    }
                    .padding(.vertical, 16)
                }
            }

            Spacer(minLength: 8)
        }
    }

    private var consolePerformanceLogsPane: some View {
        let entries = logStore.entries(newestFirst: true)
        return VStack(spacing: 0) {
            Spacer(minLength: 8)

            HStack {
                Text("LIVE SESSION LOG")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(1.54)
                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
                Spacer()
                Text("\(entries.count) RECENT EVENTS")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(1.54)
                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
            }
            .padding(.bottom, 12)

            Rectangle()
                .fill(ConsoleModeSpec.hairline)
                .frame(height: 1)

            if entries.isEmpty {
                Text("No session events recorded yet")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(ConsoleModeSpec.theaterMuted)
                    .padding(.vertical, 48)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.prefix(6).enumerated()), id: \.element.id) { idx, entry in
                        if idx > 0 {
                            Rectangle()
                                .fill(ConsoleModeSpec.hairline)
                                .frame(height: 1)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 20) {
                            Text(Self.logTimeFormatter.string(from: entry.timestamp))
                                .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                                .frame(width: 62, alignment: .leading)

                            Text(consoleLogCategoryLabel(entry.category))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(consoleLogCategoryColor(entry.level))
                                .frame(width: 88, alignment: .leading)

                            Text(entry.message)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.88))
                                .lineLimit(1)

                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 14)
                    }
                }
            }

            Spacer(minLength: 8)
        }
    }

    private func formatConsoleTaskStats(_ task: BackgroundTaskUsage) -> String {
        if task.memoryMB >= 1024 {
            return String(format: "%.1f%% · %.1f GB", task.cpuPercent, task.memoryMB / 1024.0)
        }
        return String(format: "%.1f%% · %.0f MB", task.cpuPercent, task.memoryMB)
    }

    private func consoleLogCategoryLabel(_ category: SteaMetalLogCategory) -> String {
        switch category {
        case .controller: return "Controllers"
        case .updater: return "Updates"
        case .playability: return "System"
        default: return category.rawValue
        }
    }

    private func consoleLogCategoryColor(_ level: SteaMetalLogLevel) -> Color {
        switch level {
        case .notice: return ConsoleModeSpec.blueAccent
        case .warning: return ConsoleModeSpec.amberAccent
        case .error: return ConsoleModeSpec.coralAccent
        case .info: return ConsoleModeSpec.theaterMuted
        }
    }

    // MARK: - Sub-Pane 2: Console Mode System (Synced 03 Monochrome Editorial 2-Column + Full D-Pad Control)

    private var isConsoleLiveUpdateInFlight: Bool {
        if case .checking = updateChecker.status { return true }
        if case .downloading = updateChecker.status { return true }
        if case .verifying = updateChecker.status { return true }
        if case .checking = effectiveUpdateStage { return true }
        if case .installing = effectiveUpdateStage { return true }
        return false
    }

    private var consoleSystemPane: some View {
        let portraitImage = MacHardwareArtwork.shared.portrait(forModelIdentifier: deviceIdentity.modelIdentifier)
        let cleanHeadline = SystemStageView.cleanDeviceHeadline(
            from: deviceIdentity.displayName,
            chipName: hardware.chipName
        )
        let storageFreeGB = Int(hardware.availableStorageGB.rounded())
        let chipValue = "\(hardware.chipName) (\(hardware.gpuCores)-Core GPU)"
        let railWidth = max(224, min(286, (256.0 * cs).rounded()))
        let columnGap = max(26, min(48, (36.0 * cs).rounded()))

        return VStack(spacing: 12) {
            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: columnGap) {
                // Left Hardware Rail: Retina Mac Portrait + Clean Headline + 5-Row Hairline Spec Ledger
                VStack(spacing: 0) {
                    Image(nsImage: portraitImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: (172.0 * cs).rounded())
                        .shadow(color: Color.black.opacity(0.60), radius: 22, x: 0, y: 12)
                        .accessibilityLabel(cleanHeadline)

                    Text(cleanHeadline)
                        .font(.system(size: 20 * max(0.92, cs), weight: .semibold, design: .rounded))
                        .tracking(-0.5)
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                        .padding(.top, (14.0 * cs).rounded())

                    VStack(spacing: 0) {
                        consoleHardwareLedgerRow(label: "Chip", value: chipValue)
                        consoleHardwareLedgerRow(label: "Memory", value: "\(hardware.unifiedMemoryGB) GB Unified")
                        consoleHardwareLedgerRow(label: "Storage", value: "\(storageFreeGB) GB Free")
                        consoleHardwareLedgerRow(label: "macOS", value: deviceIdentity.macOSDisplayVersion)
                        consoleHardwareLedgerRow(label: "SteaMetal", value: "v\(updateChecker.currentVersion)")
                    }
                    .padding(.top, (18.0 * cs).rounded())
                }
                .frame(width: railWidth)

                // Soft Vertical Hairline Divider
                Rectangle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color.clear, location: 0.0),
                                .init(color: Color.white.opacity(0.10), location: 0.14),
                                .init(color: Color.white.opacity(0.10), location: 0.86),
                                .init(color: Color.clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 1)
                    .frame(maxHeight: (360.0 * cs).rounded())

                // Right Editorial Settings Column (Strict Top-to-Bottom D-Pad Order: Steam -> Updates -> GPU Guard -> Graphics Engine -> Shader Cache)
                VStack(alignment: .leading, spacing: (16.0 * cs).rounded()) {
                    VStack(alignment: .leading, spacing: 2) {
                        consoleSystemSectionHeader("STEAM")
                        consoleSteamAccountRow
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        consoleSystemSectionHeader("APPLICATION")
                        consoleUpdatesSystemRow
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        consoleSystemSectionHeader("ENGINE & PERFORMANCE")
                        consoleGpuGuardSystemRow
                        consoleSystemRowHairline
                        consoleGraphicsEngineSystemRow
                        consoleSystemRowHairline
                        consoleShaderCacheSystemRow
                    }
                }
                .frame(maxWidth: (560.0 * cs).rounded(), alignment: .leading)
                .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.82), value: state.focusedSystemRow)
            }
            .frame(maxWidth: (900.0 * cs).rounded())

            Spacer(minLength: 0)

            // Bottom HUD Bar: D-Pad Navigate + A/Return Select | Menu + Exit Console
            HStack(spacing: 16) {
                HStack(spacing: 20) {
                    HStack(spacing: 6) {
                        ConsoleInputPromptView(glyph: .dpad, inputMode: activeInputMode, size: (18.0 * cs).rounded(), onLightSurface: false, compactKeyboard: true, verticalArrows: true)
                        Text("Navigate")
                    }

                    Button {
                        activateConsoleSystemRowWithMotion(state.focusedSystemRow)
                    } label: {
                        HStack(spacing: 6) {
                            ConsoleInputPromptView(glyph: .a, inputMode: activeInputMode, size: (16.0 * cs).rounded(), onLightSurface: false, compactKeyboard: true)
                            Text("Select")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if let onSyncLibrary {
                        Button(action: onSyncLibrary) {
                            HStack(spacing: 6) {
                                ConsoleInputPromptView(glyph: .x, inputMode: activeInputMode, size: (16.0 * cs).rounded(), onLightSurface: false, compactKeyboard: true)
                                Text(isLibrarySyncing ? "Syncing" : "Resync Steam")
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .font(.system(size: 11.5 * max(0.92, cs), weight: .medium))
                .foregroundStyle(ConsoleModeSpec.theaterMuted)

                Spacer()

                consoleUtilityRightHints
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: utilityContentMaxWidth)
        .padding(.horizontal, edgePadding)
        .padding(.top, (10.0 * cs).rounded())
        .padding(.bottom, (22.0 * cs).rounded())
    }

    private func consoleHardwareLedgerRow(label: String, value: String) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            HStack(spacing: 10) {
                Text(label)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.42))
                Spacer(minLength: 8)
                Text(value)
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.vertical, 8.5)
        }
    }

    private func consoleSystemSectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(1.1)
            .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.40))
            .padding(.horizontal, 12)
            .padding(.bottom, 4)
    }

    private var consoleSystemRowHairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
            .padding(.horizontal, 12)
    }

    private var consoleSteamAccountRow: some View {
        let handle = signedInAccountName ?? "Steam Library"
        let subtitle = games.isEmpty
            ? "Synced with your local Steam library"
            : "\(games.count) \(games.count == 1 ? "game" : "games") synced"

        return consoleSystemFocusContainer(row: .steamAccount) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(handle)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .tracking(-0.2)
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.42))
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                SteaMetalPerimeterTracePill(
                    label: isLibrarySyncing ? "Syncing" : "Resync",
                    isTracing: isLibrarySyncing,
                    isBlueAccent: false,
                    minWidth: 82,
                    action: {
                        state.systemFocusIndex = ConsoleSystemRow.steamAccount.rawValue
                        onActivateSystemRow(.steamAccount)
                    }
                )
            }
        }
    }

    private var consoleUpdatesSystemRow: some View {
        let resolved = SystemStageView.resolveUpdateDisplay(
            checkerStatus: updateChecker.status,
            stageOverride: effectiveUpdateStage
        )
        let isTracing: Bool = {
            switch consoleUpdateChoreoPhase {
            case .tracingCheck, .tracingUpdate: return true
            case .idle: return resolved.isTracing
            case .fadingOutStatus, .settlingStatus: return false
            }
        }()
        let pillLabel: String = {
            switch consoleUpdateChoreoPhase {
            case .tracingCheck: return "Checking"
            case .tracingUpdate: return "Updating"
            case .fadingOutStatus, .settlingStatus, .idle: return resolved.actionTitle
            }
        }()
        let pillIsBlue: Bool = {
            switch consoleUpdateChoreoPhase {
            case .tracingUpdate: return true
            case .tracingCheck: return false
            case .fadingOutStatus, .settlingStatus, .idle: return resolved.isBluePill
            }
        }()
        let showStatus = isConsoleUpdateStatusVisible && !isTracing && !resolved.statusText.isEmpty

        return consoleSystemFocusContainer(row: .updates) {
            HStack(spacing: 14) {
                Text("Updates")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .tracking(-0.2)
                    .foregroundStyle(ConsoleModeSpec.theaterInk)
                    .lineLimit(1)

                Spacer(minLength: 12)

                HStack(spacing: 12) {
                    Text(resolved.statusText)
                        .font(.system(size: 12.5, weight: resolved.isBlueStatus ? .semibold : .regular).monospacedDigit())
                        .foregroundStyle(resolved.isBlueStatus ? ConsoleModeSpec.blueAccent : ConsoleModeSpec.theaterInk.opacity(0.56))
                        .lineLimit(1)
                        .opacity(showStatus ? 1.0 : 0.0)
                        .animation(isSnapshot ? nil : .easeInOut(duration: 0.16), value: showStatus)

                    SteaMetalPerimeterTracePill(
                        label: pillLabel,
                        isTracing: isTracing,
                        isBlueAccent: pillIsBlue,
                        minWidth: 82,
                        action: {
                            state.systemFocusIndex = ConsoleSystemRow.updates.rawValue
                            triggerConsoleChoreographedUpdate()
                        }
                    )
                }
            }
        }
    }

    private var consoleGpuGuardSystemRow: some View {
        consoleSystemFocusContainer(row: .gpuGuard) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GPU Guard")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .tracking(-0.2)
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                    Text("Frees background VRAM before launching games")
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.42))
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

                Button {
                    state.systemFocusIndex = ConsoleSystemRow.gpuGuard.rawValue
                    onActivateSystemRow(.gpuGuard)
                } label: {
                    ZStack(alignment: isGpuGuardEnabled ? .trailing : .leading) {
                        Capsule()
                            .fill(isGpuGuardEnabled ? Color.white.opacity(0.24) : Color.white.opacity(0.08))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(isGpuGuardEnabled ? 0.28 : 0.12), lineWidth: 1)
                            )
                            .frame(width: 44, height: 24)

                        Circle()
                            .fill(isGpuGuardEnabled ? Color.white : Color.white.opacity(0.54))
                            .frame(width: 18, height: 18)
                            .padding(.horizontal, 3)
                    }
                    .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.78), value: isGpuGuardEnabled)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("GPU Guard")
                .accessibilityValue(isGpuGuardEnabled ? "On" : "Off")
            }
        }
    }

    private var consoleGraphicsEngineSystemRow: some View {
        consoleSystemFocusContainer(row: .graphicsEngine) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Graphics Engine")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .tracking(-0.2)
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                    Text("DirectX-to-Metal translation backend")
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.42))
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

                HStack(spacing: 0) {
                    ForEach(SystemStageView.engineOptions, id: \.engine) { option in
                        let isSelected = state.graphicsEngine == option.engine
                        Button {
                            state.systemFocusIndex = ConsoleSystemRow.graphicsEngine.rawValue
                            if let onSelectGraphicsEngine {
                                onSelectGraphicsEngine(option.engine)
                            } else {
                                state.graphicsEngine = option.engine
                            }
                        } label: {
                            Text(option.label)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                                .foregroundStyle(isSelected ? ConsoleModeSpec.theaterInk : ConsoleModeSpec.theaterMuted)
                                .padding(.horizontal, 11)
                                .frame(height: 26)
                                .background {
                                    if isSelected {
                                        Capsule()
                                            .fill(Color.white.opacity(0.16))
                                            .matchedGeometryEffect(id: "consoleEngineThumb", in: consoleEngineTubeNamespace)
                                    }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.055))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                )
                .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.78), value: state.graphicsEngine)
            }
        }
    }

    private var consoleShaderCacheSystemRow: some View {
        let displayText: String = {
            if let drained = consoleDisplayedShaderCacheGB {
                return SystemStageView.formatShaderCacheGB(drained)
            }
            return state.shaderCacheCleared ? "0.0 GB" : state.shaderCacheSizeLabel
        }()

        return consoleSystemFocusContainer(row: .shaderCache) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Shader Cache")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .tracking(-0.2)
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                    Text("Pre-compiled Metal pipelines for zero stutter")
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.42))
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

                HStack(spacing: 12) {
                    Text(displayText)
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(state.shaderCacheCleared ? 0.42 : 0.62))
                        .lineLimit(1)

                    SteaMetalPerimeterTracePill(
                        label: isConsoleClearingShaderCache ? "Clearing" : "Clear",
                        isTracing: isConsoleClearingShaderCache,
                        isBlueAccent: false,
                        isDisabled: state.shaderCacheCleared,
                        minWidth: 82,
                        action: {
                            state.systemFocusIndex = ConsoleSystemRow.shaderCache.rawValue
                            triggerConsoleClearShaderCache()
                        }
                    )
                }
            }
        }
    }

    private func consoleSystemFocusContainer<Content: View>(
        row: ConsoleSystemRow,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isFocused = state.focusedSystemRow == row
        return content()
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background {
                if isFocused {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.085))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                        )
                        .matchedGeometryEffect(id: "consoleSysFocusBar", in: systemFocusNamespace)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onTapGesture {
                if isSnapshot {
                    state.systemFocusIndex = row.rawValue
                } else {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        state.systemFocusIndex = row.rawValue
                    }
                }
            }
    }

    private func activateConsoleSystemRowWithMotion(_ row: ConsoleSystemRow) {
        switch row {
        case .steamAccount:
            onActivateSystemRow(.steamAccount)
        case .updates:
            triggerConsoleChoreographedUpdate()
        case .shaderCache:
            triggerConsoleClearShaderCache()
        case .gpuGuard, .graphicsEngine:
            onActivateSystemRow(row)
        }
    }

    private func triggerConsoleClearShaderCache() {
        guard !isConsoleClearingShaderCache else { return }
        if state.shaderCacheCleared || isSnapshot {
            onActivateSystemRow(.shaderCache)
            return
        }
        runConsoleShaderCacheDrainVisual(notifyCompletion: true)
    }

    private func runConsoleShaderCacheDrainVisual(notifyCompletion: Bool) {
        let startGB = SystemStageView.parseShaderCacheGB(from: state.shaderCacheSizeLabel)
        isConsoleClearingShaderCache = true
        consoleDisplayedShaderCacheGB = startGB
        consoleClearCacheTask?.cancel()

        consoleClearCacheTask = Task { @MainActor in
            let steps = 28
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(28))
                guard !Task.isCancelled else { return }
                let t = Double(step) / Double(steps)
                let eased = t < 0.5
                    ? 2.0 * t * t
                    : 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0
                consoleDisplayedShaderCacheGB = max(0.0, startGB * (1.0 - eased))
            }
            guard !Task.isCancelled else { return }
            consoleDisplayedShaderCacheGB = 0.0
            if notifyCompletion {
                onActivateSystemRow(.shaderCache)
            }
            isConsoleClearingShaderCache = false
            consoleDisplayedShaderCacheGB = nil
        }
    }

    private func triggerConsoleChoreographedUpdate() {
        guard consoleUpdateChoreoPhase == .idle else { return }
        let currentDisplay = SystemStageView.resolveUpdateDisplay(
            checkerStatus: updateChecker.status,
            stageOverride: effectiveUpdateStage
        )
        if isSnapshot || currentDisplay.actionTitle == "Restart" {
            onActivateSystemRow(.updates)
            return
        }

        let isStartingDownload = currentDisplay.actionTitle == "Update"
        startConsoleUpdateVisualTrace(isDownload: isStartingDownload, triggerBackendAction: true)
    }

    private func startConsoleUpdateVisualTrace(isDownload: Bool, triggerBackendAction: Bool = false) {
        consoleUpdateChoreoTask?.cancel()
        consoleUpdateChoreoTask = Task { @MainActor in
            consoleUpdateChoreoPhase = .fadingOutStatus
            withAnimation(.easeOut(duration: 0.14)) {
                isConsoleUpdateStatusVisible = false
            }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }

            consoleUpdateChoreoPhase = isDownload ? .tracingUpdate : .tracingCheck
            if triggerBackendAction {
                onActivateSystemRow(.updates)
            }

            try? await Task.sleep(for: .milliseconds(820))
            while !Task.isCancelled && isConsoleLiveUpdateInFlight {
                try? await Task.sleep(for: .milliseconds(45))
            }
            guard !Task.isCancelled else { return }

            consoleUpdateChoreoPhase = .settlingStatus
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            consoleUpdateChoreoPhase = .idle
            withAnimation(.easeIn(duration: 0.18)) {
                isConsoleUpdateStatusVisible = true
            }
        }
    }

    private var consoleUtilityRightHints: some View {
        HStack(spacing: 20) {
            Button {
                toggleMenu(true)
            } label: {
                HStack(spacing: 6) {
                    ConsoleInputPromptView(glyph: .y, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                    Text("Menu")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onExitConsoleMode) {
                HStack(spacing: 6) {
                    ConsoleInputPromptView(glyph: .home, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                    Text("Exit Console")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(ConsoleModeSpec.theaterMuted)
    }

    // MARK: - Locked [M]enu Overlay (`03 Split Header` Center Focus)

    private var consoleMenuOverlay: some View {
        ZStack {
            // Dimmed Cinema Shelf backdrop (88% OLED dark + soft material blur in live mode)
            Group {
                if isSnapshot {
                    ConsoleModeSpec.menuScrimFill
                } else {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        ConsoleModeSpec.menuScrimFill
                    }
                }
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture {
                toggleMenu(false)
            }

            VStack(spacing: 24) {
                // Iconic [M]enu typographic lockup: SteaMetal M piston glyph flush with "enu"
                HStack(alignment: .firstTextBaseline, spacing: -1.5) {
                    BrandGlyphView(width: 25, height: 22.5, color: ConsoleModeSpec.theaterInk)
                        .offset(y: 2.3)
                    Text("enu")
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .tracking(-0.65)
                        .foregroundStyle(ConsoleModeSpec.theaterInk)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Menu")

                // Locked Unified [M]enu: Reachable Art-Bleed Download Strip (when installing/done) + Controller & Control Rows
                VStack(spacing: 0) {
                    if let activeInstall {
                        let isDownloadFocused = state.focusedRow == .download
                        ArtBleedDownloadStripView(
                            snapshot: activeInstall,
                            onTogglePause: onTogglePauseInstall,
                            onCancel: onCancelInstall,
                            onPlay: {
                                toggleMenu(false)
                                onPlayCompletedInstall()
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(
                                    isDownloadFocused ? ConsoleModeSpec.silkWhiteFill : Color.clear,
                                    lineWidth: isDownloadFocused ? 2.0 : 0
                                )
                        )
                        .offset(y: isDownloadFocused ? -1 : 0)
                        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .onTapGesture {
                            state.menuFocusIndex = ConsoleMenuRow.download.rawValue
                        }
                        .padding(.bottom, 12)

                        Rectangle()
                            .fill(ConsoleModeSpec.menuHairline)
                            .frame(height: 1)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 12)
                    }

                    menuControllerRow

                    Rectangle()
                        .fill(ConsoleModeSpec.menuHairline)
                        .frame(height: 1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 10)

                    VStack(spacing: 4) {
                        menuPerformanceHUDRow
                        menuFrameLimitRow
                        menuVolumeRow
                    }
                }

                // Compact Bottom Footer (Context-aware prompts when download strip is focused)
                HStack(spacing: 22) {
                    if state.focusedRow == .download, let inst = activeInstall {
                        HStack(spacing: 6) {
                            ConsoleInputPromptView(glyph: .a, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                            Text(inst.isCompleted ? "Play" : (inst.isPaused ? "Resume" : "Pause"))
                        }

                        if !inst.isCompleted {
                            HStack(spacing: 6) {
                                ConsoleInputPromptView(glyph: .x, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                                Text("Cancel")
                            }
                        }
                    } else {
                        HStack(spacing: 6) {
                            ConsoleInputPromptView(glyph: .a, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                            Text("Select")
                        }
                    }

                    Button {
                        toggleMenu(false)
                    } label: {
                        HStack(spacing: 6) {
                            ConsoleInputPromptView(glyph: .b, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                            Text("Close")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button(action: onExitConsoleMode) {
                        HStack(spacing: 6) {
                            ConsoleInputPromptView(glyph: .home, inputMode: activeInputMode, size: 16, onLightSurface: false, compactKeyboard: true, useDesktopShortcut: true)
                            Text("Desktop")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ConsoleModeSpec.theaterInk.opacity(0.52))
                .padding(.top, 4)
            }
            .frame(maxWidth: (ConsoleModeSpec.menuMaxWidth * cs).rounded())
            .padding(.horizontal, 16)
        }
    }

    private var menuControllerRow: some View {
        let isFocused = state.focusedRow == .controller
        let primaryColor = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk.opacity(0.76)
        let secondaryColor = isFocused ? ConsoleModeSpec.silkWhiteInk.opacity(0.62) : ConsoleModeSpec.theaterInk.opacity(0.48)
        let iconColor = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk
        let tunePillBg = isFocused ? ConsoleModeSpec.silkWhiteInk.opacity(0.10) : Color.white.opacity(0.08)

        return Button {
            state.menuFocusIndex = ConsoleMenuRow.controller.rawValue
            state.isMenuOpen = false
            onOpenControllerTune()
        } label: {
            HStack(spacing: 12) {
                if isUsingKeyboard {
                    ConsoleKeyboardIconView(size: 22)
                        .foregroundStyle(iconColor)
                        .frame(width: 32, alignment: .center)
                } else {
                    HardwareControllerIconView(kind: resolvedControllerKind, baseWidth: 28, color: iconColor)
                        .frame(width: 32, alignment: .center)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(resolvedControllerName)
                        .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(primaryColor)
                        .lineLimit(1)

                    if isUsingKeyboard {
                        Text("No controller connected")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(secondaryColor)
                            .lineLimit(1)
                    } else {
                        HStack(spacing: 6) {
                            if let pct = resolvedBatteryPercent {
                                BatteryGlyphView(
                                    percent: pct,
                                    isCharging: false,
                                    knockoutColor: isFocused ? ConsoleModeSpec.silkWhiteFill : ConsoleModeSpec.theaterBg,
                                    tintColor: iconColor
                                )
                                Text("\(pct)%")
                                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                                    .foregroundStyle(secondaryColor)
                                ConnectionSymbolView(
                                    connection: .bluetooth,
                                    scale: 0.78,
                                    strokeOpacity: 0.76,
                                    color: iconColor
                                )
                            } else {
                                ConnectionSymbolView(
                                    connection: activeDevice?.connection ?? .usbC,
                                    scale: 0.78,
                                    strokeOpacity: 0.76,
                                    color: iconColor
                                )
                                Text("Connected")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(secondaryColor)
                            }
                        }
                    }
                }

                Spacer(minLength: 8)

                // Circular tuning symbol button (opens Controller Tester & Tune)
                ConsoleTuneSlidersGlyph()
                    .stroke(iconColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(tunePillBg))
            }
            .padding(.horizontal, 16)
            .frame(height: (ConsoleModeSpec.menuControllerRowHeight * cs).rounded())
            .background(menuFocusBackground(for: .controller))
            .contentShape(RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var menuPerformanceHUDRow: some View {
        let isFocused = state.focusedRow == .performanceHUD
        let primaryColor = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk.opacity(0.68)
        let statusColor: Color = {
            if isFocused {
                return state.isPerformanceHUDEnabled
                    ? ConsoleModeSpec.silkWhiteInk
                    : ConsoleModeSpec.silkWhiteInk.opacity(0.50)
            }
            return state.isPerformanceHUDEnabled
                ? ConsoleModeSpec.theaterInk
                : ConsoleModeSpec.theaterInk.opacity(0.44)
        }()

        return Button {
            state.menuFocusIndex = ConsoleMenuRow.performanceHUD.rawValue
            state.isPerformanceHUDEnabled.toggle()
        } label: {
            HStack {
                Text("Performance HUD")
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(primaryColor)
                Spacer()
                Text(state.isPerformanceHUDEnabled ? "On" : "Off")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(statusColor)
            }
            .padding(.horizontal, 16)
            .frame(height: (ConsoleModeSpec.menuStandardRowHeight * cs).rounded())
            .background(menuFocusBackground(for: .performanceHUD))
            .contentShape(RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var menuFrameLimitRow: some View {
        let isFocused = state.focusedRow == .frameLimit
        let primaryColor = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk.opacity(0.68)
        let valueColor = isFocused ? ConsoleModeSpec.silkWhiteInk.opacity(0.62) : ConsoleModeSpec.theaterInk.opacity(0.48)

        return Button {
            state.menuFocusIndex = ConsoleMenuRow.frameLimit.rawValue
            state.stepFocusedMenuSetting(delta: 1)
        } label: {
            HStack {
                Text("Frame Limit")
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(primaryColor)
                Spacer()
                Text(state.frameLimit.rawValue)
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(valueColor)
            }
            .padding(.horizontal, 16)
            .frame(height: (ConsoleModeSpec.menuStandardRowHeight * cs).rounded())
            .background(menuFocusBackground(for: .frameLimit))
            .contentShape(RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var menuVolumeRow: some View {
        let isFocused = state.focusedRow == .volume
        let primaryColor = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk.opacity(0.68)
        let trackFill = isFocused ? ConsoleModeSpec.silkWhiteInk.opacity(0.16) : Color.white.opacity(0.16)
        let barFill = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.silkWhiteFill
        let fraction = CGFloat(max(0.0, min(1.0, state.volumeLevel)))
        let trackWidth: CGFloat = 136

        return HStack(spacing: 14) {
            Text("Volume")
                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryColor)
            Spacer()
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackFill)
                    .frame(width: trackWidth, height: 5)
                Capsule()
                    .fill(barFill)
                    .frame(width: max(5, trackWidth * fraction), height: 5)
                    .animation(isSnapshot ? nil : .linear(duration: 0.06), value: state.volumeLevel)
                if isFocused {
                    Circle()
                        .fill(barFill)
                        .frame(width: 11, height: 11)
                        .offset(x: max(0, min(trackWidth - 11, trackWidth * fraction - 5.5)))
                        .animation(isSnapshot ? nil : .linear(duration: 0.06), value: state.volumeLevel)
                }
            }
            .frame(width: trackWidth, height: 24, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        state.menuFocusIndex = ConsoleMenuRow.volume.rawValue
                        let nextFrac = Double(value.location.x / trackWidth)
                        state.setVolumeContinuous(nextFrac)
                    }
            )
            .accessibilityLabel("Volume")
            .accessibilityValue("\(state.volumePercent) percent")
        }
        .padding(.horizontal, 16)
        .frame(height: (ConsoleModeSpec.menuStandardRowHeight * cs).rounded())
        .background(menuFocusBackground(for: .volume))
        .contentShape(RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous))
        .onTapGesture {
            if isSnapshot {
                state.menuFocusIndex = ConsoleMenuRow.volume.rawValue
            } else {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    state.menuFocusIndex = ConsoleMenuRow.volume.rawValue
                }
            }
        }
    }

    @ViewBuilder
    private func menuFocusBackground(for row: ConsoleMenuRow) -> some View {
        if state.focusedRow == row {
            RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous)
                .fill(ConsoleModeSpec.silkWhiteFill)
                .matchedGeometryEffect(id: "consoleMenuFocusBar", in: menuFocusNamespace)
        }
    }

    // MARK: - Actions

    private func selectShelfGame(_ idx: Int) {
        guard shelfGames.indices.contains(idx) else { return }
        let delta = idx >= clampedShelfIndex ? 1 : -1
        state.heroDirection = delta
        if isSnapshot {
            activeGameIndex = idx
        } else {
            withAnimation(.easeOut(duration: 0.22)) {
                activeGameIndex = idx
            }
        }
    }

    private func selectTab(_ tab: HomeNavTab) {
        if isSnapshot {
            state.activeTab = tab
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                state.activeTab = tab
            }
        }
    }

    private func stepTab(_ delta: Int) {
        if isSnapshot {
            state.switchTab(delta: delta)
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                state.switchTab(delta: delta)
            }
        }
    }

    private func selectPerformanceSubTab(_ subTab: PerformanceSubTab) {
        if isSnapshot {
            state.performanceSubTab = subTab
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                state.performanceSubTab = subTab
            }
        }
    }

    private func selectAndActivateSystemRow(_ row: ConsoleSystemRow) {
        if isSnapshot {
            state.systemFocusIndex = row.rawValue
        } else {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                state.systemFocusIndex = row.rawValue
            }
        }
        onActivateSystemRow(row)
    }

    private func toggleMenu(_ open: Bool) {
        if isSnapshot {
            state.isMenuOpen = open
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                state.isMenuOpen = open
            }
        }
    }

    private static let clockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    private static let logTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}

// MARK: - Crisp 3-Slider Tuning Symbol for [M]enu Row 0

private struct ConsoleTuneSlidersGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        // Top rail + knob
        path.move(to: CGPoint(x: 4 * sx, y: 7 * sy))
        path.addLine(to: CGPoint(x: 11 * sx, y: 7 * sy))
        path.move(to: CGPoint(x: 15 * sx, y: 7 * sy))
        path.addLine(to: CGPoint(x: 20 * sx, y: 7 * sy))
        path.addEllipse(in: CGRect(x: 11 * sx, y: 5 * sy, width: 4 * sx, height: 4 * sy))
        // Bottom rail + knob
        path.move(to: CGPoint(x: 4 * sx, y: 17 * sy))
        path.addLine(to: CGPoint(x: 8 * sx, y: 17 * sy))
        path.move(to: CGPoint(x: 12 * sx, y: 17 * sy))
        path.addLine(to: CGPoint(x: 20 * sx, y: 17 * sy))
        path.addEllipse(in: CGRect(x: 8 * sx, y: 15 * sy, width: 4 * sx, height: 4 * sy))
        return path
    }
}

// MARK: - Crisp Console All Games Prompt Glyphs (Vector Down, 4-Way D-Pad & Triggers)

private struct ConsoleDownPromptBadge: View {
    let isKeyboard: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            if isKeyboard {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                Text("↓")
                    .font(.system(size: size * 0.56, weight: .bold))
                    .foregroundStyle(ConsoleModeSpec.theaterInk)
            } else {
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.36), lineWidth: 1.4))
                Canvas { context, canvasSize in
                    let w = canvasSize.width
                    let h = canvasSize.height
                    var p = Path()
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.25))
                    p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.74))
                    p.move(to: CGPoint(x: w * 0.28, y: h * 0.52))
                    p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.75))
                    p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.52))
                    context.stroke(p, with: .color(ConsoleModeSpec.theaterInk), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
                .padding(3)
            }
        }
        .frame(width: size, height: size)
    }
}

private struct ConsoleHorizontalBrowseBadge: View {
    let isKeyboard: Bool
    let size: CGFloat

    var body: some View {
        if isKeyboard {
            Text("← →")
                .font(.system(size: max(9, size * 0.50), weight: .bold))
                .foregroundStyle(ConsoleModeSpec.theaterInk)
                .padding(.horizontal, 6)
                .frame(height: size)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                )
        } else {
            ZStack {
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.36), lineWidth: 1.4))
                Canvas { context, canvasSize in
                    let w = canvasSize.width
                    let h = canvasSize.height
                    var p = Path()
                    // Left chevron
                    p.move(to: CGPoint(x: w * 0.37, y: h * 0.30))
                    p.addLine(to: CGPoint(x: w * 0.22, y: h * 0.50))
                    p.addLine(to: CGPoint(x: w * 0.37, y: h * 0.70))
                    // Right chevron
                    p.move(to: CGPoint(x: w * 0.63, y: h * 0.30))
                    p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.50))
                    p.addLine(to: CGPoint(x: w * 0.63, y: h * 0.70))
                    context.stroke(
                        p,
                        with: .color(ConsoleModeSpec.theaterInk),
                        style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            .frame(width: (size * 1.55).rounded(), height: size)
        }
    }
}

private struct ConsoleFourWayPromptBadge: View {
    let isKeyboard: Bool
    let size: CGFloat

    var body: some View {
        if isKeyboard {
            Text("←↑↓→")
                .font(.system(size: max(9, size * 0.50), weight: .bold))
                .foregroundStyle(ConsoleModeSpec.theaterInk)
                .padding(.horizontal, 5)
                .frame(height: size)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(Color.white.opacity(0.36), lineWidth: 1.4))
                Canvas { context, canvasSize in
                    let w = canvasSize.width
                    let h = canvasSize.height
                    let arm = w * 0.28
                    let bar = w * 0.80
                    let vRect = CGRect(x: (w - arm) * 0.5, y: (h - bar) * 0.5, width: arm, height: bar)
                    let hRect = CGRect(x: (w - bar) * 0.5, y: (h - arm) * 0.5, width: bar, height: arm)
                    context.fill(Path(roundedRect: vRect, cornerRadius: 1.1), with: .color(ConsoleModeSpec.theaterInk))
                    context.fill(Path(roundedRect: hRect, cornerRadius: 1.1), with: .color(ConsoleModeSpec.theaterInk))
                    // Subtle concave center pivot dimple so icon reads unmistakably as hardware D-pad
                    let dimple = arm * 0.56
                    let center = CGRect(x: (w - dimple) * 0.5, y: (h - dimple) * 0.5, width: dimple, height: dimple)
                    context.fill(Path(ellipseIn: center), with: .color(ConsoleModeSpec.theaterBg.opacity(0.85)))
                }
                .padding(2.5)
            }
            .frame(width: size, height: size)
        }
    }
}

private struct ConsoleTriggerPromptPill: View {
    let label: String
    let isKeyboard: Bool
    let scale: CGFloat

    var body: some View {
        Text(label)
            .font(.system(size: (isKeyboard ? 10.0 : 9.5) * scale, weight: .bold))
            .foregroundStyle(ConsoleModeSpec.theaterInk)
            .padding(.horizontal, isKeyboard ? 6 : 7)
            .frame(minWidth: (isKeyboard ? 19.0 : 26.0) * scale, minHeight: (18.0 * scale).rounded())
            .background(
                RoundedRectangle(cornerRadius: isKeyboard ? 5 : 6, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: isKeyboard ? 5 : 6, style: .continuous)
                            .strokeBorder(Color.white.opacity(isKeyboard ? 0.28 : 0.36), lineWidth: isKeyboard ? 1 : 1.4)
                    )
            )
    }
}
