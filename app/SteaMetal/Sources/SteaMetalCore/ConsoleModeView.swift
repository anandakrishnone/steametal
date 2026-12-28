import SwiftUI
import AppKit

// MARK: - Locked Console Mode State Machine (`Cinema Shelf` + `[M]enu` 03 Split Header)

public enum ConsoleFrameLimitOption: String, CaseIterable, Sendable, Equatable, Identifiable {
    case fps60 = "60 FPS"
    case fps120 = "120 FPS"
    case uncapped = "Uncapped"

    public var id: String { rawValue }
}

public enum ConsoleMenuRow: Int, CaseIterable, Sendable, Equatable, Identifiable {
    case controller = 0
    case performanceHUD = 1
    case frameLimit = 2
    case volume = 3

    public var id: Int { rawValue }
}

public enum ConsoleMenuActivationOutcome: Sendable, Equatable {
    case openControllerTune
    case updatedSetting
}

public struct ConsoleModeState: Sendable, Equatable {
    public var isActive: Bool
    public var activeTab: HomeNavTab
    public var isMenuOpen: Bool
    public var menuFocusIndex: Int
    public var isPerformanceHUDEnabled: Bool
    public var frameLimit: ConsoleFrameLimitOption
    public var volumePercent: Int
    public var heroDirection: Int

    public init(
        isActive: Bool = false,
        activeTab: HomeNavTab = .library,
        isMenuOpen: Bool = false,
        menuFocusIndex: Int = 0,
        isPerformanceHUDEnabled: Bool = true,
        frameLimit: ConsoleFrameLimitOption = .fps60,
        volumePercent: Int = 78,
        heroDirection: Int = 1
    ) {
        self.isActive = isActive
        self.activeTab = activeTab
        self.isMenuOpen = isMenuOpen
        self.menuFocusIndex = max(0, min(ConsoleMenuRow.allCases.count - 1, menuFocusIndex))
        self.isPerformanceHUDEnabled = isPerformanceHUDEnabled
        self.frameLimit = frameLimit
        self.volumePercent = max(0, min(100, volumePercent))
        self.heroDirection = heroDirection >= 0 ? 1 : -1
    }

    public var focusedRow: ConsoleMenuRow {
        ConsoleMenuRow(rawValue: menuFocusIndex) ?? .controller
    }

    public mutating func toggleConsoleMode() {
        isActive.toggle()
        if !isActive {
            isMenuOpen = false
        }
    }

    public mutating func switchTab(delta: Int) {
        let tabs = HomeNavTab.allCases
        guard let idx = tabs.firstIndex(of: activeTab), !tabs.isEmpty else { return }
        let next = ((idx + delta) % tabs.count + tabs.count) % tabs.count
        activeTab = tabs[next]
    }

    public mutating func moveMenuFocus(delta: Int) {
        let count = ConsoleMenuRow.allCases.count
        menuFocusIndex = ((menuFocusIndex + delta) % count + count) % count
    }

    /// Steps Performance HUD (Row 1), Frame Limit (Row 2), or Volume (Row 3) horizontally via D-Pad / Stick Left-Right.
    public mutating func stepFocusedMenuSetting(delta: Int) {
        let step = delta >= 0 ? 1 : -1
        switch focusedRow {
        case .controller:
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

    public static let theaterBg = Color(hex: theaterBgHex)
    public static let theaterInk = Color(hex: theaterInkHex)
    public static let theaterMuted = Color(hex: theaterInkHex, opacity: 0.62)
    public static let silkWhiteFill = Color(hex: silkWhiteFillHex)
    public static let silkWhiteInk = Color(hex: silkWhiteInkHex)
    public static let mattePillFill = Color(hex: mattePillFillHex)
    public static let mattePillBorder = Color.white.opacity(0.12)
    public static let menuScrimFill = Color(hex: theaterBgHex, opacity: 0.88)
    public static let menuHairline = Color.white.opacity(0.10)

    public static let shelfVisibleCount: Int = 6
    public static let shelfTileHeight: CGFloat = 88.0
    public static let shelfTileRadius: CGFloat = 14.0
    public static let menuMaxWidth: CGFloat = 392.0
    public static let menuControllerRowHeight: CGFloat = 56.0
    public static let menuStandardRowHeight: CGFloat = 48.0
    public static let menuRowRadius: CGFloat = 14.0
}

// MARK: - Full-Screen Living-Room Console Mode (`Cinema Shelf` + `[M]enu`)

public struct ConsoleModeView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Namespace private var consoleNavNamespace
    @Namespace private var menuFocusNamespace

    public let games: [GameLibraryItem]
    @Binding public var activeGameIndex: Int
    @Binding public var state: ConsoleModeState
    public let promptStyle: ControllerPromptStyle
    public let activeDevice: ConnectedControllerDevice?
    public let hardware: MacHardwareSpec
    public let telemetry: SystemTelemetrySnapshot
    public let frametimesMs: [Double]
    public let frametimeMetrics: FrametimeMetrics
    public let backgroundTasks: [BackgroundTaskUsage]
    public let logStore: SteaMetalLogStore
    public let updateChecker: AutoUpdateChecker
    public let isGpuGuardEnabled: Bool
    public let onPlayGame: (GameLibraryItem) -> Void
    public let onCheckGame: (GameLibraryItem) -> Void
    public let onOpenControllerTune: () -> Void
    public let onExitConsoleMode: () -> Void

    @State private var heroParallaxOffset: CGFloat = 0

    public init(
        games: [GameLibraryItem],
        activeGameIndex: Binding<Int>,
        state: Binding<ConsoleModeState>,
        promptStyle: ControllerPromptStyle = .playstation,
        activeDevice: ConnectedControllerDevice? = nil,
        hardware: MacHardwareSpec = .presetM4Base16GB(),
        telemetry: SystemTelemetrySnapshot = .zero,
        frametimesMs: [Double] = [],
        frametimeMetrics: FrametimeMetrics = .empty,
        backgroundTasks: [BackgroundTaskUsage] = [],
        logStore: SteaMetalLogStore = SteaMetalLogStore(),
        updateChecker: AutoUpdateChecker = AutoUpdateChecker(),
        isGpuGuardEnabled: Bool = true,
        onPlayGame: @escaping (GameLibraryItem) -> Void = { _ in },
        onCheckGame: @escaping (GameLibraryItem) -> Void = { _ in },
        onOpenControllerTune: @escaping () -> Void = {},
        onExitConsoleMode: @escaping () -> Void = {}
    ) {
        self.games = games
        self._activeGameIndex = activeGameIndex
        self._state = state
        self.promptStyle = promptStyle
        self.activeDevice = activeDevice
        self.hardware = hardware
        self.telemetry = telemetry
        self.frametimesMs = frametimesMs
        self.frametimeMetrics = frametimeMetrics
        self.backgroundTasks = backgroundTasks
        self.logStore = logStore
        self.updateChecker = updateChecker
        self.isGpuGuardEnabled = isGpuGuardEnabled
        self.onPlayGame = onPlayGame
        self.onCheckGame = onCheckGame
        self.onOpenControllerTune = onOpenControllerTune
        self.onExitConsoleMode = onExitConsoleMode
    }

    private var shelfGames: [GameLibraryItem] {
        Array(games.prefix(ConsoleModeSpec.shelfVisibleCount))
    }

    private var clampedShelfIndex: Int {
        guard !shelfGames.isEmpty else { return 0 }
        return max(0, min(shelfGames.count - 1, activeGameIndex))
    }

    private var activeGame: GameLibraryItem? {
        guard shelfGames.indices.contains(clampedShelfIndex) else { return nil }
        return shelfGames[clampedShelfIndex]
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
        activeDevice?.name ?? resolvedControllerKind.displayName
    }

    private var resolvedControllerConnection: ControllerConnectionType {
        activeDevice?.connection ?? .bluetooth
    }

    private var resolvedBatteryPercent: Int? {
        if let activeDevice {
            return activeDevice.connection == .usbC ? nil : activeDevice.batteryPercent
        }
        return 84
    }

    public var body: some View {
        ZStack {
            ConsoleModeSpec.theaterBg
                .ignoresSafeArea()

            // Dual-buffer crossfading hero key art backdrop (visible behind Library Cinema Shelf)
            if state.activeTab == .library, let game = activeGame {
                heroBackdropLayer(game: game)
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                topConsoleHUD

                // Crossfading Console Sub-Panes (Library | Performance | System)
                ZStack {
                    if state.activeTab == .library {
                        cinemaShelfPane
                            .transition(.opacity)
                    } else if state.activeTab == .performance {
                        consolePerformancePane
                            .transition(.opacity)
                    } else {
                        consoleSystemPane
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: state.activeTab)
            }

            // Locked [M]enu (`03 · Split Header` Center Focus Overlay)
            if state.isMenuOpen {
                consoleMenuOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(30)
            }
        }
        .environment(\.steametalTheme, SteaMetalTheme(appearance: .dark))
        .preferredColorScheme(.dark)
        .animation(isSnapshot ? nil : .spring(response: 0.36, dampingFraction: 0.84), value: state.isMenuOpen)
        .onChange(of: activeGameIndex) { _, _ in
            guard !isSnapshot else { return }
            heroParallaxOffset = CGFloat(state.heroDirection) * 18.0
            withAnimation(.easeOut(duration: 0.42)) {
                heroParallaxOffset = 0
            }
        }
    }

    // MARK: - Dual-Buffer Hero Key Art Backdrop

    private func heroBackdropLayer(game: GameLibraryItem) -> some View {
        ZStack {
            heroArtworkImage(for: game)
                .id(game.id)
                .scaleEffect(1.04)
                .offset(x: heroParallaxOffset)
                .transition(.opacity)
                .animation(isSnapshot ? nil : .easeInOut(duration: 0.38), value: game.id)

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
        }
        .ignoresSafeArea()
        .clipped()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func heroArtworkImage(for game: GameLibraryItem) -> some View {
        if !isSnapshot, let url = game.localArtworkURL, let nsImage = NSImage(contentsOf: url) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            GameCoverArtView(game: game)
        }
    }

    // MARK: - Top Minimal Console HUD

    private var topConsoleHUD: some View {
        HStack(spacing: 16) {
            // Left: SteaMetal Glyph + Wordmark
            HStack(spacing: 10) {
                BrandGlyphView(width: 24, height: 22, color: ConsoleModeSpec.theaterInk)
                Text("SteaMetal")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .tracking(-0.28)
                    .foregroundStyle(ConsoleModeSpec.theaterInk)
            }
            .frame(width: 200, alignment: .leading)

            Spacer(minLength: 12)

            // Center: [LB/L1/L] Library | Performance | System [RB/R1/R] with spring-sliding underline
            HStack(spacing: 14) {
                Button {
                    stepTab(-1)
                } label: {
                    GamepadGlyphView(glyph: .lb, style: promptStyle, size: 20, onLightSurface: false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous Tab")

                HStack(spacing: 28) {
                    ForEach(HomeNavTab.allCases) { tab in
                        let isSelected = state.activeTab == tab
                        Button {
                            selectTab(tab)
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? ConsoleModeSpec.theaterInk : ConsoleModeSpec.theaterMuted)
                                .padding(.vertical, 6)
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
                    GamepadGlyphView(glyph: .rb, style: promptStyle, size: 20, onLightSurface: false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next Tab")
            }

            Spacer(minLength: 12)

            // Right: Controller Battery + Clock
            HStack(spacing: 16) {
                Button {
                    toggleMenu(true)
                } label: {
                    HStack(spacing: 6) {
                        BootstrapControllerIconView(size: 16)
                            .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        if let pct = resolvedBatteryPercent {
                            Text("\(pct)%")
                                .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Console Menu")

                consoleClockText
            }
            .frame(width: 200, alignment: .trailing)
        }
        .padding(.horizontal, 40)
        .padding(.top, 26)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var consoleClockText: some View {
        if isSnapshot {
            Text("12:30")
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(ConsoleModeSpec.theaterInk)
        } else {
            TimelineView(.periodic(from: Date(), by: 30)) { timeline in
                Text(Self.clockFormatter.string(from: timeline.date))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(ConsoleModeSpec.theaterInk)
            }
        }
    }

    // MARK: - Sub-Pane 0: Cinema Shelf

    private var cinemaShelfPane: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)

            if let game = activeGame {
                // Hero Header Row: Official Game Logo + Clean Last Played ONLY (Left) | Action Pills (Right)
                HStack(alignment: .bottom, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        gameLogoLockup(game: game)

                        Text(game.consoleLastPlayedLabel)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(ConsoleModeSpec.theaterMuted)
                    }
                    .id(game.id)
                    .transition(.opacity.combined(with: .offset(y: 6)))
                    .animation(isSnapshot ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: game.id)

                    Spacer(minLength: 20)

                    HStack(spacing: 10) {
                        // Silk-White flat Play / Install pill
                        Button {
                            onPlayGame(game)
                        } label: {
                            HStack(spacing: 8) {
                                GamepadGlyphView(
                                    glyph: .a,
                                    style: promptStyle,
                                    size: 21,
                                    onLightSurface: true
                                )
                                Text(game.primaryActionLabel)
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundStyle(ConsoleModeSpec.silkWhiteInk)
                            .padding(.leading, 16)
                            .padding(.trailing, 22)
                            .frame(height: 44)
                            .background(Capsule().fill(ConsoleModeSpec.silkWhiteFill))
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))

                        // Flat matte obsidian Check pill (opens PlayabilityReportSheetView)
                        Button {
                            onCheckGame(game)
                        } label: {
                            HStack(spacing: 8) {
                                GamepadGlyphView(
                                    glyph: .x,
                                    style: promptStyle,
                                    size: 19,
                                    onLightSurface: false
                                )
                                Text("Check")
                                    .font(.system(size: 13, weight: .medium))
                            }
                            .foregroundStyle(ConsoleModeSpec.theaterInk)
                            .padding(.leading, 14)
                            .padding(.trailing, 18)
                            .frame(height: 44)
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

                        // Flat matte obsidian Menu pill (opens [M]enu)
                        Button {
                            toggleMenu(true)
                        } label: {
                            HStack(spacing: 8) {
                                GamepadGlyphView(
                                    glyph: .y,
                                    style: promptStyle,
                                    size: 19,
                                    onLightSurface: false
                                )
                                Text("Menu")
                                    .font(.system(size: 13, weight: .medium))
                            }
                            .foregroundStyle(ConsoleModeSpec.theaterInk)
                            .padding(.leading, 14)
                            .padding(.trailing, 18)
                            .frame(height: 44)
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
                    .padding(.bottom, 4)
                }
                .padding(.bottom, 22)

                // Bottom 6-Game Poster Shelf
                HStack(spacing: 14) {
                    ForEach(Array(shelfGames.enumerated()), id: \.element.id) { idx, item in
                        let isFocused = idx == clampedShelfIndex
                        VStack(spacing: 6) {
                            Button {
                                selectShelfGame(idx)
                            } label: {
                                shelfPosterTile(item: item, isFocused: isFocused)
                            }
                            .buttonStyle(.plain)

                            // Thin white indicator pip underneath focused tile
                            Capsule()
                                .fill(Color.white)
                                .frame(width: isFocused ? 24 : 0, height: 2.5)
                                .opacity(isFocused ? 0.92 : 0)
                                .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: isFocused)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, 16)

                // Bottom Whisper Hints
                HStack {
                    HStack(spacing: 8) {
                        GamepadGlyphView(glyph: .dpad, style: promptStyle, size: 18, onLightSurface: false)
                        Text("Browse Library (\(clampedShelfIndex + 1) / \(shelfGames.count))")
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(ConsoleModeSpec.theaterMuted)
                    }

                    Spacer()

                    Button(action: onExitConsoleMode) {
                        HStack(spacing: 8) {
                            GamepadGlyphView(glyph: .home, style: promptStyle, size: 18, onLightSurface: false)
                            Text("Exit Console")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(ConsoleModeSpec.theaterMuted)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.bottom, 22)
    }

    @ViewBuilder
    private func gameLogoLockup(game: GameLibraryItem) -> some View {
        if !isSnapshot, let logoURL = game.localLogoURL, let nsImage = NSImage(contentsOf: logoURL) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 310, maxHeight: 78, alignment: .leading)
                .shadow(color: Color.black.opacity(0.65), radius: 12, x: 0, y: 4)
        } else {
            Text(game.title)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .tracking(-1.0)
                .foregroundStyle(ConsoleModeSpec.theaterInk)
                .lineLimit(1)
        }
    }

    private func shelfPosterTile(item: GameLibraryItem, isFocused: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: ConsoleModeSpec.shelfTileRadius, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            Group {
                if !isSnapshot, let headerURL = item.localHeaderURL, let nsImage = NSImage(contentsOf: headerURL) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    GameCoverArtView(game: item)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: ConsoleModeSpec.shelfTileHeight)
            .clipped()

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
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(isFocused ? 0.96 : 0.78))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }
        }
        .frame(height: ConsoleModeSpec.shelfTileHeight)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                isFocused ? Color.white : Color.white.opacity(0.14),
                lineWidth: isFocused ? 2.0 : 1.5
            )
        )
        .opacity(isFocused ? 1.0 : 0.66)
        .scaleEffect(isFocused ? 1.06 : 0.975)
        .offset(y: isFocused ? -7 : 0)
        .zIndex(isFocused ? 4 : 1)
        .animation(isSnapshot ? nil : .spring(response: 0.36, dampingFraction: 0.76), value: isFocused)
    }

    // MARK: - Sub-Pane 1: Console Performance (Locked Pure Floating Summary)

    private var consolePerformancePane: some View {
        PerformanceStageView(
            hardware: hardware,
            telemetry: telemetry,
            frametimesMs: frametimesMs,
            frametimeMetrics: frametimeMetrics,
            backgroundTasks: backgroundTasks,
            logStore: logStore,
            activeGame: activeGame,
            initialSubTab: .live
        )
        .frame(maxWidth: 1040)
        .padding(.horizontal, 40)
        .padding(.top, 12)
    }

    // MARK: - Sub-Pane 2: Console System Summary

    private var consoleSystemPane: some View {
        VStack(spacing: 12) {
            Text("\(hardware.chipName) · \(hardware.unifiedMemoryGB) GB Unified")
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .tracking(-0.9)
                .foregroundStyle(ConsoleModeSpec.theaterInk)

            Text("SteaMetal v\(updateChecker.currentVersion.description) · \(updateChecker.status.shortLabel) · GPU Guard \(isGpuGuardEnabled ? "On" : "Off")")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(ConsoleModeSpec.theaterMuted)
        }
        .padding(.horizontal, 44)
    }

    // MARK: - Locked [M]enu Overlay (`03 · Split Header` Center Focus)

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

                // 03 · Split Header: Dedicated Controller Row (56pt) + Hairline + 3 Live Control Rows (48pt)
                VStack(spacing: 0) {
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

                // Compact Bottom Footer (Exit to Desktop lives strictly here, never a full-width menu row)
                HStack(spacing: 24) {
                    HStack(spacing: 6) {
                        GamepadGlyphView(glyph: .a, style: promptStyle, size: 16, onLightSurface: false)
                        Text("Select")
                    }

                    Button {
                        toggleMenu(false)
                    } label: {
                        HStack(spacing: 6) {
                            GamepadGlyphView(glyph: .b, style: promptStyle, size: 16, onLightSurface: false)
                            Text("Close")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button(action: onExitConsoleMode) {
                        HStack(spacing: 6) {
                            GamepadGlyphView(glyph: .home, style: promptStyle, size: 16, onLightSurface: false)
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
            .frame(maxWidth: ConsoleModeSpec.menuMaxWidth)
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
                HardwareControllerIconView(kind: resolvedControllerKind, baseWidth: 28, color: iconColor)
                    .frame(width: 32, alignment: .center)

                VStack(alignment: .leading, spacing: 2) {
                    Text(resolvedControllerName)
                        .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(primaryColor)
                        .lineLimit(1)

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
                                connection: .usbC,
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

                Spacer(minLength: 8)

                // Circular tuning symbol button (opens Controller Tester & Tune)
                ConsoleTuneSlidersGlyph()
                    .stroke(iconColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(tunePillBg))
            }
            .padding(.horizontal, 16)
            .frame(height: ConsoleModeSpec.menuControllerRowHeight)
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
                    ? Color(hex: ConsoleModeSpec.okEmeraldFocusedHex)
                    : ConsoleModeSpec.silkWhiteInk.opacity(0.50)
            }
            return state.isPerformanceHUDEnabled
                ? Color(hex: ConsoleModeSpec.okEmeraldHex)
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
            .frame(height: ConsoleModeSpec.menuStandardRowHeight)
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
            .frame(height: ConsoleModeSpec.menuStandardRowHeight)
            .background(menuFocusBackground(for: .frameLimit))
            .contentShape(RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var menuVolumeRow: some View {
        let isFocused = state.focusedRow == .volume
        let primaryColor = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.theaterInk.opacity(0.68)
        let valueColor = isFocused ? ConsoleModeSpec.silkWhiteInk.opacity(0.62) : ConsoleModeSpec.theaterInk.opacity(0.48)
        let trackFill = isFocused ? ConsoleModeSpec.silkWhiteInk.opacity(0.16) : Color.white.opacity(0.16)
        let barFill = isFocused ? ConsoleModeSpec.silkWhiteInk : ConsoleModeSpec.silkWhiteFill
        let fraction = CGFloat(max(0, min(100, state.volumePercent))) / 100.0

        return Button {
            state.menuFocusIndex = ConsoleMenuRow.volume.rawValue
            _ = state.activateFocusedMenuRow()
        } label: {
            HStack {
                Text("Volume")
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(primaryColor)
                Spacer()
                HStack(spacing: 10) {
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(trackFill)
                            .frame(width: 68, height: 3)
                        Capsule()
                            .fill(barFill)
                            .frame(width: 68 * fraction, height: 3)
                    }
                    Text("\(state.volumePercent)%")
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(valueColor)
                        .frame(width: 34, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: ConsoleModeSpec.menuStandardRowHeight)
            .background(menuFocusBackground(for: .volume))
            .contentShape(RoundedRectangle(cornerRadius: ConsoleModeSpec.menuRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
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
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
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
