import SwiftUI

// MARK: - Concentric Perimeter Pill Trace Button (Zero Inner Spinners, Zero Status Dots)

/// Flat monochrome (or Steam blue) action capsule featuring a smooth rotating `AngularGradient`
/// comet trace strictly along its outer `1.5pt` perimeter whenever `isTracing` is active.
public struct SteaMetalPerimeterTracePill: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let label: String
    public let isTracing: Bool
    public let isBlueAccent: Bool
    public let isDisabled: Bool
    public let minWidth: CGFloat
    public let action: () -> Void

    public init(
        label: String,
        isTracing: Bool = false,
        isBlueAccent: Bool = false,
        isDisabled: Bool = false,
        minWidth: CGFloat = 82,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.isTracing = isTracing
        self.isBlueAccent = isBlueAccent
        self.isDisabled = isDisabled
        self.minWidth = minWidth
        self.action = action
    }

    private var isDark: Bool { theme.isDark }
    private var blueColor: Color { isDark ? Color(hex: 0x4EA1FF) : Color(hex: 0x1C72E2) }

    private var pillFill: Color {
        if isBlueAccent {
            return blueColor.opacity(isDark ? 0.16 : 0.11)
        }
        return isDark ? Color.white.opacity(0.068) : Color(hex: 0x12151C, opacity: 0.055)
    }

    private var restingBorder: Color {
        if isBlueAccent {
            return blueColor.opacity(isDark ? 0.34 : 0.28)
        }
        return isDark ? Color.white.opacity(0.11) : Color(hex: 0x12151C, opacity: 0.11)
    }

    private var labelInk: Color {
        if isBlueAccent { return blueColor }
        return theme.primaryInk
    }

    private var traceGlowColor: Color {
        if isBlueAccent { return blueColor }
        return theme.primaryInk.opacity(isDark ? 0.90 : 0.72)
    }

    public var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(labelInk)
                .lineLimit(1)
                .padding(.horizontal, 13)
                .frame(minWidth: minWidth)
                .frame(height: 30)
                .background(
                    Capsule()
                        .fill(pillFill)
                        .overlay(
                            Capsule()
                                .strokeBorder(restingBorder, lineWidth: 1)
                        )
                )
                .overlay {
                    if isTracing {
                        perimeterCometOverlay
                            .allowsHitTesting(false)
                    }
                }
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
        .disabled(isDisabled || isTracing)
        .opacity(isDisabled && !isTracing ? 0.50 : 1.0)
    }

    @ViewBuilder
    private var perimeterCometOverlay: some View {
        if isSnapshot {
            cometCapsule(angleDegrees: -35)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let degrees = (timeline.date.timeIntervalSinceReferenceDate * 270.0)
                    .truncatingRemainder(dividingBy: 360.0)
                cometCapsule(angleDegrees: degrees)
            }
        }
    }

    private func cometCapsule(angleDegrees: Double) -> some View {
        Capsule()
            .strokeBorder(
                AngularGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .clear, location: 0.56),
                        .init(color: traceGlowColor.opacity(0.32), location: 0.76),
                        .init(color: traceGlowColor, location: 0.94),
                        .init(color: .clear, location: 1.0)
                    ]),
                    center: .center,
                    angle: .degrees(angleDegrees)
                ),
                lineWidth: 1.5
            )
    }
}

// MARK: - Exact Lucide Fine Line Monochrome Appearance Glyphs (`24x24` ViewBox, `1.9pt` Stroke)

/// Exact Lucide `laptop-minimal.svg` monochrome glyph (`rect(3,4,18,12,rx=2)` + `line(2,20->22,20)`).
public struct LucideLaptopMinimalShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        let s = min(sx, sy)
        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: 3.0 * sx, y: 4.0 * sy, width: 18.0 * sx, height: 12.0 * sy),
            cornerSize: CGSize(width: 2.0 * s, height: 2.0 * s)
        )
        path.move(to: CGPoint(x: 2.0 * sx, y: 20.0 * sy))
        path.addLine(to: CGPoint(x: 22.0 * sx, y: 20.0 * sy))
        return path
    }
}

/// Exact Lucide `moon-star.svg` monochrome glyph (star cross + crescent outer r=9 / inner r=6 arcs).
public struct LucideMoonStarShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * sx, y: y * sy)
        }

        var path = Path()
        // Star cross: (18,5 -> 22,5) and (20,3 -> 20,7)
        path.move(to: pt(18.0, 5.0))
        path.addLine(to: pt(22.0, 5.0))
        path.move(to: pt(20.0, 3.0))
        path.addLine(to: pt(20.0, 7.0))

        // Crescent path matching M20.985 12.486a9 9 0 1 1-9.473-9.472...
        // Outer circle centered at (12, 12), radius 9; inner cutout circle centered at (17, 7), radius 6
        let rScale = min(sx, sy)
        path.move(to: pt(20.985, 12.486))
        path.addArc(
            center: pt(12.0, 12.0),
            radius: 9.0 * rScale,
            startAngle: .degrees(3.095),
            endAngle: .degrees(266.891),
            clockwise: false
        )
        path.addCurve(
            to: pt(11.914, 3.817),
            control1: pt(11.917, 2.992),
            control2: pt(12.129, 3.474)
        )
        path.addArc(
            center: pt(17.0, 7.0),
            radius: 6.0 * rScale,
            startAngle: .degrees(212.04),
            endAngle: .degrees(57.96),
            clockwise: true
        )
        path.addCurve(
            to: pt(20.985, 12.486),
            control1: pt(20.526, 11.870),
            control2: pt(21.007, 12.081)
        )
        path.closeSubpath()
        return path
    }
}

/// Exact Lucide `sun.svg` monochrome glyph (center r=4 circle + 8 radial rays).
public struct LucideSunShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * sx, y: y * sy)
        }

        var path = Path()
        path.addEllipse(in: CGRect(x: 8.0 * sx, y: 8.0 * sy, width: 8.0 * sx, height: 8.0 * sy))

        let rays: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (12.0, 2.0, 12.0, 4.0),
            (12.0, 20.0, 12.0, 22.0),
            (4.93, 4.93, 6.34, 6.34),
            (17.66, 17.66, 19.07, 19.07),
            (2.0, 12.0, 4.0, 12.0),
            (20.0, 12.0, 22.0, 12.0),
            (6.34, 17.66, 4.93, 19.07),
            (19.07, 4.93, 17.66, 6.34)
        ]
        for ray in rays {
            path.move(to: pt(ray.0, ray.1))
            path.addLine(to: pt(ray.2, ray.3))
        }
        return path
    }
}

// MARK: - Pure System Update Display Model (Zero Green Text, Zero Redundant Words)

public struct SystemUpdateDisplayState: Sendable, Equatable {
    public let statusText: String
    public let actionTitle: String
    public let isBlueStatus: Bool
    public let isBluePill: Bool
    public let isTracing: Bool

    public init(
        statusText: String,
        actionTitle: String,
        isBlueStatus: Bool,
        isBluePill: Bool,
        isTracing: Bool
    ) {
        self.statusText = statusText
        self.actionTitle = actionTitle
        self.isBlueStatus = isBlueStatus
        self.isBluePill = isBluePill
        self.isTracing = isTracing
    }
}

// MARK: - Locked Desktop System Tab (`03 Lucide Fine Line Monochrome`)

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
    public let appearancePreference: SteaMetalAppearancePreference?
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
    public let onSelectAppearancePreference: ((SteaMetalAppearancePreference) -> Void)?

    private enum UpdateChoreoPhase: Equatable {
        case idle
        case fadingOutStatus
        case tracingCheck
        case tracingUpdate
        case settlingStatus
    }

    @State private var hoveredRowID: String?
    @State private var isClearingShaderCache = false
    @State private var displayedShaderCacheGB: Double? = nil
    @State private var clearTask: Task<Void, Never>?

    @State private var updateChoreoPhase: UpdateChoreoPhase = .idle
    @State private var isUpdateStatusVisible: Bool = true
    @State private var updateChoreoTask: Task<Void, Never>?

    @State private var sunSpinDegrees: Double = 0
    @State private var sunScale: CGFloat = 1.0
    @State private var moonTiltDegrees: Double = 0
    @State private var systemPopScale: CGFloat = 1.0

    public init(
        hardware: MacHardwareSpec,
        deviceIdentity: MacDeviceIdentity? = nil,
        updateChecker: AutoUpdateChecker,
        updateStageOverride: ConsoleSystemUpdateStage? = nil,
        appearance: SteaMetalAppearance,
        appearancePreference: SteaMetalAppearancePreference? = nil,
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
        onSelectAppearance: ((SteaMetalAppearance) -> Void)? = nil,
        onSelectAppearancePreference: ((SteaMetalAppearancePreference) -> Void)? = nil
    ) {
        self.hardware = hardware
        self.deviceIdentity = deviceIdentity ?? MacDeviceIdentity.detectCurrent(hardware: hardware)
        self.updateChecker = updateChecker
        self.updateStageOverride = updateStageOverride
        self.appearance = appearance
        self.appearancePreference = appearancePreference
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
        self.onSelectAppearancePreference = onSelectAppearancePreference
    }

    // MARK: - Pure Testable Helpers

    /// Strips a redundant trailing `(M4)` / `(M4 Pro)` chip suffix from the hardware headline
    /// because the exact chip name is already listed in the hardware ledger below.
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

    /// Parses numeric gigabytes from shader cache labels (e.g. `"2.4 GB"` -> `2.4`, `"512 MB"` -> `0.5`).
    public nonisolated static func parseShaderCacheGB(from label: String) -> Double {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0.0 }
        let lower = trimmed.lowercased()
        let tokens = trimmed.components(separatedBy: CharacterSet(charactersIn: "0123456789.").inverted)
        guard let numeric = tokens.first(where: { !$0.isEmpty }),
              let value = Double(numeric),
              value.isFinite,
              value > 0 else {
            return 0.0
        }
        if lower.contains("mb") {
            return value / 1024.0
        }
        return value
    }

    /// Formats a shader cache gigabyte value with consistent 1-decimal tabular formatting.
    public nonisolated static func formatShaderCacheGB(_ gb: Double) -> String {
        String(format: "%.1f GB", max(0.0, gb))
    }

    /// Computes locked monochrome System 03 update status text & action pill state:
    /// - Up to date: calm `mutedInk` `"Up to date"` + `[Check]` (zero green!)
    /// - Available: Steam blue `"vX.Y.Z"` only (no `"available"` word!) + Steam blue `[Update]`
    /// - Downloading/Verifying: `"42%"` / `"Verifying"` + Steam blue `[Updating]` Perimeter Trace
    /// - Staged/Installed: empty status text (zero `"Ready to restart"`!) + standalone `[Restart]`
    public nonisolated static func resolveUpdateDisplay(
        checkerStatus: UpdateCheckStatus,
        stageOverride: ConsoleSystemUpdateStage?,
        isCheckingTrace: Bool = false,
        isUpdatingTrace: Bool = false
    ) -> SystemUpdateDisplayState {
        let stage: ConsoleSystemUpdateStage = {
            if let stageOverride, stageOverride != .current {
                return stageOverride
            }
            return ConsoleSystemUpdateStage.from(checkerStatus: checkerStatus)
        }()

        switch checkerStatus {
        case .downloading(_, let progress):
            let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
            return SystemUpdateDisplayState(
                statusText: "\(pct)%",
                actionTitle: "Updating",
                isBlueStatus: true,
                isBluePill: true,
                isTracing: true
            )
        case .verifying:
            return SystemUpdateDisplayState(
                statusText: "Verifying",
                actionTitle: "Updating",
                isBlueStatus: true,
                isBluePill: true,
                isTracing: true
            )
        case .checking:
            return SystemUpdateDisplayState(
                statusText: "",
                actionTitle: "Checking",
                isBlueStatus: false,
                isBluePill: false,
                isTracing: true
            )
        case .staged:
            return SystemUpdateDisplayState(
                statusText: "",
                actionTitle: "Restart",
                isBlueStatus: false,
                isBluePill: false,
                isTracing: false
            )
        case .updateAvailable(let info):
            if isUpdatingTrace {
                return SystemUpdateDisplayState(
                    statusText: "",
                    actionTitle: "Updating",
                    isBlueStatus: true,
                    isBluePill: true,
                    isTracing: true
                )
            }
            return SystemUpdateDisplayState(
                statusText: "v\(info.version)",
                actionTitle: "Update",
                isBlueStatus: true,
                isBluePill: true,
                isTracing: false
            )
        default:
            break
        }

        if isUpdatingTrace {
            return SystemUpdateDisplayState(
                statusText: "",
                actionTitle: "Updating",
                isBlueStatus: true,
                isBluePill: true,
                isTracing: true
            )
        }
        if isCheckingTrace {
            return SystemUpdateDisplayState(
                statusText: "",
                actionTitle: "Checking",
                isBlueStatus: false,
                isBluePill: false,
                isTracing: true
            )
        }

        switch stage {
        case .checking:
            return SystemUpdateDisplayState(
                statusText: "",
                actionTitle: "Checking",
                isBlueStatus: false,
                isBluePill: false,
                isTracing: true
            )
        case .installing:
            return SystemUpdateDisplayState(
                statusText: "Verifying",
                actionTitle: "Updating",
                isBlueStatus: true,
                isBluePill: true,
                isTracing: true
            )
        case .available(let ver):
            return SystemUpdateDisplayState(
                statusText: "v\(ver)",
                actionTitle: "Update",
                isBlueStatus: true,
                isBluePill: true,
                isTracing: false
            )
        case .installed:
            return SystemUpdateDisplayState(
                statusText: "",
                actionTitle: "Restart",
                isBlueStatus: false,
                isBluePill: false,
                isTracing: false
            )
        case .current:
            return SystemUpdateDisplayState(
                statusText: "Up to date",
                actionTitle: "Check",
                isBlueStatus: false,
                isBluePill: false,
                isTracing: false
            )
        }
    }

    /// Canonical display order for the flat monochrome Graphics Engine segmented control.
    public nonisolated static let engineOptions: [(engine: ConsoleGraphicsEngine, label: String)] = [
        (.autoMetal, "Auto"),
        (.dxmt, "DXMT"),
        (.d3dMetal4, "D3DMetal")
    ]

    // MARK: - Pure Monochrome Palette (ZERO Green Text, ZERO Status Dots)

    private var isDark: Bool { theme.isDark }
    private var ink: Color { theme.primaryInk }
    private var mutedInk: Color { theme.mutedInk }
    private var whisperInk: Color {
        isDark
            ? Color(hex: 0xF2F4F8, opacity: 0.36)
            : Color(hex: 0x12151C, opacity: 0.42)
    }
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
    private var blueColor: Color {
        isDark ? Color(hex: 0x4EA1FF) : Color(hex: 0x1C72E2)
    }

    private var effectiveAppearancePreference: SteaMetalAppearancePreference {
        if let appearancePreference { return appearancePreference }
        return appearance == .dark ? .dark : .light
    }

    private var isShaderCacheCleared: Bool {
        !isClearingShaderCache && Self.parseShaderCacheGB(from: shaderCacheLabel) <= 0.001
    }

    private var displayedShaderCacheText: String {
        if let liveGB = displayedShaderCacheGB {
            return Self.formatShaderCacheGB(liveGB)
        }
        return shaderCacheLabel
    }

    private var isLiveUpdateInFlight: Bool {
        switch updateChecker.status {
        case .checking, .downloading, .verifying:
            return true
        default:
            break
        }
        if let override = updateStageOverride {
            switch override {
            case .checking, .installing: return true
            default: break
            }
        }
        return false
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
        .onChange(of: shaderCacheLabel) { _, next in
            if !isClearingShaderCache && Self.parseShaderCacheGB(from: next) > 0.001 {
                displayedShaderCacheGB = nil
            }
        }
        .onDisappear {
            clearTask?.cancel()
            updateChoreoTask?.cancel()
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

    // MARK: - Right Column: 3 Tracked Editorial Sections (Selective 10.5pt Whispers, Zero Boxes)

    private func settingsColumn(scale s: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: (24.0 * SteaMetalViewport.clamp(s, 0.90, 1.12)).rounded()) {
            // Section 1: STEAM
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading("STEAM")
                steamAccountRow
            }

            // Section 2: ENGINE & PERFORMANCE (selective 10.5pt technical whisper subtitles)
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

            // Section 3: APPLICATION (pure single-line rows, zero subtitles)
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
                    SteaMetalPerimeterTracePill(
                        label: isLibrarySyncing ? "Syncing" : "Resync",
                        isTracing: isLibrarySyncing,
                        isBlueAccent: false,
                        isDisabled: isLibrarySyncing,
                        minWidth: 82,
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
                SteaMetalPerimeterTracePill(
                    label: "Sign In",
                    isTracing: false,
                    isBlueAccent: false,
                    isDisabled: false,
                    minWidth: 82,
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
            .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.80), value: graphicsEngine)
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
            .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.80), value: isGpuGuardEnabled)
        }
    }

    private var shaderCacheRow: some View {
        let pillLabel: String = {
            if isClearingShaderCache { return "Clearing" }
            if isShaderCacheCleared { return "Cleared" }
            return "Clear"
        }()

        return settingRowContainer(
            id: "shader-cache",
            title: "Shader Cache",
            subtitle: "Pre-compiled game pipelines on disk"
        ) {
            HStack(spacing: 12) {
                Text(displayedShaderCacheText)
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(mutedInk)

                SteaMetalPerimeterTracePill(
                    label: pillLabel,
                    isTracing: isClearingShaderCache,
                    isBlueAccent: false,
                    isDisabled: isShaderCacheCleared,
                    minWidth: 82,
                    action: triggerClearShaderCache
                )
            }
        }
    }

    private var updatesRow: some View {
        let display = Self.resolveUpdateDisplay(
            checkerStatus: updateChecker.status,
            stageOverride: updateStageOverride,
            isCheckingTrace: updateChoreoPhase == .tracingCheck,
            isUpdatingTrace: updateChoreoPhase == .tracingUpdate
        )

        let showLiveProgressStatus: Bool = {
            switch updateChecker.status {
            case .downloading, .verifying:
                return true
            default:
                return false
            }
        }()

        let statusOpacity: Double = {
            if display.statusText.isEmpty { return 0 }
            if showLiveProgressStatus { return 1 }
            if updateChoreoPhase == .fadingOutStatus
                || updateChoreoPhase == .tracingCheck
                || updateChoreoPhase == .settlingStatus {
                return 0
            }
            return isUpdateStatusVisible ? 1 : 0
        }()

        return settingRowContainer(id: "updates", title: "Updates", subtitle: nil) {
            HStack(spacing: 12) {
                if !display.statusText.isEmpty {
                    Text(display.statusText)
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(display.isBlueStatus ? blueColor : mutedInk)
                        .lineLimit(1)
                        .opacity(statusOpacity)
                        .animation(isSnapshot ? nil : .easeInOut(duration: 0.15), value: statusOpacity)
                }

                SteaMetalPerimeterTracePill(
                    label: display.actionTitle,
                    isTracing: display.isTracing,
                    isBlueAccent: display.isBluePill,
                    isDisabled: updateChoreoPhase != .idle || display.isTracing,
                    minWidth: 82,
                    action: triggerChoreographedUpdateAction
                )
            }
        }
    }

    private var appearanceRow: some View {
        let activePref = effectiveAppearancePreference
        return settingRowContainer(id: "appearance", title: "Appearance", subtitle: nil) {
            HStack(spacing: 2) {
                ForEach(SteaMetalAppearancePreference.allCases) { option in
                    let isSelected = activePref == option
                    Button {
                        selectAppearancePreference(option)
                    } label: {
                        HStack(spacing: 5.5) {
                            appearanceGlyph(for: option, isSelected: isSelected)
                            Text(option.rawValue)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? ink : mutedInk)
                        .padding(.horizontal, 11)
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
            .animation(isSnapshot ? nil : .spring(response: 0.34, dampingFraction: 0.80), value: activePref)
        }
    }

    @ViewBuilder
    private func appearanceGlyph(for option: SteaMetalAppearancePreference, isSelected: Bool) -> some View {
        let strokeStyle = StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)
        let color = isSelected ? ink : mutedInk
        switch option {
        case .system:
            LucideLaptopMinimalShape()
                .stroke(color, style: strokeStyle)
                .frame(width: 13, height: 13)
                .scaleEffect(systemPopScale)
        case .dark:
            LucideMoonStarShape()
                .stroke(color, style: strokeStyle)
                .frame(width: 13, height: 13)
                .rotationEffect(.degrees(moonTiltDegrees))
        case .light:
            LucideSunShape()
                .stroke(color, style: strokeStyle)
                .frame(width: 13, height: 13)
                .rotationEffect(.degrees(sunSpinDegrees))
                .scaleEffect(sunScale)
        }
    }

    // MARK: - Shared Row Primitive

    private func settingRowContainer<Trailing: View>(
        id: String,
        title: String,
        subtitle: String?,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: subtitle == nil ? 0 : 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .tracking(-0.2)
                    .foregroundStyle(ink)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(whisperInk)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 14)

            trailing()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, subtitle == nil ? 13 : 11)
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

    // MARK: - Actions & Choreographed Micro-Motion

    private func selectGraphicsEngine(_ engine: ConsoleGraphicsEngine) {
        guard engine != graphicsEngine else { return }
        if let onSelectGraphicsEngine {
            onSelectGraphicsEngine(engine)
        } else {
            onCycleGraphicsEngine()
        }
    }

    private func selectAppearancePreference(_ target: SteaMetalAppearancePreference) {
        guard target != effectiveAppearancePreference else { return }

        if !isSnapshot {
            switch target {
            case .light:
                sunSpinDegrees = -45
                sunScale = 0.84
                withAnimation(.spring(response: 0.42, dampingFraction: 0.66)) {
                    sunSpinDegrees = 0
                    sunScale = 1.0
                }
            case .dark:
                moonTiltDegrees = 26
                withAnimation(.spring(response: 0.44, dampingFraction: 0.68)) {
                    moonTiltDegrees = 0
                }
            case .system:
                systemPopScale = 0.86
                withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                    systemPopScale = 1.0
                }
            }
        }

        if let onSelectAppearancePreference {
            onSelectAppearancePreference(target)
        } else {
            switch target {
            case .dark:
                if let onSelectAppearance {
                    onSelectAppearance(.dark)
                } else if appearance != .dark {
                    onToggleAppearance()
                }
            case .light:
                if let onSelectAppearance {
                    onSelectAppearance(.light)
                } else if appearance != .light {
                    onToggleAppearance()
                }
            case .system:
                let osIsDark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .aqua
                let resolved: SteaMetalAppearance = osIsDark ? .dark : .light
                if let onSelectAppearance {
                    onSelectAppearance(resolved)
                } else if appearance != resolved {
                    onToggleAppearance()
                }
            }
        }
    }

    private func triggerClearShaderCache() {
        guard !isClearingShaderCache, !isShaderCacheCleared else { return }
        if isSnapshot {
            onClearShaderCache()
            return
        }

        let startGB = Self.parseShaderCacheGB(from: shaderCacheLabel)
        isClearingShaderCache = true
        displayedShaderCacheGB = startGB
        clearTask?.cancel()

        clearTask = Task { @MainActor in
            let steps = 28
            let stepDurationMs = 30
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(stepDurationMs))
                guard !Task.isCancelled else { return }
                let t = Double(step) / Double(steps)
                let eased = t < 0.5
                    ? 2.0 * t * t
                    : 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0
                displayedShaderCacheGB = max(0.0, startGB * (1.0 - eased))
            }
            guard !Task.isCancelled else { return }
            displayedShaderCacheGB = 0.0
            onClearShaderCache()
            isClearingShaderCache = false
        }
    }

    private func triggerChoreographedUpdateAction() {
        guard updateChoreoPhase == .idle else { return }
        let currentDisplay = Self.resolveUpdateDisplay(
            checkerStatus: updateChecker.status,
            stageOverride: updateStageOverride
        )
        if isSnapshot || currentDisplay.actionTitle == "Restart" {
            onCheckUpdatesNow()
            return
        }

        let isStartingDownload = currentDisplay.actionTitle == "Update"
        updateChoreoTask?.cancel()
        updateChoreoTask = Task { @MainActor in
            // Beat 1 (150ms): Fade adjacent status cleanly to 0 before starting Perimeter Trace
            updateChoreoPhase = .fadingOutStatus
            withAnimation(.easeOut(duration: 0.15)) {
                isUpdateStatusVisible = false
            }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }

            // Beat 2: Run Perimeter Pill Trace + real update check / download
            updateChoreoPhase = isStartingDownload ? .tracingUpdate : .tracingCheck
            onCheckUpdatesNow()

            // Crisp minimum visible trace window (680ms) while waiting for any real network work
            try? await Task.sleep(for: .milliseconds(680))
            while !Task.isCancelled && isLiveUpdateInFlight {
                try? await Task.sleep(for: .milliseconds(45))
            }
            guard !Task.isCancelled else { return }

            // Beat 3: Settle pill cleanly, then fade new status smoothly in 120ms later
            updateChoreoPhase = .settlingStatus
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            updateChoreoPhase = .idle
            withAnimation(.easeIn(duration: 0.18)) {
                isUpdateStatusVisible = true
            }
        }
    }
}
