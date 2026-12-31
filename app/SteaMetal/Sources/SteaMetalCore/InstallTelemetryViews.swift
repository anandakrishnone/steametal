import SwiftUI

// MARK: - Occluded-Stage Animation Suspension Environment (0% Hidden GPU/CPU)

private struct SteaMetalAnimationsSuspendedKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    var steametalAnimationsSuspended: Bool {
        get { self[SteaMetalAnimationsSuspendedKey.self] }
        set { self[SteaMetalAnimationsSuspendedKey.self] = newValue }
    }
}

// MARK: - Shared Active Install Telemetry Model & Locked Frosted Signal Bars UI

public struct ActiveInstallSnapshot: Sendable, Equatable {
    public let game: GameLibraryItem
    public let progress: Double
    public let isPaused: Bool
    public let isCompleted: Bool
    public let speedMBs: Int

    public init(
        game: GameLibraryItem,
        progress: Double,
        isPaused: Bool = false,
        isCompleted: Bool = false,
        speedMBs: Int = 118
    ) {
        self.game = game
        self.progress = max(0.0, min(1.0, progress))
        self.isPaused = isPaused
        self.isCompleted = isCompleted
        self.speedMBs = max(0, speedMBs)
    }

    public var roundedPercent: Int {
        Int((progress * 100.0).rounded())
    }

    public var totalGB: Double {
        Self.parseTotalGB(from: game.sizeLabel) ?? 48.0
    }

    public var downloadedGB: Double {
        totalGB * progress
    }

    public var downloadedOfTotalLabel: String {
        String(format: "%.1f of %.1f GB", downloadedGB, totalGB)
    }

    public var etaLabel: String {
        guard !isCompleted else { return "Installed" }
        guard !isPaused else { return "Paused" }
        let remainGB = max(0.05, totalGB - downloadedGB)
        let effectiveSpeed = max(12, speedMBs)
        let remainSeconds = max(5, Int(((remainGB * 1024.0) / Double(effectiveSpeed)).rounded()))
        if remainSeconds >= 60 {
            let mins = Int(ceil(Double(remainSeconds) / 60.0))
            return "\(mins)m left"
        }
        return "\(remainSeconds)s left"
    }

    public var speedLabel: String {
        "\(max(1, speedMBs)) MB/s"
    }

    public static func parseTotalGB(from sizeLabel: String) -> Double? {
        let trimmed = sizeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let upper = trimmed.uppercased()
        let numberPart = upper
            .replacingOccurrences(of: "GB", with: "")
            .replacingOccurrences(of: "MB", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(numberPart), value > 0 else { return nil }
        if upper.contains("MB") {
            return max(0.1, value / 1024.0)
        }
        return value
    }
}

// MARK: - Locked Frosted Signal Bars Canvas (Download Columns + Upload Thread)

/// Native SwiftUI Canvas implementation of the locked `01 Frosted Signal Bars` visualizer:
/// - Translucent frosted vertical download columns with crisp specular top caps
/// - Smooth quadratic Bezier live upload thread fading gently at both horizontal ends
/// - Strict zero-CPU idle gating: halts 60fps animation when paused, completed, or in snapshot mode
public struct FrostedSignalBarsView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalAnimationsSuspended) private var isSuspended

    public let barCount: Int
    public let barMaxWidth: CGFloat
    public let isAnimating: Bool
    public let energy: Double

    public init(
        barCount: Int = 26,
        barMaxWidth: CGFloat = 4.0,
        isAnimating: Bool = true,
        energy: Double = 1.0
    ) {
        self.barCount = max(8, barCount)
        self.barMaxWidth = barMaxWidth
        self.isAnimating = isAnimating
        self.energy = max(0.0, min(1.0, energy))
    }

    public var body: some View {
        let activeMotion = isAnimating && !isSnapshot && !isSuspended && energy > 0.004
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !activeMotion)) { timeline in
            let phaseTime: Double = activeMotion
                ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600.0)
                : (barCount <= 16 ? 4.2 : 12.4)
            FrostedSignalBarsCanvas(
                barCount: barCount,
                barMaxWidth: barMaxWidth,
                phaseTime: phaseTime,
                energy: energy
            )
        }
        .accessibilityHidden(true)
    }
}

private struct FrostedSignalBarsCanvas: View, Animatable {
    let barCount: Int
    let barMaxWidth: CGFloat
    let phaseTime: Double
    var energy: Double

    nonisolated var animatableData: Double {
        get { energy }
        set { energy = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let easeE = energy * energy * (3.0 - 2.0 * energy)
            guard size.width > 8, size.height > 4, easeE > 0.004 else { return }

            let w = size.width
            let h = size.height
            let padBottom: CGFloat = 1.0
            let maxH = h - 3.0
            let count = max(8, barCount)
            let step = w / CGFloat(count)
            let isCompact = count <= 16
            let barW = max(2.0, min(barMaxWidth, step * (isCompact ? 0.50 : 0.48)))
            let t = phaseTime * 2.8

            var uploadPoints: [CGPoint] = []
            uploadPoints.reserveCapacity(count)

            for i in 0..<count {
                let u = Double(i) / Double(max(1, count - 1))
                let fade: Double = isCompact
                    ? (min(1.0, (u + 0.08) / 0.16) * min(1.0, (1.0 - u + 0.08) / 0.16))
                    : (min(1.0, u / 0.14) * min(1.0, (1.0 - u) / 0.12))
                let idx = Double(i) * (isCompact ? 1.35 : 1.0) + t
                let macro = (isCompact ? 0.58 : 0.54) + 0.24 * sin(idx * 0.48) + 0.14 * cos(idx * 0.96 + 0.8)
                let burst = max(0.0, sin(idx * 0.71 - 0.5)) * 0.16
                let micro = 0.08 * sin(idx * 1.93 + 0.4) + 0.05 * cos(idx * 2.87)
                let dlFloor = isCompact ? 0.30 : 0.16
                let dl = max(dlFloor, min(0.95, macro + burst * 0.5 + micro))

                let ul = max(
                    0.18,
                    min(
                        0.84,
                        0.46 + 0.24 * sin(idx * 0.54 + 1.8) + 0.14 * cos(idx * 1.18 + 0.5) + 0.06 * sin(idx * 2.2)
                    )
                )

                let bh = max(isCompact ? 4.0 : 2.0, CGFloat(dl * easeE) * maxH)
                let x = CGFloat(i) * step + (step - barW) * 0.5
                let y = h - padBottom - bh

                let bodyBase = isCompact ? 0.22 : 0.14
                let bodyOpacity = (bodyBase + dl * 0.28) * fade * easeE
                let bodyRect = CGRect(x: x, y: y, width: barW, height: bh)
                context.fill(
                    Path(roundedRect: bodyRect, cornerRadius: 1.6),
                    with: .color(Color.white.opacity(bodyOpacity))
                )

                let capOpacity = ((isCompact ? 0.52 : 0.40) + dl * 0.44) * fade * easeE
                let capRect = CGRect(x: x, y: y, width: barW, height: min(2.0, bh))
                context.fill(
                    Path(roundedRect: capRect, cornerRadius: 1.1),
                    with: .color(Color.white.opacity(capOpacity))
                )

                let ux = (CGFloat(i) + 0.5) * step
                let uy = h - padBottom - max(1.5, CGFloat(ul * easeE) * maxH)
                uploadPoints.append(CGPoint(x: ux, y: uy))
            }

            guard uploadPoints.count >= 2 else { return }
            var spline = Path()
            spline.move(to: uploadPoints[0])
            for i in 1..<uploadPoints.count {
                let prev = uploadPoints[i - 1]
                let curr = uploadPoints[i]
                let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
                spline.addQuadCurve(to: mid, control: prev)
            }
            if let last = uploadPoints.last {
                spline.addLine(to: last)
            }

            let lineGradient = Gradient(stops: [
                .init(color: Color.white.opacity(0.0), location: 0.0),
                .init(color: Color.white.opacity(0.86 * easeE), location: 0.14),
                .init(color: Color.white.opacity(0.95 * easeE), location: 0.88),
                .init(color: Color.white.opacity(0.0), location: 1.0)
            ])
            context.stroke(
                spline,
                with: .linearGradient(
                    lineGradient,
                    startPoint: CGPoint(x: 0, y: h * 0.5),
                    endPoint: CGPoint(x: w, y: h * 0.5)
                ),
                style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

// MARK: - Progressive Clarity Reveal Frost Veil (Left-to-Right Feathered Unblur)

public struct ProgressiveClarityFrostOverlay: View {
    public let game: GameLibraryItem
    public let progress: Double
    public let isPaused: Bool
    public let blurRadius: CGFloat

    public init(
        game: GameLibraryItem,
        progress: Double,
        isPaused: Bool = false,
        blurRadius: CGFloat = 7.0
    ) {
        self.game = game
        self.progress = max(0.0, min(1.0, progress))
        self.isPaused = isPaused
        self.blurRadius = blurRadius
    }

    public var body: some View {
        let start = max(0.0, progress - 0.20)
        let end = min(1.0, progress + 0.20)

        GameCoverArtView(game: game)
            .blur(radius: isPaused ? blurRadius + 1.5 : blurRadius, opaque: true)
            .saturation(isPaused ? 0.36 : 0.52)
            .colorMultiply(Color(white: isPaused ? 0.42 : 0.56))
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: start),
                        .init(color: .black, location: end)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .allowsHitTesting(false)
    }
}

// MARK: - Flush Specular Progress Track

public struct InstallSpecularTrackView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalAnimationsSuspended) private var isSuspended

    public let progress: Double
    public let isPaused: Bool
    public let height: CGFloat

    public init(progress: Double, isPaused: Bool = false, height: CGFloat = 2.5) {
        self.progress = max(0.0, min(1.0, progress))
        self.isPaused = isPaused
        self.height = height
    }

    public var body: some View {
        let activeSweep = !isPaused && !isSnapshot && !isSuspended && progress > 0.01 && progress < 0.999

        GeometryReader { geo in
            let fillW = max(0, geo.size.width * CGFloat(progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.20))

                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(isPaused ? 0.42 : 0.78))

                    if activeSweep {
                        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                            let cycle = (timeline.date.timeIntervalSinceReferenceDate / 2.2)
                                .truncatingRemainder(dividingBy: 1.0)
                            let sweepW = max(24, fillW * 0.38)
                            let travel = fillW + sweepW * 1.4
                            let x = -sweepW * 0.7 + CGFloat(cycle) * travel

                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .white, location: 0.5),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: sweepW)
                            .offset(x: x)
                        }
                    }
                }
                .frame(width: fillW)
                .clipShape(Capsule())
                .animation(isSnapshot ? nil : .easeOut(duration: 0.22), value: progress)
            }
        }
        .frame(height: height)
        .allowsHitTesting(false)
    }
}

// MARK: - Desktop Hero Card Locked 01 Frosted Signal Bars Overlay

public struct DesktopHeroInstallOverlayView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let snapshot: ActiveInstallSnapshot
    public let cardScale: CGFloat

    public init(snapshot: ActiveInstallSnapshot, cardScale: CGFloat = 1.0) {
        self.snapshot = snapshot
        self.cardScale = max(0.78, min(1.25, cardScale))
    }

    public var body: some View {
        let s = cardScale

        ZStack(alignment: .bottom) {
            ProgressiveClarityFrostOverlay(
                game: snapshot.game,
                progress: snapshot.progress,
                isPaused: snapshot.isPaused,
                blurRadius: 7.0 * s
            )

            // Deep bottom readability scrim for crisp telemetry on any game artwork
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.0), location: 0.0),
                    .init(color: Color.black.opacity(0.08), location: 0.42),
                    .init(color: Color.black.opacity(0.72), location: 0.78),
                    .init(color: Color.black.opacity(0.92), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(spacing: (10.0 * s).rounded()) {
                HStack(alignment: .bottom, spacing: (16.0 * s).rounded()) {
                    // Bottom-Left: Big % over muted GB downloaded
                    VStack(alignment: .leading, spacing: (3.0 * s).rounded()) {
                        Text("\(snapshot.roundedPercent)%")
                            .font(.system(size: (38.0 * s).rounded(), weight: .semibold, design: .rounded))
                            .tracking(-1.1 * s)
                            .monospacedDigit()
                            .foregroundStyle(Color.white)
                            .lineLimit(1)

                        Text(snapshot.downloadedOfTotalLabel)
                            .font(.system(size: (12.5 * s).rounded(), weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.68))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    // Center Valley: Balanced 26-column Frosted Signal Bars + Upload Thread
                    FrostedSignalBarsView(
                        barCount: 26,
                        barMaxWidth: 4.0 * s,
                        isAnimating: !snapshot.isPaused && !snapshot.isCompleted,
                        energy: (snapshot.isPaused || snapshot.isCompleted) ? 0.0 : 1.0
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: (36.0 * s).rounded())
                    .padding(.horizontal, (8.0 * s).rounded())
                    .animation(isSnapshot ? nil : .easeOut(duration: 0.28), value: snapshot.isPaused)

                    // Bottom-Right (Locked Swapped Hierarchy): Big ETA on TOP over muted MB/s on BOTTOM
                    VStack(alignment: .trailing, spacing: (3.0 * s).rounded()) {
                        if snapshot.isPaused {
                            Text("Paused")
                                .font(.system(size: (15.0 * s).rounded(), weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.76))
                                .lineLimit(1)
                                .transition(.opacity)
                        } else {
                            Text(snapshot.etaLabel)
                                .font(.system(size: (20.0 * s).rounded(), weight: .medium, design: .rounded))
                                .tracking(-0.4 * s)
                                .monospacedDigit()
                                .foregroundStyle(Color.white)
                                .lineLimit(1)

                            Text(snapshot.speedLabel)
                                .font(.system(size: (12.5 * s).rounded(), weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.68))
                                .lineLimit(1)
                        }
                    }
                    .frame(minWidth: (78.0 * s).rounded(), alignment: .trailing)
                    .animation(isSnapshot ? nil : .easeInOut(duration: 0.18), value: snapshot.isPaused)
                }
                .padding(.horizontal, (22.0 * s).rounded())

                InstallSpecularTrackView(
                    progress: snapshot.progress,
                    isPaused: snapshot.isPaused,
                    height: 2.5
                )
                .padding(.horizontal, (22.0 * s).rounded())
            }
            .padding(.bottom, (12.0 * s).rounded())
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Locked Art-Bleed Download Strip (Shared Across Desktop Bell Drawer & Console [M]enu)

public struct ArtBleedDownloadStripView: View {
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let snapshot: ActiveInstallSnapshot
    public let onTogglePause: () -> Void
    public let onCancel: () -> Void
    public let onPlay: () -> Void

    public init(
        snapshot: ActiveInstallSnapshot,
        onTogglePause: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        onPlay: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.onTogglePause = onTogglePause
        self.onCancel = onCancel
        self.onPlay = onPlay
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

        ZStack(alignment: .bottom) {
            GameCoverArtView(game: snapshot.game)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !snapshot.isCompleted {
                ProgressiveClarityFrostOverlay(
                    game: snapshot.game,
                    progress: snapshot.progress,
                    isPaused: snapshot.isPaused,
                    blurRadius: 4.5
                )
                .transition(.opacity)
            }

            // Directional dark scrim balancing left copy, center mini bars, and right monochrome pills
            LinearGradient(
                stops: snapshot.isCompleted
                    ? [
                        .init(color: Color(hex: 0x06080C, opacity: 0.82), location: 0.0),
                        .init(color: Color(hex: 0x06080C, opacity: 0.56), location: 0.36),
                        .init(color: Color(hex: 0x06080C, opacity: 0.28), location: 0.62),
                        .init(color: Color(hex: 0x06080C, opacity: 0.72), location: 1.0)
                    ]
                    : [
                        .init(color: Color(hex: 0x06080C, opacity: 0.86), location: 0.0),
                        .init(color: Color(hex: 0x06080C, opacity: 0.66), location: 0.50),
                        .init(color: Color(hex: 0x06080C, opacity: 0.84), location: 1.0)
                    ],
                startPoint: .leading,
                endPoint: .trailing
            )

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.game.title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .tracking(-0.18)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)

                    if snapshot.isCompleted {
                        Text("Installed")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .lineLimit(1)
                    } else {
                        HStack(spacing: 7) {
                            Text("\(snapshot.roundedPercent)%")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Color.white)
                            Text(snapshot.isPaused ? "Paused" : snapshot.etaLabel)
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.74))
                        }
                        .lineLimit(1)
                    }
                }
                .frame(minWidth: 112, alignment: .leading)

                FrostedSignalBarsView(
                    barCount: 12,
                    barMaxWidth: 2.8,
                    isAnimating: !snapshot.isPaused && !snapshot.isCompleted,
                    energy: (snapshot.isPaused || snapshot.isCompleted) ? 0.0 : 1.0
                )
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .padding(.horizontal, 4)
                .animation(isSnapshot ? nil : .easeOut(duration: 0.26), value: snapshot.isPaused)
                .animation(isSnapshot ? nil : .easeOut(duration: 0.28), value: snapshot.isCompleted)

                if snapshot.isCompleted {
                    Button(action: onPlay) {
                        Text("Play")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x080B10))
                            .padding(.horizontal, 14)
                            .frame(height: 28)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
                    .transition(.opacity)
                } else {
                    HStack(spacing: 7) {
                        Button(action: onCancel) {
                            Text("Cancel")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(Capsule().fill(Color.white.opacity(0.16)))
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
                        .accessibilityLabel("Cancel install")

                        Button(action: onTogglePause) {
                            ZStack {
                                if snapshot.isPaused {
                                    StripPlayTriangleGlyph()
                                        .fill(Color.white)
                                        .frame(width: 9, height: 9)
                                } else {
                                    StripPauseBarsGlyph()
                                        .fill(Color.white)
                                        .frame(width: 9, height: 9)
                                }
                            }
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.16)))
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.94))
                        .accessibilityLabel(snapshot.isPaused ? "Resume install" : "Pause install")
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 13)
            .padding(.bottom, snapshot.isCompleted ? 0 : 4)
            .frame(maxHeight: .infinity)

            if !snapshot.isCompleted {
                InstallSpecularTrackView(
                    progress: snapshot.progress,
                    isPaused: snapshot.isPaused,
                    height: 2.0
                )
                .padding(.horizontal, 13)
                .padding(.bottom, 7)
                .transition(.opacity)
            }
        }
        .frame(height: 78)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
        .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: snapshot.isCompleted)
        .animation(isSnapshot ? nil : .easeInOut(duration: 0.18), value: snapshot.isPaused)
    }
}

// MARK: - Matte Obsidian / Ceramic Completion Banner (Zero Stray Navy, Zero Conflicting Prompts)

public struct InstallCompletionBannerView: View {
    @Environment(\.steametalTheme) private var theme

    public let game: GameLibraryItem
    public let forceDark: Bool
    public let onPlay: () -> Void
    public let onDismiss: () -> Void

    public init(
        game: GameLibraryItem,
        forceDark: Bool = false,
        onPlay: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.game = game
        self.forceDark = forceDark
        self.onPlay = onPlay
        self.onDismiss = onDismiss
    }

    public var body: some View {
        let dark = forceDark || theme.isDark
        let bg = dark ? Color(hex: 0x111319) : Color.white
        let border = dark ? Color.white.opacity(0.10) : Color.black.opacity(0.10)
        let ink = dark ? Color(hex: 0xF5F7FB) : Color(hex: 0x0B0D11)
        let muted = dark ? Color(hex: 0xF5F7FB).opacity(0.62) : Color(hex: 0x0B0D11).opacity(0.56)
        let ctaBg = dark ? Color(hex: 0xF5F7FB) : Color(hex: 0x0B0D11)
        let ctaInk = dark ? Color(hex: 0x080B10) : Color.white
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        HStack(spacing: 10) {
            GameCoverArtView(game: game)
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(game.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink)
                    .lineLimit(1)

                Text("Installed")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onPlay) {
                Text("Play")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ctaInk)
                    .padding(.horizontal, 13)
                    .frame(height: 28)
                    .background(Capsule().fill(ctaBg))
            }
            .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.96))

            Button(action: onDismiss) {
                BannerBareCloseCross()
                    .stroke(muted, style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
                    .frame(width: 11, height: 11)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss completion notice")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 292)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(border, lineWidth: 1))
        .shadow(color: Color.black.opacity(dark ? 0.56 : 0.14), radius: 22, x: 0, y: 12)
    }
}

// MARK: - Compact Vector Glyphs

public struct StripPauseBarsGlyph: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 14.0
        let sy = rect.height / 14.0
        var path = Path()
        path.addRoundedRect(in: CGRect(x: 2.6 * sx, y: 2.2 * sy, width: 3.1 * sx, height: 9.6 * sy), cornerSize: CGSize(width: 1.1 * sx, height: 1.1 * sy))
        path.addRoundedRect(in: CGRect(x: 8.3 * sx, y: 2.2 * sy, width: 3.1 * sx, height: 9.6 * sy), cornerSize: CGSize(width: 1.1 * sx, height: 1.1 * sy))
        return path
    }
}

public struct StripPlayTriangleGlyph: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 14.0
        let sy = rect.height / 14.0
        var path = Path()
        path.move(to: CGPoint(x: 3.6 * sx, y: 2.1 * sy))
        path.addLine(to: CGPoint(x: 11.8 * sx, y: 7.0 * sy))
        path.addLine(to: CGPoint(x: 3.6 * sx, y: 11.9 * sy))
        path.closeSubpath()
        return path
    }
}

private struct BannerBareCloseCross: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 14.0
        let sy = rect.height / 14.0
        var path = Path()
        path.move(to: CGPoint(x: 2.5 * sx, y: 2.5 * sy))
        path.addLine(to: CGPoint(x: 11.5 * sx, y: 11.5 * sy))
        path.move(to: CGPoint(x: 11.5 * sx, y: 2.5 * sy))
        path.addLine(to: CGPoint(x: 2.5 * sx, y: 11.5 * sy))
        return path
    }
}
