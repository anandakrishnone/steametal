import SwiftUI
import Observation

// MARK: - Locked Two-Tab Expected & Original Benchmark Sheet (680 x 446 pt, SF Pro Rounded)

public enum PlayabilitySheetTab: String, CaseIterable, Sendable, Equatable {
    case expected = "Expected"
    case benchmark = "Benchmark"
}

public enum PlayabilityPresetFocusRow: Int, CaseIterable, Sendable, Equatable {
    case resolution = 0
    case quality = 1
}

/// Shared observable state enabling full mouse, keyboard, and gamepad navigation inside
/// `PlayabilityReportSheetView` (tab switching, 3D cover flip, Resolution/Quality tubes, Reset, Done).
@MainActor
@Observable
public final class PlayabilitySheetControlState {
    public var selectedTab: PlayabilitySheetTab
    public var isPresetFlipped: Bool
    public var focusedPresetRow: PlayabilityPresetFocusRow
    public var selectedResolution: PlayabilityResolutionTarget
    public var selectedQuality: PlayabilityQualityTarget
    public var hasCustomPreset: Bool

    public init(
        initialTab: PlayabilitySheetTab = .expected,
        resolution: PlayabilityResolutionTarget = .hd1080,
        quality: PlayabilityQualityTarget = .high
    ) {
        self.selectedTab = initialTab
        self.isPresetFlipped = false
        self.focusedPresetRow = .resolution
        self.selectedResolution = resolution
        self.selectedQuality = quality
        self.hasCustomPreset = false
    }

    public func reset(to report: PlayabilityReport, initialTab: PlayabilitySheetTab = .expected) {
        selectedTab = initialTab
        isPresetFlipped = false
        focusedPresetRow = .resolution
        selectedResolution = report.targetResolution
        selectedQuality = report.targetQuality
        hasCustomPreset = false
    }

    public func switchTab(delta: Int) {
        let tabs = PlayabilitySheetTab.allCases
        guard let idx = tabs.firstIndex(of: selectedTab), !tabs.isEmpty else { return }
        let next = ((idx + delta) % tabs.count + tabs.count) % tabs.count
        selectedTab = tabs[next]
        if selectedTab != .expected {
            isPresetFlipped = false
        }
    }

    public func toggleFlip(canFlip: Bool) {
        guard canFlip else {
            isPresetFlipped = false
            return
        }
        if selectedTab != .expected {
            selectedTab = .expected
            isPresetFlipped = true
            return
        }
        isPresetFlipped.toggle()
    }

    public func movePresetFocus(delta: Int) {
        let rows = PlayabilityPresetFocusRow.allCases
        let next = ((focusedPresetRow.rawValue + delta) % rows.count + rows.count) % rows.count
        focusedPresetRow = PlayabilityPresetFocusRow(rawValue: next) ?? .resolution
    }

    public func stepFocusedPreset(delta: Int) {
        let step = delta >= 0 ? 1 : -1
        switch focusedPresetRow {
        case .resolution:
            let all = PlayabilityResolutionTarget.allCases
            if let idx = all.firstIndex(of: selectedResolution) {
                let next = max(0, min(all.count - 1, idx + step))
                selectedResolution = all[next]
                hasCustomPreset = true
            }
        case .quality:
            let all = PlayabilityQualityTarget.allCases
            if let idx = all.firstIndex(of: selectedQuality) {
                let next = max(0, min(all.count - 1, idx + step))
                selectedQuality = all[next]
                hasCustomPreset = true
            }
        }
    }

    public func resetPreset(to report: PlayabilityReport) {
        selectedResolution = report.targetResolution
        selectedQuality = report.targetQuality
        hasCustomPreset = false
    }
}

public struct PlayabilityReportSheetView: View {
    @Environment(\.steametalTheme) private var theme
    @Namespace private var segNamespace
    @Namespace private var resTubeNamespace
    @Namespace private var qualTubeNamespace

    public let game: GameLibraryItem
    public let hardware: MacHardwareSpec
    public let report: PlayabilityReport
    public let recordedBenchmark: RecordedGameBenchmark?
    public let externalControlState: PlayabilitySheetControlState?
    public let consolePromptInputMode: ConsolePromptInputMode?
    public let onClose: () -> Void
    public let onProceedInstallOrPlay: () -> Void

    @State private var fallbackControlState: PlayabilitySheetControlState
    @State private var isChipHovered: Bool = false
    @State private var isResetHovered: Bool = false
    @State private var isDoneHovered: Bool = false

    public init(
        game: GameLibraryItem,
        hardware: MacHardwareSpec,
        report: PlayabilityReport,
        recordedBenchmark: RecordedGameBenchmark? = nil,
        initialTab: PlayabilitySheetTab = .expected,
        controlState: PlayabilitySheetControlState? = nil,
        consolePromptInputMode: ConsolePromptInputMode? = nil,
        onClose: @escaping () -> Void,
        onProceedInstallOrPlay: @escaping () -> Void
    ) {
        self.game = game
        self.hardware = hardware
        self.report = report
        self.recordedBenchmark = recordedBenchmark
        self.externalControlState = controlState
        self.consolePromptInputMode = consolePromptInputMode
        self._fallbackControlState = State(
            initialValue: PlayabilitySheetControlState(
                initialTab: initialTab,
                resolution: report.targetResolution,
                quality: report.targetQuality
            )
        )
        self.onClose = onClose
        self.onProceedInstallOrPlay = onProceedInstallOrPlay
    }

    private var control: PlayabilitySheetControlState {
        externalControlState ?? fallbackControlState
    }

    private var selectedTab: PlayabilitySheetTab { control.selectedTab }
    private var isPresetFlipped: Bool { control.isPresetFlipped }
    private var selectedResolution: PlayabilityResolutionTarget { control.selectedResolution }
    private var selectedQuality: PlayabilityQualityTarget { control.selectedQuality }
    private var hasCustomPreset: Bool { control.hasCustomPreset }

    nonisolated public static let windowWidth: CGFloat = 680
    nonisolated public static let windowHeight: CGFloat = 446

    private var activeReport: PlayabilityReport {
        if !hasCustomPreset || report.verdict == .unsupported {
            return report
        }
        return PlayabilityEngine.evaluate(
            game: game,
            hardware: hardware,
            resolution: selectedResolution,
            quality: selectedQuality
        )
    }

    private var isDark: Bool { theme.isDark }
    private var surfBg: Color { isDark ? Color(hex: 0x13151B) : Color.white }
    private var surfBorder: Color { isDark ? Color.white.opacity(0.10) : Color(hex: 0x12151C).opacity(0.10) }
    private var surfLine: Color { isDark ? Color.white.opacity(0.09) : Color(hex: 0x12151C).opacity(0.09) }
    private var ink: Color { isDark ? Color(hex: 0xF2F4F8) : Color(hex: 0x12151C) }
    private var mutedInk: Color { isDark ? Color(hex: 0xF2F4F8).opacity(0.56) : Color(hex: 0x12151C).opacity(0.56) }
    private var barTrack: Color { isDark ? Color.white.opacity(0.10) : Color(hex: 0x12151C).opacity(0.09) }
    private var pillTrack: Color { isDark ? Color.white.opacity(0.06) : Color(hex: 0x12151C).opacity(0.05) }
    private var pillActiveBg: Color { isDark ? Color.white.opacity(0.14) : Color.white }
    private var softBg: Color { ControllersDrawerSpec.softSurfaceFill(isDark: isDark) }

    private var okColor: Color { isDark ? Color(hex: 0x34D399) : Color(hex: 0x159365) }
    private var blueColor: Color { isDark ? Color(hex: 0x3B8BF6) : Color(hex: 0x1C72E2) }
    private var amberColor: Color { isDark ? Color(hex: 0xF5A623) : Color(hex: 0xC97B0C) }
    private var coralColor: Color { isDark ? Color(hex: 0xF26D78) : Color(hex: 0xD94250) }

    private func accentRGB(for verdict: PlayabilityVerdict) -> AnimatableRGBColor {
        if isDark {
            switch verdict {
            case .runsGreat: return AnimatableRGBColor(r: 52.0 / 255.0, g: 211.0 / 255.0, b: 153.0 / 255.0)
            case .playable: return AnimatableRGBColor(r: 59.0 / 255.0, g: 139.0 / 255.0, b: 246.0 / 255.0)
            case .tweaksNeeded, .lowStorage: return AnimatableRGBColor(r: 245.0 / 255.0, g: 166.0 / 255.0, b: 35.0 / 255.0)
            case .unsupported: return AnimatableRGBColor(r: 242.0 / 255.0, g: 109.0 / 255.0, b: 120.0 / 255.0)
            }
        } else {
            switch verdict {
            case .runsGreat: return AnimatableRGBColor(r: 21.0 / 255.0, g: 147.0 / 255.0, b: 101.0 / 255.0)
            case .playable: return AnimatableRGBColor(r: 28.0 / 255.0, g: 114.0 / 255.0, b: 226.0 / 255.0)
            case .tweaksNeeded, .lowStorage: return AnimatableRGBColor(r: 201.0 / 255.0, g: 123.0 / 255.0, b: 12.0 / 255.0)
            case .unsupported: return AnimatableRGBColor(r: 217.0 / 255.0, g: 66.0 / 255.0, b: 80.0 / 255.0)
            }
        }
    }

    private var expectedAccent: Color {
        accentRGB(for: activeReport.verdict).color
    }

    private func benchmarkAccent(for benchmark: RecordedGameBenchmark) -> Color {
        if benchmark.averageFPS >= 58 { return okColor }
        if benchmark.averageFPS >= 40 { return blueColor }
        return amberColor
    }

    private var ctaTitle: String {
        if game.installed || recordedBenchmark != nil { return "Play" }
        return activeReport.primaryActionTitle
    }

    private var ctaEnabled: Bool {
        game.installed || recordedBenchmark != nil || activeReport.verdict.isInstallRecommended
    }

    private func selectResolution(_ target: PlayabilityResolutionTarget) {
        control.focusedPresetRow = .resolution
        control.selectedResolution = target
        control.hasCustomPreset = true
    }

    private func selectQuality(_ target: PlayabilityQualityTarget) {
        control.focusedPresetRow = .quality
        control.selectedQuality = target
        control.hasCustomPreset = true
    }

    private func resetPreset() {
        control.resetPreset(to: report)
    }

    private func setFlipped(_ flipped: Bool) {
        guard report.verdict != .unsupported || !flipped else { return }
        control.isPresetFlipped = flipped
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            ZStack {
                expectedPane
                    .opacity(selectedTab == .expected ? 1 : 0)
                    .offset(y: selectedTab == .expected ? 0 : 5)
                    .allowsHitTesting(selectedTab == .expected)

                benchmarkPane
                    .opacity(selectedTab == .benchmark ? 1 : 0)
                    .offset(y: selectedTab == .benchmark ? 0 : 5)
                    .allowsHitTesting(selectedTab == .benchmark)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(.spring(response: 0.34, dampingFraction: 0.84), value: selectedTab)

            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            footerBar
        }
        .frame(width: Self.windowWidth, height: Self.windowHeight)
        .background(shape.fill(surfBg))
        .overlay(shape.strokeBorder(surfBorder, lineWidth: 1))
        .clipShape(shape)
        .onChange(of: report.appID) { _, _ in
            if externalControlState == nil {
                fallbackControlState.reset(to: report)
            }
        }
        .onChange(of: report) { _, updated in
            if !control.hasCustomPreset {
                control.selectedResolution = updated.targetResolution
                control.selectedQuality = updated.targetQuality
            }
        }
    }

    // MARK: - Header (Game Identity + Spring-Sliding Expected | Benchmark Segmented Pill)

    private var headerBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(game.title)
                    .font(.system(size: 16.5, weight: .semibold, design: .rounded))
                    .tracking(-0.35)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Text("\(hardware.chipName) · \(hardware.unifiedMemoryGB) GB Unified")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 12) {
                segmentedControl

                Button(action: onClose) {
                    SheetBareCloseGlyph()
                        .stroke(ink, style: StrokeStyle(lineWidth: 1.85, lineCap: .round))
                        .frame(width: 12, height: 12)
                        .opacity(0.55)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Playability Sheet")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var segmentedControl: some View {
        HStack(spacing: 0) {
            ForEach(PlayabilitySheetTab.allCases, id: \.self) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                        control.selectedTab = tab
                        if tab != .expected {
                            control.isPresetFlipped = false
                        }
                    }
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? ink : mutedInk)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(pillActiveBg)
                                    .matchedGeometryEffect(id: "playSegThumb", in: segNamespace)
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
                .fill(pillTrack)
                .overlay(Capsule().strokeBorder(surfLine, lineWidth: 1))
        )
    }

    // MARK: - Locked View 1: Expected (01 · Ghost Reset + Matte Done 3D Flip Cover + 520ms Live Dial)

    private var expectedPane: some View {
        let current = activeReport
        let expectedFill: Double = current.score == 0 ? 1.0 : max(0.10, Double(current.score) / 100.0)
        let targetRGB = accentRGB(for: current.verdict)
        let dialSweepAnimation = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.52)

        return HStack(spacing: 24) {
            // Left Half: Strictly bounded 50% 3D Flip Card (Cover <-> Rich Color Bleed Matte Preset Back)
            PlayabilityFlip3DCardView(angle: isPresetFlipped ? 180.0 : 0.0) {
                expectedCoverFrontFace(current: current)
            } back: {
                expectedPresetBackFace
            }
            .animation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.62), value: isPresetFlipped)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(0)

            // Right Half: Live 520ms Animated Tick Dial + Tracked Verdict Kicker + 3 Hairline Rows
            VStack(spacing: 0) {
                Spacer(minLength: 4)

                VStack(spacing: 6) {
                    AnimatedPlayabilityTickDialView(
                        fillFraction: expectedFill,
                        fpsValue: Double(current.predictedAvgFPS),
                        accentRGB: targetRGB,
                        trackColor: barTrack,
                        unitText: current.predictedAvgFPS > 0 ? "FPS" : "BLOCKED",
                        ink: ink,
                        mutedInk: mutedInk,
                        isBlocked: current.score == 0,
                        dialWidth: 142,
                        dialHeight: 120,
                        valueSize: 40,
                        unitSize: 10
                    )
                    .animation(dialSweepAnimation, value: expectedFill)
                    .animation(dialSweepAnimation, value: current.predictedAvgFPS)
                    .animation(dialSweepAnimation, value: targetRGB)

                    Text(current.verdict.displayBadgeTitle.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(1.54)
                        .foregroundStyle(expectedAccent)
                        .animation(dialSweepAnimation, value: current.verdict)
                }

                Spacer(minLength: 8)

                VStack(spacing: 0) {
                    if current.verdict == .unsupported {
                        hairlineMetricRow(label: "Smoothness", value: current.smoothnessDisplayLabel, valueColor: ink, verticalPadding: 10)
                    } else {
                        animatedSmoothnessMetricRow(low1FPS: Double(current.predictedLow1PctFPS), animation: dialSweepAnimation)
                    }
                    hairlineMetricRow(label: "Graphics", value: current.graphicsPresetLabel, valueColor: ink, verticalPadding: 10)
                    hairlineMetricRow(label: "Upscaling", value: current.upscalingDisplayLabel, valueColor: ink, verticalPadding: 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
    }

    private func expectedCoverFrontFace(current: PlayabilityReport) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let canFlip = current.verdict != .unsupported

        return ZStack(alignment: .bottomLeading) {
            GameCoverArtView(game: game)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if canFlip {
                // Subtle bottom-left dark radial corner shade so slim matte chip reads clearly on bright art
                RadialGradient(
                    stops: [
                        .init(color: Color(hex: 0x06080C).opacity(0.68), location: 0.0),
                        .init(color: Color(hex: 0x06080C).opacity(0.28), location: 0.52),
                        .init(color: Color(hex: 0x06080C).opacity(0.0), location: 1.0)
                    ],
                    center: UnitPoint(x: 0.18, y: 1.0),
                    startRadius: 4,
                    endRadius: 145
                )
                .frame(height: 94)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)

                // Slim Flat Matte Bottom-Left Corner Chip (zero gloss, zero dot)
                Button {
                    setFlipped(true)
                } label: {
                    HStack(spacing: 5) {
                        Text(current.graphicsPresetLabel)
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .tracking(-0.12)
                            .foregroundStyle(Color(hex: 0xF4F6FA).opacity(0.94))
                            .lineLimit(1)

                        LucideSlidersHorizontalShape()
                            .stroke(
                                Color(hex: 0xF4F6FA).opacity(0.72),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 10.5, height: 10.5)
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 9)
                    .frame(height: 24)
                    .background(
                        Capsule()
                            .fill(Color(hex: isChipHovered ? 0x12161E : 0x0D1016).opacity(isChipHovered ? 0.86 : 0.72))
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        Color.white.opacity(isChipHovered ? 0.22 : 0.14),
                                        lineWidth: 1
                                    )
                            )
                    )
                }
                .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isChipHovered = hovering
                    }
                }
                .padding(.leading, 11)
                .padding(.bottom, 11)
                .accessibilityLabel("Configure Graphics Preset")
            }
        }
        .clipShape(cardShape)
        .overlay(cardShape.strokeBorder(surfLine, lineWidth: 1))
        .contentShape(cardShape)
        .onTapGesture {
            if canFlip {
                setFlipped(true)
            }
        }
    }

    // MARK: - Locked Back Face: 01 · Ghost Reset + Matte Done (Rich Color Bleed Matte, Centered Header)

    private var expectedPresetBackFace: some View {
        let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return ZStack {
            Color(hex: 0x14171F)

            // Rich Color Bleed Matte Backplate (blurred saturated artwork + soft dark matte scrim, zero gloss)
            GameCoverArtView(game: game)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(1.18)
                .saturation(1.50)
                .brightness(-0.18)
                .blur(radius: 26)
                .allowsHitTesting(false)

            RadialGradient(
                stops: [
                    .init(color: Color(hex: 0x0C0F15).opacity(0.40), location: 0.0),
                    .init(color: Color(hex: 0x0A0C12).opacity(0.70), location: 1.0)
                ],
                center: UnitPoint(x: 0.5, y: 0.35),
                startRadius: 12,
                endRadius: 210
            )
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                // Centered Graphics Preset Header
                Text("Graphics Preset")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .tracking(-0.2)
                    .foregroundStyle(Color(hex: 0xF2F4F8))
                    .frame(maxWidth: .infinity, alignment: .center)

                Spacer(minLength: 8)

                // Center Controls + Hairline Split
                VStack(spacing: 13) {
                    VStack(spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("RESOLUTION")
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(1.0)
                                .foregroundStyle(Color(hex: 0xF2F4F8).opacity(0.58))
                            Spacer()
                            Text(selectedResolution.dimensionsLabel)
                                .font(.system(size: 10.5, weight: .regular).monospacedDigit())
                                .foregroundStyle(Color(hex: 0xF2F4F8).opacity(0.54))
                        }

                        resolutionTravelingTube
                    }

                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(height: 1)

                    VStack(spacing: 7) {
                        HStack {
                            Text("QUALITY")
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(1.0)
                                .foregroundStyle(Color(hex: 0xF2F4F8).opacity(0.58))
                            Spacer()
                        }

                        qualityTravelingTube
                    }
                }

                Spacer(minLength: 8)

                // Bottom-Right Action Pair: Ghost Reset + Matte Done
                HStack(spacing: 7) {
                    Spacer()

                    Button(action: resetPreset) {
                        Text("Reset")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(hex: 0xF2F4F8).opacity(isResetHovered ? 1.0 : 0.62))
                            .padding(.horizontal, 11)
                            .frame(height: 25)
                            .background(
                                Capsule()
                                    .fill(Color.white.opacity(isResetHovered ? 0.09 : 0.0))
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.14)) {
                            isResetHovered = hovering
                        }
                    }

                    Button {
                        setFlipped(false)
                    } label: {
                        Text("Done")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 13)
                            .frame(height: 25)
                            .background(
                                Capsule()
                                    .fill(Color.white.opacity(isDoneHovered ? 0.21 : 0.13))
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(
                                                Color.white.opacity(isDoneHovered ? 0.24 : 0.15),
                                                lineWidth: 1
                                            )
                                    )
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.14)) {
                            isDoneHovered = hovering
                        }
                    }
                }
            }
            .padding(.top, 17)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
        .clipShape(cardShape)
        .overlay(cardShape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private var resolutionTravelingTube: some View {
        let showFocusRing = consolePromptInputMode != nil && control.focusedPresetRow == .resolution
        return HStack(spacing: 0) {
            ForEach(PlayabilityResolutionTarget.allCases, id: \.self) { option in
                let isSelected = selectedResolution == option
                Button {
                    selectResolution(option)
                } label: {
                    Text(option.tubeLabel)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? Color.white : Color(hex: 0xF2F4F8).opacity(0.64))
                        .frame(maxWidth: .infinity)
                        .frame(height: 27)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Color.white.opacity(0.19))
                                    .matchedGeometryEffect(id: "playResTubeThumb", in: resTubeNamespace)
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
                .fill(Color.black.opacity(0.28))
                .overlay(
                    Capsule()
                        .strokeBorder(
                            Color.white.opacity(showFocusRing ? 0.36 : 0.11),
                            lineWidth: showFocusRing ? 1.2 : 1.0
                        )
                )
        )
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: selectedResolution)
    }

    private var qualityTravelingTube: some View {
        let showFocusRing = consolePromptInputMode != nil && control.focusedPresetRow == .quality
        return HStack(spacing: 0) {
            ForEach(PlayabilityQualityTarget.allCases, id: \.self) { option in
                let isSelected = selectedQuality == option
                Button {
                    selectQuality(option)
                } label: {
                    Text(option.tubeLabel)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? Color.white : Color(hex: 0xF2F4F8).opacity(0.64))
                        .frame(maxWidth: .infinity)
                        .frame(height: 27)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Color.white.opacity(0.19))
                                    .matchedGeometryEffect(id: "playQualTubeThumb", in: qualTubeNamespace)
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
                .fill(Color.black.opacity(0.28))
                .overlay(
                    Capsule()
                        .strokeBorder(
                            Color.white.opacity(showFocusRing ? 0.36 : 0.11),
                            lineWidth: showFocusRing ? 1.2 : 1.0
                        )
                )
        )
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: selectedQuality)
    }

    private func animatedSmoothnessMetricRow(low1FPS: Double, animation: Animation) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            HStack(spacing: 8) {
                Text("Smoothness")
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(mutedInk)
                Spacer()
                AnimatedSmoothnessValueText(low1FPS: low1FPS, color: ink)
                    .animation(animation, value: low1FPS)
            }
            .padding(.vertical, 10)
        }
    }

    // MARK: - Locked View 2: Original Benchmark (01 · Dial + Wave & Unplayed Empty State)

    @ViewBuilder
    private var benchmarkPane: some View {
        if let benchmark = recordedBenchmark {
            recordedDialWavePane(benchmark)
        } else {
            unplayedBenchmarkPane
        }
    }

    private func recordedDialWavePane(_ benchmark: RecordedGameBenchmark) -> some View {
        let accent = benchmarkAccent(for: benchmark)
        let delta = benchmark.delta(vsExpected: report.predictedAvgFPS)
        let deltaCol = delta >= 0 ? okColor : amberColor
        let stutterCol = benchmark.stutterCount == 0 ? okColor : amberColor
        let memCol = benchmark.peakMemoryGB > report.availableMemoryPoolGB ? amberColor : ink
        let thermCol = benchmark.isThermallyCool ? okColor : amberColor
        let fillFraction = max(0.12, Double(benchmark.dialScore) / 100.0)

        return HStack(spacing: 0) {
            // Left 5/12 Column: Matching Tick Dial + Delta + Session Readout
            VStack(spacing: 7) {
                Spacer(minLength: 0)

                PlayabilityTickDialView(
                    fillFraction: fillFraction,
                    accent: accent,
                    trackColor: barTrack,
                    valueText: "\(benchmark.averageFPS)",
                    unitText: "AVG FPS",
                    ink: ink,
                    mutedInk: mutedInk,
                    isBlocked: false,
                    dialWidth: 136,
                    dialHeight: 114,
                    valueSize: 38,
                    unitSize: 9
                )

                Text(benchmark.deltaLabel(vsExpected: report.predictedAvgFPS).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(1.32)
                    .foregroundStyle(deltaCol)

                Text("1% Low \(benchmark.low1PctFPS) · Peak \(benchmark.peakFPS)")
                    .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(mutedInk)
                    .padding(.top, 1)

                Text("\(benchmark.sessionDurationLabel) · \(benchmark.graphicsPresetLabel)")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(mutedInk.opacity(0.75))
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .frame(width: 244)
            .padding(.trailing, 20)

            Rectangle()
                .fill(surfLine)
                .frame(width: 1)

            // Right 7/12 Column: Smooth Fade-Gradient FPS Wave + 4 Hairline Hardware Rows
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    HStack {
                        Text("RECORDED FPS")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(1.1)
                            .foregroundStyle(mutedInk)
                        Spacer()
                        Text("60 FPS target")
                            .font(.system(size: 11, weight: .regular).monospacedDigit())
                            .foregroundStyle(mutedInk)
                    }

                    BenchmarkWaveCanvas(
                        samples: benchmark.fpsSamples,
                        accent: accent,
                        referenceLineColor: ink.opacity(0.16)
                    )
                    .frame(height: 86)
                }

                Spacer(minLength: 10)

                VStack(spacing: 0) {
                    hairlineMetricRow(label: "Stutters", value: benchmark.stutterLabel, valueColor: stutterCol, verticalPadding: 8)
                    hairlineMetricRow(label: "GPU Avg", value: "\(benchmark.gpuAveragePercent)%", valueColor: ink, verticalPadding: 8)
                    hairlineMetricRow(label: "Peak Memory", value: String(format: "%.1f GB", benchmark.peakMemoryGB), valueColor: memCol, verticalPadding: 8)
                    hairlineMetricRow(label: "Thermal", value: benchmark.thermalLabel, valueColor: thermCol, verticalPadding: 8)
                }
            }
            .padding(.leading, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
    }

    private var unplayedBenchmarkPane: some View {
        let isBlocked = report.verdict == .unsupported
        return VStack(spacing: 12) {
            Spacer(minLength: 0)

            PlayabilityTickDialView(
                fillFraction: 0.0,
                accent: barTrack,
                trackColor: barTrack,
                valueText: "00",
                unitText: "FPS",
                ink: mutedInk,
                mutedInk: mutedInk,
                isBlocked: false,
                dialWidth: 132,
                dialHeight: 112,
                valueSize: 30,
                unitSize: 9.5
            )
            .opacity(0.70)

            VStack(spacing: 4) {
                Text(isBlocked ? "Cannot record on macOS" : "No benchmark recorded yet")
                    .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                    .tracking(-0.3)
                    .foregroundStyle(ink)
                Text(
                    isBlocked
                        ? "\(game.title) is blocked by Windows kernel anti-cheat and cannot launch on this Mac."
                        : "Play \(game.title) once on your \(hardware.chipName) to record real FPS, 1% lows, and frame pacing automatically."
                )
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(mutedInk)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 360)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
    }

    // MARK: - Footer (Adaptive Console Prompt Hints Left + Right-Aligned Actions)

    private var footerBar: some View {
        HStack(spacing: 8) {
            if let inputMode = consolePromptInputMode {
                HStack(spacing: 12) {
                    if isPresetFlipped {
                        HStack(spacing: 5) {
                            ConsoleInputPromptView(glyph: .dpad, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("Tune")
                        }
                        HStack(spacing: 5) {
                            ConsoleInputPromptView(glyph: .y, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("Reset")
                        }
                        HStack(spacing: 5) {
                            ConsoleInputPromptView(glyph: .a, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("Done")
                        }
                    } else {
                        HStack(spacing: 5) {
                            ConsoleInputPromptView(glyph: .lb, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("Tab")
                        }
                        if activeReport.verdict != .unsupported && selectedTab == .expected {
                            HStack(spacing: 5) {
                                ConsoleInputPromptView(glyph: .x, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                                Text("Preset")
                            }
                        }
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(mutedInk)
            }

            Spacer()

            Button(action: onClose) {
                HStack(spacing: 6) {
                    if let inputMode = consolePromptInputMode {
                        ConsoleInputPromptView(
                            glyph: .b,
                            inputMode: inputMode,
                            size: 16,
                            onLightSurface: !isDark,
                            compactKeyboard: true
                        )
                    }
                    Text(isPresetFlipped && consolePromptInputMode != nil ? "Back" : "Close")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ink)
                }
                .padding(.horizontal, consolePromptInputMode != nil ? 13 : 16)
                .frame(height: 30)
                .background(Capsule().fill(softBg))
            }
            .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))

            Button(action: onProceedInstallOrPlay) {
                HStack(spacing: 6) {
                    if let inputMode = consolePromptInputMode, !isPresetFlipped {
                        ConsoleInputPromptView(
                            glyph: .a,
                            inputMode: inputMode,
                            size: 16,
                            onLightSurface: isDark,
                            compactKeyboard: true
                        )
                    }
                    Text(ctaTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.ctaForeground)
                }
                .padding(.horizontal, consolePromptInputMode != nil ? 16 : 20)
                .frame(height: 30)
                .background(Capsule().fill(theme.ctaBackground))
            }
            .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
            .opacity(ctaEnabled ? 1.0 : 0.42)
            .disabled(!ctaEnabled)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private func hairlineMetricRow(
        label: String,
        value: String,
        valueColor: Color,
        verticalPadding: CGFloat
    ) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(mutedInk)
                Spacer()
                Text(value)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
            }
            .padding(.vertical, verticalPadding)
        }
    }
}

// MARK: - Locked Tick Dial Instrument Gauge (270-Degree Arc + 19 Inner Radial Ticks)

public struct PlayabilityTickDialView: View {
    public let fillFraction: Double
    public let accent: Color
    public let trackColor: Color
    public let valueText: String
    public let unitText: String
    public let ink: Color
    public let mutedInk: Color
    public let isBlocked: Bool
    public let dialWidth: CGFloat
    public let dialHeight: CGFloat
    public let valueSize: CGFloat
    public let unitSize: CGFloat

    public init(
        fillFraction: Double,
        accent: Color,
        trackColor: Color,
        valueText: String,
        unitText: String,
        ink: Color,
        mutedInk: Color,
        isBlocked: Bool = false,
        dialWidth: CGFloat = 142,
        dialHeight: CGFloat = 120,
        valueSize: CGFloat = 40,
        unitSize: CGFloat = 10
    ) {
        self.fillFraction = fillFraction
        self.accent = accent
        self.trackColor = trackColor
        self.valueText = valueText
        self.unitText = unitText
        self.ink = ink
        self.mutedInk = mutedInk
        self.isBlocked = isBlocked
        self.dialWidth = dialWidth
        self.dialHeight = dialHeight
        self.valueSize = valueSize
        self.unitSize = unitSize
    }

    public var body: some View {
        ZStack {
            Canvas { ctx, size in
                let sx = size.width / 132.0
                let sy = size.height / 114.0
                let scale = min(sx, sy)
                let cx = size.width * 0.5
                let cy = 62.0 * scale + (size.height - 114.0 * scale) * 0.5
                let rad = 50.0 * scale
                let center = CGPoint(x: cx, y: cy)
                let strokeW = 5.2 * scale

                // Full 270-degree background arc (135 deg bottom-left clockwise to 405 deg bottom-right)
                var bgArc = Path()
                bgArc.addArc(
                    center: center,
                    radius: rad,
                    startAngle: .degrees(135),
                    endAngle: .degrees(405),
                    clockwise: false
                )
                ctx.stroke(
                    bgArc,
                    with: .color(trackColor),
                    style: StrokeStyle(lineWidth: strokeW, lineCap: .round)
                )

                // Active verdict arc
                let clamped = max(0.0, min(1.0, fillFraction))
                if clamped > 0.001 {
                    var fgArc = Path()
                    fgArc.addArc(
                        center: center,
                        radius: rad,
                        startAngle: .degrees(135),
                        endAngle: .degrees(135 + 270 * clamped),
                        clockwise: false
                    )
                    ctx.stroke(
                        fgArc,
                        with: .color(accent.opacity(isBlocked ? 0.82 : 1.0)),
                        style: StrokeStyle(lineWidth: strokeW, lineCap: .round)
                    )
                }

                // 19 delicate inner radial ticks (major ticks at i % 6 == 0)
                let tickCount = 18
                for i in 0...tickCount {
                    let frac = Double(i) / Double(tickCount)
                    let deg = 135.0 + frac * 270.0
                    let radA = deg * .pi / 180.0
                    let isMajor = i % 6 == 0
                    let r1 = (isMajor ? 37.5 : 39.2) * scale
                    let r2 = 43.0 * scale
                    let p1 = CGPoint(x: cx + r1 * cos(radA), y: cy + r1 * sin(radA))
                    let p2 = CGPoint(x: cx + r2 * cos(radA), y: cy + r2 * sin(radA))

                    var tick = Path()
                    tick.move(to: p1)
                    tick.addLine(to: p2)

                    let lit = clamped > 0.001 && frac <= clamped + 0.001
                    let col: Color
                    if lit {
                        let op = isBlocked ? 0.65 : (isMajor ? 0.85 : 0.56)
                        col = accent.opacity(op)
                    } else {
                        col = trackColor
                    }
                    ctx.stroke(
                        tick,
                        with: .color(col),
                        style: StrokeStyle(lineWidth: (isMajor ? 1.6 : 1.2) * scale, lineCap: .round)
                    )
                }
            }

            VStack(spacing: 3) {
                Text(valueText)
                    .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(-1.4)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Text(unitText)
                    .font(.system(size: unitSize, weight: .semibold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }
            .padding(.top, 8)
        }
        .frame(width: dialWidth, height: dialHeight)
    }
}

// MARK: - Smooth Catmull-Rom Recorded FPS Wave with Vertical Fade Gradient

public struct BenchmarkWaveCanvas: View {
    public let samples: [Double]
    public let accent: Color
    public let referenceLineColor: Color

    public init(samples: [Double], accent: Color, referenceLineColor: Color) {
        self.samples = samples
        self.accent = accent
        self.referenceLineColor = referenceLineColor
    }

    public var body: some View {
        Canvas { ctx, size in
            guard samples.count >= 2, size.width > 4, size.height > 4 else { return }
            let padX: CGFloat = 2
            let padTop: CGFloat = 10
            let padBot: CGFloat = 4
            let peakVal = max(60.0, samples.max() ?? 60.0)
            let maxFps = max(80.0, ceil((peakVal * 1.18) / 10.0) * 10.0)
            let usableW = size.width - padX * 2
            let usableH = size.height - padTop - padBot

            // Dashed 60 FPS reference target line
            let refNorm = min(0.96, 60.0 / maxFps)
            let refY = padTop + CGFloat(1.0 - refNorm) * usableH
            var refPath = Path()
            refPath.move(to: CGPoint(x: 0, y: refY))
            refPath.addLine(to: CGPoint(x: size.width, y: refY))
            ctx.stroke(
                refPath,
                with: .color(referenceLineColor),
                style: StrokeStyle(lineWidth: 1, dash: [3, 4])
            )

            // Sample points
            let pts: [CGPoint] = samples.enumerated().map { idx, val in
                let x = padX + (CGFloat(idx) / CGFloat(samples.count - 1)) * usableW
                let norm = max(0.06, min(0.98, val / maxFps))
                let y = padTop + CGFloat(1.0 - norm) * usableH
                return CGPoint(x: x, y: y)
            }

            // Smooth Catmull-Rom cubic Bezier curve
            var linePath = Path()
            linePath.move(to: pts[0])
            for i in 0..<(pts.count - 1) {
                let p0 = pts[max(0, i - 1)]
                let p1 = pts[i]
                let p2 = pts[i + 1]
                let p3 = pts[min(pts.count - 1, i + 2)]
                let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6.0, y: p1.y + (p2.y - p0.y) / 6.0)
                let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6.0, y: p2.y - (p3.y - p1.y) / 6.0)
                linePath.addCurve(to: p2, control1: c1, control2: c2)
            }

            // Soft vertical fade gradient fill dissolving into card background
            var areaPath = linePath
            areaPath.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: size.height))
            areaPath.addLine(to: CGPoint(x: pts[0].x, y: size.height))
            areaPath.closeSubpath()

            let grad = Gradient(stops: [
                .init(color: accent.opacity(0.24), location: 0.0),
                .init(color: accent.opacity(0.0), location: 1.0)
            ])
            ctx.fill(
                areaPath,
                with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: padTop), endPoint: CGPoint(x: 0, y: size.height))
            )

            ctx.stroke(
                linePath,
                with: .color(accent),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

// MARK: - Whisper-Quiet Adaptive Gamepad Navigation Bar

public struct ControllerNavHintBar: View {
    @Environment(\.steametalTheme) private var theme

    public let style: ControllerPromptStyle
    public let contextHints: [(button: String, action: String)]

    public init(style: ControllerPromptStyle, isDrawerOrModalOpen: Bool = false) {
        self.style = style
        let a = GamepadButtonID.south.glyphLabel(for: style)
        let b = GamepadButtonID.east.glyphLabel(for: style)
        let x = GamepadButtonID.west.glyphLabel(for: style)
        let y = GamepadButtonID.north.glyphLabel(for: style)
        let lb = GamepadButtonID.leftShoulder.glyphLabel(for: style)
        let rb = GamepadButtonID.rightShoulder.glyphLabel(for: style)
        if isDrawerOrModalOpen {
            self.contextHints = [(a, "Select"), (b, "Close")]
        } else {
            self.contextHints = [
                (a, "Play"),
                (x, "Tune"),
                (y, "Controllers"),
                ("\(lb)/\(rb)", "Tabs"),
                (b, "Back")
            ]
        }
    }

    public var body: some View {
        HStack(spacing: 14) {
            ForEach(Array(contextHints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 5) {
                    Text(hint.button)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.primaryInk)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(Capsule().fill(theme.primaryInk.opacity(0.12)))
                    Text(hint.action)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(theme.mutedInk)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(
            Capsule()
                .fill(theme.pillSurfaceFill)
                .overlay(Capsule().strokeBorder(theme.pillSurfaceBorder, lineWidth: 1))
        )
    }
}

private struct SheetBareCloseGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        path.move(to: CGPoint(x: 5.5 * sx, y: 5.5 * sy))
        path.addLine(to: CGPoint(x: 18.5 * sx, y: 18.5 * sy))
        path.move(to: CGPoint(x: 18.5 * sx, y: 5.5 * sy))
        path.addLine(to: CGPoint(x: 5.5 * sx, y: 18.5 * sy))
        return path
    }
}

// MARK: - Lucide Sliders Horizontal Glyph (MIT, exact 24x24 geometry)

public struct LucideSlidersHorizontalShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()

        // Top track + knob at (16, 8) r=2
        path.move(to: CGPoint(x: 4.0 * sx, y: 8.0 * sy))
        path.addLine(to: CGPoint(x: 14.0 * sx, y: 8.0 * sy))
        path.move(to: CGPoint(x: 18.0 * sx, y: 8.0 * sy))
        path.addLine(to: CGPoint(x: 20.0 * sx, y: 8.0 * sy))
        path.addEllipse(in: CGRect(x: 14.0 * sx, y: 6.0 * sy, width: 4.0 * sx, height: 4.0 * sy))

        // Bottom track + knob at (10, 16) r=2
        path.move(to: CGPoint(x: 4.0 * sx, y: 16.0 * sy))
        path.addLine(to: CGPoint(x: 8.0 * sx, y: 16.0 * sy))
        path.move(to: CGPoint(x: 12.0 * sx, y: 16.0 * sy))
        path.addLine(to: CGPoint(x: 20.0 * sx, y: 16.0 * sy))
        path.addEllipse(in: CGRect(x: 8.0 * sx, y: 14.0 * sy, width: 4.0 * sx, height: 4.0 * sy))

        return path
    }
}

// MARK: - 3D Cover Flip Container (Exact 90-Degree Face Swap, Zero Mirror Bleed)

private struct PlayabilityFlip3DCardView<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    init(
        angle: Double,
        @ViewBuilder front: () -> Front,
        @ViewBuilder back: () -> Back
    ) {
        self.angle = angle
        self.front = front()
        self.back = back()
    }

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let showingBack = angle >= 90.0
        ZStack {
            front
                .opacity(showingBack ? 0.0 : 1.0)
                .allowsHitTesting(!showingBack)
                .rotation3DEffect(
                    .degrees(angle),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: 0.42
                )

            back
                .opacity(showingBack ? 1.0 : 0.0)
                .allowsHitTesting(showingBack)
                .rotation3DEffect(
                    .degrees(angle - 180.0),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: 0.42
                )
        }
    }
}

// MARK: - Smooth 520ms Animatable RGB, Tick Dial & Smoothness Roll

private struct AnimatableRGBColor: Equatable, VectorArithmetic, Sendable {
    var r: Double
    var g: Double
    var b: Double

    static let zero = AnimatableRGBColor(r: 0, g: 0, b: 0)

    var color: Color {
        Color(
            red: max(0.0, min(1.0, r)),
            green: max(0.0, min(1.0, g)),
            blue: max(0.0, min(1.0, b))
        )
    }

    var magnitudeSquared: Double {
        r * r + g * g + b * b
    }

    mutating func scale(by rhs: Double) {
        r *= rhs
        g *= rhs
        b *= rhs
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(r: lhs.r + rhs.r, g: lhs.g + rhs.g, b: lhs.b + rhs.b)
    }

    static func - (lhs: Self, rhs: Self) -> Self {
        Self(r: lhs.r - rhs.r, g: lhs.g - rhs.g, b: lhs.b - rhs.b)
    }
}

private struct AnimatedPlayabilityTickDialView: View, Animatable {
    var fillFraction: Double
    var fpsValue: Double
    var accentRGB: AnimatableRGBColor
    let trackColor: Color
    let unitText: String
    let ink: Color
    let mutedInk: Color
    let isBlocked: Bool
    let dialWidth: CGFloat
    let dialHeight: CGFloat
    let valueSize: CGFloat
    let unitSize: CGFloat

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatableRGBColor> {
        get { AnimatablePair(AnimatablePair(fillFraction, fpsValue), accentRGB) }
        set {
            fillFraction = newValue.first.first
            fpsValue = newValue.first.second
            accentRGB = newValue.second
        }
    }

    var body: some View {
        let roundedFPS = max(0, Int(fpsValue.rounded()))
        PlayabilityTickDialView(
            fillFraction: fillFraction,
            accent: accentRGB.color,
            trackColor: trackColor,
            valueText: isBlocked ? "0" : "\(roundedFPS)",
            unitText: unitText,
            ink: ink,
            mutedInk: mutedInk,
            isBlocked: isBlocked,
            dialWidth: dialWidth,
            dialHeight: dialHeight,
            valueSize: valueSize,
            unitSize: unitSize
        )
    }
}

private struct AnimatedSmoothnessValueText: View, Animatable {
    var low1FPS: Double
    let color: Color

    nonisolated var animatableData: Double {
        get { low1FPS }
        set { low1FPS = newValue }
    }

    var body: some View {
        Text("1% Low \(max(0, Int(low1FPS.rounded()))) FPS")
            .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
    }
}
