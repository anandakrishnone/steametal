import SwiftUI

// MARK: - Locked Controller Tester & Dual Precision Tune Window (Adaptive Surface, Pure Flat 2D)

public enum ControllerTesterSubTab: String, Sendable, CaseIterable, Identifiable {
    case test = "Test"
    case tune = "Tune"

    public var id: String { rawValue }
}

public enum ControllerTuneFocusRow: Int, CaseIterable, Sendable, Equatable, Identifiable {
    case deadzone = 0
    case responseCurve = 1
    case vibration = 2
    case intensity = 3
    case buttonIcons = 4
    case recenterSticks = 5
    case resetDefaults = 6

    public var id: Int { rawValue }
}

/// Centered 960 x 557.5 floating diagnostic & tuning window opened from the tuning sliders button
/// in `ControllersSideDrawerView`. Pairs our locked Dual-Angle Orthographic Hardware CAD + Pure Hairline Wave
/// + always-on Stick Accuracy (`Test`) with our locked Adaptive Surface Dual Precision Stacked Actions (`Tune`)
/// at an exact fixed 448pt body height (0.0 pt layout shift between Test, Tune, and all 4 controllers).
public struct ControllerTesterWindowView: View {
    @Environment(\.steametalTheme) private var theme
    @Namespace private var pillNamespace

    public let device: ConnectedControllerDevice
    public let diagnostics: LiveGamepadDiagnosticState
    public let onClose: () -> Void
    public let onResetCircularity: () -> Void
    public let onTestRumble: (_ left: Bool, _ right: Bool) -> Void
    public let onUpdateDeadzone: (Int) -> Void
    public let onUpdateResponseCurve: (StickResponseCurve) -> Void
    public let onUpdateVibrationIntensity: (Int) -> Void
    public let onUpdatePromptStyle: (ControllerPromptStyle) -> Void
    public let onToggleVibration: () -> Void
    public let onResetTuneDefaults: () -> Void

    public let externalSelectedTab: Binding<ControllerTesterSubTab>?
    public let consolePromptInputMode: ConsolePromptInputMode?
    public let focusedTuneRow: ControllerTuneFocusRow?
    @State private var fallbackTab: ControllerTesterSubTab
    @State private var pulsingMotorID: String?
    @State private var rumbleStatusText: String = "Ready"

    private var activeTab: ControllerTesterSubTab {
        externalSelectedTab?.wrappedValue ?? fallbackTab
    }

    private var isGamepadOnTestTab: Bool {
        guard activeTab == .test, let mode = consolePromptInputMode else { return false }
        if case .gamepad = mode { return true }
        return false
    }

    private func setActiveTab(_ tab: ControllerTesterSubTab) {
        if let externalSelectedTab {
            externalSelectedTab.wrappedValue = tab
        } else {
            fallbackTab = tab
        }
    }

    public init(
        device: ConnectedControllerDevice,
        diagnostics: LiveGamepadDiagnosticState,
        initialTab: ControllerTesterSubTab = .test,
        selectedTab: Binding<ControllerTesterSubTab>? = nil,
        consolePromptInputMode: ConsolePromptInputMode? = nil,
        focusedTuneRow: ControllerTuneFocusRow? = nil,
        onClose: @escaping () -> Void,
        onResetCircularity: @escaping () -> Void = {},
        onTestRumble: @escaping (_ left: Bool, _ right: Bool) -> Void = { _, _ in },
        onUpdateDeadzone: @escaping (Int) -> Void = { _ in },
        onUpdateResponseCurve: @escaping (StickResponseCurve) -> Void = { _ in },
        onUpdateVibrationIntensity: @escaping (Int) -> Void = { _ in },
        onUpdatePromptStyle: @escaping (ControllerPromptStyle) -> Void = { _ in },
        onToggleVibration: @escaping () -> Void = {},
        onResetTuneDefaults: @escaping () -> Void = {}
    ) {
        self.device = device
        self.diagnostics = diagnostics
        self.externalSelectedTab = selectedTab
        self.consolePromptInputMode = consolePromptInputMode
        self.focusedTuneRow = focusedTuneRow
        self._fallbackTab = State(initialValue: initialTab)
        self.onClose = onClose
        self.onResetCircularity = onResetCircularity
        self.onTestRumble = onTestRumble
        self.onUpdateDeadzone = onUpdateDeadzone
        self.onUpdateResponseCurve = onUpdateResponseCurve
        self.onUpdateVibrationIntensity = onUpdateVibrationIntensity
        self.onUpdatePromptStyle = onUpdatePromptStyle
        self.onToggleVibration = onToggleVibration
        self.onResetTuneDefaults = onResetTuneDefaults
    }

    // Locked Adaptive Surface palette matching Test & Tune seamlessly
    private var isDark: Bool { theme.isDark }
    private var cardBg: Color { isDark ? Color(hex: 0x13151B) : Color.white }
    private var ink: Color { isDark ? Color(hex: 0xF2F4F8) : Color(hex: 0x12151C) }
    private var mutedInk: Color { isDark ? Color(hex: 0xF2F4F8).opacity(0.56) : Color(hex: 0x12151C).opacity(0.56) }
    private var hairline: Color { isDark ? Color.white.opacity(0.10) : Color(hex: 0x12151C).opacity(0.10) }
    private var softSurface: Color { isDark ? Color.white.opacity(0.07) : Color(hex: 0x12151C).opacity(0.055) }
    private var segTrack: Color { isDark ? Color.white.opacity(0.08) : Color(hex: 0x12151C).opacity(0.06) }
    private var segThumbFill: Color { isDark ? Color.white : Color(hex: 0x162A45) }
    private var segThumbText: Color { isDark ? Color(hex: 0x13151B) : Color.white }
    private var accentBlue: Color { isDark ? Color(hex: 0x2C84F6) : Color(hex: 0x1C72E2) }
    private var telemetryBlue: Color { isDark ? Color(hex: 0x52A8FF) : Color(hex: 0x1C72E2) }
    private var outlineBorder: Color { isDark ? Color.white.opacity(0.20) : Color(hex: 0x12151C).opacity(0.20) }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

        VStack(spacing: 0) {
            headerBar
                .padding(.bottom, 16)

            Rectangle()
                .fill(hairline)
                .frame(height: 1)

            // Exact fixed 448pt dual-pane viewport: 0.0 pt jump across Test, Tune, and all 4 controllers
            ZStack {
                testPane
                    .opacity(activeTab == .test ? 1 : 0)
                    .offset(x: activeTab == .test ? 0 : -14)
                    .scaleEffect(activeTab == .test ? 1 : 0.992)
                    .allowsHitTesting(activeTab == .test)

                tunePane
                    .opacity(activeTab == .tune ? 1 : 0)
                    .offset(x: activeTab == .tune ? 0 : 14)
                    .scaleEffect(activeTab == .tune ? 1 : 0.992)
                    .allowsHitTesting(activeTab == .tune)
            }
            .frame(height: 448)
            .clipped()
            .animation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.34), value: activeTab)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(width: 960)
        .background(shape.fill(cardBg))
        .overlay(shape.strokeBorder(hairline, lineWidth: 1))
        .clipShape(shape)
    }

    // MARK: - Header (Hardware Icon + Transport + Battery + Polling Hz | Sliding Test/Tune + Bare X)

    private var headerBar: some View {
        HStack(spacing: 14) {
            HardwareControllerIconView(kind: device.kind, baseWidth: 28, color: ink)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(device.name)
                        .font(.system(size: 15.5, weight: .semibold))
                        .tracking(-0.25)
                        .foregroundStyle(ink)
                    ConnectionSymbolView(connection: device.connection, scale: 0.85, strokeOpacity: 0.72, color: ink)
                }

                HStack(spacing: 12) {
                    if device.connection == .usbC {
                        Text("Wired")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(mutedInk)
                    } else if let pct = device.batteryPercent {
                        HStack(spacing: 5) {
                            BatteryGlyphView(
                                percent: pct,
                                isLow: pct < 20,
                                tintColor: pct < 20 ? Color(hex: 0xF26D78) : ink
                            )
                            Text("\(pct)%")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundStyle(mutedInk)
                        }
                    } else {
                        Text("Wireless")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(mutedInk)
                    }

                    let hz = diagnostics.pollingRateHz > 0 ? Int(diagnostics.pollingRateHz.rounded()) : 250
                    let ms = diagnostics.pollingIntervalMs > 0 ? diagnostics.pollingIntervalMs : 4.0
                    Text("\(hz) Hz (\(String(format: "%.1f", ms)) ms)")
                        .font(.system(size: 11, weight: .regular).monospacedDigit())
                        .foregroundStyle(mutedInk)
                }
            }

            Spacer(minLength: 16)

            // Spring-sliding Test | Tune segmented switcher (Test tab shows LB+RB chord on gamepad; Tune shows LB/RB)
            HStack(spacing: 8) {
                if let inputMode = consolePromptInputMode, !isGamepadOnTestTab {
                    Button {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            setActiveTab(activeTab == .test ? .tune : .test)
                        }
                    } label: {
                        ConsoleInputPromptView(glyph: .lb, inputMode: inputMode, size: 17, onLightSurface: false, compactKeyboard: true)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 2) {
                    ForEach(ControllerTesterSubTab.allCases) { tab in
                        let isSelected = activeTab == tab
                        Button {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                setActiveTab(tab)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if tab == .tune {
                                    TesterTuneSlidersGlyph()
                                        .stroke(
                                            isSelected ? segThumbText : mutedInk,
                                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                                        )
                                        .frame(width: 12, height: 12)
                                }
                                Text(tab.rawValue)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? segThumbText : mutedInk)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 26)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(segThumbFill)
                                        .matchedGeometryEffect(id: "testerSubTabThumb", in: pillNamespace)
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(Capsule().fill(segTrack))

                if let inputMode = consolePromptInputMode {
                    if isGamepadOnTestTab {
                        HStack(spacing: 3) {
                            ConsoleInputPromptView(glyph: .lb, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("+")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(mutedInk)
                            ConsoleInputPromptView(glyph: .rb, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                        }
                    } else {
                        Button {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                setActiveTab(activeTab == .test ? .tune : .test)
                            }
                        } label: {
                            ConsoleInputPromptView(glyph: .rb, inputMode: inputMode, size: 17, onLightSurface: false, compactKeyboard: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let inputMode = consolePromptInputMode {
                Button(action: onClose) {
                    HStack(spacing: 5) {
                        if isGamepadOnTestTab {
                            ConsoleInputPromptView(glyph: .lb, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("+")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(mutedInk)
                            ConsoleInputPromptView(glyph: .b, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                        } else {
                            ConsoleInputPromptView(glyph: .b, inputMode: inputMode, size: 16, onLightSurface: false, compactKeyboard: true)
                        }
                        Text("Close")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(ink)
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 28)
                    .background(Capsule().fill(softSurface))
                }
                .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))
                .accessibilityLabel("Close Controller Tester")
            } else {
                Button(action: onClose) {
                    TesterBareCloseGlyph()
                        .stroke(ink, style: StrokeStyle(lineWidth: 1.85, lineCap: .round))
                        .frame(width: 12.5, height: 12.5)
                        .opacity(0.60)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Controller Tester")
            }
        }
    }

    // MARK: - Locked Test Pane (Dual-Angle Hardware CAD | Pure Hairline Wave + Stick Accuracy)

    private var testPane: some View {
        HStack(spacing: 0) {
            // Left: Calibrated Dual-Angle Orthographic Controller CAD (~405..414pt tall)
            VStack {
                Spacer(minLength: 0)
                ControllerHardwareCADView(kind: device.kind, diagnostics: diagnostics, isDark: isDark)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.trailing, 28)

            Rectangle()
                .fill(hairline)
                .frame(width: 1)
                .padding(.vertical, 20)

            // Right: Locked Pure Hairline Wave + Always-On Stick Accuracy Radars
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)

                // Top: Oversized 36pt tabular readout + quiet input name (zero idle nag!)
                let isIdle = diagnostics.activeInputName == nil && diagnostics.activeInputValue < 0.01 && diagnostics.pressedButtons.isEmpty
                HStack(alignment: .firstTextBaseline) {
                    Text(String(format: "%.2f", diagnostics.activeInputValue))
                        .font(.system(size: 36, weight: .medium).monospacedDigit())
                        .tracking(-0.8)
                        .foregroundStyle(ink)
                    Spacer(minLength: 10)
                    if !isIdle, let inputName = diagnostics.activeInputName {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(inputName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                            let pct = Int((max(0, min(1, diagnostics.activeInputValue)) * 100.0).rounded())
                            let ms = diagnostics.pollingIntervalMs > 0 ? diagnostics.pollingIntervalMs : 4.0
                            Text("\(pct)% \(diagnostics.activeInputState) · \(String(format: "%.1f", ms)) ms")
                                .font(.system(size: 11, weight: .regular).monospacedDigit())
                                .foregroundStyle(mutedInk)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(minHeight: 40)

                // Open Frameless Silky Hairline Wave (Catmull-Rom Cubic Bezier)
                PureHairlineWaveView(
                    samples: isIdle ? Array(repeating: 0.03, count: 16) : diagnostics.waveHistory,
                    isIdle: isIdle,
                    lineColor: accentBlue,
                    idleStroke: ink.opacity(0.16),
                    baselineColor: ink.opacity(0.10)
                )
                .frame(height: 58)
                .padding(.top, 12)

                // Quiet Active Inputs Row (blank & calm when idle, zero placeholder nag)
                HStack {
                    Text(diagnostics.lastInputLabel)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(ink.opacity(0.78))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if !diagnostics.lastInputLabel.isEmpty {
                        Button("Clear", action: onResetCircularity)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(mutedInk)
                            .buttonStyle(.plain)
                    } else {
                        let hz = diagnostics.pollingRateHz > 0 ? Int(diagnostics.pollingRateHz.rounded()) : 250
                        Text("\(hz) Hz")
                            .font(.system(size: 11, weight: .regular).monospacedDigit())
                            .foregroundStyle(mutedInk)
                    }
                }
                .frame(height: 20)
                .padding(.top, 10)
                .padding(.bottom, 16)

                Rectangle()
                    .fill(hairline)
                    .frame(height: 1)

                // Always-On Circular Thumbsticks (Stick Accuracy)
                VStack(spacing: 12) {
                    HStack {
                        HStack(spacing: 8) {
                            Text("Thumbsticks")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(ink)
                            Text("Stick Accuracy")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(mutedInk)
                        }
                        Spacer()
                        if diagnostics.leftCircularity.coveredSectors >= 3 || diagnostics.rightCircularity.coveredSectors >= 3 {
                            Button("Reset", action: onResetCircularity)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(mutedInk)
                                .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 20) {
                        stickAccuracyRadar(
                            title: "Left",
                            vector: diagnostics.leftStick,
                            circularity: diagnostics.leftCircularity,
                            size: 112
                        )
                        stickAccuracyRadar(
                            title: "Right",
                            vector: diagnostics.rightStick,
                            circularity: diagnostics.rightCircularity,
                            size: 112
                        )
                    }
                }
                .padding(.top, 16)

                Spacer(minLength: 0)
            }
            .frame(width: 348)
            .padding(.leading, 32)
        }
        .padding(.top, 16)
    }

    private func stickAccuracyRadar(title: String, vector: StickAxisVector, circularity: CircularityAnalyzer, size: CGFloat) -> some View {
        let hasTrace = circularity.coveredSectors >= 3
        let accuracy = max(0.0, 100.0 - circularity.averageErrorPercent)
        return VStack(spacing: 6) {
            StickScopeCanvas(
                vector: vector,
                deadzoneFraction: Double(device.deadzonePercent) / 100.0,
                circularity: hasTrace ? circularity : nil,
                ink: ink,
                accent: accentBlue
            )
            .frame(width: size, height: size)

            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(ink)
                if hasTrace {
                    Text(String(format: "%.1f%%", accuracy))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(telemetryBlue)
                }
            }
            Text(String(format: "%.2f, %.2f", vector.x, vector.y))
                .font(.system(size: 10.5, weight: .regular).monospacedDigit())
                .foregroundStyle(mutedInk)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Locked Tune Pane (Dual Precision · Adaptive Surface · Stacked Actions)

    private func tuneFocusBorder(for row: ControllerTuneFocusRow) -> some View {
        let active = consolePromptInputMode != nil && focusedTuneRow == row
        return RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(active ? Color.white.opacity(0.34) : Color.clear, lineWidth: 1.2)
            .padding(-6)
    }

    private var tunePane: some View {
        HStack(spacing: 0) {
            // Left 50%: Deadzone Scope | Centered Hairline Divider | Stick Feel Live Curve + Controls
            VStack(spacing: 24) {
                Spacer(minLength: 0)

                HStack(spacing: 0) {
                    // Deadzone Instrument
                    VStack(spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Deadzone")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(ink)
                            Spacer()
                            Text("\(device.deadzonePercent)%")
                                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                                .foregroundStyle(telemetryBlue)
                        }
                        StickScopeCanvas(
                            vector: diagnostics.leftStick,
                            deadzoneFraction: Double(device.deadzonePercent) / 100.0,
                            circularity: nil,
                            ink: ink,
                            accent: accentBlue
                        )
                        .frame(width: 148, height: 148)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.trailing, 18)

                    // Locked Centered Vertical Hairline Divider between Deadzone and Stick Feel
                    Rectangle()
                        .fill(hairline)
                        .frame(width: 1)
                        .frame(height: 176)

                    // Stick Feel Live Curve Instrument
                    VStack(spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Stick Feel")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(ink)
                            Spacer()
                            Text(device.responseCurve.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(telemetryBlue)
                        }
                        ResponseCurveGraphView(
                            curve: device.responseCurve,
                            deadzoneFraction: Double(device.deadzonePercent) / 100.0,
                            ink: ink,
                            accent: accentBlue
                        )
                        .frame(width: 148, height: 148)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.leading, 18)
                }

                Rectangle()
                    .fill(hairline)
                    .frame(height: 1)

                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        HStack {
                            Text("Center Deadzone")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(mutedInk)
                            Spacer()
                            Text("\(device.deadzonePercent)%")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundStyle(ink)
                        }
                        AdaptiveFlatSlider(
                            value: Double(device.deadzonePercent),
                            range: 0...25,
                            trackColor: ink.opacity(0.14),
                            fillColor: accentBlue,
                            thumbColor: accentBlue,
                            thumbBorderColor: cardBg,
                            isDisabled: false
                        ) { newVal in
                            onUpdateDeadzone(Int(newVal.rounded()))
                        }
                    }
                    .overlay(tuneFocusBorder(for: .deadzone))

                    HStack {
                        Text("Response Curve")
                            .font(.system(size: 11.5, weight: .regular))
                            .foregroundStyle(mutedInk)
                        Spacer()
                        HStack(spacing: 2) {
                            ForEach(StickResponseCurve.allCases) { curve in
                                let selected = device.responseCurve == curve
                                Button {
                                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                        onUpdateResponseCurve(curve)
                                    }
                                } label: {
                                    Text(curve.rawValue)
                                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                        .foregroundStyle(selected ? segThumbText : mutedInk)
                                        .padding(.horizontal, 12)
                                        .frame(height: 26)
                                        .background {
                                            if selected {
                                                Capsule()
                                                    .fill(segThumbFill)
                                                    .matchedGeometryEffect(id: "curveSegThumb", in: pillNamespace)
                                            }
                                        }
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Capsule().fill(segTrack))
                    }
                    .overlay(tuneFocusBorder(for: .responseCurve))
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.trailing, 32)

            Rectangle()
                .fill(hairline)
                .frame(width: 1)
                .padding(.vertical, 20)

            // Right 50%: Vibration + Intensity | Test Motors | Button Icons | Stacked [Recenter Sticks] / [Reset Defaults]
            VStack(spacing: 0) {
                Spacer(minLength: 0)

                // 1. Vibration + Intensity Slider
                VStack(spacing: 12) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Vibration")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ink)
                            Text(device.kind.vibrationDescription)
                                .font(.system(size: 11.5, weight: .regular))
                                .foregroundStyle(mutedInk)
                        }
                        Spacer(minLength: 12)
                        AdaptiveFlatToggle(
                            isOn: device.vibrationEnabled,
                            onFill: accentBlue,
                            offFill: ink.opacity(0.18),
                            knobColor: .white,
                            action: onToggleVibration
                        )
                    }
                    .overlay(tuneFocusBorder(for: .vibration))

                    VStack(spacing: 6) {
                        HStack {
                            Text("Intensity")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(mutedInk)
                            Spacer()
                            Text(device.vibrationEnabled ? "\(device.vibrationIntensity)%" : "Off")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundStyle(ink)
                        }
                        AdaptiveFlatSlider(
                            value: device.vibrationEnabled ? Double(device.vibrationIntensity) : 0,
                            range: 0...100,
                            trackColor: ink.opacity(0.14),
                            fillColor: accentBlue,
                            thumbColor: accentBlue,
                            thumbBorderColor: cardBg,
                            isDisabled: !device.vibrationEnabled
                        ) { newVal in
                            onUpdateVibrationIntensity(Int(newVal.rounded()))
                        }
                    }
                    .opacity(device.vibrationEnabled ? 1.0 : 0.38)
                    .animation(.easeOut(duration: 0.24), value: device.vibrationEnabled)
                    .overlay(tuneFocusBorder(for: .intensity))
                }
                .padding(.bottom, 16)

                Rectangle().fill(hairline).frame(height: 1)

                // 2. Hardware-Accurate Test Motors Grid
                VStack(spacing: 10) {
                    HStack {
                        Text("Test Motors")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ink)
                        Spacer()
                        Text(rumbleStatusText)
                            .font(.system(size: 11, weight: .regular).monospacedDigit())
                            .foregroundStyle(mutedInk)
                    }

                    let motors = device.kind.tuneMotors
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(motors) { motor in
                            let pulsing = pulsingMotorID == motor.id
                            Button {
                                triggerMotorPulse(motor)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(motor.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(pulsing ? segThumbText : ink)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text(motor.subtitle)
                                        .font(.system(size: 10.5, weight: .regular))
                                        .foregroundStyle(pulsing ? segThumbText.opacity(0.72) : mutedInk)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(pulsing ? segThumbFill : softSurface)
                                )
                                .scaleEffect(pulsing ? 0.965 : 1.0)
                                .opacity(device.vibrationEnabled ? 1.0 : 0.38)
                            }
                            .buttonStyle(.plain)
                            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: pulsing)
                        }
                    }
                }
                .padding(.vertical, 14)

                Rectangle().fill(hairline).frame(height: 1)

                // 3. Button Icons Spring Segmented Pill
                HStack {
                    Text("Button Icons")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(ink)
                    Spacer()
                    HStack(spacing: 2) {
                        ForEach(ControllerPromptStyle.allCases) { style in
                            let selected = device.promptStyle == style
                            Button {
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                    onUpdatePromptStyle(style)
                                }
                            } label: {
                                Text(style.shortLabel)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? segThumbText : mutedInk)
                                    .padding(.horizontal, 12)
                                    .frame(height: 26)
                                    .background {
                                        if selected {
                                            Capsule()
                                                .fill(segThumbFill)
                                                .matchedGeometryEffect(id: "promptSegThumb", in: pillNamespace)
                                        }
                                    }
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(Capsule().fill(segTrack))
                }
                .overlay(tuneFocusBorder(for: .buttonIcons))
                .padding(.vertical, 14)

                Rectangle().fill(hairline).frame(height: 1)

                // 4. Locked 02 Stacked Actions: [Recenter Sticks] directly above [Reset Defaults]
                VStack(spacing: 6) {
                    Button {
                        rumbleStatusText = "Centered & Reset"
                        onResetCircularity()
                    } label: {
                        Text("Recenter Sticks")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(
                                        consolePromptInputMode != nil && focusedTuneRow == .recenterSticks
                                            ? Color.white.opacity(0.48)
                                            : outlineBorder,
                                        lineWidth: consolePromptInputMode != nil && focusedTuneRow == .recenterSticks ? 1.5 : 1
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.98))

                    Button {
                        rumbleStatusText = "Defaults Restored"
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            onResetTuneDefaults()
                        }
                    } label: {
                        Text("Reset Defaults")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(mutedInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(softSurface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(
                                                consolePromptInputMode != nil && focusedTuneRow == .resetDefaults
                                                    ? Color.white.opacity(0.42)
                                                    : Color.clear,
                                                lineWidth: 1.4
                                            )
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.98))
                }
                .padding(.top, 12)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.leading, 32)
        }
        .padding(.top, 16)
    }

    private func triggerMotorPulse(_ motor: TuneMotorOption) {
        guard device.vibrationEnabled else {
            rumbleStatusText = "Vibration Off"
            return
        }
        pulsingMotorID = motor.id
        rumbleStatusText = "\(motor.title) Active"
        onTestRumble(motor.triggersLeft, motor.triggersRight)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            if pulsingMotorID == motor.id {
                pulsingMotorID = nil
                rumbleStatusText = "Ready"
            }
        }
    }
}

// MARK: - Silky Catmull-Rom Pure Hairline Wave

private struct PureHairlineWaveView: View {
    let samples: [Double]
    let isIdle: Bool
    let lineColor: Color
    let idleStroke: Color
    let baselineColor: Color

    var body: some View {
        Canvas { ctx, size in
            let padTop: CGFloat = 8
            let padBot: CGFloat = 6
            let usableH = max(1, size.height - padTop - padBot)
            let vals = samples.count >= 2 ? samples : [0.03, 0.03]

            let pts: [CGPoint] = vals.enumerated().map { idx, raw in
                let t = CGFloat(idx) / CGFloat(max(1, vals.count - 1))
                let v = CGFloat(max(0.02, min(0.98, raw)))
                return CGPoint(x: t * size.width, y: size.height - padBot - v * usableH)
            }

            var line = Path()
            line.move(to: pts[0])
            for i in 0..<(pts.count - 1) {
                let p0 = pts[max(0, i - 1)]
                let p1 = pts[i]
                let p2 = pts[i + 1]
                let p3 = pts[min(pts.count - 1, i + 2)]
                let cp1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6.0, y: p1.y + (p2.y - p0.y) / 6.0)
                let cp2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6.0, y: p2.y - (p3.y - p1.y) / 6.0)
                line.addCurve(to: p2, control1: cp1, control2: cp2)
            }

            if !isIdle, let last = pts.last {
                var area = line
                area.addLine(to: CGPoint(x: size.width, y: size.height - 2))
                area.addLine(to: CGPoint(x: 0, y: size.height - 2))
                area.closeSubpath()
                ctx.fill(area, with: .linearGradient(
                    Gradient(colors: [lineColor.opacity(0.24), lineColor.opacity(0.0)]),
                    startPoint: CGPoint(x: 0, y: padTop),
                    endPoint: CGPoint(x: 0, y: size.height - 2)
                ))
                ctx.stroke(line, with: .color(lineColor), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: last.x - 3.2, y: last.y - 3.2, width: 6.4, height: 6.4)), with: .color(Color(hex: 0x52A8FF)))
            } else {
                ctx.stroke(line, with: .color(idleStroke), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }

            var base = Path()
            base.move(to: CGPoint(x: 0, y: size.height - 2))
            base.addLine(to: CGPoint(x: size.width, y: size.height - 2))
            ctx.stroke(base, with: .color(baselineColor), lineWidth: 1)
        }
    }
}

// MARK: - Circular Stick Scope (100% Perfect Circle at Rest, Dashed Deadzone, Optional Accuracy Polygon)

private struct StickScopeCanvas: View {
    let vector: StickAxisVector
    let deadzoneFraction: Double
    let circularity: CircularityAnalyzer?
    let ink: Color
    let accent: Color

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let radius = min(size.width, size.height) * 0.42

            let outer = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            ctx.fill(outer, with: .color(ink.opacity(0.03)))
            let mid = Path(ellipseIn: CGRect(x: center.x - radius * 0.5, y: center.y - radius * 0.5, width: radius, height: radius))
            ctx.stroke(mid, with: .color(ink.opacity(0.10)), lineWidth: 1)

            var axes = Path()
            axes.move(to: CGPoint(x: center.x - radius, y: center.y))
            axes.addLine(to: CGPoint(x: center.x + radius, y: center.y))
            axes.move(to: CGPoint(x: center.x, y: center.y - radius))
            axes.addLine(to: CGPoint(x: center.x, y: center.y + radius))
            ctx.stroke(axes, with: .color(ink.opacity(0.11)), lineWidth: 1)

            if let circularity, circularity.coveredSectors >= 3 {
                var poly = Path()
                var started = false
                for i in 0..<CircularityAnalyzer.sectorCount {
                    let rVal = circularity.sectorMaxRadius[i]
                    guard rVal > 0.01 else { continue }
                    let capped = min(1.09, rVal)
                    let theta = (Double(i) / Double(CircularityAnalyzer.sectorCount)) * 2.0 * .pi
                    let pt = CGPoint(x: center.x + CGFloat(cos(theta) * capped) * radius, y: center.y - CGFloat(sin(theta) * capped) * radius)
                    if !started { poly.move(to: pt); started = true } else { poly.addLine(to: pt) }
                }
                poly.closeSubpath()
                ctx.fill(poly, with: .color(accent.opacity(0.16)))
                ctx.stroke(poly, with: .color(accent.opacity(0.90)), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
            }

            ctx.stroke(outer, with: .color(ink.opacity(circularity != nil ? 0.34 : 0.28)), lineWidth: 1.25)

            let dzR = radius * CGFloat(max(0.05, deadzoneFraction))
            let dzPath = Path(ellipseIn: CGRect(x: center.x - dzR, y: center.y - dzR, width: dzR * 2, height: dzR * 2))
            ctx.fill(dzPath, with: .color(ink.opacity(0.10)))
            ctx.stroke(dzPath, with: .color(ink.opacity(0.45)), style: StrokeStyle(lineWidth: 1.05, dash: [2.5, 2.0]))

            let dot = CGPoint(x: center.x + CGFloat(vector.x) * radius, y: center.y - CGFloat(vector.y) * radius)
            var stem = Path()
            stem.move(to: center)
            stem.addLine(to: dot)
            ctx.stroke(stem, with: .color(accent.opacity(0.65)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 4.4, y: dot.y - 4.4, width: 8.8, height: 8.8)), with: .color(accent))
            ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 1.7, y: dot.y - 1.7, width: 3.4, height: 3.4)), with: .color(.white))
        }
    }
}

// MARK: - Live Smoothly Animated Response Curve Graph (Linear / Balanced / Snappy)

private struct ResponseCurveGraphView: View {
    let curve: StickResponseCurve
    let deadzoneFraction: Double
    let ink: Color
    let accent: Color

    var body: some View {
        let cp = curve.controlPoints
        ZStack {
            Canvas { ctx, size in
                let pad: CGFloat = 16
                let w = size.width - pad * 2
                let rect = CGRect(x: pad, y: pad, width: w, height: w)
                let box = Path(roundedRect: rect, cornerRadius: 8)
                ctx.fill(box, with: .color(ink.opacity(0.03)))
                ctx.stroke(box, with: .color(ink.opacity(0.18)), lineWidth: 1)

                var grid = Path()
                grid.move(to: CGPoint(x: pad + w * 0.5, y: pad)); grid.addLine(to: CGPoint(x: pad + w * 0.5, y: pad + w))
                grid.move(to: CGPoint(x: pad, y: pad + w * 0.5)); grid.addLine(to: CGPoint(x: pad + w, y: pad + w * 0.5))
                ctx.stroke(grid, with: .color(ink.opacity(0.08)), lineWidth: 1)

                var diag = Path()
                diag.move(to: CGPoint(x: pad, y: pad + w))
                diag.addLine(to: CGPoint(x: pad + w, y: pad))
                ctx.stroke(diag, with: .color(ink.opacity(0.16)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                let dzW = CGFloat(max(0, min(0.25, deadzoneFraction))) * w
                if dzW > 0.5 {
                    ctx.fill(Path(CGRect(x: pad, y: pad, width: dzW, height: w)), with: .color(ink.opacity(0.06)))
                }
            }

            AnimatableResponseCurveShape(
                dz: deadzoneFraction,
                c1x: cp.c1x, c1y: cp.c1y, c2x: cp.c2x, c2y: cp.c2y,
                closedArea: true
            )
            .fill(LinearGradient(colors: [accent.opacity(0.24), accent.opacity(0.0)], startPoint: .top, endPoint: .bottom))

            AnimatableResponseCurveShape(
                dz: deadzoneFraction,
                c1x: cp.c1x, c1y: cp.c1y, c2x: cp.c2x, c2y: cp.c2y,
                closedArea: false
            )
            .stroke(accent, style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))

            // Start knee & top endpoint dots
            GeometryReader { geo in
                let pad: CGFloat = 16
                let w = geo.size.width - pad * 2
                let dzX = pad + CGFloat(max(0, min(0.25, deadzoneFraction))) * w
                Circle()
                    .fill(ink)
                    .frame(width: 5.6, height: 5.6)
                    .position(x: dzX, y: pad + w)
                Circle()
                    .fill(accent)
                    .frame(width: 6.2, height: 6.2)
                    .position(x: pad + w, y: pad)
            }
        }
        .animation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.34), value: curve)
        .animation(.easeOut(duration: 0.18), value: deadzoneFraction)
    }
}

private struct AnimatableResponseCurveShape: Shape {
    var dz: Double
    var c1x: Double
    var c1y: Double
    var c2x: Double
    var c2y: Double
    let closedArea: Bool

    var animatableData: AnimatablePair<Double, AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>>> {
        get { AnimatablePair(dz, AnimatablePair(AnimatablePair(c1x, c1y), AnimatablePair(c2x, c2y))) }
        set {
            dz = newValue.first
            c1x = newValue.second.first.first
            c1y = newValue.second.first.second
            c2x = newValue.second.second.first
            c2y = newValue.second.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let pad: CGFloat = 16
        let w = max(1, min(rect.width, rect.height) - pad * 2)
        let x0 = pad, y0 = pad + w, x1 = pad + w, y1 = pad
        let dzX = x0 + CGFloat(max(0, min(0.25, dz))) * w
        let span = x1 - dzX
        let cp1 = CGPoint(x: dzX + span * CGFloat(c1x), y: y0 - w * CGFloat(c1y))
        let cp2 = CGPoint(x: dzX + span * CGFloat(c2x), y: y0 - w * CGFloat(c2y))

        var p = Path()
        p.move(to: CGPoint(x: x0, y: y0))
        p.addLine(to: CGPoint(x: dzX, y: y0))
        p.addCurve(to: CGPoint(x: x1, y: y1), control1: cp1, control2: cp2)
        if closedArea {
            p.addLine(to: CGPoint(x: x1, y: y0))
            p.closeSubpath()
        }
        return p
    }
}

// MARK: - Custom Flat Adaptive Slider & Spring Toggle

private struct AdaptiveFlatSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let trackColor: Color
    let fillColor: Color
    let thumbColor: Color
    let thumbBorderColor: Color
    let isDisabled: Bool
    let onChange: (Double) -> Void

    var body: some View {
        let span = max(0.001, range.upperBound - range.lowerBound)
        let fraction = max(0.0, min(1.0, (value - range.lowerBound) / span))
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let thumbX = w * CGFloat(fraction)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)
                    .frame(height: 4)
                Capsule()
                    .fill(fillColor)
                    .frame(width: max(4, thumbX), height: 4)
                Circle()
                    .fill(thumbColor)
                    .overlay(Circle().strokeBorder(thumbBorderColor, lineWidth: 2))
                    .frame(width: 15, height: 15)
                    .offset(x: max(0, min(w - 15, thumbX - 7.5)))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard !isDisabled else { return }
                        let clamped = max(0, min(1, drag.location.x / w))
                        onChange(range.lowerBound + clamped * span)
                    }
            )
        }
        .frame(height: 18)
    }
}

private struct AdaptiveFlatToggle: View {
    let isOn: Bool
    let onFill: Color
    let offFill: Color
    let knobColor: Color
    let action: () -> Void

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) {
                action()
            }
        } label: {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(isOn ? onFill : offFill)
                    .frame(width: 44, height: 24)
                Circle()
                    .fill(knobColor)
                    .frame(width: 19, height: 19)
                    .offset(x: isOn ? 22.5 : 2.5)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Vibration")
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

private struct TesterTuneSlidersGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var p = Path()
        p.move(to: CGPoint(x: 4 * sx, y: 7 * sy)); p.addLine(to: CGPoint(x: 20 * sx, y: 7 * sy))
        p.addEllipse(in: CGRect(x: 13 * sx, y: 4.5 * sy, width: 5 * sx, height: 5 * sy))
        p.move(to: CGPoint(x: 4 * sx, y: 17 * sy)); p.addLine(to: CGPoint(x: 20 * sx, y: 17 * sy))
        p.addEllipse(in: CGRect(x: 6 * sx, y: 14.5 * sy, width: 5 * sx, height: 5 * sy))
        return p
    }
}

private struct TesterBareCloseGlyph: Shape {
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
