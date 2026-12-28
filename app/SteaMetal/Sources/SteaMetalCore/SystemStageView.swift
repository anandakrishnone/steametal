import SwiftUI

// MARK: - Locked Desktop System Tab (`03 Editorial About` Box-Free Mac Portrait + Hairline Rows)

public struct SystemStageView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    public let hardware: MacHardwareSpec
    public let deviceIdentity: MacDeviceIdentity
    public let updateChecker: AutoUpdateChecker
    public let updateStageOverride: ConsoleSystemUpdateStage?
    public let appearance: SteaMetalAppearance
    public let isGpuGuardEnabled: Bool
    public let graphicsEngine: ConsoleGraphicsEngine
    public let shaderCacheLabel: String
    public let signedInAccountName: String?
    public let onResyncLibrary: () -> Void
    public let onSignOutOrSignIn: () -> Void
    public let onCheckUpdatesNow: () -> Void
    public let onToggleAutoUpdate: () -> Void
    public let onToggleGpuGuard: () -> Void
    public let onCycleGraphicsEngine: () -> Void
    public let onClearShaderCache: () -> Void
    public let onToggleAppearance: () -> Void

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
        onResyncLibrary: @escaping () -> Void = {},
        onSignOutOrSignIn: @escaping () -> Void = {},
        onCheckUpdatesNow: @escaping () -> Void = {},
        onToggleAutoUpdate: @escaping () -> Void = {},
        onToggleGpuGuard: @escaping () -> Void = {},
        onCycleGraphicsEngine: @escaping () -> Void = {},
        onClearShaderCache: @escaping () -> Void = {},
        onToggleAppearance: @escaping () -> Void = {}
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
        self.onResyncLibrary = onResyncLibrary
        self.onSignOutOrSignIn = onSignOutOrSignIn
        self.onCheckUpdatesNow = onCheckUpdatesNow
        self.onToggleAutoUpdate = onToggleAutoUpdate
        self.onToggleGpuGuard = onToggleGpuGuard
        self.onCycleGraphicsEngine = onCycleGraphicsEngine
        self.onClearShaderCache = onClearShaderCache
        self.onToggleAppearance = onToggleAppearance
    }

    private var isDark: Bool { theme.isDark }
    private var ink: Color { theme.primaryInk }
    private var mutedInk: Color { theme.mutedInk }
    private var hairlineColor: Color {
        isDark ? Color.white.opacity(0.09) : Color(hex: 0x12151C, opacity: 0.09)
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

    public var body: some View {
        let portrait = MacHardwareArtwork.shared.portrait(forModelIdentifier: deviceIdentity.modelIdentifier)
        let storageFreeGB = Int(hardware.availableStorageGB.rounded())
        let updateStage = resolvedUpdateStage
        let s = viewport.scale
        let rowHeight = (44.0 * SteaMetalViewport.clamp(s, 0.90, 1.14)).rounded()

        let content = VStack(spacing: 0) {
            Spacer(minLength: 4)

            // Centered Apple About-This-Mac Vertical Stack (scales smoothly with viewport.editorialMaxWidth)
            VStack(spacing: 0) {
                Image(nsImage: portrait)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: (156.0 * SteaMetalViewport.clamp(s, 0.86, 1.24)).rounded())
                    .shadow(
                        color: Color.black.opacity(isDark ? 0.58 : 0.20),
                        radius: isDark ? 18 : 14,
                        x: 0,
                        y: isDark ? 10 : 7
                    )
                    .accessibilityLabel(deviceIdentity.displayName)

                Text(deviceIdentity.displayName)
                    .font(.system(size: 21 * SteaMetalViewport.clamp(s, 0.92, 1.16), weight: .semibold, design: .rounded))
                    .tracking(-0.52)
                    .foregroundStyle(ink)
                    .padding(.top, (12.0 * s).rounded())

                Text(deviceIdentity.macOSDisplayVersion)
                    .font(.system(size: 12.5 * SteaMetalViewport.clamp(s, 0.92, 1.10), weight: .medium))
                    .foregroundStyle(ink.opacity(0.72))
                    .padding(.top, 2)

                Text("\(hardware.gpuCores)-Core GPU · \(hardware.unifiedMemoryGB) GB Unified · \(storageFreeGB) GB Free")
                    .font(.system(size: 11 * SteaMetalViewport.clamp(s, 0.92, 1.10), weight: .regular).monospacedDigit())
                    .foregroundStyle(mutedInk)
                    .padding(.top, 4)

                Rectangle()
                    .fill(hairlineColor)
                    .frame(height: 1)
                    .padding(.top, (16.0 * s).rounded())
                    .padding(.bottom, 2)

                // 6 Clean Box-Free Hairline Rows (zero nested cards, zero iOS switch pills)
                VStack(spacing: 0) {
                    steamAccountRow(height: rowHeight)

                    rowDivider

                    updatesRow(stage: updateStage, height: rowHeight)

                    rowDivider

                    editorialActionRow(
                        title: "GPU Guard",
                        value: isGpuGuardEnabled ? "On" : "Off",
                        valueColor: isGpuGuardEnabled ? emeraldColor : mutedInk,
                        height: rowHeight,
                        action: onToggleGpuGuard
                    )

                    rowDivider

                    editorialActionRow(
                        title: "Graphics Engine",
                        value: graphicsEngine.rawValue,
                        valueColor: ink.opacity(0.74),
                        height: rowHeight,
                        action: onCycleGraphicsEngine
                    )

                    rowDivider

                    editorialActionRow(
                        title: "Shader Cache",
                        value: shaderCacheLabel,
                        valueColor: ink.opacity(0.74),
                        height: rowHeight,
                        action: onClearShaderCache
                    )

                    rowDivider

                    editorialActionRow(
                        title: "Appearance",
                        value: appearance == .dark ? "Obsidian Dark" : "Ceramic Light",
                        valueColor: ink.opacity(0.74),
                        height: rowHeight,
                        action: onToggleAppearance
                    )
                }
            }
            .frame(maxWidth: viewport.editorialMaxWidth)
            .frame(maxWidth: .infinity)

            Spacer(minLength: 16)
        }
        .padding(.bottom, 18)

        return Group {
            if isSnapshot {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                GeometryReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        content
                            .frame(maxWidth: .infinity, minHeight: max(0, proxy.size.height))
                    }
                }
            }
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(hairlineColor)
            .frame(height: 1)
    }

    private func steamAccountRow(height: CGFloat) -> some View {
        HStack(spacing: 14) {
            Text("Steam Account")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .tracking(-0.21)
                .foregroundStyle(ink)

            Spacer(minLength: 12)

            if let account = signedInAccountName, !account.isEmpty {
                HStack(spacing: 8) {
                    Text(account)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(mutedInk)
                        .lineLimit(1)

                    Text("·")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(mutedInk.opacity(0.55))

                    Button(action: onResyncLibrary) {
                        Text("Resync")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(blueColor)
                    }
                    .buttonStyle(.plain)

                    Text("·")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(mutedInk.opacity(0.55))

                    Button(action: onSignOutOrSignIn) {
                        Text("Sign Out")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ink.opacity(0.72))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button(action: onSignOutOrSignIn) {
                    Text("Sign In")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(blueColor)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: height)
        .padding(.horizontal, 4)
    }

    private func updatesRow(stage: ConsoleSystemUpdateStage, height: CGFloat) -> some View {
        let resolvedLabel: String = {
            switch updateChecker.status {
            case .downloading(_, let progress):
                let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
                return "Downloading \(pct)%"
            case .verifying:
                return "Verifying..."
            case .staged(let info, _):
                return "Restart for v\(info.version)"
            default:
                if case .installed(let ver) = stage {
                    return "Restart for v\(ver)"
                }
                return stage.valueLabel
            }
        }()

        let statusColor: Color = {
            switch stage.valueTone {
            case .ok: return emeraldColor
            case .blue: return blueColor
            case .plain: return ink.opacity(0.74)
            case .muted: return mutedInk
            }
        }()

        return HStack(spacing: 14) {
            Text("Updates")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .tracking(-0.21)
                .foregroundStyle(ink)

            Spacer(minLength: 12)

            Button(action: onCheckUpdatesNow) {
                Text(resolvedLabel)
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(statusColor)
            }
            .buttonStyle(.plain)
        }
        .frame(height: height)
        .padding(.horizontal, 4)
    }

    private func editorialActionRow(
        title: String,
        value: String,
        valueColor: Color,
        height: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .tracking(-0.21)
                    .foregroundStyle(ink)

                Spacer(minLength: 12)

                Text(value)
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(valueColor)
            }
            .frame(height: height)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
