import SwiftUI

// MARK: - Reusable Native Monochrome Rotating Arc Spinner (Zero Status Dots)

/// Pure flat native circular arc spinner used across System tab actions (Check Updates, Clear Cache, Resync).
/// Renders as a static crisp partial arc under snapshot mode so offscreen captures stay deterministic.
public struct SteaMetalSpinnerArc: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let size: CGFloat
    public let lineWidth: CGFloat
    public let color: Color

    @State private var isSpinning = false

    public init(size: CGFloat = 12, lineWidth: CGFloat = 1.6, color: Color) {
        self.size = size
        self.lineWidth = lineWidth
        self.color = color
    }

    public var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.72)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(isSnapshot ? -30 : (isSpinning ? 360 : 0)))
            .onAppear {
                guard !isSnapshot else { return }
                withAnimation(.linear(duration: 0.75).repeatForever(autoreverses: false)) {
                    isSpinning = true
                }
            }
    }
}

// MARK: - Locked Desktop System Tab (`03A Pure Monochrome Precision`)

public struct SystemStageView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    @Namespace private var engineSegmentNamespace
    @Namespace private var gpuGuardSegmentNamespace
    @Namespace private var appearanceSegmentNamespace

    public let hardware: MacHardwareSpec
    public let deviceIdentity: MacDeviceIdentity
    public let updateChecker: AutoUpdateChecker
    public let updateStageOverride: ConsoleSystemUpdateStage?
    public let appearance: SteaMetalAppearance
    public let isGpuGuardEnabled: Bool
    public let graphicsEngine: ConsoleGraphicsEngine
    public let shaderCacheLabel: String
    public let signedInAccountName: String?
    public let gameCount: Int
    public let isLibrarySyncing: Bool
    public let onResyncLibrary: () -> Void
    public let onSignOutOrSignIn: () -> Void
    public let onCheckUpdatesNow: () -> Void
    public let onToggleAutoUpdate: () -> Void
    public let onToggleGpuGuard: () -> Void
    public let onCycleGraphicsEngine: () -> Void
    public let onSelectGraphicsEngine: ((ConsoleGraphicsEngine) -> Void)?
    public let onClearShaderCache: () -> Void
    public let onToggleAppearance: () -> Void
    public let onSelectAppearance: ((SteaMetalAppearance) -> Void)?

    @State private var hoveredRowID: String?
    @State private var isClearingShaderCache = false
    @State private var isManualCheckSpinning = false
    @State private var clearTask: Task<Void, Never>?
    @State private var manualCheckSpinTask: Task<Void, Never>?

    public init(
        hardware: MacHardwareSpec,
        deviceIdentity: MacDeviceIdentity? = nil,
        updateChecker: AutoUpdateChecker,
        updateStageOverride: ConsoleSystemUpdateStage? = nil,
        appearance: SteaMetalAppearance,
        isGpuGuardEnabled: Bool,
        graphicsEngine: ConsoleGraphicsEngine = .autoMetal,
        shaderCacheLabel: String = "2.4 GB",
        signedInAccountName: String? = nil,
        gameCount: Int = 0,
        isLibrarySyncing: Bool = false,
        onResyncLibrary: @escaping () -> Void = {},
        onSignOutOrSignIn: @escaping () -> Void = {},
        onCheckUpdatesNow: @escaping () -> Void = {},
        onToggleAutoUpdate: @escaping () -> Void = {},
        onToggleGpuGuard: @escaping () -> Void = {},
        onCycleGraphicsEngine: @escaping () -> Void = {},
        onSelectGraphicsEngine: ((ConsoleGraphicsEngine) -> Void)? = nil,
        onClearShaderCache: @escaping () -> Void = {},
        onToggleAppearance: @escaping () -> Void = {},
        onSelectAppearance: ((SteaMetalAppearance) -> Void)? = nil
    ) {
        self.hardware = hardware
        self.deviceIdentity = deviceIdentity ?? MacDeviceIdentity.detectCurrent(hardware: hardware)
        self.updateChecker = updateChecker
        self.updateStageOverride = updateStageOverride
        self.appearance = appearance
        self.isGpuGuardEnabled = isGpuGuardEnabled
        self.graphicsEngine = graphicsEngine
        self.shaderCacheLabel = shaderCacheLabel
        self.signedInAccountName = signedInAccountName
        self.gameCount = gameCount
        self.isLibrarySyncing = isLibrarySyncing
        self.onResyncLibrary = onResyncLibrary
        self.onSignOutOrSignIn = onSignOutOrSignIn
        self.onCheckUpdatesNow = onCheckUpdatesNow
        self.onToggleAutoUpdate = onToggleAutoUpdate
        self.onToggleGpuGuard = onToggleGpuGuard
        self.onCycleGraphicsEngine = onCycleGraphicsEngine
        self.onSelectGraphicsEngine = onSelectGraphicsEngine
        self.onClearShaderCache = onClearShaderCache
        self.onToggleAppearance = onToggleAppearance
        self.onSelectAppearance = onSelectAppearance
    }

    // MARK: - Pure Helpers

    /// Strips a redundant trailing `(M4)` / `(M4 Pro)` chip suffix from the hardware headline
    /// because the exact chip name is already surfaced cleanly in the hardware ledger below.
    public nonisolated static func cleanDeviceHeadline(from displayName: String, chipName: String) -> String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return displayName }

        let shortChip = MacDeviceIdentity.shortChipLabel(from: chipName)
        if !shortChip.isEmpty {
            let exactSuffix = " (\(shortChip))"
            if trimmed.hasSuffix(exactSuffix) {
                return String(trimmed.dropLast(exactSuffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if let openParen = trimmed.lastIndex(of: "("),
           trimmed.hasSuffix(")") {
            let inside = trimmed[trimmed.index(after: openParen)..<trimmed.index(before: trimmed.endIndex)]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let upper = inside.uppercased()
            if upper.hasPrefix("M1")
                || upper.hasPrefix("M2")
                || upper.hasPrefix("M3")
                || upper.hasPrefix("M4")
                || upper.hasPrefix("M5")
                || upper.hasPrefix("APPLE M") {
                return String(trimmed[..<openParen]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed
    }

    /// Canonical display order for the flat monochrome Graphics Engine segmented control.
    public nonisolated static let engineOptions: [(engine: ConsoleGraphicsEngine, label: String)] = [
        (.autoMetal, "Auto"),
        (.dxmt, "DXMT"),
        (.d3dMetal4, "D3DMetal")
    ]

    // MARK: - Palette (Pure Monochrome Precision, Zero Status Dots)

    private var isDark: Bool { theme.isDark }
    private var ink: Color { theme.primaryInk }
    private var mutedInk: Color { theme.mutedInk }
    private var hairlineColor: Color {
        isDark ? Color.white.opacity(0.09) : Color(hex: 0x12151C, opacity: 0.09)
    }
    private var rowHoverFill: Color {
        isDark ? Color.white.opacity(0.032) : Color(hex: 0x12151C, opacity: 0.028)
    }
    private var pillTrackFill: Color {
        isDark ? Color.white.opacity(0.055) : Color(hex: 0x12151C, opacity: 0.055)
    }
    private var pillThumbFill: Color {
        isDark ? Color.white.opacity(0.145) : Color.white
    }
    private var actionPillFill: Color {
        isDark ? Color.white.opacity(0.07) : Color(hex: 0x12151C, opacity: 0.055)
    }
    private var actionPillBorder: Color {
        isDark ? Color.white.opacity(0.11) : Color(hex: 0x12151C, opacity: 0.11)
    }
    private var emeraldColor: Color {
        isDark ? Color(hex: 0x34D399) : Color(hex: 0x0F7A4D)
    }
    private var blueColor: Color {
        isDark ? Color(hex: 0x4EA1FF) : Color(hex: 0x1C72E2)
    }

    private var resolvedUpdateStage: ConsoleSystemUpdateStage {
        if let override = updateStageOverride, override != .current {
            return override
        }
        return ConsoleSystemUpdateStage.from(checkerStatus: updateChecker.status)
    }

    private var isUpdateBusy: Bool {
        if isManualCheckSpinning { return true }
        switch updateChecker.status {
        case .checking, .downloading, .verifying:
            return true
        default:
            break
        }
        switch resolvedUpdateStage {
        case .checking, .installing:
            return true
        default:
            return false
        }
    }

    // MARK: - Root Two-Column Responsive Layout

    public var body: some View {
        let s = viewport.scale
        let isCompactSingleColumn = viewport.size.width < 820
        let maxStageWidth = min(viewport.contentMaxWidth, (1080.0 * s).rounded())

        let stageContent = VStack(spacing: 0) {
            Spacer(minLength: isCompactSingleColumn ? 12 : 24)

            if isCompactSingleColumn {
                VStack(spacing: 28) {
                    hardwareRail(scale: s, compact: true)
                    Rectangle()
                        .fill(hairlineColor)
                        .frame(height: 1)
                    settingsColumn(scale: s)
                }
                .frame(maxWidth: maxStageWidth)
            } else {
                HStack(alignment: .center, spacing: (36.0 * SteaMetalViewport.clamp(s, 0.90, 1.15)).rounded()) {
                    hardwareRail(scale: s, compact: false)
                        .frame(width: (296.0 * SteaMetalViewport.clamp(s, 0.90, 1.15)).rounded())

                    softVerticalDivider

                    settingsColumn(scale: s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: maxStageWidth)
            }

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 22)

        return Group {
            if isSnapshot {
                stageContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                GeometryReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        stageContent
                            .frame(maxWidth: .infinity, minHeight: max(0, proxy.size.height))
                    }
                }
            }
        }
        .onDisappear {
            clearTask?.cancel()
            manualCheckSpinTask?.cancel()
        }
    }

    // MARK: - Left Column: Ambient Mac Portrait + Clean 5-Row Hardware Ledger

    private func hardwareRail(scale s: CGFloat, compact: Bool) -> some View {
        let portrait = MacHardwareArtwork.shared.portrait(forModelIdentifier: deviceIdentity.modelIdentifier)
        let storageFreeGB = Int(hardware.availableStorageGB.rounded())
        let portraitScale = SteaMetalViewport.clamp(s, 0.88, 1.20)
        let headline = Self.cleanDeviceHeadline(from: deviceIdentity.displayName, chipName: hardware.chipName)

        return VStack(spacing: 0) {
            ZStack {
                RadialGradient(
                    colors: [
                        isDark ? Color.white.opacity(0.085) : Color(hex: 0x101217, opacity: 0.06),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 8,
                    endRadius: (116.0 * portraitScale).rounded()
                )
                .frame(
                    width: (232.0 * portraitScale).rounded(),
                    height: (168.0 * portraitScale).rounded()
                )
                .allowsHitTesting(false)

                Image(nsImage: portrait)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: (208.0 * portraitScale).rounded())
                    .shadow(
                        color: Color.black.opacity(isDark ? 0.56 : 0.18),
                        radius: isDark ? 20 : 14,
                        x: 0,
                        y: isDark ? 12 : 8
                    )
                    .accessibilityLabel(headline)
            }

            Text(headline)
                .font(.system(size: 22.0 * SteaMetalViewport.clamp(s, 0.92, 1.14), weight: .semibold, design: .rounded))
                .tracking(-0.55)
                .foregroundStyle(ink)
                .multilineTextAlignment(.center)
                .padding(.top, 8)

            Text(deviceIdentity.macOSDisplayVersion)
                .font(.system(size: 12.5 * SteaMetalViewport.clamp(s, 0.92, 1.08), weight: .medium))
                .foregroundStyle(mutedInk)
                .padding(.top, 3)

            // 5-Row Hairline Hardware Ledger
            VStack(spacing: 0) {
                hardwareLedgerRow(label: "Chip", value: hardware.chipName)
                rowDivider
                hardwareLedgerRow(label: "Graphics", value: "\(hardware.gpuCores)-Core Metal")
                rowDivider
                hardwareLedgerRow(label: "Memory", value: "\(hardware.unifiedMemoryGB) GB Unified")
                rowDivider
                hardwareLedgerRow(label: "Free Space", value: "\(storageFreeGB) GB")
                rowDivider
                hardwareLedgerRow(label: "SteaMetal", value: "v\(updateChecker.currentVersion)")
            }
            .padding(.top, 20)
            .frame(maxWidth: compact ? 360 : .infinity)
        }
    }

    private func hardwareLedgerRow(label: String, value: String) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(mutedInk)

            Spacer(minLength: 10)

            Text(value)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(ink.opacity(0.90))
                .lineLimit(1)
        }
        .frame(height: 34)
    }

    private var softVerticalDivider: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: hairlineColor, location: 0.14),
                        .init(color: hairlineColor, location: 0.86),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 1)
            .padding(.vertical, 6)
    }

    // MARK: - Right Column: 3 Tracked Editorial Sections (Zero Card Boxes)

    private func settingsColumn(scale s: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: (24.0 * SteaMetalViewport.clamp(s, 0.90, 1.12)).rounded()) {
            // Section 1: STEAM
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading("STEAM")
                steamAccountRow
            }

            // Section 2: ENGINE & PERFORMANCE
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading("ENGINE & PERFORMANCE")
                VStack(spacing: 0) {
                    graphicsEngineRow
                    rowDivider.padding(.horizontal, 10)
                    gpuGuardRow
                    rowDivider.padding(.horizontal, 10)
                    shaderCacheRow
                }
            }

            // Section 3: APPLICATION
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading("APPLICATION")
                VStack(spacing: 0) {
                    updatesRow
                    rowDivider.padding(.horizontal, 10)
                    appearanceRow
                }
            }
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(1.45)
            .foregroundStyle(mutedInk.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.bottom, 2)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(hairlineColor)
            .frame(height: 1)
    }

    // MARK: - Section Rows

    private var steamAccountRow: some View {
        let isSignedIn = !(signedInAccountName?.isEmpty ?? true)
        let title = isSignedIn ? (signedInAccountName ?? "") : "Not signed in"
        let subtitle: String = {
            if !isSignedIn {
                return "Sign in to sync your Steam library"
            }
            if isLibrarySyncing {
                return "Syncing Steam library..."
            }
            return gameCount == 1 ? "1 game synced" : "\(gameCount) games synced"
        }()

        return settingRowContainer(id: "steam-account", title: title, subtitle: subtitle) {
            if isSignedIn {
                HStack(spacing: 12) {
                    monochromeActionPill(
                        label: isLibrarySyncing ? "Syncing" : "Resync",
                        isLoading: isLibrarySyncing,
                        disabled: isLibrarySyncing,
                        action: onResyncLibrary
                    )

                    Button(action: onSignOutOrSignIn) {
                        Text("Sign Out")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(mutedInk)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
                }
            } else {
                monochromeActionPill(
                    label: "Sign In",
                    isLoading: false,
                    disabled: false,
                    action: onSignOutOrSignIn
                )
            }
        }
    }

    private var graphicsEngineRow: some View {
        settingRowContainer(
            id: "graphics-engine",
            title: "Graphics Engine",
            subtitle: "DirectX to Metal translation layer"
        ) {
            HStack(spacing: 2) {
                ForEach(Self.engineOptions, id: \.engine) { option in
                    let isSelected = graphicsEngine == option.engine
                    Button {
                        selectGraphicsEngine(option.engine)
                    } label: {
                        Text(option.label)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? ink : mutedInk)
                            .padding(.horizontal, 12)
                            .frame(height: 26)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(pillThumbFill)
                                        .matchedGeometryEffect(id: "sysEngineThumb", in: engineSegmentNamespace)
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
                    .fill(pillTrackFill)
                    .overlay(Capsule().strokeBorder(hairlineColor, lineWidth: 1))
            )
            .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.82), value: graphicsEngine)
        }
    }

    private var gpuGuardRow: some View {
        settingRowContainer(
            id: "gpu-guard",
            title: "GPU Guard",
            subtitle: "Pause idle browser GPUs during play"
        ) {
            HStack(spacing: 2) {
                ForEach([true, false], id: \.self) { enabledOption in
                    let isSelected = isGpuGuardEnabled == enabledOption
                    Button {
                        if !isSelected {
                            onToggleGpuGuard()
                        }
                    } label: {
                        Text(enabledOption ? "On" : "Off")
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? ink : mutedInk)
                            .padding(.horizontal, 14)
                            .frame(height: 26)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(pillThumbFill)
                                        .matchedGeometryEffect(id: "sysGpuGuardThumb", in: gpuGuardSegmentNamespace)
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
                    .fill(pillTrackFill)
                    .overlay(Capsule().strokeBorder(hairlineColor, lineWidth: 1))
            )
            .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.82), value: isGpuGuardEnabled)
        }
    }

    private var shaderCacheRow: some View {
        settingRowContainer(
            id: "shader-cache",
            title: "Shader Cache",
            subtitle: "Pre-compiled game pipelines on disk"
        ) {
            HStack(spacing: 12) {
                Text(shaderCacheLabel)
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(mutedInk)

                monochromeActionPill(
                    label: isClearingShaderCache ? "Clearing" : "Clear",
                    isLoading: isClearingShaderCache,
                    disabled: isClearingShaderCache,
                    action: triggerClearShaderCache
                )
            }
        }
    }

    private var updatesRow: some View {
        let stage = resolvedUpdateStage
        let busy = isUpdateBusy

        let statusText: String = {
            if isManualCheckSpinning {
                if case .downloading(_, let progress) = updateChecker.status {
                    let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
                    return "Downloading \(pct)%"
                }
                if case .verifying = updateChecker.status {
                    return "Verifying..."
                }
                return "Checking..."
            }
            switch updateChecker.status {
            case .checking:
                return "Checking..."
            case .downloading(_, let progress):
                let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
                return "Downloading \(pct)%"
            case .verifying:
                return "Verifying..."
            case .updateAvailable(let info):
                return "v\(info.version) available"
            case .staged(let info, _):
                return "Restart for v\(info.version)"
            default:
                switch stage {
                case .checking:
                    return "Checking..."
                case .available(let ver):
                    return "v\(ver) available"
                case .installing:
                    return "Installing..."
                case .installed(let ver):
                    return "Restart for v\(ver)"
                case .current:
                    return "Up to date"
                }
            }
        }()

        let statusColor: Color = {
            if busy {
                switch updateChecker.status {
                case .downloading, .verifying:
                    return blueColor
                default:
                    return mutedInk
                }
            }
            switch updateChecker.status {
            case .updateAvailable:
                return blueColor
            case .staged:
                return emeraldColor
            default:
                switch stage {
                case .current, .installed:
                    return emeraldColor
                case .available, .installing:
                    return blueColor
                case .checking:
                    return mutedInk
                }
            }
        }()

        let actionTitle: String = {
            if busy {
                switch updateChecker.status {
                case .downloading, .verifying:
                    return "Updating"
                default:
                    if case .installing = stage { return "Updating" }
                    return "Checking"
                }
            }
            switch updateChecker.status {
            case .updateAvailable:
                return "Update"
            case .staged:
                return "Restart"
            default:
                switch stage {
                case .available: return "Update"
                case .installed: return "Restart"
                default: return "Check"
                }
            }
        }()

        return settingRowContainer(
            id: "updates",
            title: "Updates",
            subtitle: "Manual beta and stable releases"
        ) {
            HStack(spacing: 12) {
                Text(statusText)
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(statusColor)
                    .lineLimit(1)

                monochromeActionPill(
                    label: actionTitle,
                    isLoading: busy,
                    disabled: busy,
                    action: triggerUpdatesAction
                )
            }
        }
    }

    private var appearanceRow: some View {
        settingRowContainer(
            id: "appearance",
            title: "Appearance",
            subtitle: "Obsidian Dark or Ceramic Light"
        ) {
            HStack(spacing: 2) {
                ForEach([SteaMetalAppearance.dark, SteaMetalAppearance.light], id: \.self) { mode in
                    let isSelected = appearance == mode
                    Button {
                        selectAppearance(mode)
                    } label: {
                        Text(mode == .dark ? "Dark" : "Light")
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? ink : mutedInk)
                            .padding(.horizontal, 14)
                            .frame(height: 26)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(pillThumbFill)
                                        .matchedGeometryEffect(id: "sysAppearanceThumb", in: appearanceSegmentNamespace)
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
                    .fill(pillTrackFill)
                    .overlay(Capsule().strokeBorder(hairlineColor, lineWidth: 1))
            )
            .animation(isSnapshot ? nil : .spring(response: 0.30, dampingFraction: 0.82), value: appearance)
        }
    }

    // MARK: - Shared Row & Pill Primitives

    private func settingRowContainer<Trailing: View>(
        id: String,
        title: String,
        subtitle: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .tracking(-0.2)
                    .foregroundStyle(ink)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }

            Spacer(minLength: 14)

            trailing()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hoveredRowID == id ? rowHoverFill : Color.clear)
        )
        .onHover { hovering in
            guard !isSnapshot else { return }
            withAnimation(.easeInOut(duration: 0.14)) {
                if hovering {
                    hoveredRowID = id
                } else if hoveredRowID == id {
                    hoveredRowID = nil
                }
            }
        }
    }

    private func monochromeActionPill(
        label: String,
        isLoading: Bool,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isLoading {
                    SteaMetalSpinnerArc(size: 11.5, lineWidth: 1.6, color: ink)
                }
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ink)
            }
            .padding(.horizontal, 13)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(actionPillFill)
                    .overlay(
                        Capsule()
                            .strokeBorder(actionPillBorder, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
        .disabled(disabled)
        .opacity(disabled && !isLoading ? 0.55 : 1.0)
    }

    // MARK: - Actions

    private func selectGraphicsEngine(_ engine: ConsoleGraphicsEngine) {
        guard engine != graphicsEngine else { return }
        if let onSelectGraphicsEngine {
            onSelectGraphicsEngine(engine)
        } else {
            onCycleGraphicsEngine()
        }
    }

    private func selectAppearance(_ target: SteaMetalAppearance) {
        guard target != appearance else { return }
        if let onSelectAppearance {
            onSelectAppearance(target)
        } else {
            onToggleAppearance()
        }
    }

    private func triggerClearShaderCache() {
        guard !isClearingShaderCache else { return }
        if isSnapshot {
            onClearShaderCache()
            return
        }
        isClearingShaderCache = true
        clearTask?.cancel()
        clearTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(480))
            guard !Task.isCancelled else { return }
            onClearShaderCache()
            isClearingShaderCache = false
        }
    }

    private func triggerUpdatesAction() {
        guard !isUpdateBusy else { return }
        let isAlreadyStaged: Bool = {
            if case .staged = updateChecker.status { return true }
            if case .installed = resolvedUpdateStage { return true }
            return false
        }()
        if isSnapshot || isAlreadyStaged {
            onCheckUpdatesNow()
            return
        }
        isManualCheckSpinning = true
        onCheckUpdatesNow()
        manualCheckSpinTask?.cancel()
        manualCheckSpinTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            guard !Task.isCancelled else { return }
            isManualCheckSpinning = false
        }
    }
}
