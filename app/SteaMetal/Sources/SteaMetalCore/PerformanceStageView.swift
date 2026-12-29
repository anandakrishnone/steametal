import SwiftUI
import AppKit

// MARK: - Locked Pure Floating Performance, Background & Logs Stage

public enum PerformanceSubTab: String, CaseIterable, Sendable, Equatable {
    case live = "Live"
    case background = "Background"
    case logs = "Logs"
}

public struct PerformanceStageView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport
    @Namespace private var segNamespace

    public let hardware: MacHardwareSpec
    public let telemetry: SystemTelemetrySnapshot
    public let frametimesMs: [Double]
    public let frametimeMetrics: FrametimeMetrics
    public let backgroundTasks: [BackgroundTaskUsage]
    public let logStore: SteaMetalLogStore
    public let activeGame: GameLibraryItem?
    public let onRefreshTelemetry: () -> Void
    public let onSimulateFrameBurst: () -> Void

    @State private var selectedSubTab: PerformanceSubTab
    @State private var selectedLogCategory: SteaMetalLogCategory? = nil
    @State private var copiedBadgeVisible: Bool = false

    public init(
        hardware: MacHardwareSpec,
        telemetry: SystemTelemetrySnapshot,
        frametimesMs: [Double],
        frametimeMetrics: FrametimeMetrics,
        backgroundTasks: [BackgroundTaskUsage],
        logStore: SteaMetalLogStore,
        activeGame: GameLibraryItem? = nil,
        initialSubTab: PerformanceSubTab = .live,
        onRefreshTelemetry: @escaping () -> Void = {},
        onSimulateFrameBurst: @escaping () -> Void = {}
    ) {
        self.hardware = hardware
        self.telemetry = telemetry
        self.frametimesMs = frametimesMs
        self.frametimeMetrics = frametimeMetrics
        self.backgroundTasks = backgroundTasks
        self.logStore = logStore
        self.activeGame = activeGame
        self._selectedSubTab = State(initialValue: initialSubTab)
        self.onRefreshTelemetry = onRefreshTelemetry
        self.onSimulateFrameBurst = onSimulateFrameBurst
    }

    private var isDark: Bool { theme.isDark }
    private var ink: Color { isDark ? Color(hex: 0xF2F4F8) : Color(hex: 0x12151C) }
    private var mutedInk: Color { isDark ? Color(hex: 0xF2F4F8).opacity(0.52) : Color(hex: 0x12151C).opacity(0.52) }
    private var surfLine: Color { isDark ? Color.white.opacity(0.08) : Color(hex: 0x12151C).opacity(0.08) }
    private var surfBorder: Color { isDark ? Color.white.opacity(0.09) : Color(hex: 0x12151C).opacity(0.09) }
    private var barTrack: Color { isDark ? Color.white.opacity(0.10) : Color(hex: 0x12151C).opacity(0.09) }
    private var pillTrack: Color { isDark ? Color.white.opacity(0.055) : Color(hex: 0x12151C).opacity(0.05) }
    private var pillActiveBg: Color { isDark ? Color.white.opacity(0.13) : Color.white }

    private var okColor: Color { isDark ? Color(hex: 0x34D399) : Color(hex: 0x159365) }
    private var blueColor: Color { isDark ? Color(hex: 0x4EA1FF) : Color(hex: 0x1C72E2) }
    private var amberColor: Color { isDark ? Color(hex: 0xF5A623) : Color(hex: 0xC97B0C) }

    // Derived consumer telemetry metrics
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

    private var peakFPS: Int {
        guard hasLiveSession else { return 0 }
        let maxSample = Int((fpsSamples.max() ?? Double(liveFPS)).rounded())
        return max(liveFPS, maxSample)
    }

    private var fpsAccent: Color {
        guard hasLiveSession else { return okColor }
        if liveFPS >= 58 { return okColor }
        if liveFPS >= 40 { return blueColor }
        return amberColor
    }

    private var fpsDialFill: Double {
        guard hasLiveSession else { return 0.0 }
        let bonus = liveFPS >= 58 ? 35.0 : 22.0
        let score = min(99.0, max(24.0, (Double(liveFPS) / 120.0) * 65.0 + bonus))
        return score / 100.0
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
        thermalTitle == "Cool" ? okColor : amberColor
    }

    private var gpuPercent: Int {
        min(100, max(0, Int(telemetry.gpuPercent.rounded())))
    }

    private var cpuPercent: Int {
        min(100, max(0, Int(telemetry.cpuPercent.rounded())))
    }

    private var gpuAccent: Color {
        gpuPercent >= 90 ? amberColor : okColor
    }

    private var memoryTight: Bool {
        telemetry.memoryUsedGB > max(1.0, telemetry.metalWorkingSetMaxGB) * 0.96
    }

    private var memoryAccent: Color {
        memoryTight ? amberColor : blueColor
    }

    private var stutterLabel: String {
        frametimeMetrics.stutterCount == 0 ? "0 hitches" : "\(frametimeMetrics.stutterCount) hitches"
    }

    private var stutterColor: Color {
        frametimeMetrics.stutterCount == 0 ? okColor : amberColor
    }

    private var sessionSubtitle: String {
        if hasLiveSession {
            let res = frametimeMetrics.renderHeight >= 1440 ? "1440p" : (frametimeMetrics.renderHeight >= 1080 ? "1080p" : "900p")
            return "\(res) · \(hardware.chipName)"
        }
        return "\(hardware.chipName) · \(hardware.unifiedMemoryGB) GB Unified"
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Pure Floating Header: Game Session Chip + Spring-Sliding Live | Background | Logs Pill
            HStack(spacing: 16) {
                sessionIdentityChip
                Spacer(minLength: 16)
                segmentedControl
            }
            .padding(.bottom, 16)

            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            // Crossfading Full-Canvas Stage (Zero Card Boxes, Zero Layout Shift, Scroll-Safe on Compact Windows)
            GeometryReader { stageProxy in
                ZStack {
                    paneContainer(minHeight: stageProxy.size.height) { livePane }
                        .opacity(selectedSubTab == .live ? 1 : 0)
                        .offset(y: selectedSubTab == .live ? 0 : 6)
                        .allowsHitTesting(selectedSubTab == .live)

                    paneContainer(minHeight: stageProxy.size.height) { backgroundPane }
                        .opacity(selectedSubTab == .background ? 1 : 0)
                        .offset(y: selectedSubTab == .background ? 0 : 6)
                        .allowsHitTesting(selectedSubTab == .background)

                    paneContainer(minHeight: stageProxy.size.height) { logsPane }
                        .opacity(selectedSubTab == .logs ? 1 : 0)
                        .offset(y: selectedSubTab == .logs ? 0 : 6)
                        .allowsHitTesting(selectedSubTab == .logs)
                }
                .frame(width: stageProxy.size.width, height: stageProxy.size.height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(.spring(response: 0.34, dampingFraction: 0.84), value: selectedSubTab)
        }
        .padding(.bottom, 28)
    }

    @ViewBuilder
    private func paneContainer<Content: View>(
        minHeight: CGFloat,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if isSnapshot {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                content()
                    .frame(maxWidth: .infinity, minHeight: max(0, minHeight), alignment: .top)
            }
        }
    }

    // MARK: - Top Session Identity & Spring-Sliding Sub-Tab Switcher

    private var sessionIdentityChip: some View {
        HStack(spacing: 12) {
            if let game = activeGame, hasLiveSession {
                GameCoverArtView(game: game)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(surfBorder, lineWidth: 1)
                    )
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(pillTrack)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(surfLine, lineWidth: 1)
                    )
                    .overlay(
                        Text(hardware.family.rawValue)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(mutedInk)
                    )
                    .frame(width: 44, height: 44)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(hasLiveSession ? (activeGame?.title ?? "Active Session") : "Ready to Play")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .tracking(-0.3)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Text(sessionSubtitle)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }
        }
    }

    private var segmentedControl: some View {
        HStack(spacing: 0) {
            ForEach(PerformanceSubTab.allCases, id: \.self) { tab in
                let isSelected = selectedSubTab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                        selectedSubTab = tab
                    }
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? ink : mutedInk)
                        .padding(.horizontal, 16)
                        .frame(height: 26)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(pillActiveBg)
                                    .matchedGeometryEffect(id: "perfSegThumb", in: segNamespace)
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

    // MARK: - Pane 1: Pure Floating Live Telemetry (Tick Dial + Wave + 4 Open-Arc Hardware Dials)

    private var livePane: some View {
        let s = viewport.scale
        return VStack(spacing: 0) {
            Spacer(minLength: (14.0 * s).rounded())

            // Hero Split: Floating Tick Dial left + Floating Smooth Wave right
            HStack(alignment: .center, spacing: (36.0 * s).rounded()) {
                VStack(spacing: 6) {
                    PerformanceHeroTickDialView(
                        fillFraction: fpsDialFill,
                        accent: fpsAccent,
                        trackColor: barTrack,
                        valueText: hasLiveSession ? "\(liveFPS)" : "00",
                        numericValue: hasLiveSession ? Double(liveFPS) : nil,
                        unitText: hasLiveSession ? "FPS" : "IDLE",
                        ink: hasLiveSession ? ink : mutedInk,
                        mutedInk: mutedInk,
                        dialWidth: (148.0 * s).rounded(),
                        dialHeight: (124.0 * s).rounded(),
                        valueSize: (44.0 * s).rounded(),
                        unitSize: 10.0 * max(0.92, s),
                        isSnapshot: isSnapshot
                    )
                    .animation(isSnapshot ? nil : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.68), value: fpsDialFill)

                    Text((hasLiveSession ? thermalTitle : "Standby").uppercased())
                        .font(.system(size: 11 * max(0.92, s), weight: .semibold, design: .rounded))
                        .tracking(1.54)
                        .foregroundStyle(thermalColor)

                    Text(hasLiveSession ? "1% Low \(low1PctFPS) · Peak \(peakFPS)" : thermalSubtitle)
                        .font(.system(size: 11.5 * max(0.92, s), weight: .regular).monospacedDigit())
                        .foregroundStyle(mutedInk)
                }
                .frame(width: (248.0 * s).rounded())

                VStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("LIVE FRAME PACING")
                            .font(.system(size: 11 * max(0.92, s), weight: .semibold))
                            .tracking(1.32)
                            .foregroundStyle(mutedInk)
                        Spacer()
                        Text(hasLiveSession ? "\(stutterLabel) · \(String(format: "%.1f ms", frametimeMetrics.avgMs))" : "Idle")
                            .font(.system(size: 11.5 * max(0.92, s), weight: .semibold).monospacedDigit())
                            .foregroundStyle(hasLiveSession ? stutterColor : mutedInk)
                    }

                    PerformanceLiveWaveCanvas(
                        fpsSamples: fpsSamples,
                        averageFPS: liveFPS,
                        accent: fpsAccent,
                        referenceLineColor: ink.opacity(0.14),
                        labelColor: ink.opacity(0.42)
                    )
                    .frame(height: (104.0 * s).rounded())
                }
                .frame(maxWidth: .infinity)
            }

            Spacer(minLength: (18.0 * s).rounded())

            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            // 4 Matching Floating Open-Arc Hardware Dials
            HStack(spacing: (24.0 * s).rounded()) {
                PerformanceMiniDialView(
                    label: "GPU",
                    valueText: "\(gpuPercent)%",
                    unitText: nil,
                    subtitle: "\(hardware.gpuCores)-Core \(hardware.family.rawValue)",
                    fillFraction: Double(gpuPercent) / 100.0,
                    accent: gpuAccent,
                    trackColor: barTrack,
                    valueColor: ink,
                    ink: ink,
                    mutedInk: mutedInk,
                    scale: s
                )
                .frame(maxWidth: .infinity)

                PerformanceMiniDialView(
                    label: "CPU",
                    valueText: "\(cpuPercent)%",
                    unitText: nil,
                    subtitle: "\(hardware.performanceCores)P + \(hardware.efficiencyCores)E Cores",
                    fillFraction: Double(cpuPercent) / 100.0,
                    accent: blueColor,
                    trackColor: barTrack,
                    valueColor: ink,
                    ink: ink,
                    mutedInk: mutedInk,
                    scale: s
                )
                .frame(maxWidth: .infinity)

                PerformanceMiniDialView(
                    label: "Memory",
                    valueText: String(format: "%.1f", telemetry.memoryUsedGB),
                    unitText: "GB",
                    subtitle: "of \(hardware.unifiedMemoryGB) GB",
                    fillFraction: telemetry.memoryUsedFraction,
                    accent: memoryAccent,
                    trackColor: barTrack,
                    valueColor: memoryTight ? amberColor : ink,
                    ink: ink,
                    mutedInk: mutedInk,
                    scale: s
                )
                .frame(maxWidth: .infinity)

                PerformanceMiniDialView(
                    label: "Thermal",
                    valueText: thermalTitle,
                    unitText: nil,
                    subtitle: thermalSubtitle,
                    fillFraction: thermalFill,
                    accent: thermalColor,
                    trackColor: barTrack,
                    valueColor: thermalColor,
                    ink: ink,
                    mutedInk: mutedInk,
                    scale: s
                )
                .frame(maxWidth: .infinity)
            }
            .padding(.top, (24.0 * s).rounded())
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
    }

    // MARK: - Pane 2: Pure Floating Background Processes

    private var backgroundPane: some View {
        let activeCount = backgroundTasks.filter(\.isActive).count
        return VStack(spacing: 0) {
            HStack {
                Text("ACTIVE PROCESSES")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.32)
                    .foregroundStyle(mutedInk)
                Spacer()
                Text("\(activeCount) active · \(String(format: "%.1f GB used", telemetry.memoryUsedGB))")
                    .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(mutedInk)
            }
            .padding(.top, 18)
            .padding(.bottom, 14)

            Rectangle()
                .fill(surfLine)
                .frame(height: 1)

            VStack(spacing: 0) {
                ForEach(Array(backgroundTasks.enumerated()), id: \.element.id) { idx, task in
                    if idx > 0 {
                        Rectangle()
                            .fill(surfLine)
                            .frame(height: 1)
                    }
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(task.name)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                            Text(task.detail)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(mutedInk)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 16)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(task.stateLabel.uppercased())
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(task.isActive ? okColor : mutedInk)
                            Text(formatTaskStats(task))
                                .font(.system(size: 12, weight: .regular).monospacedDigit())
                                .foregroundStyle(mutedInk)
                        }
                    }
                    .padding(.vertical, 18)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private func formatTaskStats(_ task: BackgroundTaskUsage) -> String {
        if task.memoryMB >= 1024 {
            return String(format: "%.1f%% · %.1f GB", task.cpuPercent, task.memoryMB / 1024.0)
        }
        return String(format: "%.1f%% · %.0f MB", task.cpuPercent, task.memoryMB)
    }

    // MARK: - Pane 3: Pure Floating Filterable Logs

    private var logsPane: some View {
        let filteredEntries = logStore.entries(
            category: selectedLogCategory,
            query: "",
            newestFirst: true
        )
        let categories: [SteaMetalLogCategory] = [.metal, .controller, .updater, .playability]

        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    logCategoryPill(title: "All", active: selectedLogCategory == nil) {
                        selectedLogCategory = nil
                    }
                    ForEach(categories) { cat in
                        logCategoryPill(title: displayCategoryTitle(cat), active: selectedLogCategory == cat) {
                            selectedLogCategory = cat
                        }
                    }
                }

                Spacer()

                Button {
                    let bundle = logStore.exportPlainText(category: selectedLogCategory)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(bundle, forType: .string)
                    copiedBadgeVisible = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1400))
                        copiedBadgeVisible = false
                    }
                } label: {
                    Text(copiedBadgeVisible ? "Copied" : "Copy Logs")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(
                            Capsule()
                                .fill(pillTrack)
                                .overlay(Capsule().strokeBorder(surfLine, lineWidth: 1))
                        )
                }
                .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
            }
            .padding(.top, 18)
            .padding(.bottom, 14)

            if filteredEntries.isEmpty {
                Spacer()
                Text("No matching activity logs")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(mutedInk)
                Spacer()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredEntries.prefix(7).enumerated()), id: \.element.id) { idx, entry in
                        if idx > 0 {
                            Rectangle()
                                .fill(surfLine)
                                .frame(height: 1)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text(Self.timeFormatter.string(from: entry.timestamp))
                                .font(.system(size: 11, weight: .regular).monospacedDigit())
                                .foregroundStyle(mutedInk)
                                .frame(width: 58, alignment: .leading)

                            Text(displayCategoryTitle(entry.category))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(logLevelColor(entry.level))
                                .frame(width: 82, alignment: .leading)

                            Text(entry.message)
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle(ink.opacity(0.88))
                                .lineLimit(1)

                            Spacer(minLength: 4)
                        }
                        .padding(.vertical, 13)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func logCategoryPill(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? ink : mutedInk)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule().fill(active ? pillActiveBg : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private func displayCategoryTitle(_ category: SteaMetalLogCategory) -> String {
        switch category {
        case .controller: return "Controllers"
        case .updater: return "Updates"
        case .playability: return "System"
        default: return category.rawValue
        }
    }

    private func logLevelColor(_ level: SteaMetalLogLevel) -> Color {
        switch level {
        case .info: return mutedInk
        case .notice: return blueColor
        case .warning: return amberColor
        case .error: return Color(hex: 0xF26D78)
        }
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}

// MARK: - Matching Open-Arc Hardware Mini Dial (Smooth Up/Down Arc Sweep + Rolling Digits)

public struct PerformanceMiniDialView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let label: String
    public let valueText: String
    public let unitText: String?
    public let subtitle: String
    public let fillFraction: Double
    public let accent: Color
    public let trackColor: Color
    public let valueColor: Color
    public let ink: Color
    public let mutedInk: Color
    public let scale: CGFloat

    public init(
        label: String,
        valueText: String,
        unitText: String?,
        subtitle: String,
        fillFraction: Double,
        accent: Color,
        trackColor: Color,
        valueColor: Color,
        ink: Color,
        mutedInk: Color,
        scale: CGFloat = 1.0
    ) {
        self.label = label
        self.valueText = valueText
        self.unitText = unitText
        self.subtitle = subtitle
        self.fillFraction = fillFraction
        self.accent = accent
        self.trackColor = trackColor
        self.valueColor = valueColor
        self.ink = ink
        self.mutedInk = mutedInk
        self.scale = scale
    }

    /// Parses numeric strings like "21%" or "10.7" so rolling digits animate directionally up/down.
    nonisolated public static func parseNumericValue(from text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "%", with: "")
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed)
    }

    public var body: some View {
        let s = SteaMetalViewport.clamp(scale, 0.84, 1.32)
        let clampedFill = max(0.05, min(1.0, fillFraction))
        let numericValue = Self.parseNumericValue(from: valueText)
        let sweepAnim: Animation? = isSnapshot ? nil : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.68)
        let digitAnim: Animation? = isSnapshot ? nil : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.52)

        VStack(spacing: (6.0 * s).rounded()) {
            ZStack {
                PerformanceMiniDialArcCanvas(
                    fillFraction: clampedFill,
                    accent: accent,
                    trackColor: trackColor
                )
                .animation(sweepAnim, value: clampedFill)

                VStack(spacing: 1.5) {
                    if let numericValue {
                        Text(valueText)
                            .font(.system(size: 15.5 * s, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(valueColor)
                            .lineLimit(1)
                            .contentTransition(.numericText(value: numericValue))
                            .animation(digitAnim, value: valueText)
                    } else {
                        Text(valueText)
                            .font(.system(size: 15.5 * s, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(valueColor)
                            .lineLimit(1)
                            .contentTransition(.opacity)
                            .animation(isSnapshot ? nil : .easeInOut(duration: 0.32), value: valueText)
                    }
                    if let unitText {
                        Text(unitText)
                            .font(.system(size: 8.5 * s, weight: .semibold, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(mutedInk)
                    }
                }
                .padding(.top, (6.0 * s).rounded())
            }
            .frame(width: (88.0 * s).rounded(), height: (76.0 * s).rounded())

            VStack(spacing: 2) {
                Text(label.uppercased())
                    .font(.system(size: 11 * max(0.92, s), weight: .semibold, design: .rounded))
                    .tracking(1.32)
                    .foregroundStyle(ink)
                Text(subtitle)
                    .font(.system(size: 11 * max(0.92, s), weight: .regular))
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }
        }
    }
}

private struct PerformanceMiniDialArcCanvas: View, Animatable {
    var fillFraction: Double
    let accent: Color
    let trackColor: Color

    nonisolated var animatableData: Double {
        get { fillFraction }
        set { fillFraction = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 84.0
            let sy = size.height / 74.0
            let canvasScale = min(sx, sy)
            let cx = size.width * 0.5
            let cy = 40.0 * canvasScale + (size.height - 74.0 * canvasScale) * 0.5
            let center = CGPoint(x: cx, y: cy)
            let rad = 31.0 * canvasScale
            let strokeW = 4.0 * canvasScale
            let clamped = max(0.05, min(1.0, fillFraction))

            var bgArc = Path()
            bgArc.addArc(center: center, radius: rad, startAngle: .degrees(135), endAngle: .degrees(405), clockwise: false)
            ctx.stroke(bgArc, with: .color(trackColor), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))

            var fgArc = Path()
            fgArc.addArc(center: center, radius: rad, startAngle: .degrees(135), endAngle: .degrees(135 + 270 * clamped), clockwise: false)
            ctx.stroke(fgArc, with: .color(accent), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))

            let ticks = 12
            let featherSpan = 0.08
            for i in 0...ticks {
                let frac = Double(i) / Double(ticks)
                let deg = 135.0 + frac * 270.0
                let radA = deg * .pi / 180.0
                let r1 = (i % 6 == 0 ? 22.8 : 24.2) * canvasScale
                let r2 = 26.5 * canvasScale
                var tick = Path()
                tick.move(to: CGPoint(x: cx + r1 * cos(radA), y: cy + r1 * sin(radA)))
                tick.addLine(to: CGPoint(x: cx + r2 * cos(radA), y: cy + r2 * sin(radA)))
                let litBlend = max(0.0, min(1.0, (clamped - frac + featherSpan) / featherSpan))
                ctx.stroke(
                    tick,
                    with: .color(trackColor),
                    style: StrokeStyle(lineWidth: 1.2 * canvasScale, lineCap: .round)
                )
                if litBlend > 0.01 {
                    ctx.stroke(
                        tick,
                        with: .color(accent.opacity(0.72 * litBlend)),
                        style: StrokeStyle(lineWidth: 1.2 * canvasScale, lineCap: .round)
                    )
                }
            }
        }
    }
}

public struct PerformanceHeroTickDialView: View, Animatable {
    public var fillFraction: Double
    public let accent: Color
    public let trackColor: Color
    public let valueText: String
    public let numericValue: Double?
    public let unitText: String
    public let ink: Color
    public let mutedInk: Color
    public let dialWidth: CGFloat
    public let dialHeight: CGFloat
    public let valueSize: CGFloat
    public let unitSize: CGFloat
    public let isSnapshot: Bool

    public init(
        fillFraction: Double,
        accent: Color,
        trackColor: Color,
        valueText: String,
        numericValue: Double?,
        unitText: String,
        ink: Color,
        mutedInk: Color,
        dialWidth: CGFloat,
        dialHeight: CGFloat,
        valueSize: CGFloat,
        unitSize: CGFloat,
        isSnapshot: Bool
    ) {
        self.fillFraction = fillFraction
        self.accent = accent
        self.trackColor = trackColor
        self.valueText = valueText
        self.numericValue = numericValue
        self.unitText = unitText
        self.ink = ink
        self.mutedInk = mutedInk
        self.dialWidth = dialWidth
        self.dialHeight = dialHeight
        self.valueSize = valueSize
        self.unitSize = unitSize
        self.isSnapshot = isSnapshot
    }

    nonisolated public var animatableData: Double {
        get { fillFraction }
        set { fillFraction = newValue }
    }

    public var body: some View {
        ZStack {
            PlayabilityTickDialView(
                fillFraction: fillFraction,
                accent: accent,
                trackColor: trackColor,
                valueText: "",
                unitText: "",
                ink: ink,
                mutedInk: mutedInk,
                isBlocked: false,
                dialWidth: dialWidth,
                dialHeight: dialHeight,
                valueSize: valueSize,
                unitSize: unitSize
            )

            VStack(spacing: 3) {
                if let numericValue {
                    Text(valueText)
                        .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
                        .tracking(-1.4)
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .contentTransition(.numericText(value: numericValue))
                        .animation(isSnapshot ? nil : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.52), value: valueText)
                } else {
                    Text(valueText)
                        .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
                        .tracking(-1.4)
                        .foregroundStyle(ink)
                        .lineLimit(1)
                }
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

// MARK: - Smooth Catmull-Rom Live FPS Wave with Non-Colliding 60 FPS Reference Line

public struct PerformanceLiveWaveCanvas: View {
    public let fpsSamples: [Double]
    public let averageFPS: Int
    public let accent: Color
    public let referenceLineColor: Color
    public let labelColor: Color

    public var body: some View {
        Canvas { ctx, size in
            guard size.width > 8, size.height > 8 else { return }

            if fpsSamples.count < 2 || averageFPS <= 0 {
                let y = size.height * 0.56
                var idleLine = Path()
                idleLine.move(to: CGPoint(x: 0, y: y))
                idleLine.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(idleLine, with: .color(referenceLineColor), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                let txt = Text("Play any game to see live frame pacing")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(labelColor)
                ctx.draw(txt, at: CGPoint(x: size.width * 0.5, y: y - 14), anchor: .center)
                return
            }

            let padX: CGFloat = 2
            let padTop: CGFloat = 10
            let padBot: CGFloat = 4
            let peakVal = max(60.0, fpsSamples.max() ?? 60.0)
            let maxFps = max(80.0, ceil((peakVal * 1.18) / 10.0) * 10.0)
            let usableW = size.width - padX * 2
            let usableH = size.height - padTop - padBot

            // Dashed 60 FPS target line
            let refNorm = min(0.96, 60.0 / maxFps)
            let refY = padTop + CGFloat(1.0 - refNorm) * usableH
            var refPath = Path()
            refPath.move(to: CGPoint(x: 0, y: refY))
            refPath.addLine(to: CGPoint(x: size.width, y: refY))
            ctx.stroke(refPath, with: .color(referenceLineColor), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))

            // Smart non-colliding 60 FPS label (below line when >= 60, above when < 60)
            let lblY = averageFPS >= 60 ? refY + 10 : refY - 9
            let refLabel = Text("60 FPS")
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(labelColor)
            ctx.draw(refLabel, at: CGPoint(x: size.width - 2, y: lblY), anchor: .trailing)

            let pts: [CGPoint] = fpsSamples.enumerated().map { idx, val in
                let x = padX + (CGFloat(idx) / CGFloat(fpsSamples.count - 1)) * usableW
                let norm = max(0.06, min(0.98, val / maxFps))
                let y = padTop + CGFloat(1.0 - norm) * usableH
                return CGPoint(x: x, y: y)
            }

            // Smooth Catmull-Rom cubic Bezier wave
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

            var areaPath = linePath
            areaPath.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: size.height))
            areaPath.addLine(to: CGPoint(x: pts[0].x, y: size.height))
            areaPath.closeSubpath()

            let grad = Gradient(stops: [
                .init(color: accent.opacity(0.22), location: 0.0),
                .init(color: accent.opacity(0.0), location: 1.0)
            ])
            ctx.fill(
                areaPath,
                with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: padTop), endPoint: CGPoint(x: 0, y: size.height))
            )

            ctx.stroke(
                linePath,
                with: .color(accent),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            )
        }
    }
}
