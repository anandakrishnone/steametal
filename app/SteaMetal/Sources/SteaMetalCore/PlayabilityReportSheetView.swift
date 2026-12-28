import SwiftUI

// MARK: - Locked Two-Tab Expected & Original Benchmark Sheet (680 x 446 pt, SF Pro Rounded)

public enum PlayabilitySheetTab: String, CaseIterable, Sendable, Equatable {
    case expected = "Expected"
    case benchmark = "Benchmark"
}

public struct PlayabilityReportSheetView: View {
    @Environment(\.steametalTheme) private var theme
    @Namespace private var segNamespace

    public let game: GameLibraryItem
    public let hardware: MacHardwareSpec
    public let report: PlayabilityReport
    public let recordedBenchmark: RecordedGameBenchmark?
    public let onClose: () -> Void
    public let onProceedInstallOrPlay: () -> Void

    @State private var selectedTab: PlayabilitySheetTab

    public init(
        game: GameLibraryItem,
        hardware: MacHardwareSpec,
        report: PlayabilityReport,
        recordedBenchmark: RecordedGameBenchmark? = nil,
        initialTab: PlayabilitySheetTab = .expected,
        onClose: @escaping () -> Void,
        onProceedInstallOrPlay: @escaping () -> Void
    ) {
        self.game = game
        self.hardware = hardware
        self.report = report
        self.recordedBenchmark = recordedBenchmark
        self._selectedTab = State(initialValue: initialTab)
        self.onClose = onClose
        self.onProceedInstallOrPlay = onProceedInstallOrPlay
    }

    nonisolated public static let windowWidth: CGFloat = 680
    nonisolated public static let windowHeight: CGFloat = 446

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

    private var expectedAccent: Color {
        switch report.verdict {
        case .runsGreat: return okColor
        case .playable: return blueColor
        case .tweaksNeeded, .lowStorage: return amberColor
        case .unsupported: return coralColor
        }
    }

    private func benchmarkAccent(for benchmark: RecordedGameBenchmark) -> Color {
        if benchmark.averageFPS >= 58 { return okColor }
        if benchmark.averageFPS >= 40 { return blueColor }
        return amberColor
    }

    private var ctaTitle: String {
        if game.installed || recordedBenchmark != nil { return "Play" }
        return report.primaryActionTitle
    }

    private var ctaEnabled: Bool {
        game.installed || recordedBenchmark != nil || report.verdict.isInstallRecommended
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
                        selectedTab = tab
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

    // MARK: - Locked View 1: Expected (Pure Full-Height Artwork + Tick Dial + 3 Hairline Rows, Zero Divider)

    private var expectedPane: some View {
        let expectedFill: Double = report.score == 0 ? 1.0 : max(0.10, Double(report.score) / 100.0)

        return HStack(spacing: 24) {
            // Left Half: Strictly bounded 50% rounded artwork (never expands into right column)
            GameCoverArtView(game: game)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(surfLine, lineWidth: 1)
                )
                .layoutPriority(0)

            // Right Half: Centered Tick Dial + Tracked Verdict Kicker + 3 Hairline Rows
            VStack(spacing: 0) {
                Spacer(minLength: 4)

                VStack(spacing: 6) {
                    PlayabilityTickDialView(
                        fillFraction: expectedFill,
                        accent: expectedAccent,
                        trackColor: barTrack,
                        valueText: report.predictedAvgFPS > 0 ? "\(report.predictedAvgFPS)" : "0",
                        unitText: report.predictedAvgFPS > 0 ? "FPS" : "BLOCKED",
                        ink: ink,
                        mutedInk: mutedInk,
                        isBlocked: report.score == 0,
                        dialWidth: 142,
                        dialHeight: 120,
                        valueSize: 40,
                        unitSize: 10
                    )

                    Text(report.verdict.displayBadgeTitle.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(1.54)
                        .foregroundStyle(expectedAccent)
                }

                Spacer(minLength: 8)

                VStack(spacing: 0) {
                    hairlineMetricRow(label: "Smoothness", value: report.smoothnessDisplayLabel, valueColor: ink, verticalPadding: 10)
                    hairlineMetricRow(label: "Graphics", value: report.graphicsPresetLabel, valueColor: ink, verticalPadding: 10)
                    hairlineMetricRow(label: "Upscaling", value: report.upscalingDisplayLabel, valueColor: ink, verticalPadding: 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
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

    // MARK: - Footer (Clean Right-Aligned Actions, No Redundant Hardware Footnote)

    private var footerBar: some View {
        HStack(spacing: 8) {
            Spacer()

            Button(action: onClose) {
                Text("Close")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ink)
                    .padding(.horizontal, 16)
                    .frame(height: 30)
                    .background(Capsule().fill(softBg))
            }
            .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))

            Button(action: onProceedInstallOrPlay) {
                Text(ctaTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.ctaForeground)
                    .padding(.horizontal, 20)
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
