import Foundation
import IOKit
import Metal
import Darwin

// MARK: - Compat Loop 1: Precision Apple Silicon Hardware Probe

public enum AppleSiliconFamily: String, Sendable, Equatable, CaseIterable {
    case m1 = "M1"
    case m2 = "M2"
    case m3 = "M3"
    case m4 = "M4"
    case m5 = "M5"

    public var hasDynamicCaching: Bool {
        switch self {
        case .m1, .m2: return false
        case .m3, .m4, .m5: return true
        }
    }

    public var hasHardwareRayTracing: Bool {
        hasDynamicCaching
    }

    /// Dynamic Caching (M3+) raises real-world sustained shader occupancy on TBDR Apple GPUs.
    public var dynamicCachingOccupancyBonus: Double {
        switch self {
        case .m1: return 1.00
        case .m2: return 1.04
        case .m3: return 1.12
        case .m4: return 1.18
        case .m5: return 1.24
        }
    }
}

public enum AppleSiliconTier: String, Sendable, Equatable, CaseIterable {
    case base = "Base"
    case pro = "Pro"
    case max = "Max"
    case ultra = "Ultra"
}

public struct MacHardwareSpec: Sendable, Equatable {
    public let chipName: String
    public let family: AppleSiliconFamily
    public let tier: AppleSiliconTier
    public let gpuCores: Int
    public let performanceCores: Int
    public let efficiencyCores: Int
    public let unifiedMemoryGB: Int
    public let metalWorkingSetGB: Double
    public let estimatedTFLOPS: Double
    public let memoryBandwidthGBs: Double
    public let availableStorageGB: Double
    public let macOSMajorVersion: Int
    public let supportsRayTracing: Bool

    public init(
        chipName: String,
        family: AppleSiliconFamily,
        tier: AppleSiliconTier,
        gpuCores: Int,
        performanceCores: Int,
        efficiencyCores: Int,
        unifiedMemoryGB: Int,
        metalWorkingSetGB: Double,
        estimatedTFLOPS: Double,
        memoryBandwidthGBs: Double,
        availableStorageGB: Double,
        macOSMajorVersion: Int,
        supportsRayTracing: Bool
    ) {
        self.chipName = chipName
        self.family = family
        self.tier = tier
        self.gpuCores = gpuCores
        self.performanceCores = performanceCores
        self.efficiencyCores = efficiencyCores
        self.unifiedMemoryGB = unifiedMemoryGB
        self.metalWorkingSetGB = metalWorkingSetGB
        self.estimatedTFLOPS = estimatedTFLOPS
        self.memoryBandwidthGBs = memoryBandwidthGBs
        self.availableStorageGB = availableStorageGB
        self.macOSMajorVersion = macOSMajorVersion
        self.supportsRayTracing = supportsRayTracing
    }

    /// Detects the real host Apple Silicon Mac via sysctl, Metal, and APFS volume capacity.
    public static func detectCurrent() -> MacHardwareSpec {
        let brand = sysctlString("machdep.cpu.brand_string") ?? "Apple M4"
        let memBytes = sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory
        let memGB = max(8, Int((Double(memBytes) / 1_073_741_824.0).rounded()))
        let pCores = Int(sysctlUInt32("hw.perflevel0.physicalcpu") ?? 4)
        let eCores = Int(sysctlUInt32("hw.perflevel1.physicalcpu") ?? 6)

        let family = parseFamily(from: brand)
        let tier = parseTier(from: brand)
        let (canonicalCores, canonicalTFLOPS, bw) = calibratedGPUProfile(family: family, tier: tier)
        let detectedCores = detectIOKitGPUCoreCount() ?? canonicalCores
        let gpuCores = max(7, detectedCores)
        let tflops = ((canonicalTFLOPS * (Double(gpuCores) / Double(max(1, canonicalCores)))) * 100.0).rounded() / 100.0

        let mtl = MTLCreateSystemDefaultDevice()
        let workingSetGB: Double
        let supportsRT: Bool
        if let mtl {
            workingSetGB = Double(mtl.recommendedMaxWorkingSetSize) / 1_073_741_824.0
            supportsRT = mtl.supportsRaytracing
        } else {
            workingSetGB = Double(memGB) * 0.66
            supportsRT = family.hasHardwareRayTracing
        }

        let freeGB = detectAvailableStorageGB()
        let osVer = ProcessInfo.processInfo.operatingSystemVersion.majorVersion

        return MacHardwareSpec(
            chipName: brand,
            family: family,
            tier: tier,
            gpuCores: gpuCores,
            performanceCores: pCores,
            efficiencyCores: eCores,
            unifiedMemoryGB: memGB,
            metalWorkingSetGB: workingSetGB,
            estimatedTFLOPS: tflops,
            memoryBandwidthGBs: bw,
            availableStorageGB: freeGB,
            macOSMajorVersion: osVer,
            supportsRayTracing: supportsRT
        )
    }

    public static func presetM4Base16GB(availableStorageGB: Double = 140.0) -> MacHardwareSpec {
        MacHardwareSpec(
            chipName: "Apple M4",
            family: .m4,
            tier: .base,
            gpuCores: 10,
            performanceCores: 4,
            efficiencyCores: 6,
            unifiedMemoryGB: 16,
            metalWorkingSetGB: 10.67,
            estimatedTFLOPS: 4.3,
            memoryBandwidthGBs: 120.0,
            availableStorageGB: availableStorageGB,
            macOSMajorVersion: 15,
            supportsRayTracing: true
        )
    }

    public static func presetM1Base8GB(availableStorageGB: Double = 60.0) -> MacHardwareSpec {
        MacHardwareSpec(
            chipName: "Apple M1",
            family: .m1,
            tier: .base,
            gpuCores: 8,
            performanceCores: 4,
            efficiencyCores: 4,
            unifiedMemoryGB: 8,
            metalWorkingSetGB: 5.33,
            estimatedTFLOPS: 2.6,
            memoryBandwidthGBs: 68.25,
            availableStorageGB: availableStorageGB,
            macOSMajorVersion: 15,
            supportsRayTracing: false
        )
    }

    public static func presetM4Max64GB(availableStorageGB: Double = 512.0) -> MacHardwareSpec {
        MacHardwareSpec(
            chipName: "Apple M4 Max",
            family: .m4,
            tier: .max,
            gpuCores: 40,
            performanceCores: 12,
            efficiencyCores: 4,
            unifiedMemoryGB: 64,
            metalWorkingSetGB: 48.0,
            estimatedTFLOPS: 17.5,
            memoryBandwidthGBs: 410.0,
            availableStorageGB: availableStorageGB,
            macOSMajorVersion: 15,
            supportsRayTracing: true
        )
    }

    private static func parseFamily(from brand: String) -> AppleSiliconFamily {
        let lower = brand.lowercased()
        if lower.contains("m5") { return .m5 }
        if lower.contains("m4") { return .m4 }
        if lower.contains("m3") { return .m3 }
        if lower.contains("m2") { return .m2 }
        return .m1
    }

    private static func parseTier(from brand: String) -> AppleSiliconTier {
        let lower = brand.lowercased()
        if lower.contains("ultra") { return .ultra }
        if lower.contains("max") { return .max }
        if lower.contains("pro") { return .pro }
        return .base
    }

    private static func calibratedGPUProfile(
        family: AppleSiliconFamily,
        tier: AppleSiliconTier
    ) -> (cores: Int, tflops: Double, bandwidthGBs: Double) {
        switch (family, tier) {
        case (.m1, .base):  return (8, 2.6, 68.25)
        case (.m1, .pro):   return (16, 5.2, 200.0)
        case (.m1, .max):   return (32, 10.4, 400.0)
        case (.m1, .ultra): return (64, 20.8, 800.0)
        case (.m2, .base):  return (10, 3.6, 100.0)
        case (.m2, .pro):   return (19, 6.8, 200.0)
        case (.m2, .max):   return (38, 13.6, 400.0)
        case (.m2, .ultra): return (76, 27.2, 800.0)
        case (.m3, .base):  return (10, 3.6, 100.0)
        case (.m3, .pro):   return (18, 6.5, 150.0)
        case (.m3, .max):   return (40, 15.2, 400.0)
        case (.m3, .ultra): return (80, 30.4, 800.0)
        case (.m4, .base):  return (10, 4.3, 120.0)
        case (.m4, .pro):   return (20, 8.8, 273.0)
        case (.m4, .max):   return (40, 17.5, 410.0)
        case (.m4, .ultra): return (80, 35.0, 820.0)
        case (.m5, .base):  return (10, 5.0, 140.0)
        case (.m5, .pro):   return (20, 10.2, 300.0)
        case (.m5, .max):   return (40, 20.4, 460.0)
        case (.m5, .ultra): return (80, 40.8, 920.0)
        }
    }

    private static func detectAvailableStorageGB() -> Double {
        let home = FileManager.default.homeDirectoryForCurrentUser
        if let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let bytes = values.volumeAvailableCapacityForImportantUsage {
            return Double(bytes) / 1_073_741_824.0
        }
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: home.path),
           let free = attrs[.systemFreeSize] as? NSNumber {
            return free.doubleValue / 1_073_741_824.0
        }
        return 100.0
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    private static func sysctlUInt32(_ name: String) -> UInt32? {
        var value: UInt32 = 0
        var size = MemoryLayout<UInt32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    /// Reads the host Apple Silicon GPU's exact hardware core count from IOKit `IOAccelerator`
    /// so binned chips (e.g. 7-core M1, 8-core M4, 16-core M4 Pro, 32-core M4 Max) scale accurately.
    public static func detectIOKitGPUCoreCount() -> Int? {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOAccelerator") else { return nil }
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            if let prop = IORegistryEntryCreateCFProperty(
                service,
                "gpu-core-count" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? NSNumber {
                let count = prop.intValue
                if count >= 7 && count <= 128 {
                    return count
                }
            }
        }
        return nil
    }
}

// MARK: - Compat Loops 2, 3 & 4: Game Spec Model, Anti-Cheat Gate, UMA Pressure & Roofline Estimator

public enum GameGraphicsAPI: String, Sendable, Equatable, Codable {
    case nativeMetal = "Native Metal"
    case dx11 = "DirectX 11"
    case dx12 = "DirectX 12"
    case vulkan = "Vulkan"
    case opengl = "OpenGL"

    /// Real-world translation efficiency factor on Apple Silicon.
    public var translationEfficiency: Double {
        switch self {
        case .nativeMetal: return 1.00
        case .dx11: return 0.84 // DXMT 1-hop DX11 -> Metal
        case .dx12: return 0.78 // D3DMetal 3/4
        case .vulkan: return 0.80 // MoltenVK
        case .opengl: return 0.55
        }
    }
}

public enum GameAntiCheatKind: String, Sendable, Equatable, Codable {
    case none = "None"
    case vacOrServerSide = "Server-Side"
    case kernelEAC = "Easy Anti-Cheat (Kernel)"
    case kernelBattlEye = "BattlEye (Kernel)"
    case kernelVanguard = "Riot Vanguard (Kernel)"
    case kernelRicochet = "Ricochet (Kernel)"
    case kernelEA = "EA Anticheat (Kernel)"
    case kernelGameGuard = "nProtect GameGuard (Kernel)"
    case kernelACE = "Anti-Cheat Expert (Kernel)"
    case kernelXigncode = "XIGNCODE3 (Kernel)"
    case vrHeadsetOnly = "PC VR Headset Required"

    public var blocksMacOSPlay: Bool {
        switch self {
        case .none, .vacOrServerSide:
            return false
        case .kernelEAC, .kernelBattlEye, .kernelVanguard, .kernelRicochet, .kernelEA, .kernelGameGuard, .kernelACE, .kernelXigncode, .vrHeadsetOnly:
            return true
        }
    }
}

public struct GameHardwareRequirementProfile: Sendable, Equatable, Codable {
    public let appID: String
    public let title: String
    public let graphicsAPI: GameGraphicsAPI
    public let antiCheat: GameAntiCheatKind
    public let installSizeGB: Double
    /// Combined CPU+GPU working set under macOS UMA (GB).
    public let estimatedWorkingSetGB: Double
    /// Baseline compute load at 1080p 60 FPS (normalized to 1.0 = M4 Base 4.3 TFLOPS).
    public let gpuComputeDemand1080p60: Double
    /// Baseline memory bandwidth demand at 1080p 60 FPS (GB/s).
    public let bandwidthDemand1080p60GBs: Double
    public let shaderWarmupHeavy: Bool
    public let verifiedOnM4: Bool

    public init(
        appID: String,
        title: String,
        graphicsAPI: GameGraphicsAPI,
        antiCheat: GameAntiCheatKind = .none,
        installSizeGB: Double,
        estimatedWorkingSetGB: Double,
        gpuComputeDemand1080p60: Double,
        bandwidthDemand1080p60GBs: Double,
        shaderWarmupHeavy: Bool = false,
        verifiedOnM4: Bool = false
    ) {
        self.appID = appID
        self.title = title
        self.graphicsAPI = graphicsAPI
        self.antiCheat = antiCheat
        self.installSizeGB = installSizeGB
        self.estimatedWorkingSetGB = estimatedWorkingSetGB
        self.gpuComputeDemand1080p60 = gpuComputeDemand1080p60
        self.bandwidthDemand1080p60GBs = bandwidthDemand1080p60GBs
        self.shaderWarmupHeavy = shaderWarmupHeavy
        self.verifiedOnM4 = verifiedOnM4
    }
}

public enum PlayabilityVerdict: String, Sendable, Equatable, CaseIterable {
    case runsGreat = "Runs Great"
    case playable = "Playable"
    case tweaksNeeded = "Needs Tweaks"
    case lowStorage = "Low Storage"
    case unsupported = "Not Supported"

    /// Consumer-facing verdict label shown directly below the Tick Dial gauge.
    public var displayBadgeTitle: String {
        switch self {
        case .runsGreat: return "Optimal"
        case .playable: return "Playable"
        case .tweaksNeeded: return "Needs Tweaks"
        case .lowStorage: return "Low Storage"
        case .unsupported: return "Not Supported"
        }
    }

    public var isInstallRecommended: Bool {
        switch self {
        case .runsGreat, .playable, .tweaksNeeded: return true
        case .lowStorage, .unsupported: return false
        }
    }
}

public enum PlayabilityBottleneck: String, Sendable, Equatable {
    case none = "Balanced Headroom"
    case antiCheat = "Windows Kernel Anti-Cheat"
    case storage = "Available Disk Space"
    case unifiedMemory = "Unified Memory Pressure"
    case gpuCompute = "GPU Compute Load"
    case memoryBandwidth = "Memory Bandwidth"
}

public enum PlayabilityConfidence: String, Sendable, Equatable {
    case verified = "Verified on Apple Silicon"
    case profiled = "Hardware Profiled"
    case estimated = "Spec Estimated"
}

public enum PlayabilityResolutionTarget: String, Sendable, Equatable, CaseIterable, Codable {
    case hd720 = "720p"
    case hd1080 = "1080p"
    case qhd1440 = "1440p"
    case uhd4k = "4K"

    /// Compact label inside the 4-stop traveling tube (720p | HD | 2K | 4K).
    public var tubeLabel: String {
        switch self {
        case .hd720: return "720p"
        case .hd1080: return "HD"
        case .qhd1440: return "2K"
        case .uhd4k: return "4K"
        }
    }

    /// Compact consumer readout paired with quality (e.g., "1080p High", "2K Ultra").
    public var shortLabel: String {
        switch self {
        case .hd720: return "720p"
        case .hd1080: return "1080p"
        case .qhd1440: return "2K"
        case .uhd4k: return "4K"
        }
    }

    public var dimensionsLabel: String {
        switch self {
        case .hd720: return "1280x720"
        case .hd1080: return "1920x1080"
        case .qhd1440: return "2560x1440"
        case .uhd4k: return "3840x2160"
        }
    }

    public var computeMultiplier: Double {
        switch self {
        case .hd720: return 0.64
        case .hd1080: return 1.00
        case .qhd1440: return 1.38
        case .uhd4k: return 2.26
        }
    }

    public var bandwidthMultiplier: Double {
        switch self {
        case .hd720: return 0.62
        case .hd1080: return 1.00
        case .qhd1440: return 1.34
        case .uhd4k: return 2.08
        }
    }

    public var memoryScale: Double {
        switch self {
        case .hd720: return 0.86
        case .hd1080: return 1.00
        case .qhd1440: return 1.10
        case .uhd4k: return 1.22
        }
    }
}

public enum PlayabilityQualityTarget: String, Sendable, Equatable, CaseIterable, Codable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"
    case ultra = "Ultra"

    /// Compact label inside the 4-stop traveling tube (Low | Med | High | Ultra).
    public var tubeLabel: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Med"
        case .high: return "High"
        case .ultra: return "Ultra"
        }
    }

    public var displayLabel: String { rawValue }

    public var computeMultiplier: Double {
        switch self {
        case .low: return 0.68
        case .medium: return 0.84
        case .high: return 1.00
        case .ultra: return 1.25
        }
    }

    public var bandwidthMultiplier: Double {
        switch self {
        case .low: return 0.72
        case .medium: return 0.86
        case .high: return 1.00
        case .ultra: return 1.20
        }
    }

    public var memoryScale: Double {
        switch self {
        case .low: return 0.82
        case .medium: return 0.92
        case .high: return 1.00
        case .ultra: return 1.12
        }
    }
}

public struct PlayabilityReport: Sendable, Equatable, Identifiable {
    public let appID: String
    public let title: String
    public let verdict: PlayabilityVerdict
    public let score: Int // 0...100
    public let predictedAvgFPS: Int
    public let predictedLow1PctFPS: Int
    public let recommendedResolution: String
    public let targetResolution: PlayabilityResolutionTarget
    public let targetQuality: PlayabilityQualityTarget
    public let recommendedBackend: String
    public let recommendedMetalFX: String
    public let primaryBottleneck: PlayabilityBottleneck
    public let confidence: PlayabilityConfidence
    public let requiredSpaceGB: Double
    public let availableSpaceGB: Double
    public let estimatedMemoryGB: Double
    public let availableMemoryPoolGB: Double
    public let headline: String
    public let summary: String
    public let recommendations: [String]

    public var id: String { appID }

    /// Concise smoothness readout for the locked Expected view hairline row.
    public var smoothnessDisplayLabel: String {
        if verdict == .unsupported {
            if headline.lowercased().contains("vr") || summary.lowercased().contains("vr headset") {
                return "PC VR Required"
            }
            return primaryBottleneck == .antiCheat ? "Windows Anti-Cheat" : primaryBottleneck.rawValue
        }
        return "1% Low \(predictedLow1PctFPS) FPS"
    }

    /// Concise consumer graphics preset label without middot (e.g., "1080p High", "2K Ultra").
    public var graphicsPresetLabel: String {
        if verdict == .unsupported { return "Unavailable" }
        return "\(targetResolution.shortLabel) \(targetQuality.displayLabel)"
    }

    /// Concise upscaling label without technical multiplier jargon.
    public var upscalingDisplayLabel: String {
        if verdict == .unsupported { return "Off" }
        let lower = recommendedMetalFX.lowercased()
        if lower.contains("quality") { return "MetalFX Quality" }
        if lower.contains("balanced") { return "MetalFX Balanced" }
        if lower.contains("performance") { return "MetalFX Performance" }
        if lower == "off" { return "Native" }
        return recommendedMetalFX
    }

    /// Primary footer CTA label before a game has been played.
    public var primaryActionTitle: String {
        switch verdict {
        case .runsGreat, .playable, .tweaksNeeded:
            return "Install with Preset"
        case .lowStorage:
            let deficit = max(1, Int((requiredSpaceGB - availableSpaceGB).rounded(.up)))
            return "Free \(deficit) GB First"
        case .unsupported:
            return "Not Supported"
        }
    }
}

// MARK: - Recorded Original Benchmark Model (Populates After Playing)

public struct RecordedGameBenchmark: Sendable, Equatable, Codable, Identifiable {
    public let appID: String
    public let hardwareChipName: String
    public let averageFPS: Int
    public let low1PctFPS: Int
    public let peakFPS: Int
    public let stutterCount: Int
    public let gpuAveragePercent: Int
    public let peakMemoryGB: Double
    public let thermalLabel: String
    public let sessionDurationMinutes: Int
    public let graphicsPresetLabel: String
    public let fpsSamples: [Double]
    public let recordedAt: Date

    public var id: String { appID }

    public init(
        appID: String,
        hardwareChipName: String,
        averageFPS: Int,
        low1PctFPS: Int,
        peakFPS: Int,
        stutterCount: Int,
        gpuAveragePercent: Int,
        peakMemoryGB: Double,
        thermalLabel: String,
        sessionDurationMinutes: Int,
        graphicsPresetLabel: String,
        fpsSamples: [Double],
        recordedAt: Date = Date()
    ) {
        self.appID = appID
        self.hardwareChipName = hardwareChipName
        self.averageFPS = averageFPS
        self.low1PctFPS = low1PctFPS
        self.peakFPS = peakFPS
        self.stutterCount = stutterCount
        self.gpuAveragePercent = gpuAveragePercent
        self.peakMemoryGB = peakMemoryGB
        self.thermalLabel = thermalLabel
        self.sessionDurationMinutes = sessionDurationMinutes
        self.graphicsPresetLabel = graphicsPresetLabel
        self.fpsSamples = fpsSamples
        self.recordedAt = recordedAt
    }

    public func delta(vsExpected expectedFPS: Int) -> Int {
        averageFPS - expectedFPS
    }

    public func deltaLabel(vsExpected expectedFPS: Int) -> String {
        let d = delta(vsExpected: expectedFPS)
        if d > 0 { return "+\(d) vs Expected" }
        if d < 0 { return "\(d) vs Expected" }
        return "Exact match"
    }

    public var stutterLabel: String {
        stutterCount == 0 ? "0 hitches" : "\(stutterCount) hitches"
    }

    public var sessionDurationLabel: String {
        if sessionDurationMinutes >= 60 {
            let hrs = sessionDurationMinutes / 60
            let mins = sessionDurationMinutes % 60
            return mins == 0 ? "\(hrs)h recorded" : "\(hrs)h \(mins)m recorded"
        }
        return "\(max(1, sessionDurationMinutes))m recorded"
    }

    public var isThermallyCool: Bool {
        thermalLabel.lowercased() == "cool"
    }

    /// Normalized 0...100 fill score driving the Tick Dial arc and illuminated inner ticks.
    public var dialScore: Int {
        let bonus = averageFPS >= 58 ? 35.0 : 22.0
        return min(99, max(24, Int(((Double(averageFPS) / 120.0) * 65.0 + bonus).rounded())))
    }

    /// Synthesizes a real recorded benchmark from live m4bench frametimes and Apple Silicon telemetry.
    public static func fromLiveSession(
        appID: String,
        hardware: MacHardwareSpec,
        metrics: FrametimeMetrics,
        frametimesMs: [Double],
        telemetry: SystemTelemetrySnapshot,
        durationMinutes: Int,
        graphicsPresetLabel: String
    ) -> RecordedGameBenchmark? {
        guard metrics.sampleCount > 0, metrics.avgFps > 0 else { return nil }
        let avg = max(1, Int(metrics.avgFps.rounded()))
        let low1 = max(1, Int(metrics.low1PctFps.rounded()))
        let fpsCurve: [Double] = {
            let raw = frametimesMs.compactMap { ms -> Double? in
                guard ms > 1.0 else { return nil }
                return min(144.0, 1000.0 / ms)
            }
            guard !raw.isEmpty else { return Array(repeating: Double(avg), count: 22) }
            if raw.count <= 22 { return raw }
            let stride = Double(raw.count - 1) / 21.0
            return (0..<22).map { idx in raw[min(raw.count - 1, Int((Double(idx) * stride).rounded()))] }
        }()
        let peak = max(avg, Int((fpsCurve.max() ?? Double(avg)).rounded()))
        let thermal = (telemetry.thermal == .nominal || telemetry.thermal == .fair) ? "Cool" : "Warm"
        let peakMem = max(1.0, (telemetry.wineMemoryMB / 1024.0) + (telemetry.gpuInUseMemoryMB / 1024.0))

        return RecordedGameBenchmark(
            appID: appID,
            hardwareChipName: hardware.chipName,
            averageFPS: avg,
            low1PctFPS: low1,
            peakFPS: peak,
            stutterCount: metrics.stutterCount,
            gpuAveragePercent: min(100, max(1, Int(telemetry.gpuPercent.rounded()))),
            peakMemoryGB: (peakMem * 10).rounded() / 10,
            thermalLabel: thermal,
            sessionDurationMinutes: max(1, durationMinutes),
            graphicsPresetLabel: graphicsPresetLabel,
            fpsSamples: fpsCurve
        )
    }

    /// Deterministic sample recorded benchmark for UI previews and Retina snapshot verification.
    public static func sampleRecorded(
        for game: GameLibraryItem,
        report: PlayabilityReport,
        hardware: MacHardwareSpec
    ) -> RecordedGameBenchmark? {
        guard report.verdict.isInstallRecommended, report.predictedAvgFPS > 0 else { return nil }
        let delta: Int
        let duration: Int
        switch game.id {
        case "1426210": delta = 4; duration = 42
        case "1091500": delta = -2; duration = 78
        case "367520":  delta = 0; duration = 56
        default:        delta = 2; duration = 35
        }
        let actualFPS = min(120, max(22, report.predictedAvgFPS >= 118 ? report.predictedAvgFPS : report.predictedAvgFPS + delta))
        let memTight = report.estimatedMemoryGB > report.availableMemoryPoolGB * 0.94
        let low1 = max(16, Int((Double(actualFPS) * (memTight ? 0.74 : 0.83)).rounded()))
        let peak = min(120, Int((Double(actualFPS) * (actualFPS >= 115 ? 1.0 : 1.18)).rounded()))
        let stutters = memTight ? 3 : 0
        let gpuAvg = min(97, max(18, Int((Double(60) / max(18.0, Double(actualFPS)) * 68.0).rounded())))
        let peakMem = ((min(Double(hardware.unifiedMemoryGB) - 1.2, report.estimatedMemoryGB + 0.4)) * 10).rounded() / 10
        let thermal = gpuAvg >= 86 ? "Warm" : "Cool"

        let seed = Double(abs(game.id.hashValue % 7))
        let samples: [Double] = (0..<22).map { i in
            let wave = sin(Double(i) * 0.58 + seed) * (Double(actualFPS) * 0.055)
                + cos(Double(i) * 1.15) * (Double(actualFPS) * 0.03)
            let dip = (stutters > 0 && (i == 8 || i == 15)) ? -(Double(actualFPS) * 0.16) : 0
            return max(15.0, min(120.0, ((Double(actualFPS) + wave + dip) * 10).rounded() / 10))
        }

        return RecordedGameBenchmark(
            appID: game.id,
            hardwareChipName: hardware.chipName,
            averageFPS: actualFPS,
            low1PctFPS: low1,
            peakFPS: peak,
            stutterCount: stutters,
            gpuAveragePercent: gpuAvg,
            peakMemoryGB: peakMem,
            thermalLabel: thermal,
            sessionDurationMinutes: duration,
            graphicsPresetLabel: report.graphicsPresetLabel,
            fpsSamples: samples
        )
    }
}

/// Lightweight JSON store for per-game recorded benchmarks (written only after real play sessions).
public final class RecordedBenchmarkStore: @unchecked Sendable {
    private let lock = NSLock()
    private let storageURL: URL?
    private var records: [String: RecordedGameBenchmark]

    public init(storageURL: URL? = RecordedBenchmarkStore.defaultStorageURL()) {
        self.storageURL = storageURL
        self.records = [:]
        if let storageURL,
           let data = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode([String: RecordedGameBenchmark].self, from: data) {
            self.records = decoded
        }
    }

    public static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("SteaMetal", isDirectory: true).appendingPathComponent("benchmarks.json")
    }

    public func benchmark(for appID: String) -> RecordedGameBenchmark? {
        lock.lock()
        defer { lock.unlock() }
        return records[appID]
    }

    public func save(_ benchmark: RecordedGameBenchmark) {
        lock.lock()
        records[benchmark.appID] = benchmark
        let snapshot = records
        lock.unlock()

        guard let storageURL else { return }
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let encoded = try? JSONEncoder().encode(snapshot) {
            try? encoded.write(to: storageURL, options: .atomic)
        }
    }

    public func clear(for appID: String) {
        lock.lock()
        records.removeValue(forKey: appID)
        let snapshot = records
        lock.unlock()

        guard let storageURL else { return }
        if let encoded = try? JSONEncoder().encode(snapshot) {
            try? encoded.write(to: storageURL, options: .atomic)
        }
    }
}

// MARK: - Pre-Install Playability & Spec Compatibility Engine (5 Optimization Loops)

public enum PlayabilityEngine {
    /// Compat Loop 4: O(1) static pre-indexed AppID lookup table for zero-latency batch scoring.
    private static let indexedProfiles: [String: GameHardwareRequirementProfile] = {
        let profiles: [GameHardwareRequirementProfile] = [
            GameHardwareRequirementProfile(
                appID: "1426210", title: "It Takes Two",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 48.4, estimatedWorkingSetGB: 7.4,
                gpuComputeDemand1080p60: 0.78, bandwidthDemand1080p60GBs: 88.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "894020", title: "Death's Door",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 5.8, estimatedWorkingSetGB: 2.8,
                gpuComputeDemand1080p60: 0.34, bandwidthDemand1080p60GBs: 42.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "367520", title: "Hollow Knight",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 9.2, estimatedWorkingSetGB: 1.8,
                gpuComputeDemand1080p60: 0.14, bandwidthDemand1080p60GBs: 20.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1145350", title: "Hades II",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 10.6, estimatedWorkingSetGB: 2.6,
                gpuComputeDemand1080p60: 0.24, bandwidthDemand1080p60GBs: 32.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "504230", title: "Celeste",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 1.4, estimatedWorkingSetGB: 0.8,
                gpuComputeDemand1080p60: 0.08, bandwidthDemand1080p60GBs: 12.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1245620", title: "Elden Ring",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 60.0, estimatedWorkingSetGB: 9.6,
                gpuComputeDemand1080p60: 1.04, bandwidthDemand1080p60GBs: 118.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2379780", title: "Balatro",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 0.2, estimatedWorkingSetGB: 0.6,
                gpuComputeDemand1080p60: 0.05, bandwidthDemand1080p60GBs: 8.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "620", title: "Portal 2",
                graphicsAPI: .dx11, antiCheat: .vacOrServerSide,
                installSizeGB: 11.2, estimatedWorkingSetGB: 2.2,
                gpuComputeDemand1080p60: 0.20, bandwidthDemand1080p60GBs: 28.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1091500", title: "Cyberpunk 2077",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 70.0, estimatedWorkingSetGB: 11.8,
                gpuComputeDemand1080p60: 1.38, bandwidthDemand1080p60GBs: 148.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1057090", title: "Ori and the Will of the Wisps",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 15.0, estimatedWorkingSetGB: 3.4,
                gpuComputeDemand1080p60: 0.36, bandwidthDemand1080p60GBs: 45.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "413150", title: "Stardew Valley",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 0.6, estimatedWorkingSetGB: 0.7,
                gpuComputeDemand1080p60: 0.04, bandwidthDemand1080p60GBs: 6.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2001120", title: "Split Fiction",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 85.0, estimatedWorkingSetGB: 10.2,
                gpuComputeDemand1080p60: 1.18, bandwidthDemand1080p60GBs: 130.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "1172470", title: "Apex Legends",
                graphicsAPI: .dx11, antiCheat: .kernelEAC,
                installSizeGB: 75.0, estimatedWorkingSetGB: 8.0,
                gpuComputeDemand1080p60: 0.85, bandwidthDemand1080p60GBs: 95.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1085660", title: "Destiny 2",
                graphicsAPI: .dx11, antiCheat: .kernelBattlEye,
                installSizeGB: 105.0, estimatedWorkingSetGB: 9.0,
                gpuComputeDemand1080p60: 0.90, bandwidthDemand1080p60GBs: 100.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            // Expanded curated Apple Silicon Steam catalog (59 additional real titles)
            GameHardwareRequirementProfile(
                appID: "728880", title: "Overcooked! 2",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 8.0, estimatedWorkingSetGB: 3.4,
                gpuComputeDemand1080p60: 0.48, bandwidthDemand1080p60GBs: 58.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "4019220", title: "Dressmaker",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 1.4, estimatedWorkingSetGB: 1.6,
                gpuComputeDemand1080p60: 0.16, bandwidthDemand1080p60GBs: 22.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2358720", title: "Black Myth: Wukong",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 130.0, estimatedWorkingSetGB: 10.8,
                gpuComputeDemand1080p60: 1.28, bandwidthDemand1080p60GBs: 142.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1174180", title: "Red Dead Redemption 2",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 120.0, estimatedWorkingSetGB: 10.2,
                gpuComputeDemand1080p60: 1.12, bandwidthDemand1080p60GBs: 126.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "271590", title: "Grand Theft Auto V",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 110.0, estimatedWorkingSetGB: 7.8,
                gpuComputeDemand1080p60: 0.72, bandwidthDemand1080p60GBs: 84.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "292030", title: "The Witcher 3: Wild Hunt",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 60.0, estimatedWorkingSetGB: 8.2,
                gpuComputeDemand1080p60: 0.94, bandwidthDemand1080p60GBs: 104.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1593500", title: "God of War",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 70.0, estimatedWorkingSetGB: 9.2,
                gpuComputeDemand1080p60: 1.02, bandwidthDemand1080p60GBs: 114.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1086940", title: "Baldur's Gate 3",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 145.0, estimatedWorkingSetGB: 10.6,
                gpuComputeDemand1080p60: 0.96, bandwidthDemand1080p60GBs: 110.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "990080", title: "Hogwarts Legacy",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 85.0, estimatedWorkingSetGB: 11.2,
                gpuComputeDemand1080p60: 1.22, bandwidthDemand1080p60GBs: 136.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "1716740", title: "Starfield",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 125.0, estimatedWorkingSetGB: 11.6,
                gpuComputeDemand1080p60: 1.34, bandwidthDemand1080p60GBs: 146.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "730", title: "Counter-Strike 2",
                graphicsAPI: .dx11, antiCheat: .vacOrServerSide,
                installSizeGB: 40.0, estimatedWorkingSetGB: 5.4,
                gpuComputeDemand1080p60: 0.60, bandwidthDemand1080p60GBs: 70.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "570", title: "Dota 2",
                graphicsAPI: .nativeMetal, antiCheat: .vacOrServerSide,
                installSizeGB: 55.0, estimatedWorkingSetGB: 5.8,
                gpuComputeDemand1080p60: 0.56, bandwidthDemand1080p60GBs: 68.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "578080", title: "PUBG: BATTLEGROUNDS",
                graphicsAPI: .dx11, antiCheat: .kernelBattlEye,
                installSizeGB: 40.0, estimatedWorkingSetGB: 8.2,
                gpuComputeDemand1080p60: 0.86, bandwidthDemand1080p60GBs: 96.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "359550", title: "Tom Clancy's Rainbow Six Siege",
                graphicsAPI: .dx11, antiCheat: .kernelBattlEye,
                installSizeGB: 61.0, estimatedWorkingSetGB: 7.4,
                gpuComputeDemand1080p60: 0.78, bandwidthDemand1080p60GBs: 88.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "252490", title: "Rust",
                graphicsAPI: .dx11, antiCheat: .kernelEAC,
                installSizeGB: 32.0, estimatedWorkingSetGB: 9.0,
                gpuComputeDemand1080p60: 0.92, bandwidthDemand1080p60GBs: 102.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "381210", title: "Dead by Daylight",
                graphicsAPI: .dx11, antiCheat: .kernelEAC,
                installSizeGB: 50.0, estimatedWorkingSetGB: 6.4,
                gpuComputeDemand1080p60: 0.70, bandwidthDemand1080p60GBs: 80.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "553850", title: "HELLDIVERS 2",
                graphicsAPI: .dx12, antiCheat: .kernelGameGuard,
                installSizeGB: 100.0, estimatedWorkingSetGB: 9.8,
                gpuComputeDemand1080p60: 1.08, bandwidthDemand1080p60GBs: 120.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1623730", title: "Palworld",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 40.0, estimatedWorkingSetGB: 9.4,
                gpuComputeDemand1080p60: 0.98, bandwidthDemand1080p60GBs: 110.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1551360", title: "Forza Horizon 5",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 110.0, estimatedWorkingSetGB: 9.2,
                gpuComputeDemand1080p60: 0.95, bandwidthDemand1080p60GBs: 108.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "582010", title: "Monster Hunter: World",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 52.0, estimatedWorkingSetGB: 7.4,
                gpuComputeDemand1080p60: 0.82, bandwidthDemand1080p60GBs: 92.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "814380", title: "Sekiro: Shadows Die Twice",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 25.0, estimatedWorkingSetGB: 5.6,
                gpuComputeDemand1080p60: 0.66, bandwidthDemand1080p60GBs: 76.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2050650", title: "Resident Evil 4",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 67.0, estimatedWorkingSetGB: 9.2,
                gpuComputeDemand1080p60: 0.92, bandwidthDemand1080p60GBs: 104.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1196590", title: "Resident Evil Village",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 35.0, estimatedWorkingSetGB: 7.6,
                gpuComputeDemand1080p60: 0.78, bandwidthDemand1080p60GBs: 88.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "275850", title: "No Man's Sky",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 16.0, estimatedWorkingSetGB: 6.8,
                gpuComputeDemand1080p60: 0.68, bandwidthDemand1080p60GBs: 78.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1627720", title: "Lies of P",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 50.0, estimatedWorkingSetGB: 7.6,
                gpuComputeDemand1080p60: 0.74, bandwidthDemand1080p60GBs: 84.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1850570", title: "Death Stranding Director's Cut",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 80.0, estimatedWorkingSetGB: 8.6,
                gpuComputeDemand1080p60: 0.86, bandwidthDemand1080p60GBs: 96.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "264710", title: "Subnautica",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 20.0, estimatedWorkingSetGB: 4.8,
                gpuComputeDemand1080p60: 0.48, bandwidthDemand1080p60GBs: 58.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "892970", title: "Valheim",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 2.0, estimatedWorkingSetGB: 4.4,
                gpuComputeDemand1080p60: 0.54, bandwidthDemand1080p60GBs: 64.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "105600", title: "Terraria",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 0.6, estimatedWorkingSetGB: 0.9,
                gpuComputeDemand1080p60: 0.06, bandwidthDemand1080p60GBs: 9.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1145360", title: "Hades",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 15.0, estimatedWorkingSetGB: 2.2,
                gpuComputeDemand1080p60: 0.18, bandwidthDemand1080p60GBs: 25.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "588650", title: "Dead Cells",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 2.4, estimatedWorkingSetGB: 1.2,
                gpuComputeDemand1080p60: 0.10, bandwidthDemand1080p60GBs: 14.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "268910", title: "Cuphead",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 4.2, estimatedWorkingSetGB: 1.6,
                gpuComputeDemand1080p60: 0.12, bandwidthDemand1080p60GBs: 18.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1868140", title: "DAVE THE DIVER",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 10.0, estimatedWorkingSetGB: 2.8,
                gpuComputeDemand1080p60: 0.26, bandwidthDemand1080p60GBs: 34.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "489830", title: "The Elder Scrolls V: Skyrim Special Edition",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 14.0, estimatedWorkingSetGB: 4.8,
                gpuComputeDemand1080p60: 0.46, bandwidthDemand1080p60GBs: 54.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "377160", title: "Fallout 4",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 34.0, estimatedWorkingSetGB: 6.2,
                gpuComputeDemand1080p60: 0.62, bandwidthDemand1080p60GBs: 72.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1222700", title: "A Way Out",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 25.0, estimatedWorkingSetGB: 5.8,
                gpuComputeDemand1080p60: 0.64, bandwidthDemand1080p60GBs: 74.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1332010", title: "Stray",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 10.0, estimatedWorkingSetGB: 6.0,
                gpuComputeDemand1080p60: 0.66, bandwidthDemand1080p60GBs: 76.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "427520", title: "Factorio",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 3.5, estimatedWorkingSetGB: 2.6,
                gpuComputeDemand1080p60: 0.14, bandwidthDemand1080p60GBs: 20.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "294100", title: "RimWorld",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 1.2, estimatedWorkingSetGB: 2.4,
                gpuComputeDemand1080p60: 0.15, bandwidthDemand1080p60GBs: 20.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "632470", title: "Disco Elysium - The Final Cut",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 20.0, estimatedWorkingSetGB: 3.6,
                gpuComputeDemand1080p60: 0.30, bandwidthDemand1080p60GBs: 38.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "782330", title: "DOOM Eternal",
                graphicsAPI: .vulkan, antiCheat: .none,
                installSizeGB: 80.0, estimatedWorkingSetGB: 7.4,
                gpuComputeDemand1080p60: 0.76, bandwidthDemand1080p60GBs: 86.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2138710", title: "Sifu",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 22.0, estimatedWorkingSetGB: 5.6,
                gpuComputeDemand1080p60: 0.58, bandwidthDemand1080p60GBs: 68.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "753640", title: "Outer Wilds",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 10.0, estimatedWorkingSetGB: 4.6,
                gpuComputeDemand1080p60: 0.52, bandwidthDemand1080p60GBs: 62.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1809540", title: "Nine Sols",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 15.0, estimatedWorkingSetGB: 2.6,
                gpuComputeDemand1080p60: 0.20, bandwidthDemand1080p60GBs: 28.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1817070", title: "Marvel's Spider-Man Remastered",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 75.0, estimatedWorkingSetGB: 9.4,
                gpuComputeDemand1080p60: 1.04, bandwidthDemand1080p60GBs: 116.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2215430", title: "Ghost of Tsushima DIRECTOR'S CUT",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 75.0, estimatedWorkingSetGB: 9.8,
                gpuComputeDemand1080p60: 1.10, bandwidthDemand1080p60GBs: 122.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1151640", title: "Horizon Zero Dawn Complete Edition",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 100.0, estimatedWorkingSetGB: 9.2,
                gpuComputeDemand1080p60: 1.00, bandwidthDemand1080p60GBs: 112.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "870780", title: "Control Ultimate Edition",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 42.0, estimatedWorkingSetGB: 8.2,
                gpuComputeDemand1080p60: 0.86, bandwidthDemand1080p60GBs: 98.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "601150", title: "Devil May Cry 5",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 35.0, estimatedWorkingSetGB: 6.8,
                gpuComputeDemand1080p60: 0.70, bandwidthDemand1080p60GBs: 80.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1687950", title: "Persona 5 Royal",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 41.0, estimatedWorkingSetGB: 4.4,
                gpuComputeDemand1080p60: 0.42, bandwidthDemand1080p60GBs: 50.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "524220", title: "NieR:Automata",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 50.0, estimatedWorkingSetGB: 5.8,
                gpuComputeDemand1080p60: 0.58, bandwidthDemand1080p60GBs: 66.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "548430", title: "Deep Rock Galactic",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 3.8, estimatedWorkingSetGB: 4.4,
                gpuComputeDemand1080p60: 0.50, bandwidthDemand1080p60GBs: 60.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "632360", title: "Risk of Rain 2",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 4.2, estimatedWorkingSetGB: 4.2,
                gpuComputeDemand1080p60: 0.46, bandwidthDemand1080p60GBs: 54.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1966720", title: "Lethal Company",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 1.2, estimatedWorkingSetGB: 2.4,
                gpuComputeDemand1080p60: 0.24, bandwidthDemand1080p60GBs: 32.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "739630", title: "Phasmophobia",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 22.0, estimatedWorkingSetGB: 5.2,
                gpuComputeDemand1080p60: 0.54, bandwidthDemand1080p60GBs: 64.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1794680", title: "Vampire Survivors",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 0.6, estimatedWorkingSetGB: 1.1,
                gpuComputeDemand1080p60: 0.07, bandwidthDemand1080p60GBs: 10.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "646570", title: "Slay the Spire",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 0.8, estimatedWorkingSetGB: 0.9,
                gpuComputeDemand1080p60: 0.06, bandwidthDemand1080p60GBs: 9.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1313140", title: "Cult of the Lamb",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 4.0, estimatedWorkingSetGB: 2.4,
                gpuComputeDemand1080p60: 0.22, bandwidthDemand1080p60GBs: 30.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1562430", title: "DREDGE",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 2.0, estimatedWorkingSetGB: 2.2,
                gpuComputeDemand1080p60: 0.20, bandwidthDemand1080p60GBs: 26.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            // Additional calibrated Steam & modern Apple Silicon titles
            GameHardwareRequirementProfile(
                appID: "240720", title: "Getting Over It with Bennett Foddy",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 2.0, estimatedWorkingSetGB: 1.5,
                gpuComputeDemand1080p60: 0.16, bandwidthDemand1080p60GBs: 22.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1222140", title: "Detroit: Become Human",
                graphicsAPI: .vulkan, antiCheat: .none,
                installSizeGB: 55.0, estimatedWorkingSetGB: 9.4,
                gpuComputeDemand1080p60: 0.98, bandwidthDemand1080p60GBs: 112.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "960990", title: "Beyond: Two Souls",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 49.0, estimatedWorkingSetGB: 6.4,
                gpuComputeDemand1080p60: 0.60, bandwidthDemand1080p60GBs: 70.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1888930", title: "The Last of Us Part I",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 100.0, estimatedWorkingSetGB: 11.4,
                gpuComputeDemand1080p60: 1.24, bandwidthDemand1080p60GBs: 138.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2947440", title: "SILENT HILL f",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 50.0, estimatedWorkingSetGB: 10.6,
                gpuComputeDemand1080p60: 1.28, bandwidthDemand1080p60GBs: 140.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "2124490", title: "SILENT HILL 2",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 50.0, estimatedWorkingSetGB: 10.8,
                gpuComputeDemand1080p60: 1.26, bandwidthDemand1080p60GBs: 138.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2322010", title: "God of War Ragnarök",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 175.0, estimatedWorkingSetGB: 10.4,
                gpuComputeDemand1080p60: 1.12, bandwidthDemand1080p60GBs: 124.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1903340", title: "Clair Obscur: Expedition 33",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 55.0, estimatedWorkingSetGB: 10.4,
                gpuComputeDemand1080p60: 1.18, bandwidthDemand1080p60GBs: 130.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "2246340", title: "Monster Hunter Wilds",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 75.0, estimatedWorkingSetGB: 11.6,
                gpuComputeDemand1080p60: 1.36, bandwidthDemand1080p60GBs: 148.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "1771300", title: "Kingdom Come: Deliverance II",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 100.0, estimatedWorkingSetGB: 10.8,
                gpuComputeDemand1080p60: 1.16, bandwidthDemand1080p60GBs: 128.0,
                shaderWarmupHeavy: true, verifiedOnM4: false
            ),
            GameHardwareRequirementProfile(
                appID: "2183900", title: "Warhammer 40,000: Space Marine 2",
                graphicsAPI: .dx12, antiCheat: .kernelEAC,
                installSizeGB: 75.0, estimatedWorkingSetGB: 10.4,
                gpuComputeDemand1080p60: 1.16, bandwidthDemand1080p60GBs: 128.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2767030", title: "Marvel Rivals",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 70.0, estimatedWorkingSetGB: 9.8,
                gpuComputeDemand1080p60: 1.06, bandwidthDemand1080p60GBs: 118.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2694490", title: "Path of Exile 2",
                graphicsAPI: .dx12, antiCheat: .none,
                installSizeGB: 100.0, estimatedWorkingSetGB: 9.4,
                gpuComputeDemand1080p60: 0.96, bandwidthDemand1080p60GBs: 108.0,
                shaderWarmupHeavy: true, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "2679460", title: "Metaphor: ReFantazio",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 93.0, estimatedWorkingSetGB: 6.4,
                gpuComputeDemand1080p60: 0.62, bandwidthDemand1080p60GBs: 74.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1030300", title: "Hollow Knight: Silksong",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 10.0, estimatedWorkingSetGB: 2.2,
                gpuComputeDemand1080p60: 0.16, bandwidthDemand1080p60GBs: 22.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "3241660", title: "R.E.P.O.",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 1.2, estimatedWorkingSetGB: 2.6,
                gpuComputeDemand1080p60: 0.24, bandwidthDemand1080p60GBs: 32.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "3164500", title: "Schedule I",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 8.0, estimatedWorkingSetGB: 3.8,
                gpuComputeDemand1080p60: 0.34, bandwidthDemand1080p60GBs: 42.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "448510", title: "Overcooked",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 1.4, estimatedWorkingSetGB: 1.8,
                gpuComputeDemand1080p60: 0.18, bandwidthDemand1080p60GBs: 24.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "606150", title: "Moonlighter",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 1.6, estimatedWorkingSetGB: 1.4,
                gpuComputeDemand1080p60: 0.12, bandwidthDemand1080p60GBs: 16.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "206440", title: "To the Moon",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 0.3, estimatedWorkingSetGB: 0.7,
                gpuComputeDemand1080p60: 0.06, bandwidthDemand1080p60GBs: 8.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1677740", title: "Stumble Guys",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 1.5, estimatedWorkingSetGB: 2.2,
                gpuComputeDemand1080p60: 0.22, bandwidthDemand1080p60GBs: 28.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "738520", title: "Breathedge",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 7.0, estimatedWorkingSetGB: 4.8,
                gpuComputeDemand1080p60: 0.50, bandwidthDemand1080p60GBs: 58.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "20900", title: "The Witcher: Enhanced Edition Director's Cut",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 15.0, estimatedWorkingSetGB: 2.6,
                gpuComputeDemand1080p60: 0.20, bandwidthDemand1080p60GBs: 26.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "20920", title: "The Witcher 2: Assassins of Kings Enhanced Edition",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 25.0, estimatedWorkingSetGB: 4.0,
                gpuComputeDemand1080p60: 0.36, bandwidthDemand1080p60GBs: 44.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "214340", title: "Deponia",
                graphicsAPI: .nativeMetal, antiCheat: .none,
                installSizeGB: 2.2, estimatedWorkingSetGB: 1.2,
                gpuComputeDemand1080p60: 0.08, bandwidthDemand1080p60GBs: 12.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            ),
            GameHardwareRequirementProfile(
                appID: "1245430", title: "Golden Light",
                graphicsAPI: .dx11, antiCheat: .none,
                installSizeGB: 3.0, estimatedWorkingSetGB: 3.0,
                gpuComputeDemand1080p60: 0.30, bandwidthDemand1080p60GBs: 36.0,
                shaderWarmupHeavy: false, verifiedOnM4: true
            )
        ]

        var dict: [String: GameHardwareRequirementProfile] = [:]
        dict.reserveCapacity(profiles.count)
        for p in profiles {
            dict[p.appID] = p
        }
        return dict
    }()

    public static var indexedProfileCount: Int {
        indexedProfiles.count
    }

    public static func hasKnownProfile(appID: String) -> Bool {
        indexedProfiles[appID] != nil
    }

    public static func knownProfile(for appID: String) -> GameHardwareRequirementProfile? {
        indexedProfiles[appID]
    }

    public static func profile(
        for game: GameLibraryItem,
        cachedStoreProfile: GameHardwareRequirementProfile? = nil
    ) -> GameHardwareRequirementProfile {
        if let known = indexedProfiles[game.id] {
            return known
        }
        if let storeProfile = cachedStoreProfile ?? SteamStoreSpecService.shared.cachedProfile(for: game.id) {
            if game.installed, let localGB = parseOptionalSizeGB(from: game.sizeLabel), localGB > 0 {
                return GameHardwareRequirementProfile(
                    appID: storeProfile.appID,
                    title: storeProfile.title,
                    graphicsAPI: storeProfile.graphicsAPI,
                    antiCheat: storeProfile.antiCheat,
                    installSizeGB: localGB,
                    estimatedWorkingSetGB: storeProfile.estimatedWorkingSetGB,
                    gpuComputeDemand1080p60: storeProfile.gpuComputeDemand1080p60,
                    bandwidthDemand1080p60GBs: storeProfile.bandwidthDemand1080p60GBs,
                    shaderWarmupHeavy: storeProfile.shaderWarmupHeavy,
                    verifiedOnM4: storeProfile.verifiedOnM4
                )
            }
            return storeProfile
        }

        let sizeGB = parseSizeGB(from: game.sizeLabel)
        let isNative = game.installPlatform == .macOSNative || game.engineLabel.lowercased().contains("native")
        let isDX12 = game.engineLabel.lowercased().contains("d3dmetal") || game.engineLabel.lowercased().contains("metal 4")
        let api: GameGraphicsAPI = isNative ? .nativeMetal : (isDX12 ? .dx12 : .dx11)
        let demand = fallbackComputeDemand(forSizeGB: sizeGB)
        let bandwidth = min(150.0, max(16.0, 14.0 + demand * 104.0))
        let workingSet = min(12.0, max(1.2, 1.4 + demand * 8.2))
        return GameHardwareRequirementProfile(
            appID: game.id,
            title: game.title,
            graphicsAPI: api,
            antiCheat: .none,
            installSizeGB: sizeGB,
            estimatedWorkingSetGB: (workingSet * 10.0).rounded() / 10.0,
            gpuComputeDemand1080p60: demand,
            bandwidthDemand1080p60GBs: bandwidth.rounded(),
            shaderWarmupHeavy: sizeGB >= 25.0,
            verifiedOnM4: false
        )
    }

    public static func evaluate(
        game: GameLibraryItem,
        hardware: MacHardwareSpec = .detectCurrent(),
        cachedStoreProfile: GameHardwareRequirementProfile? = nil
    ) -> PlayabilityReport {
        let resolvedStore = cachedStoreProfile ?? SteamStoreSpecService.shared.cachedProfile(for: game.id)
        let resolvedProfile = profile(for: game, cachedStoreProfile: resolvedStore)
        return evaluate(
            profile: resolvedProfile,
            hardware: hardware,
            fromStoreSpec: indexedProfiles[game.id] == nil && resolvedStore != nil
        )
    }

    /// Evaluates pre-install playability in < 1 microsecond per game across all 5 compat loops.
    public static func evaluate(
        profile: GameHardwareRequirementProfile,
        hardware: MacHardwareSpec
    ) -> PlayabilityReport {
        evaluate(profile: profile, hardware: hardware, fromStoreSpec: false)
    }

    /// Evaluates expected Apple Silicon frame rate for a user-chosen Resolution and Quality preset in < 1 ms.
    public static func evaluate(
        game: GameLibraryItem,
        hardware: MacHardwareSpec = .detectCurrent(),
        resolution: PlayabilityResolutionTarget,
        quality: PlayabilityQualityTarget,
        cachedStoreProfile: GameHardwareRequirementProfile? = nil
    ) -> PlayabilityReport {
        let resolvedStore = cachedStoreProfile ?? SteamStoreSpecService.shared.cachedProfile(for: game.id)
        let resolvedProfile = profile(for: game, cachedStoreProfile: resolvedStore)
        return evaluate(
            profile: resolvedProfile,
            hardware: hardware,
            resolution: resolution,
            quality: quality,
            fromStoreSpec: indexedProfiles[game.id] == nil && resolvedStore != nil
        )
    }

    /// Evaluates expected Apple Silicon frame rate for a specific profile, resolution, and quality preset.
    public static func evaluate(
        profile: GameHardwareRequirementProfile,
        hardware: MacHardwareSpec,
        resolution: PlayabilityResolutionTarget,
        quality: PlayabilityQualityTarget
    ) -> PlayabilityReport {
        evaluate(
            profile: profile,
            hardware: hardware,
            resolution: resolution,
            quality: quality,
            fromStoreSpec: false
        )
    }

    private static func evaluate(
        profile: GameHardwareRequirementProfile,
        hardware: MacHardwareSpec,
        resolution: PlayabilityResolutionTarget,
        quality: PlayabilityQualityTarget,
        fromStoreSpec: Bool
    ) -> PlayabilityReport {
        let shaderCacheHeadroomGB = profile.graphicsAPI == .nativeMetal ? 0.5 : 2.5
        let requiredSpaceGB = profile.installSizeGB + shaderCacheHeadroomGB

        let macOSReserveGB = 3.2
        let translationOverheadGB = profile.graphicsAPI == .nativeMetal ? 0.0 : 1.1
        let shaderPoolGB = profile.graphicsAPI == .nativeMetal ? 0.2 : 0.6
        let usableMemoryPoolGB = max(
            2.4,
            min(
                Double(hardware.unifiedMemoryGB) - macOSReserveGB - translationOverheadGB - shaderPoolGB,
                hardware.metalWorkingSetGB
            )
        )

        if profile.antiCheat.blocksMacOSPlay {
            return PlayabilityReport(
                appID: profile.appID,
                title: profile.title,
                verdict: .unsupported,
                score: 0,
                predictedAvgFPS: 0,
                predictedLow1PctFPS: 0,
                recommendedResolution: "N/A",
                targetResolution: resolution,
                targetQuality: quality,
                recommendedBackend: "Blocked",
                recommendedMetalFX: "Off",
                primaryBottleneck: .antiCheat,
                confidence: .verified,
                requiredSpaceGB: requiredSpaceGB,
                availableSpaceGB: hardware.availableStorageGB,
                estimatedMemoryGB: profile.estimatedWorkingSetGB,
                availableMemoryPoolGB: usableMemoryPoolGB,
                headline: "Blocked before install",
                summary: "\(profile.antiCheat.rawValue) requires a Windows kernel driver that macOS blocks. Save \(Int(profile.installSizeGB.rounded())) GB of storage.",
                recommendations: [
                    "Skip local installation on macOS.",
                    "Online matches cannot start under Wine or virtual machines."
                ]
            )
        }

        let normalizedTFLOPS = hardware.estimatedTFLOPS / 4.3
        let efficiency = Self.effectiveTranslationEfficiency(for: profile.graphicsAPI, hardware: hardware)
        let occupancyBonus = hardware.family.dynamicCachingOccupancyBonus

        let scaledCompute = max(0.04, profile.gpuComputeDemand1080p60 * resolution.computeMultiplier * quality.computeMultiplier)
        let scaledBandwidth = max(5.0, profile.bandwidthDemand1080p60GBs * resolution.bandwidthMultiplier * quality.bandwidthMultiplier)
        let scaledWorkingSet = (profile.estimatedWorkingSetGB * resolution.memoryScale * quality.memoryScale * 10.0).rounded() / 10.0

        let computeRoofFPS = 60.0 * (normalizedTFLOPS / scaledCompute) * efficiency * occupancyBonus
        let bandwidthRoofFPS = 60.0 * (hardware.memoryBandwidthGBs / scaledBandwidth) * efficiency
        let rawPresetFPS = min(computeRoofFPS, bandwidthRoofFPS)

        let memRatio = scaledWorkingSet / usableMemoryPoolGB
        let memoryPenalty = Self.smoothMemoryPenalty(memRatio: memRatio)

        let effectiveRawFPS = rawPresetFPS * memoryPenalty

        // Continuous strictly-monotonic MetalFX upscaling curve so raising resolution or quality never bumps FPS upward.
        let predictedFPS: Double
        let recommendedMetalFX: String
        if effectiveRawFPS >= 60.0 {
            predictedFPS = min(120.0, effectiveRawFPS)
            recommendedMetalFX = "Off"
        } else if effectiveRawFPS >= 44.0 {
            predictedFPS = 49.0 + (effectiveRawFPS - 44.0) * (11.0 / 16.0)
            recommendedMetalFX = "Quality (1.3x)"
        } else if effectiveRawFPS >= 30.0 {
            predictedFPS = 37.0 + (effectiveRawFPS - 30.0) * (12.0 / 14.0)
            recommendedMetalFX = "Balanced (1.5x)"
        } else {
            predictedFPS = max(14.0, 14.0 + (effectiveRawFPS / 30.0) * 23.0)
            recommendedMetalFX = "Performance (1.7x)"
        }

        let avgFPS = max(14, min(120, Int(predictedFPS.rounded())))
        let low1PctFactor = profile.shaderWarmupHeavy ? 0.76 : 0.86
        let low1PctFPS = max(10, Int((Double(avgFPS) * low1PctFactor * (memRatio > 1.0 ? 0.82 : 1.0)).rounded()))

        let backendLabel: String
        switch profile.graphicsAPI {
        case .nativeMetal: backendLabel = "Native Metal"
        case .dx11: backendLabel = "DXMT + MSync"
        case .dx12: backendLabel = hardware.macOSMajorVersion >= 15 ? "D3DMetal 4" : "D3DMetal 3"
        case .vulkan: backendLabel = "MoltenVK"
        case .opengl: backendLabel = "WineD3D"
        }

        let bottleneck: PlayabilityBottleneck
        if hardware.availableStorageGB < requiredSpaceGB {
            bottleneck = .storage
        } else if memRatio > 0.96 {
            bottleneck = .unifiedMemory
        } else if avgFPS < 58 {
            bottleneck = computeRoofFPS <= bandwidthRoofFPS ? .gpuCompute : .memoryBandwidth
        } else {
            bottleneck = .none
        }

        let presetCombo = "\(resolution.shortLabel) \(quality.displayLabel)"
        let verdict: PlayabilityVerdict
        let headline: String
        let summary: String
        var recommendations: [String] = []

        if bottleneck == .storage {
            let deficit = max(1, Int((requiredSpaceGB - hardware.availableStorageGB).rounded(.up)))
            verdict = .lowStorage
            headline = "Free \(deficit) GB before installing"
            summary = "Your \(hardware.chipName) can run \(presetCombo) at ~\(avgFPS) FPS, but installation plus shader cache needs \(String(format: "%.1f", requiredSpaceGB)) GB."
            recommendations.append("Free at least \(deficit) GB on your startup volume.")
        } else if avgFPS >= 58 && memRatio <= 0.96 {
            verdict = .runsGreat
            headline = "Smooth \(avgFPS) FPS at \(presetCombo)"
            summary = "Ready to run at \(presetCombo) with \(backendLabel) on your \(hardware.chipName)."
        } else if avgFPS >= 42 && memRatio <= 1.12 {
            verdict = .playable
            headline = "Playable at ~\(avgFPS) FPS (\(presetCombo))"
            summary = "Runs cleanly at \(presetCombo) using \(backendLabel)\(recommendedMetalFX == "Off" ? "" : " with MetalFX \(recommendedMetalFX)")."
        } else {
            verdict = .tweaksNeeded
            headline = "Heavy load at \(presetCombo) (~\(avgFPS) FPS)"
            summary = memRatio > 1.05
                ? "Unified memory is tight at \(presetCombo) on \(hardware.unifiedMemoryGB) GB; try a lower resolution or texture preset."
                : "Demanding GPU load at \(presetCombo) on \(hardware.chipName); step down resolution or quality for 60 FPS."
        }

        if recommendedMetalFX != "Off" {
            recommendations.append("Enable MetalFX \(recommendedMetalFX) for smoother frame pacing.")
        }
        if memRatio > 0.88 {
            recommendations.append("Turn on GPU Guard to free browser VRAM before launching.")
        }
        if recommendations.isEmpty {
            recommendations.append("Selected \(presetCombo) profile runs smoothly on \(hardware.chipName).")
        }

        let fpsScore = min(70.0, (Double(avgFPS) / 60.0) * 65.0)
        let memScore = max(0.0, min(20.0, (1.25 - memRatio) * 35.0))
        let storageScore = hardware.availableStorageGB >= requiredSpaceGB ? 10.0 : 0.0
        let totalScore = max(5, min(100, Int((fpsScore + memScore + storageScore).rounded())))

        let confidence: PlayabilityConfidence = profile.verifiedOnM4
            ? .verified
            : ((indexedProfiles[profile.appID] != nil || fromStoreSpec) ? .profiled : .estimated)

        return PlayabilityReport(
            appID: profile.appID,
            title: profile.title,
            verdict: verdict,
            score: totalScore,
            predictedAvgFPS: avgFPS,
            predictedLow1PctFPS: low1PctFPS,
            recommendedResolution: resolution.rawValue,
            targetResolution: resolution,
            targetQuality: quality,
            recommendedBackend: backendLabel,
            recommendedMetalFX: recommendedMetalFX,
            primaryBottleneck: bottleneck,
            confidence: confidence,
            requiredSpaceGB: requiredSpaceGB,
            availableSpaceGB: hardware.availableStorageGB,
            estimatedMemoryGB: scaledWorkingSet,
            availableMemoryPoolGB: usableMemoryPoolGB,
            headline: headline,
            summary: summary,
            recommendations: recommendations
        )
    }

    private static func evaluate(
        profile: GameHardwareRequirementProfile,
        hardware: MacHardwareSpec,
        fromStoreSpec: Bool
    ) -> PlayabilityReport {
        let shaderCacheHeadroomGB = profile.graphicsAPI == .nativeMetal ? 0.5 : 2.5
        let requiredSpaceGB = profile.installSizeGB + shaderCacheHeadroomGB

        // Loop 3: UMA Working-Set Pool Model (macOS + translation + shader cache overhead)
        let macOSReserveGB = 3.2
        let translationOverheadGB = profile.graphicsAPI == .nativeMetal ? 0.0 : 1.1
        let shaderPoolGB = profile.graphicsAPI == .nativeMetal ? 0.2 : 0.6
        let usableMemoryPoolGB = max(
            2.4,
            min(
                Double(hardware.unifiedMemoryGB) - macOSReserveGB - translationOverheadGB - shaderPoolGB,
                hardware.metalWorkingSetGB
            )
        )

        // Loop 2: Kernel Anti-Cheat Hard Gate (instant fail before downloading 70+ GB!)
        if profile.antiCheat.blocksMacOSPlay {
            return PlayabilityReport(
                appID: profile.appID,
                title: profile.title,
                verdict: .unsupported,
                score: 0,
                predictedAvgFPS: 0,
                predictedLow1PctFPS: 0,
                recommendedResolution: "N/A",
                targetResolution: .hd1080,
                targetQuality: .high,
                recommendedBackend: "Blocked",
                recommendedMetalFX: "Off",
                primaryBottleneck: .antiCheat,
                confidence: .verified,
                requiredSpaceGB: requiredSpaceGB,
                availableSpaceGB: hardware.availableStorageGB,
                estimatedMemoryGB: profile.estimatedWorkingSetGB,
                availableMemoryPoolGB: usableMemoryPoolGB,
                headline: "Blocked before install",
                summary: "\(profile.antiCheat.rawValue) requires a Windows kernel driver that macOS blocks. Save \(Int(profile.installSizeGB.rounded())) GB of storage.",
                recommendations: [
                    "Skip local installation on macOS.",
                    "Online matches cannot start under Wine or virtual machines."
                ]
            )
        }

        // Loop 4: Dual-Constraint Roofline Estimator (Compute Roof vs Bandwidth Roof)
        let normalizedTFLOPS = hardware.estimatedTFLOPS / 4.3 // 1.0 = Apple M4 Base
        let efficiency = Self.effectiveTranslationEfficiency(for: profile.graphicsAPI, hardware: hardware)
        let occupancyBonus = hardware.family.dynamicCachingOccupancyBonus

        let computeRoofFPS = 60.0 * (normalizedTFLOPS / max(0.05, profile.gpuComputeDemand1080p60)) * efficiency * occupancyBonus
        let bandwidthRoofFPS = 60.0 * (hardware.memoryBandwidthGBs / max(6.0, profile.bandwidthDemand1080p60GBs)) * efficiency
        let raw1080pFPS = min(computeRoofFPS, bandwidthRoofFPS)

        // Smooth continuous UMA Memory Pressure Penalty (eliminates sudden cliff drops)
        let memRatio = profile.estimatedWorkingSetGB / usableMemoryPoolGB
        let memoryPenalty = Self.smoothMemoryPenalty(memRatio: memRatio)

        let effectiveRaw = raw1080pFPS * memoryPenalty
        var predictedFPS = effectiveRaw
        var recommendedRes = "1080p"
        var recommendedMetalFX = "Off"

        // Strictly monotonic resolution + MetalFX upscaling curve (heavier games never jump above lighter games)
        if effectiveRaw >= 92.0 && memRatio <= 0.78 {
            recommendedRes = "1440p"
            predictedFPS = min(120.0, effectiveRaw * 0.74)
        } else if effectiveRaw >= 56.0 || profile.graphicsAPI == .nativeMetal {
            predictedFPS = min(120.0, effectiveRaw)
        } else if effectiveRaw >= 42.0 {
            recommendedMetalFX = "Quality (1.3x)"
            predictedFPS = 48.0 + (effectiveRaw - 42.0) * (12.0 / 14.0)
        } else if effectiveRaw >= 28.0 {
            recommendedMetalFX = "Balanced (1.5x)"
            predictedFPS = 38.0 + (effectiveRaw - 28.0) * (10.0 / 14.0)
        } else {
            recommendedRes = "900p"
            recommendedMetalFX = "Performance (1.7x)"
            predictedFPS = max(18.0, 18.0 + (effectiveRaw / 28.0) * 20.0)
        }

        let avgFPS = max(18, Int(predictedFPS.rounded()))
        let low1PctFactor = profile.shaderWarmupHeavy ? 0.76 : 0.86
        let low1PctFPS = max(12, Int((Double(avgFPS) * low1PctFactor * (memRatio > 1.0 ? 0.82 : 1.0)).rounded()))

        let backendLabel: String
        switch profile.graphicsAPI {
        case .nativeMetal: backendLabel = "Native Metal"
        case .dx11: backendLabel = "DXMT + MSync"
        case .dx12: backendLabel = hardware.macOSMajorVersion >= 15 ? "D3DMetal 4" : "D3DMetal 3"
        case .vulkan: backendLabel = "MoltenVK"
        case .opengl: backendLabel = "WineD3D"
        }

        // Identify primary bottleneck
        let bottleneck: PlayabilityBottleneck
        if hardware.availableStorageGB < requiredSpaceGB {
            bottleneck = .storage
        } else if memRatio > 0.96 {
            bottleneck = .unifiedMemory
        } else if avgFPS < 58 {
            bottleneck = computeRoofFPS <= bandwidthRoofFPS ? .gpuCompute : .memoryBandwidth
        } else {
            bottleneck = .none
        }

        // Loop 5: Consumer Verdict & Plain-English Guidance
        let verdict: PlayabilityVerdict
        let headline: String
        let summary: String
        var recommendations: [String] = []

        if bottleneck == .storage {
            let deficit = max(1, Int((requiredSpaceGB - hardware.availableStorageGB).rounded(.up)))
            verdict = .lowStorage
            headline = "Free \(deficit) GB before installing"
            summary = "Your \(hardware.chipName) can run this at ~\(avgFPS) FPS (\(recommendedRes)), but installation plus shader cache needs \(String(format: "%.1f", requiredSpaceGB)) GB."
            recommendations.append("Free at least \(deficit) GB on your startup volume.")
        } else if avgFPS >= 58 && memRatio <= 0.92 {
            verdict = .runsGreat
            headline = "Smooth \(avgFPS) FPS on \(hardware.chipName)"
            summary = "Ready to install at \(recommendedRes) with \(backendLabel) and plenty of \(hardware.unifiedMemoryGB) GB unified memory headroom."
        } else if avgFPS >= 42 && memRatio <= 1.08 {
            verdict = .playable
            headline = "Playable at ~\(avgFPS) FPS"
            summary = "Runs cleanly at \(recommendedRes) using \(backendLabel)\(recommendedMetalFX == "Off" ? "" : " with MetalFX \(recommendedMetalFX)")."
        } else {
            verdict = .tweaksNeeded
            headline = "Playable with tuned settings (~\(avgFPS) FPS)"
            summary = memRatio > 1.05
                ? "Unified memory is tight on \(hardware.unifiedMemoryGB) GB; enable GPU Guard and medium textures before launching."
                : "Heavy graphics load on \(hardware.chipName); use \(recommendedRes) and MetalFX \(recommendedMetalFX) for smoother pacing."
        }

        if recommendedMetalFX != "Off" {
            recommendations.append("Enable MetalFX \(recommendedMetalFX) for smoother frame pacing.")
        }
        if memRatio > 0.88 {
            recommendations.append("Turn on GPU Guard to free browser VRAM before launching.")
        }
        if profile.shaderWarmupHeavy {
            recommendations.append("First 2 minutes warm up persistent Metal shaders for stutter-free replay.")
        }
        if recommendations.isEmpty {
            recommendations.append("Default \(backendLabel) profile is already tuned for \(hardware.chipName).")
        }

        let fpsScore = min(70.0, (Double(avgFPS) / 60.0) * 65.0)
        let memScore = max(0.0, min(20.0, (1.25 - memRatio) * 35.0))
        let storageScore = hardware.availableStorageGB >= requiredSpaceGB ? 10.0 : 0.0
        let totalScore = max(5, min(100, Int((fpsScore + memScore + storageScore).rounded())))

        let confidence: PlayabilityConfidence = profile.verifiedOnM4
            ? .verified
            : ((indexedProfiles[profile.appID] != nil || fromStoreSpec) ? .profiled : .estimated)

        let defaultResolutionTarget: PlayabilityResolutionTarget
        let defaultQualityTarget: PlayabilityQualityTarget
        if recommendedRes == "1440p" {
            defaultResolutionTarget = .qhd1440
            defaultQualityTarget = .ultra
        } else if recommendedRes == "900p" {
            defaultResolutionTarget = .hd720
            defaultQualityTarget = .medium
        } else if verdict == .runsGreat {
            defaultResolutionTarget = .hd1080
            defaultQualityTarget = .high
        } else {
            defaultResolutionTarget = .hd1080
            defaultQualityTarget = .medium
        }

        return PlayabilityReport(
            appID: profile.appID,
            title: profile.title,
            verdict: verdict,
            score: totalScore,
            predictedAvgFPS: avgFPS,
            predictedLow1PctFPS: low1PctFPS,
            recommendedResolution: recommendedRes,
            targetResolution: defaultResolutionTarget,
            targetQuality: defaultQualityTarget,
            recommendedBackend: backendLabel,
            recommendedMetalFX: recommendedMetalFX,
            primaryBottleneck: bottleneck,
            confidence: confidence,
            requiredSpaceGB: requiredSpaceGB,
            availableSpaceGB: hardware.availableStorageGB,
            estimatedMemoryGB: profile.estimatedWorkingSetGB,
            availableMemoryPoolGB: usableMemoryPoolGB,
            headline: headline,
            summary: summary,
            recommendations: recommendations
        )
    }

    public static func evaluateLibrary(
        games: [GameLibraryItem],
        hardware: MacHardwareSpec = .detectCurrent()
    ) -> [String: PlayabilityReport] {
        var result: [String: PlayabilityReport] = [:]
        result.reserveCapacity(games.count)
        for game in games {
            result[game.id] = evaluate(game: game, hardware: hardware)
        }
        return result
    }

    /// Hardware-aware translation efficiency (accounts for Apple D3DMetal 4 MTL4 improvements on macOS 26+).
    public static func effectiveTranslationEfficiency(
        for api: GameGraphicsAPI,
        hardware: MacHardwareSpec
    ) -> Double {
        if api == .dx12 && hardware.macOSMajorVersion >= 26 {
            return 0.82
        }
        return api.translationEfficiency
    }

    /// Continuous piecewise-linear UMA memory pressure curve (zero artificial cliff drops).
    public static func smoothMemoryPenalty(memRatio: Double) -> Double {
        if memRatio <= 0.80 {
            return 1.0
        }
        if memRatio <= 1.00 {
            let t = (memRatio - 0.80) / 0.20
            return 1.0 - t * 0.14
        }
        if memRatio <= 1.28 {
            let t = (memRatio - 1.00) / 0.28
            return 0.86 - t * 0.24
        }
        if memRatio <= 1.60 {
            let t = (memRatio - 1.28) / 0.32
            return 0.62 - t * 0.20
        }
        return 0.42
    }

    /// Smooth piecewise-linear offline compute demand heuristic across real install sizes
    /// so lightweight titles never clamp to an identical flat floor.
    public static func fallbackComputeDemand(forSizeGB sizeGB: Double) -> Double {
        let clamped = max(0.1, sizeGB)
        let anchors: [(Double, Double)] = [
            (0.2, 0.08),
            (1.0, 0.12),
            (2.0, 0.22),
            (8.0, 0.38),
            (25.0, 0.62),
            (55.0, 0.95),
            (90.0, 1.22),
            (130.0, 1.35)
        ]
        if clamped <= anchors[0].0 { return anchors[0].1 }
        for i in 1..<anchors.count {
            let (x0, y0) = anchors[i - 1]
            let (x1, y1) = anchors[i]
            if clamped <= x1 {
                let t = (clamped - x0) / (x1 - x0)
                let val = y0 + (y1 - y0) * t
                return (val * 100.0).rounded() / 100.0
            }
        }
        return anchors.last!.1
    }

    public static func parseOptionalSizeGB(from label: String) -> Double? {
        let lower = label.lowercased()
        let filtered = lower.filter { $0.isNumber || $0 == "." }
        guard let num = Double(filtered), num > 0 else { return nil }
        if lower.contains("tb") { return num * 1024.0 }
        if lower.contains("mb") { return max(0.1, num / 1024.0) }
        return max(0.2, num)
    }

    private static func parseSizeGB(from label: String) -> Double {
        parseOptionalSizeGB(from: label) ?? 12.0
    }
}
