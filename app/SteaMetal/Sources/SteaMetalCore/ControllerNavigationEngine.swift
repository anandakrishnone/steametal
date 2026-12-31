import Foundation
import GameController
@preconcurrency import CoreHaptics
import IOKit
import Observation
import Darwin

// MARK: - Connected Controller Model (Consumer-Clean, Zero XInput/HID/P1/P2)

public enum ControllerPromptStyle: String, Sendable, CaseIterable, Identifiable {
    case auto = "Auto"
    case xbox = "Xbox"
    case playstation = "PlayStation"
    case nintendo = "Switch"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .auto: return "Auto"
        case .xbox: return "Xbox"
        case .playstation: return "PS"
        case .nintendo: return "Switch"
        }
    }
}

public enum StickResponseCurve: String, Sendable, CaseIterable, Identifiable {
    case linear = "Linear"
    case balanced = "Balanced"
    case snappy = "Snappy"

    public var id: String { rawValue }

    /// Normalized cubic Bezier control points matching the Dual Precision Stick Feel graph.
    public var controlPoints: (c1x: Double, c1y: Double, c2x: Double, c2y: Double) {
        switch self {
        case .linear:   return (0.33, 0.33, 0.66, 0.66)
        case .balanced: return (0.44, 0.14, 0.72, 0.68)
        case .snappy:   return (0.14, 0.56, 0.52, 0.90)
        }
    }

    /// Evaluates normalized stick magnitude (0...1) after applying deadzone & response shaping.
    public func evaluate(input: Double, deadzoneFraction: Double) -> Double {
        let clamped = max(0.0, min(1.0, input))
        let dz = max(0.0, min(0.25, deadzoneFraction))
        guard clamped > dz else { return 0.0 }
        let t = (clamped - dz) / max(0.001, 1.0 - dz)
        switch self {
        case .linear:
            return t
        case .balanced:
            return pow(t, 1.45)
        case .snappy:
            return pow(t, 0.65)
        }
    }
}

public struct TuneMotorOption: Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let triggersLeft: Bool
    public let triggersRight: Bool

    public init(id: String, title: String, subtitle: String, triggersLeft: Bool, triggersRight: Bool) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.triggersLeft = triggersLeft
        self.triggersRight = triggersRight
    }
}

public extension HardwareControllerKind {
    /// Hardware-accurate motor test options (never fakes trigger motors on controllers without them).
    var tuneMotors: [TuneMotorOption] {
        switch self {
        case .xbox:
            return [
                TuneMotorOption(id: "left", title: "Left Grip", subtitle: "Heavy low", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "right", title: "Right Grip", subtitle: "Crisp high", triggersLeft: false, triggersRight: true),
                TuneMotorOption(id: "lt_imp", title: "LT Trigger", subtitle: "Impulse", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "rt_imp", title: "RT Trigger", subtitle: "Impulse", triggersLeft: false, triggersRight: true)
            ]
        case .dualsense:
            return [
                TuneMotorOption(id: "left", title: "Left Grip", subtitle: "Low haptic", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "right", title: "Right Grip", subtitle: "Fine haptic", triggersLeft: false, triggersRight: true),
                TuneMotorOption(id: "lt_imp", title: "L2 Trigger", subtitle: "Adaptive", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "rt_imp", title: "R2 Trigger", subtitle: "Adaptive", triggersLeft: false, triggersRight: true)
            ]
        case .ds4:
            return [
                TuneMotorOption(id: "left", title: "Left Motor", subtitle: "Heavy rumble", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "right", title: "Right Motor", subtitle: "Fine rumble", triggersLeft: false, triggersRight: true)
            ]
        case .switchPro, .joycon:
            return [
                TuneMotorOption(id: "left", title: "Left Grip", subtitle: "HD Rumble", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "right", title: "Right Grip", subtitle: "HD Rumble", triggersLeft: false, triggersRight: true)
            ]
        case .generic:
            return [
                TuneMotorOption(id: "left", title: "Left Motor", subtitle: "Low rumble", triggersLeft: true, triggersRight: false),
                TuneMotorOption(id: "right", title: "Right Motor", subtitle: "High rumble", triggersLeft: false, triggersRight: true)
            ]
        }
    }

    var vibrationDescription: String {
        switch self {
        case .xbox: return "Grip rumble and impulse trigger feedback"
        case .dualsense: return "Grip haptics and adaptive trigger feedback"
        case .ds4: return "Dual grip rumble feedback"
        case .switchPro, .joycon: return "Dual grip HD Rumble feedback"
        case .generic: return "Dual motor vibration feedback"
        }
    }
}

public struct ConnectedControllerDevice: Sendable, Identifiable, Equatable {
    public let id: String
    public let kind: HardwareControllerKind
    public let name: String
    public let connection: ControllerConnectionType
    /// Wireless battery percentage (`nil` when wired via USB-C: locked rule).
    public let batteryPercent: Int?
    public let supportsHaptics: Bool
    public let deadzonePercent: Int
    public let responseCurve: StickResponseCurve
    public let promptStyle: ControllerPromptStyle
    public let vibrationEnabled: Bool
    public let vibrationIntensity: Int

    public init(
        id: String,
        kind: HardwareControllerKind,
        name: String? = nil,
        connection: ControllerConnectionType,
        batteryPercent: Int? = nil,
        supportsHaptics: Bool = true,
        deadzonePercent: Int = 8,
        responseCurve: StickResponseCurve = .balanced,
        promptStyle: ControllerPromptStyle = .auto,
        vibrationEnabled: Bool = true,
        vibrationIntensity: Int = 80
    ) {
        self.id = id
        self.kind = kind
        self.name = name ?? kind.displayName
        self.connection = connection
        self.batteryPercent = connection == .usbC ? nil : batteryPercent.map { max(0, min(100, $0)) }
        self.supportsHaptics = supportsHaptics
        self.deadzonePercent = max(0, min(25, deadzonePercent))
        self.responseCurve = responseCurve
        self.promptStyle = promptStyle
        self.vibrationEnabled = vibrationEnabled
        self.vibrationIntensity = max(0, min(100, vibrationIntensity))
    }

    public var effectivePromptStyle: ControllerPromptStyle {
        guard promptStyle == .auto else { return promptStyle }
        switch kind {
        case .dualsense, .ds4: return .playstation
        case .switchPro, .joycon: return .nintendo
        case .xbox, .generic: return .xbox
        }
    }

    public static func samplePreviewDevices() -> [ConnectedControllerDevice] {
        [
            ConnectedControllerDevice(
                id: "preview-xbox",
                kind: .xbox,
                name: "Xbox Wireless",
                connection: .bluetooth,
                batteryPercent: 84,
                supportsHaptics: true
            ),
            ConnectedControllerDevice(
                id: "preview-dualsense",
                kind: .dualsense,
                name: "DualSense",
                connection: .usbC,
                batteryPercent: nil,
                supportsHaptics: true
            )
        ]
    }
}

// MARK: - Live Gamepad Diagnostic & Circularity Math (HardwareTester + Native Polling Hz)

public struct StickAxisVector: Sendable, Equatable {
    public var x: Double // -1.0 ... 1.0
    public var y: Double // -1.0 ... 1.0

    public init(x: Double = 0, y: Double = 0) {
        self.x = max(-1.0, min(1.0, x))
        self.y = max(-1.0, min(1.0, y))
    }

    public var magnitude: Double {
        hypot(x, y)
    }
}

public struct CircularityAnalyzer: Sendable, Equatable {
    public static let sectorCount = 36
    public private(set) var sectorMaxRadius: [Double]

    public init() {
        self.sectorMaxRadius = Array(repeating: 0, count: Self.sectorCount)
    }

    public mutating func reset() {
        for i in 0..<sectorMaxRadius.count {
            sectorMaxRadius[i] = 0
        }
    }

    /// Records a live stick vector into one of 36 angular 10-degree sectors when deflected past 55%.
    public mutating func record(_ vector: StickAxisVector) {
        let r = vector.magnitude
        guard r >= 0.55 else { return }
        var angle = atan2(vector.y, vector.x) // -pi ... pi
        if angle < 0 { angle += 2.0 * .pi }
        let idx = Int(((angle / (2.0 * .pi)) * Double(Self.sectorCount)).rounded()) % Self.sectorCount
        if r > sectorMaxRadius[idx] {
            sectorMaxRadius[idx] = min(1.42, r)
        }
    }

    public var coveredSectors: Int {
        sectorMaxRadius.reduce(0) { $0 + ($1 > 0.01 ? 1 : 0) }
    }

    /// Mean absolute radial deviation from ideal unit circle (`r = 1.0`) across sampled sectors, as percentage.
    public var averageErrorPercent: Double {
        var sumErr = 0.0
        var count = 0
        for r in sectorMaxRadius where r > 0.01 {
            sumErr += abs(r - 1.0)
            count += 1
        }
        guard count > 0 else { return 0.0 }
        return (sumErr / Double(count)) * 100.0
    }

    public static func sampleRealisticTrace(seedOffset: Double = 0.0) -> CircularityAnalyzer {
        var analyzer = CircularityAnalyzer()
        for i in 0..<sectorCount {
            let theta = (Double(i) / Double(sectorCount)) * 2.0 * .pi
            // Realistic slight diagonal gate expansion (~6.2% avg error)
            let r = 1.0 + 0.075 * abs(sin(2.0 * theta + seedOffset)) - 0.015
            analyzer.record(StickAxisVector(x: cos(theta) * r, y: sin(theta) * r))
        }
        return analyzer
    }
}

public enum GamepadButtonID: String, Sendable, CaseIterable, Hashable, Identifiable {
    case south   // A / Cross / B
    case east    // B / Circle / A
    case west    // X / Square / Y
    case north   // Y / Triangle / X
    case dpadUp
    case dpadDown
    case dpadLeft
    case dpadRight
    case leftShoulder
    case rightShoulder
    case leftThumbstickButton
    case rightThumbstickButton
    case menu
    case options
    case home

    public var id: String { rawValue }

    public func glyphLabel(for style: ControllerPromptStyle) -> String {
        switch (self, style) {
        case (.south, .playstation): return "×"
        case (.east, .playstation): return "○"
        case (.west, .playstation): return "□"
        case (.north, .playstation): return "△"
        case (.south, .nintendo): return "B"
        case (.east, .nintendo): return "A"
        case (.west, .nintendo): return "Y"
        case (.north, .nintendo): return "X"
        case (.south, _): return "A"
        case (.east, _): return "B"
        case (.west, _): return "X"
        case (.north, _): return "Y"
        case (.dpadUp, _): return "Up"
        case (.dpadDown, _): return "Down"
        case (.dpadLeft, _): return "Left"
        case (.dpadRight, _): return "Right"
        case (.leftShoulder, .playstation): return "L1"
        case (.rightShoulder, .playstation): return "R1"
        case (.leftShoulder, .nintendo): return "L"
        case (.rightShoulder, .nintendo): return "R"
        case (.leftShoulder, _): return "LB"
        case (.rightShoulder, _): return "RB"
        case (.leftThumbstickButton, _): return "L3"
        case (.rightThumbstickButton, _): return "R3"
        case (.menu, _): return "Menu"
        case (.options, _): return "View"
        case (.home, _): return "Home"
        }
    }
}

public struct LiveGamepadDiagnosticState: Sendable, Equatable {
    public var pressedButtons: Set<GamepadButtonID> = []
    public var leftStick: StickAxisVector = .init()
    public var rightStick: StickAxisVector = .init()
    public var leftTrigger: Double = 0
    public var rightTrigger: Double = 0
    public var leftCircularity: CircularityAnalyzer = .init()
    public var rightCircularity: CircularityAnalyzer = .init()
    public var pollingRateHz: Double = 250.0
    public var pollingIntervalMs: Double = 4.0
    public var lastInputLabel: String = ""
    public var activeInputName: String? = nil
    public var activeInputValue: Double = 0
    public var activeInputState: String = ""
    public var waveHistory: [Double] = Array(repeating: 0.03, count: 16)
    public var totalEvents: Int = 0

    public init() {}

    public mutating func appendWaveSample(_ value: Double) {
        let clamped = max(0.0, min(1.0, value))
        let prev = waveHistory.last ?? 0.03
        let mid = prev * 0.45 + clamped * 0.55
        waveHistory.append(mid)
        waveHistory.append(clamped)
        while waveHistory.count > 18 {
            waveHistory.removeFirst()
        }
    }

    public static func sampleActiveState(for kind: HardwareControllerKind = .xbox) -> LiveGamepadDiagnosticState {
        var state = LiveGamepadDiagnosticState()
        state.pressedButtons = [.south, .rightShoulder]
        state.leftStick = StickAxisVector(x: 0.0, y: 0.0)
        state.rightStick = StickAxisVector(x: 0.0, y: 0.0)
        state.leftTrigger = 0.24
        state.rightTrigger = 0.82
        state.pollingRateHz = 250.0
        state.pollingIntervalMs = 4.0
        state.activeInputValue = 0.82
        state.activeInputState = "Pulling"
        switch kind {
        case .dualsense, .ds4:
            state.activeInputName = "R2 Trigger"
            state.lastInputLabel = "R2 82%  L2 24%  ×  R1"
        case .switchPro, .joycon:
            state.activeInputName = "ZR Trigger"
            state.lastInputLabel = "ZR 82%  ZL 24%  B  R"
        case .xbox, .generic:
            state.activeInputName = "Right Trigger"
            state.lastInputLabel = "RT 82%  LT 24%  A  RB"
        }
        state.waveHistory = [0.04, 0.12, 0.06, 0.24, 0.42, 0.28, 0.54, 0.68, 0.46, 0.62, 0.78, 0.64, 0.84, 0.74, 0.86, 0.82]
        state.totalEvents = 148
        return state
    }
}

// MARK: - Full Controller Navigation Layer (100% Controllable via Gamepad!)

public enum ControllerNavCommand: String, Sendable, Equatable {
    case moveLeft
    case moveRight
    case moveUp
    case moveDown
    case previousTab
    case nextTab
    case previousFilter
    case nextFilter
    case confirm
    case back
    case tune
    case controllers
    case info
    case toggleConsoleMode
    case testerToggleTab
    case testerClose
    case testerResetCircularity
}

/// Real-time Apple `GameController.framework` hub powering:
/// 1. Connected hardware discovery (Xbox, DualSense, DualShock 4, Switch Pro, Joy-Con, Generic)
/// 2. Zero-latency UI Navigation layer (D-Pad/Stick repeat, LB/RB tabs, A/B/X/Y actions, auto-adapting glyphs)
/// 3. Live Hardware Tester diagnostics (36-sector circularity error %, true native polling Hz, analog triggers, CoreHaptics rumble)
@MainActor
@Observable
public final class ControllerHubModel {
    public var devices: [ConnectedControllerDevice] = []
    public var selectedDeviceID: String?
    public var isTesterWindowOpen: Bool = false
    public var isTesterOnTestTab: Bool = true
    public var isContinuousHorizontalSliderActive: Bool = false
    public var isControllerNavigating: Bool = false
    public var diagnostics: LiveGamepadDiagnosticState = LiveGamepadDiagnosticState()

    @ObservationIgnored public var onNavCommand: (@MainActor (ControllerNavCommand) -> Void)?
    @ObservationIgnored public var onContinuousHorizontalSlide: (@MainActor (Double) -> Void)?
    @ObservationIgnored public var onDeviceConnected: (@MainActor (ConnectedControllerDevice) -> Void)?

    private final class ObserverTokenBox: @unchecked Sendable {
        var tokens: [NSObjectProtocol] = []
        func removeAll() {
            for token in tokens {
                NotificationCenter.default.removeObserver(token)
            }
            tokens.removeAll()
        }
        deinit {
            removeAll()
        }
    }

    @ObservationIgnored private var activeControllers: [String: GCController] = [:]
    @ObservationIgnored private var hapticEngines: [String: CHHapticEngine] = [:]
    @ObservationIgnored private var lastPressedButtons: Set<GamepadButtonID> = []
    @ObservationIgnored private var leftTriggerLatched: Bool = false
    @ObservationIgnored private var rightTriggerLatched: Bool = false
    @ObservationIgnored private var lastEventNs: UInt64 = 0
    @ObservationIgnored private var smoothedIntervalMs: Double = 0
    @ObservationIgnored private var stickRepeatTask: Task<Void, Never>?
    @ObservationIgnored private var continuousSlideTask: Task<Void, Never>?
    @ObservationIgnored private var continuousSlideRate: Double = 0
    @ObservationIgnored private var batteryRefreshTask: Task<Void, Never>?
    @ObservationIgnored private var activeStickDirection: ControllerNavCommand?
    @ObservationIgnored private var isMonitoringHardware = false
    @ObservationIgnored private let observerBox = ObserverTokenBox()
    @ObservationIgnored private let logStore: SteaMetalLogStore?

    public init(
        initialDevices: [ConnectedControllerDevice] = [],
        logStore: SteaMetalLogStore? = nil
    ) {
        self.devices = initialDevices
        self.selectedDeviceID = initialDevices.first?.id
        self.logStore = logStore
    }

    deinit {
        stickRepeatTask?.cancel()
        continuousSlideTask?.cancel()
        batteryRefreshTask?.cancel()
    }

    public var activeDevice: ConnectedControllerDevice? {
        if let selectedDeviceID, let match = devices.first(where: { $0.id == selectedDeviceID }) {
            return match
        }
        return devices.first
    }

    public var activePromptStyle: ControllerPromptStyle {
        activeDevice?.effectivePromptStyle ?? .xbox
    }

    public func openConfigureTester(for deviceID: String? = nil) {
        if let deviceID {
            selectedDeviceID = deviceID
        } else if selectedDeviceID == nil {
            selectedDeviceID = devices.first?.id
        }
        isTesterWindowOpen = true
    }

    public func closeConfigureTester() {
        isTesterWindowOpen = false
    }

    public func updateDeadzone(for deviceID: String, percent: Int) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        let cur = devices[idx]
        devices[idx] = ConnectedControllerDevice(
            id: cur.id,
            kind: cur.kind,
            name: cur.name,
            connection: cur.connection,
            batteryPercent: cur.batteryPercent,
            supportsHaptics: cur.supportsHaptics,
            deadzonePercent: percent,
            responseCurve: cur.responseCurve,
            promptStyle: cur.promptStyle,
            vibrationEnabled: cur.vibrationEnabled,
            vibrationIntensity: cur.vibrationIntensity
        )
    }

    public func updateResponseCurve(for deviceID: String, curve: StickResponseCurve) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        let cur = devices[idx]
        devices[idx] = ConnectedControllerDevice(
            id: cur.id,
            kind: cur.kind,
            name: cur.name,
            connection: cur.connection,
            batteryPercent: cur.batteryPercent,
            supportsHaptics: cur.supportsHaptics,
            deadzonePercent: cur.deadzonePercent,
            responseCurve: curve,
            promptStyle: cur.promptStyle,
            vibrationEnabled: cur.vibrationEnabled,
            vibrationIntensity: cur.vibrationIntensity
        )
    }

    public func updateVibrationIntensity(for deviceID: String, percent: Int) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        let cur = devices[idx]
        let clamped = max(0, min(100, percent))
        devices[idx] = ConnectedControllerDevice(
            id: cur.id,
            kind: cur.kind,
            name: cur.name,
            connection: cur.connection,
            batteryPercent: cur.batteryPercent,
            supportsHaptics: cur.supportsHaptics,
            deadzonePercent: cur.deadzonePercent,
            responseCurve: cur.responseCurve,
            promptStyle: cur.promptStyle,
            vibrationEnabled: clamped > 0 ? true : cur.vibrationEnabled,
            vibrationIntensity: clamped
        )
    }

    public func updatePromptStyle(for deviceID: String, style: ControllerPromptStyle) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        let cur = devices[idx]
        devices[idx] = ConnectedControllerDevice(
            id: cur.id,
            kind: cur.kind,
            name: cur.name,
            connection: cur.connection,
            batteryPercent: cur.batteryPercent,
            supportsHaptics: cur.supportsHaptics,
            deadzonePercent: cur.deadzonePercent,
            responseCurve: cur.responseCurve,
            promptStyle: style,
            vibrationEnabled: cur.vibrationEnabled,
            vibrationIntensity: cur.vibrationIntensity
        )
    }

    public func toggleVibration(for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        let cur = devices[idx]
        devices[idx] = ConnectedControllerDevice(
            id: cur.id,
            kind: cur.kind,
            name: cur.name,
            connection: cur.connection,
            batteryPercent: cur.batteryPercent,
            supportsHaptics: cur.supportsHaptics,
            deadzonePercent: cur.deadzonePercent,
            responseCurve: cur.responseCurve,
            promptStyle: cur.promptStyle,
            vibrationEnabled: !cur.vibrationEnabled,
            vibrationIntensity: cur.vibrationIntensity
        )
    }

    public func resetTuningDefaults(for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        let cur = devices[idx]
        devices[idx] = ConnectedControllerDevice(
            id: cur.id,
            kind: cur.kind,
            name: cur.name,
            connection: cur.connection,
            batteryPercent: cur.batteryPercent,
            supportsHaptics: cur.supportsHaptics,
            deadzonePercent: 8,
            responseCurve: .balanced,
            promptStyle: .auto,
            vibrationEnabled: true,
            vibrationIntensity: 80
        )
        resetCircularityTraces()
    }

    public func resetCircularityTraces() {
        diagnostics.leftCircularity.reset()
        diagnostics.rightCircularity.reset()
        diagnostics.leftStick = .init()
        diagnostics.rightStick = .init()
        diagnostics.pressedButtons.removeAll()
        diagnostics.leftTrigger = 0
        diagnostics.rightTrigger = 0
        diagnostics.activeInputName = nil
        diagnostics.activeInputValue = 0
        diagnostics.activeInputState = ""
        diagnostics.lastInputLabel = ""
        diagnostics.waveHistory = Array(repeating: 0.03, count: 16)
    }

    /// Dispatches a navigation command (also directly callable by unit tests and keyboard/UI simulation).
    public func dispatchNav(_ command: ControllerNavCommand) {
        isControllerNavigating = true
        onNavCommand?(command)
        if activeDevice?.vibrationEnabled == true {
            triggerHapticPulse(intensity: 0.28, sharpness: 0.85, duration: 0.035, locality: .default)
        }
    }

    /// Triggers a CoreHaptics vibration test on left handle, right handle, or both motors.
    public func testRumble(leftMotor: Bool, rightMotor: Bool) {
        guard activeDevice?.vibrationEnabled != false else { return }
        if leftMotor {
            triggerHapticPulse(intensity: 0.85, sharpness: 0.25, duration: 0.26, locality: .leftHandle)
        }
        if rightMotor {
            triggerHapticPulse(intensity: 0.65, sharpness: 0.78, duration: 0.22, locality: .rightHandle)
        }
        diagnostics.lastInputLabel = leftMotor && rightMotor ? "Dual Rumble Test" : (leftMotor ? "Left Heavy Motor" : "Right Light Motor")
    }

    /// Starts real macOS `GCController` monitoring (safe in GUI apps; never called during headless snapshots).
    public func startHardwareMonitoring() {
        guard !isMonitoringHardware else { return }
        isMonitoringHardware = true

        let connectToken = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncConnectedControllersFromHardware()
            }
        }

        let disconnectToken = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncConnectedControllersFromHardware()
            }
        }
        observerBox.tokens = [connectToken, disconnectToken]

        syncConnectedControllersFromHardware()
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    public func stopHardwareMonitoring() {
        guard isMonitoringHardware else { return }
        isMonitoringHardware = false
        observerBox.removeAll()
        stickRepeatTask?.cancel()
        stickRepeatTask = nil
        stopContinuousSlide()
        batteryRefreshTask?.cancel()
        batteryRefreshTask = nil
        for engine in hapticEngines.values {
            engine.stop(completionHandler: nil)
        }
        hapticEngines.removeAll()
        GCController.stopWirelessControllerDiscovery()
    }

    private func syncConnectedControllersFromHardware() {
        let live = GCController.controllers()
        let liveIDs = Set(live.map { ObjectIdentifier($0).debugDescription })
        for (id, ctrl) in activeControllers where !liveIDs.contains(id) {
            handleHardwareDisconnect(ctrl)
        }
        for ctrl in live {
            let id = ObjectIdentifier(ctrl).debugDescription
            if activeControllers[id] == nil {
                handleHardwareConnect(ctrl)
            }
        }
    }

    private func handleHardwareConnect(_ controller: GCController) {
        let id = ObjectIdentifier(controller).debugDescription
        activeControllers[id] = controller

        let device = Self.classifyDevice(id: id, controller: controller)
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            devices[idx] = device
        } else {
            devices.append(device)
        }
        if selectedDeviceID == nil {
            selectedDeviceID = id
        }

        bindLiveInput(id: id, controller: controller)
        scheduleBatteryRefreshIfNeeded()
        logStore?.append(level: .notice, category: .controller, message: "Connected \(device.name) via \(device.connection.rawValue).")
        onDeviceConnected?(device)
    }

    private func handleHardwareDisconnect(_ controller: GCController) {
        let id = ObjectIdentifier(controller).debugDescription
        activeControllers.removeValue(forKey: id)
        let prefix = "\(id)::"
        for key in hapticEngines.keys where key.hasPrefix(prefix) {
            hapticEngines[key]?.stop(completionHandler: nil)
            hapticEngines.removeValue(forKey: key)
        }
        if activeControllers.isEmpty {
            batteryRefreshTask?.cancel()
            batteryRefreshTask = nil
        }
        if let removed = devices.first(where: { $0.id == id }) {
            logStore?.append(level: .info, category: .controller, message: "Disconnected \(removed.name).")
        }
        devices.removeAll { $0.id == id }
        if selectedDeviceID == id {
            selectedDeviceID = devices.first?.id
        }
        if devices.isEmpty {
            isTesterWindowOpen = false
        }
    }

    private func scheduleBatteryRefreshIfNeeded() {
        batteryRefreshTask?.cancel()
        guard !activeControllers.isEmpty else {
            batteryRefreshTask = nil
            return
        }
        batteryRefreshTask = Task { @MainActor [weak self] in
            // Initial delayed refresh catches Bluetooth GATT battery reports arriving right after pairing
            try? await Task.sleep(for: .milliseconds(1500))
            guard let self, !Task.isCancelled, !self.activeControllers.isEmpty else { return }
            self.refreshConnectedBatteries()

            while !Task.isCancelled && !self.activeControllers.isEmpty {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, !self.activeControllers.isEmpty else { return }
                self.refreshConnectedBatteries()
            }
        }
    }

    private func refreshConnectedBatteries() {
        for idx in devices.indices {
            let cur = devices[idx]
            guard cur.connection != .usbC, let controller = activeControllers[cur.id] else { continue }
            var updatedPct: Int? = nil
            if let batt = controller.battery {
                updatedPct = Self.resolveBatteryPercent(
                    level: batt.batteryLevel,
                    state: batt.batteryState,
                    isWired: false
                )
            }
            if updatedPct == nil {
                updatedPct = Self.readIOKitBatteryPercent(
                    productName: controller.vendorName ?? controller.productCategory
                )
            }
            guard updatedPct != cur.batteryPercent else { continue }
            devices[idx] = ConnectedControllerDevice(
                id: cur.id,
                kind: cur.kind,
                name: cur.name,
                connection: cur.connection,
                batteryPercent: updatedPct,
                supportsHaptics: cur.supportsHaptics,
                deadzonePercent: cur.deadzonePercent,
                responseCurve: cur.responseCurve,
                promptStyle: cur.promptStyle,
                vibrationEnabled: cur.vibrationEnabled,
                vibrationIntensity: cur.vibrationIntensity
            )
        }
    }

    private func bindLiveInput(id: String, controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }

        // Defer macOS system Home/Share gestures (e.g. Apple Games overlay) to SteaMetal Console Mode
        pad.buttonHome?.preferredSystemGestureState = .disabled
        controller.physicalInputProfile.buttons[GCInputButtonHome]?.preferredSystemGestureState = .disabled
        if let xbox = pad as? GCXboxGamepad {
            xbox.buttonShare?.preferredSystemGestureState = .disabled
        }

        pad.valueChangedHandler = { [weak self] gamepad, _ in
            let nowNs = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
            let lx = Double(gamepad.leftThumbstick.xAxis.value)
            let ly = Double(gamepad.leftThumbstick.yAxis.value)
            let rx = Double(gamepad.rightThumbstick.xAxis.value)
            let ry = Double(gamepad.rightThumbstick.yAxis.value)
            let lt = Double(gamepad.leftTrigger.value)
            let rt = Double(gamepad.rightTrigger.value)

            var pressed: Set<GamepadButtonID> = []
            if gamepad.buttonA.isPressed { pressed.insert(.south) }
            if gamepad.buttonB.isPressed { pressed.insert(.east) }
            if gamepad.buttonX.isPressed { pressed.insert(.west) }
            if gamepad.buttonY.isPressed { pressed.insert(.north) }
            if gamepad.dpad.up.isPressed { pressed.insert(.dpadUp) }
            if gamepad.dpad.down.isPressed { pressed.insert(.dpadDown) }
            if gamepad.dpad.left.isPressed { pressed.insert(.dpadLeft) }
            if gamepad.dpad.right.isPressed { pressed.insert(.dpadRight) }
            if gamepad.leftShoulder.isPressed { pressed.insert(.leftShoulder) }
            if gamepad.rightShoulder.isPressed { pressed.insert(.rightShoulder) }
            if gamepad.leftThumbstickButton?.isPressed == true { pressed.insert(.leftThumbstickButton) }
            if gamepad.rightThumbstickButton?.isPressed == true { pressed.insert(.rightThumbstickButton) }
            if gamepad.buttonMenu.isPressed { pressed.insert(.menu) }
            if gamepad.buttonOptions?.isPressed == true { pressed.insert(.options) }
            if gamepad.buttonHome?.isPressed == true { pressed.insert(.home) }

            let finalPressed = pressed
            Task { @MainActor [weak self] in
                self?.ingestLiveFrame(
                    deviceID: id,
                    timestampNs: nowNs,
                    pressed: finalPressed,
                    leftStick: StickAxisVector(x: lx, y: ly),
                    rightStick: StickAxisVector(x: rx, y: ry),
                    leftTrigger: lt,
                    rightTrigger: rt
                )
            }
        }
    }

    public func ingestLiveFrame(
        deviceID: String,
        timestampNs: UInt64,
        pressed: Set<GamepadButtonID>,
        leftStick: StickAxisVector,
        rightStick: StickAxisVector,
        leftTrigger: Double,
        rightTrigger: Double
    ) {
        let prevPressed = lastPressedButtons
        let newlyPressed = pressed.subtracting(prevPressed)
        lastPressedButtons = pressed

        // Only update high-frequency `@Observable` diagnostics while the Hardware Tester is actually visible
        // so analog stick micro-jitter at 250-1000Hz never causes background SwiftUI re-renders.
        if isTesterWindowOpen {
            if lastEventNs > 0 && timestampNs > lastEventNs {
                let dtMs = Double(timestampNs - lastEventNs) / 1_000_000.0
                if dtMs >= 0.4 && dtMs <= 120.0 {
                    smoothedIntervalMs = smoothedIntervalMs == 0 ? dtMs : (smoothedIntervalMs * 0.85 + dtMs * 0.15)
                    diagnostics.pollingIntervalMs = smoothedIntervalMs
                    diagnostics.pollingRateHz = min(1000.0, 1000.0 / max(0.5, smoothedIntervalMs))
                }
            }
            lastEventNs = timestampNs

            diagnostics.pressedButtons = pressed
            diagnostics.leftStick = leftStick
            diagnostics.rightStick = rightStick
            diagnostics.leftTrigger = leftTrigger
            diagnostics.rightTrigger = rightTrigger
            diagnostics.leftCircularity.record(leftStick)
            diagnostics.rightCircularity.record(rightStick)
            diagnostics.totalEvents &+= 1

            let style = activePromptStyle
            if rightTrigger > 0.04 || leftTrigger > 0.04 {
                let useRight = rightTrigger >= leftTrigger
                let val = useRight ? rightTrigger : leftTrigger
                diagnostics.activeInputValue = val
                diagnostics.activeInputState = val >= 0.98 ? "Full Pull" : "Pulling"
                diagnostics.activeInputName = useRight
                    ? (style == .playstation ? "R2 Trigger" : (style == .nintendo ? "ZR Trigger" : "Right Trigger"))
                    : (style == .playstation ? "L2 Trigger" : (style == .nintendo ? "ZL Trigger" : "Left Trigger"))
                diagnostics.appendWaveSample(val)
            } else if !newlyPressed.isEmpty {
                let names = newlyPressed.sorted(by: { $0.rawValue < $1.rawValue }).map { $0.glyphLabel(for: style) }
                diagnostics.lastInputLabel = names.joined(separator: "  ")
                diagnostics.activeInputName = names.first
                diagnostics.activeInputValue = 1.0
                diagnostics.activeInputState = "Pressed"
                diagnostics.appendWaveSample(1.0)
            } else if pressed.isEmpty && leftStick.magnitude < 0.05 && rightStick.magnitude < 0.05 {
                diagnostics.activeInputValue = 0
                diagnostics.activeInputName = nil
                diagnostics.activeInputState = ""
                diagnostics.lastInputLabel = ""
            }
        } else {
            lastEventNs = timestampNs
        }

        // When the Hardware Tester is open on the live Test tab, keep ALL solo buttons free for testing
        // and only respond to explicit 2-button chords (LB+RB = Switch to Tune, LB+B = Close, LB+X = Reset Trace).
        if isTesterWindowOpen && isTesterOnTestTab {
            stopContinuousSlide()
            let isLB = pressed.contains(.leftShoulder)
            if isLB && pressed.contains(.rightShoulder) && (newlyPressed.contains(.leftShoulder) || newlyPressed.contains(.rightShoulder)) {
                dispatchNav(.testerToggleTab)
            } else if isLB && pressed.contains(.east) && (newlyPressed.contains(.leftShoulder) || newlyPressed.contains(.east)) {
                dispatchNav(.testerClose)
            } else if isLB && pressed.contains(.west) && (newlyPressed.contains(.leftShoulder) || newlyPressed.contains(.west)) {
                dispatchNav(.testerResetCircularity)
            }
            return
        }

        // Smooth 60Hz continuous horizontal slider glide (e.g. Console Menu Volume or Tune Sliders)
        if isContinuousHorizontalSliderActive {
            let dpadHoriz: Double = pressed.contains(.dpadRight) ? 1.0 : (pressed.contains(.dpadLeft) ? -1.0 : 0.0)
            let stickHoriz: Double = abs(leftStick.x) >= 0.22 ? leftStick.x : 0.0
            let combinedRate = dpadHoriz != 0 ? dpadHoriz : stickHoriz
            updateContinuousSlide(rate: combinedRate)
        } else {
            stopContinuousSlide()
        }

        // Universal never-hijacked Console Mode chord: Select + Start (View + Menu)
        let isSelectStartCombo = pressed.contains(.options)
            && pressed.contains(.menu)
            && (newlyPressed.contains(.options) || newlyPressed.contains(.menu))

        if !isContinuousHorizontalSliderActive {
            if newlyPressed.contains(.dpadLeft) { dispatchNav(.moveLeft) }
            if newlyPressed.contains(.dpadRight) { dispatchNav(.moveRight) }
        }
        if newlyPressed.contains(.dpadUp) { dispatchNav(.moveUp) }
        if newlyPressed.contains(.dpadDown) { dispatchNav(.moveDown) }
        if newlyPressed.contains(.leftShoulder) { dispatchNav(.previousTab) }
        if newlyPressed.contains(.rightShoulder) { dispatchNav(.nextTab) }

        // Edge-triggered analog trigger hysteresis (LT/RT, L2/R2, ZL/ZR) for filter cycling
        if leftTrigger >= 0.55 && !leftTriggerLatched {
            leftTriggerLatched = true
            dispatchNav(.previousFilter)
        } else if leftTrigger < 0.30 {
            leftTriggerLatched = false
        }
        if rightTrigger >= 0.55 && !rightTriggerLatched {
            rightTriggerLatched = true
            dispatchNav(.nextFilter)
        } else if rightTrigger < 0.30 {
            rightTriggerLatched = false
        }

        if newlyPressed.contains(.south) { dispatchNav(.confirm) }
        if newlyPressed.contains(.east) { dispatchNav(.back) }
        if newlyPressed.contains(.west) { dispatchNav(.tune) }
        if newlyPressed.contains(.north) { dispatchNav(.controllers) }
        if isSelectStartCombo {
            dispatchNav(.toggleConsoleMode)
        } else {
            if newlyPressed.contains(.menu) { dispatchNav(.info) }
            if newlyPressed.contains(.home) { dispatchNav(.toggleConsoleMode) }
        }

        handleAnalogStickNavigation(leftStick: leftStick, deviceID: deviceID)
    }

    private func updateContinuousSlide(rate: Double) {
        continuousSlideRate = rate
        guard abs(rate) >= 0.15 else {
            stopContinuousSlide()
            return
        }
        if continuousSlideTask == nil {
            onContinuousHorizontalSlide?(rate * 0.018)
            continuousSlideTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(16))
                    guard let self, self.isContinuousHorizontalSliderActive, abs(self.continuousSlideRate) >= 0.15 else {
                        self?.continuousSlideTask = nil
                        return
                    }
                    self.onContinuousHorizontalSlide?(self.continuousSlideRate * 0.016)
                }
            }
        }
    }

    private func stopContinuousSlide() {
        continuousSlideRate = 0
        continuousSlideTask?.cancel()
        continuousSlideTask = nil
    }

    private func handleAnalogStickNavigation(leftStick: StickAxisVector, deviceID: String) {
        let deadzone = max(0.38, Double(devices.first(where: { $0.id == deviceID })?.deadzonePercent ?? 8) / 100.0 + 0.35)
        let dir: ControllerNavCommand?
        if abs(leftStick.x) >= abs(leftStick.y) {
            if isContinuousHorizontalSliderActive {
                dir = nil
            } else if leftStick.x <= -deadzone { dir = .moveLeft }
            else if leftStick.x >= deadzone { dir = .moveRight }
            else { dir = nil }
        } else {
            if leftStick.y >= deadzone { dir = .moveUp }
            else if leftStick.y <= -deadzone { dir = .moveDown }
            else { dir = nil }
        }

        guard dir != activeStickDirection else { return }
        activeStickDirection = dir
        stickRepeatTask?.cancel()
        stickRepeatTask = nil

        guard let dir else { return }
        dispatchNav(dir)
        stickRepeatTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            while !Task.isCancelled {
                guard let self, self.activeStickDirection == dir, !(self.isTesterWindowOpen && self.isTesterOnTestTab) else { return }
                self.dispatchNav(dir)
                try? await Task.sleep(for: .milliseconds(110))
            }
        }
    }

    private func triggerHapticPulse(intensity: Float, sharpness: Float, duration: TimeInterval, locality: GCHapticsLocality) {
        guard let id = activeDevice?.id,
              let controller = activeControllers[id],
              let haptics = controller.haptics else {
            return
        }
        let cacheKey = "\(id)::\(locality.rawValue)"
        let engine: CHHapticEngine
        if let existing = hapticEngines[cacheKey] {
            engine = existing
        } else if let created = haptics.createEngine(withLocality: locality) {
            created.isAutoShutdownEnabled = true
            let keyToClear = cacheKey
            created.resetHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.clearCachedHapticEngine(forKey: keyToClear)
                }
            }
            hapticEngines[cacheKey] = created
            engine = created
        } else {
            return
        }
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ],
                relativeTime: 0,
                duration: duration
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {
            hapticEngines.removeValue(forKey: cacheKey)
        }
    }

    private func clearCachedHapticEngine(forKey key: String) {
        hapticEngines.removeValue(forKey: key)
    }

    public static func classifyHardwareKind(vendorName: String?, productCategory: String) -> HardwareControllerKind {
        let combined = "\(vendorName ?? "") \(productCategory)".lowercased()
        if combined.contains("dualsense") { return .dualsense }
        if combined.contains("dualshock") || combined.contains("ps4") { return .ds4 }
        if combined.contains("joy-con") || combined.contains("joycon") { return .joycon }
        if combined.contains("pro controller") || combined.contains("switch") || combined.contains("nintendo") { return .switchPro }
        if combined.contains("xbox") { return .xbox }
        return .generic
    }

    /// Pure battery percentage resolver that never turns unreported `0.0` / `.unknown` firmware
    /// readings into a fake coral `0%` empty battery indicator.
    public nonisolated static func resolveBatteryPercent(
        level: Float,
        state: GCDeviceBattery.State,
        isWired: Bool
    ) -> Int? {
        if isWired { return nil }
        if state == .unknown {
            return level > 0.01 ? max(1, min(100, Int((level * 100.0).rounded()))) : nil
        }
        if level <= 0.0 { return nil }
        return max(1, min(100, Int((level * 100.0).rounded())))
    }

    /// Secondary IOKit HID battery lookup (`AppleDeviceManagementHIDEventService` and `IOHIDDevice`)
    /// for controllers whose battery percentage is exposed in IORegistry while `GCDeviceBattery` reports nil/unknown.
    public nonisolated static func readIOKitBatteryPercent(productName: String?) -> Int? {
        let query = productName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        let serviceClasses = ["AppleDeviceManagementHIDEventService", "IOHIDDevice"]

        for serviceClass in serviceClasses {
            guard let matching = IOServiceMatching(serviceClass) else { continue }
            var iterator: io_iterator_t = 0
            let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
            guard kr == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }

            var entry = IOIteratorNext(iterator)
            while entry != 0 {
                defer {
                    IOObjectRelease(entry)
                    entry = IOIteratorNext(iterator)
                }

                guard let rawBattery = IORegistryEntryCreateCFProperty(
                    entry,
                    "BatteryPercent" as CFString,
                    kCFAllocatorDefault,
                    0
                )?.takeRetainedValue() as? NSNumber else {
                    continue
                }
                let pct = rawBattery.intValue
                guard pct > 0 && pct <= 100 else { continue }

                let entryProduct = (IORegistryEntryCreateCFProperty(
                    entry,
                    "Product" as CFString,
                    kCFAllocatorDefault,
                    0
                )?.takeRetainedValue() as? String)?.lowercased() ?? ""

                if !query.isEmpty && !entryProduct.isEmpty {
                    if entryProduct.contains(query) || query.contains(entryProduct) {
                        return pct
                    }
                    let queryTokens = query.split(separator: " ").filter { $0.count >= 4 }
                    if queryTokens.contains(where: { entryProduct.contains($0) }) {
                        return pct
                    }
                }
            }
        }
        return nil
    }

    private static func classifyDevice(id: String, controller: GCController) -> ConnectedControllerDevice {
        let kind = classifyHardwareKind(vendorName: controller.vendorName, productCategory: controller.productCategory)
        let isWired = (controller.battery == nil) || (controller.battery?.batteryState == .charging && controller.battery?.batteryLevel == 1.0 && controller.isAttachedToDevice)
        let conn: ControllerConnectionType = isWired ? .usbC : .bluetooth
        var batteryPct: Int? = nil
        if let batt = controller.battery {
            batteryPct = resolveBatteryPercent(
                level: batt.batteryLevel,
                state: batt.batteryState,
                isWired: isWired
            )
        }
        if !isWired && batteryPct == nil {
            batteryPct = readIOKitBatteryPercent(
                productName: controller.vendorName ?? controller.productCategory
            )
        }
        return ConnectedControllerDevice(
            id: id,
            kind: kind,
            name: kind.displayName,
            connection: conn,
            batteryPercent: batteryPct,
            supportsHaptics: controller.haptics != nil
        )
    }
}
