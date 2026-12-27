import SwiftUI

// MARK: - Locked Choreographed Splash Screen Animation (02 Crank Unfold: Steam Piston -> Counter-Rotating Titanium M Wings)

/// Pure timing math for the locked SteaMetal 02 Crank Unfold splash choreography.
/// Phase 1 (0.00...0.34): Obsidian disc settles + pure white Steam crank arrives with a subtle -12 deg torque pulse.
/// Phase 2 (0.34...0.84): Left & right machined titanium M wings sweep open radially in counter-rotating arcs
///                        anchored directly on the lower (58.2, 76.8) and upper (75.2, 49.2) Steam piston hubs,
///                        carving the 6.8pt destinationOut halo moat around the crank.
/// Phase 3 (0.48...1.00): Perimeter ring completes from 12 o'clock + crisp "SteaMetal" wordmark resolves beneath.
public struct SplashChoreographyFrame: Sendable, Equatable {
    public let discOpacity: Double
    public let discScale: CGFloat
    public let crankOpacity: Double
    public let crankScale: CGFloat
    public let crankOffsetY: CGFloat
    public let crankRotationDegrees: Double
    public let unfoldProgress: Double
    public let leftSweepDegrees: Double
    public let rightSweepDegrees: Double
    public let ringTrim: CGFloat
    public let wordmarkOpacity: Double
    public let wordmarkOffsetY: CGFloat

    public static func evaluate(progress raw: Double) -> SplashChoreographyFrame {
        let p = max(0.0, min(1.0, raw))

        // Phase 1: Obsidian disc + pure white Steam piston crank settle with subtle torque
        let discT = easeOutQuint(segment(p, start: 0.00, end: 0.22))
        let crankT = easeOutQuint(segment(p, start: 0.06, end: 0.34))

        // Phase 2: Counter-rotating machined titanium M wings sweep open from both piston pivot hubs
        let unfoldT = easeInOutQuad(segment(p, start: 0.34, end: 0.84))

        // Phase 3: Quiet perimeter hairline ring + wordmark settle
        let ringT = easeOutQuint(segment(p, start: 0.48, end: 0.90))
        let textT = easeOutQuint(segment(p, start: 0.68, end: 0.96))

        return SplashChoreographyFrame(
            discOpacity: discT,
            discScale: CGFloat(0.92 + 0.08 * discT),
            crankOpacity: crankT,
            crankScale: CGFloat(0.88 + 0.12 * crankT),
            crankOffsetY: CGFloat(4.0 * (1.0 - crankT)),
            crankRotationDegrees: -12.0 * (1.0 - crankT),
            unfoldProgress: unfoldT,
            leftSweepDegrees: 184.0 * unfoldT,
            rightSweepDegrees: 214.0 * unfoldT,
            ringTrim: CGFloat(ringT),
            wordmarkOpacity: textT,
            wordmarkOffsetY: CGFloat(8.0 * (1.0 - textT))
        )
    }

    @inline(__always)
    private static func segment(_ p: Double, start: Double, end: Double) -> Double {
        guard end > start else { return p >= end ? 1.0 : 0.0 }
        return max(0.0, min(1.0, (p - start) / (end - start)))
    }

    @inline(__always)
    private static func easeInOutQuad(_ x: Double) -> Double {
        x < 0.5 ? 2.0 * x * x : 1.0 - pow(-2.0 * x + 2.0, 2.0) / 2.0
    }

    @inline(__always)
    private static func easeOutQuint(_ x: Double) -> Double {
        1.0 - pow(1.0 - x, 5.0)
    }
}

/// Pure flat 2D Splash Screen View presenting the Steam crank first, then unfolding the machined titanium M from both piston hubs.
public struct SplashScreenView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let durationSeconds: Double
    public let fixedProgress: Double?
    public let onComplete: (() -> Void)?

    @State private var startDate = Date()
    @State private var hasFiredCompletion = false

    public init(
        durationSeconds: Double = 2.25,
        fixedProgress: Double? = nil,
        onComplete: (() -> Void)? = nil
    ) {
        self.durationSeconds = durationSeconds
        self.fixedProgress = fixedProgress
        self.onComplete = onComplete
    }

    public var body: some View {
        Group {
            if let fixedProgress {
                splashContent(progress: fixedProgress)
            } else if isSnapshot {
                splashContent(progress: 1.0)
            } else {
                TimelineView(.animation) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                    let progress = min(1.0, elapsed / max(0.4, durationSeconds))
                    splashContent(progress: progress)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.canvasBackground.ignoresSafeArea())
        .onAppear {
            guard fixedProgress == nil, !isSnapshot, !hasFiredCompletion else { return }
            hasFiredCompletion = true
            Task { @MainActor in
                let holdMs = Int((durationSeconds + 0.35) * 1000.0)
                try? await Task.sleep(for: .milliseconds(holdMs))
                onComplete?()
            }
        }
    }

    private func splashContent(progress: Double) -> some View {
        let frame = SplashChoreographyFrame.evaluate(progress: progress)

        return VStack(spacing: 22) {
            ChoreographedBrandEmblemCanvas(frame: frame, size: 112)
                .frame(width: 112, height: 112)

            Text("SteaMetal")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.66)
                .foregroundStyle(theme.primaryInk)
                .opacity(frame.wordmarkOpacity)
                .offset(y: frame.wordmarkOffsetY)
        }
    }
}

/// Zero-allocation Canvas renderer using cached `BrandIconGeometry` paths for 120 Hz splash playback.
public struct ChoreographedBrandEmblemCanvas: View {
    public let frame: SplashChoreographyFrame
    public let size: CGFloat

    public init(frame: SplashChoreographyFrame, size: CGFloat = 112) {
        self.frame = frame
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            let unit = side / 120.0
            let dx = (canvasSize.width - side) * 0.5
            let dy = (canvasSize.height - side) * 0.5

            context.translateBy(x: dx, y: dy)
            context.scaleBy(x: unit, y: unit)

            let discRect = CGRect(x: 60 - 58.2, y: 60 - 58.2, width: 116.4, height: 116.4)
            let discPath = Path(ellipseIn: discRect)

            // 1. Subtle Two-Tone Obsidian Disc
            context.drawLayer { discCtx in
                discCtx.opacity = frame.discOpacity
                discCtx.translateBy(x: 60, y: 60)
                discCtx.scaleBy(x: frame.discScale, y: frame.discScale)
                discCtx.translateBy(x: -60, y: -60)

                let discGradient = Gradient(colors: [
                    Color(hex: 0x1B1E26),
                    Color(hex: 0x0C0E13)
                ])
                discCtx.fill(
                    discPath,
                    with: .linearGradient(
                        discGradient,
                        startPoint: CGPoint(x: 16, y: 8),
                        endPoint: CGPoint(x: 104, y: 112)
                    )
                )
            }

            // 2. Clipped Emblem Geometry: Steam Crank First -> Counter-Rotating Titanium M Unfolding from Both Hubs
            let zoomScale: CGFloat = 1.07
            let ratio: CGFloat = 58.2 / 46.5
            let innerScale = zoomScale * ratio
            let ty = min(2.5, 43.5 - 30.8 * zoomScale) * ratio

            let mainColor = Color(hex: 0xCAD0DC)
            let crankColor = Color.white

            context.drawLayer { clipped in
                clipped.clip(to: discPath)
                clipped.translateBy(x: 60, y: 60 + ty)
                clipped.scaleBy(x: innerScale, y: innerScale)
                clipped.translateBy(x: -60, y: -60)

                // Phase 2: Machined titanium M wings sweeping open from lower (58.2, 76.8) and upper (75.2, 49.2) hubs
                if frame.unfoldProgress > 0.001 {
                    clipped.drawLayer { pillars in
                        if frame.leftSweepDegrees > 0.1 {
                            var leftCtx = pillars
                            leftCtx.clip(
                                to: Self.rotaryWedgePath(
                                    center: CGPoint(x: 58.2, y: 76.8),
                                    radius: 120,
                                    startDegrees: -78.0,
                                    sweepDegrees: frame.leftSweepDegrees,
                                    counterClockwise: true
                                )
                            )
                            leftCtx.fill(BrandIconGeometry.cachedLeftPillar, with: .color(mainColor))
                        }

                        if frame.rightSweepDegrees > 0.1 {
                            var rightCtx = pillars
                            rightCtx.clip(
                                to: Self.rotaryWedgePath(
                                    center: CGPoint(x: 75.2, y: 49.2),
                                    radius: 120,
                                    startDegrees: -124.0,
                                    sweepDegrees: frame.rightSweepDegrees,
                                    counterClockwise: false
                                )
                            )
                            rightCtx.fill(BrandIconGeometry.cachedRightPillar, with: .color(mainColor))
                        }

                        // Carve exact 6.8pt obsidian moat aligned to the active Steam crank transform
                        var moatCtx = pillars
                        moatCtx.blendMode = .destinationOut
                        moatCtx.translateBy(x: 65, y: 62 + frame.crankOffsetY)
                        moatCtx.rotate(by: .degrees(frame.crankRotationDegrees))
                        moatCtx.scaleBy(x: frame.crankScale, y: frame.crankScale)
                        moatCtx.translateBy(x: -65, y: -62)
                        moatCtx.fill(BrandIconGeometry.cachedCrankSilhouette, with: .color(.black))
                        moatCtx.stroke(
                            BrandIconGeometry.cachedCrankSilhouette,
                            with: .color(.black),
                            style: StrokeStyle(lineWidth: 6.8, lineCap: .round, lineJoin: .round)
                        )
                    }
                }

                // Phase 1: Pure white floating Steam piston crank arriving first with subtle torque pulse
                if frame.crankOpacity > 0.001 {
                    clipped.drawLayer { crank in
                        crank.opacity = frame.crankOpacity
                        crank.translateBy(x: 65, y: 62 + frame.crankOffsetY)
                        crank.rotate(by: .degrees(frame.crankRotationDegrees))
                        crank.scaleBy(x: frame.crankScale, y: frame.crankScale)
                        crank.translateBy(x: -65, y: -62)

                        crank.fill(BrandIconGeometry.cachedCrankSilhouette, with: .color(crankColor))
                        crank.blendMode = .destinationOut
                        crank.fill(BrandIconGeometry.cachedLowerJointHole, with: .color(.black))
                        crank.fill(BrandIconGeometry.cachedUpperJointCutout, with: .color(.black))
                        crank.blendMode = .normal
                        crank.fill(BrandIconGeometry.cachedUpperJointCenterDot, with: .color(crankColor))
                    }
                }
            }

            // 3. Quiet perimeter hairline ring completing clockwise from 12 o'clock
            if frame.ringTrim > 0.001 {
                var ringArc = Path()
                ringArc.addArc(
                    center: CGPoint(x: 60, y: 60),
                    radius: 58.2,
                    startAngle: .degrees(-90.0),
                    endAngle: .degrees(-90.0 + 360.0 * Double(frame.ringTrim)),
                    clockwise: false
                )
                context.stroke(
                    ringArc,
                    with: .color(Color.white.opacity(0.20)),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                )
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private static func rotaryWedgePath(
        center: CGPoint,
        radius: CGFloat,
        startDegrees: Double,
        sweepDegrees: Double,
        counterClockwise: Bool
    ) -> Path {
        let clampedSweep = min(359.5, max(0.0, sweepDegrees))
        let endDegrees = counterClockwise ? (startDegrees - clampedSweep) : (startDegrees + clampedSweep)
        var path = Path()
        path.move(to: center)
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(startDegrees),
            endAngle: .degrees(endDegrees),
            clockwise: counterClockwise
        )
        path.closeSubpath()
        return path
    }
}
