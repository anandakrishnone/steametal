import SwiftUI

// MARK: - Locked Element 02: Dead-Center Primary CTA (03 Grid Locked) Hero Action Bar

public enum MinimalSymmetricHeroBarSpec {
    public static let wingWidth: CGFloat = 112.0
    public static let installingWingWidth: CGFloat = 168.0
    public static let primaryPillWidth: CGFloat = 188.0
    public static let primaryPillHeight: CGFloat = 44.0
    public static let wingSpacing: CGFloat = 12.0
    public static let rightWingInnerSpacing: CGFloat = 10.0
    public static let titleFontSize: CGFloat = 42.0
    public static let titleTracking: CGFloat = -1.76
    public static let titleMaxWidth: CGFloat = 840.0
    public static let titleHorizontalPadding: CGFloat = 44.0
    public static let titleMinimumScaleFactor: CGFloat = 0.62
}

/// Production-locked Home Element 02 (`03 Dead-Center Primary CTA`, Grid Locked):
/// - Centered game title (`42pt` semibold, smoothly scales down to `0.62` inside `840pt` max width so long titles never clip)
/// - Mathematically dead-center primary CTA pill (`[Play]` triangle when installed, `[Install]` download glyph when uninstalled)
/// - Equal-width `112pt` outer wings: left trailing-aligned `<`, center primary CTA, right leading-aligned `[Tune]` + `>`
/// - Pure flat 2D surface grammar with zero shadows and zero `(i)` info clutter
public struct MinimalSymmetricHeroBarView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    public let game: GameLibraryItem
    public let activeIndex: Int
    public let gameCount: Int
    public let installProgress: Double?
    public let isInstallPaused: Bool
    /// Retained solely for source compatibility with legacy callers; unused by the locked `03` layout.
    @Binding public var isInfoExpanded: Bool
    public let onStepPrevious: () -> Void
    public let onStepNext: () -> Void
    public var onPlay: (() -> Void)?
    public var onTune: (() -> Void)?
    public var onTogglePauseInstall: (() -> Void)?
    public var onCancelInstall: (() -> Void)?

    public init(
        game: GameLibraryItem,
        activeIndex: Int = 0,
        gameCount: Int = 12,
        installProgress: Double? = nil,
        isInstallPaused: Bool = false,
        isInfoExpanded: Binding<Bool> = .constant(false),
        onStepPrevious: @escaping () -> Void,
        onStepNext: @escaping () -> Void,
        onPlay: (() -> Void)? = nil,
        onTune: (() -> Void)? = nil,
        onTogglePauseInstall: (() -> Void)? = nil,
        onCancelInstall: (() -> Void)? = nil
    ) {
        self.game = game
        self.activeIndex = activeIndex
        self.gameCount = gameCount
        self.installProgress = installProgress
        self.isInstallPaused = isInstallPaused
        self._isInfoExpanded = isInfoExpanded
        self.onStepPrevious = onStepPrevious
        self.onStepNext = onStepNext
        self.onPlay = onPlay
        self.onTune = onTune
        self.onTogglePauseInstall = onTogglePauseInstall
        self.onCancelInstall = onCancelInstall
    }

    private var isActiveInstall: Bool {
        !game.installed && installProgress != nil
    }

    private var stepState: CarouselStepButtonState {
        CarouselLayoutEngine.stepButtonState(activeIndex: activeIndex, count: gameCount)
    }

    public var body: some View {
        let state = stepState
        let s = viewport.scale
        let baseWing = isActiveInstall ? MinimalSymmetricHeroBarSpec.installingWingWidth : MinimalSymmetricHeroBarSpec.wingWidth
        let wingWidth = (baseWing * s).rounded()
        let wingSpacing = (MinimalSymmetricHeroBarSpec.wingSpacing * s).rounded()
        let rightWingGap = (MinimalSymmetricHeroBarSpec.rightWingInnerSpacing * s).rounded()
        let titleMaxWidth = min(viewport.contentMaxWidth, (980.0 * s).rounded())
        let titleSlotHeight = (74.0 * s).rounded()
        let logoMaxWidth = min(titleMaxWidth, (480.0 * s).rounded())

        VStack(spacing: (16.0 * s).rounded()) {
            heroTitleOrLogo(
                scale: s,
                titleMaxWidth: titleMaxWidth,
                logoMaxWidth: logoMaxWidth,
                slotHeight: titleSlotHeight
            )

            // Grid-Locked Dead-Center Primary CTA (`x = 50%`, 0.0pt shift across Play/Install/Pause/Resume):
            // Left proportional wing (trailing): [<] + flat matte monochrome [Cancel] when installing
            // Center: fixed-width [ Play / Install / Pause / Resume ] primary pill
            // Right proportional wing (leading): [Tune] + [>] when 2+ games
            HStack(spacing: wingSpacing) {
                HStack(spacing: rightWingGap) {
                    if state.showStepButtons {
                        stepCircleButton(
                            pointsRight: false,
                            isDimmed: state.isPreviousDimmed,
                            scale: s,
                            accessibilityLabel: "Previous game",
                            action: onStepPrevious
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.72)))
                    }

                    if isActiveInstall {
                        cancelInstallPillButton(scale: s)
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }
                }
                .frame(width: wingWidth, alignment: .trailing)

                playPillButton(scale: s)

                HStack(spacing: rightWingGap) {
                    tuneIconButton(scale: s)

                    if state.showStepButtons {
                        stepCircleButton(
                            pointsRight: true,
                            isDimmed: state.isNextDimmed,
                            scale: s,
                            accessibilityLabel: "Next game",
                            action: onStepNext
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.72)))
                    }
                }
                .frame(width: wingWidth, alignment: .leading)
            }
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: state)
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: isActiveInstall)
            .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: isInstallPaused)
        }
        .id(game.id)
        .transition(.opacity)
    }

    // MARK: - Official Steam Game Logo Wordmark with Clean Typographic Fallback

    @ViewBuilder
    private func heroTitleOrLogo(
        scale s: CGFloat,
        titleMaxWidth: CGFloat,
        logoMaxWidth: CGFloat,
        slotHeight: CGFloat
    ) -> some View {
        Group {
            if !isSnapshot,
               let logoURL = game.localLogoURL,
               let nsImage = SteamImageCache.shared.trimmedLogoImage(for: logoURL) {
                let displaySize = SteamImageCache.opticalLogoSize(
                    for: nsImage.size,
                    maxWidth: logoMaxWidth,
                    minHeight: (54.0 * s).rounded(),
                    maxHeight: slotHeight,
                    targetArea: 17_500.0 * s * s
                )
                let invertForLight = !theme.isDark && SteamImageCache.shared.isPredominantlyLightLogo(for: logoURL)
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .modifier(ConditionalColorInvertModifier(active: invertForLight))
                    .frame(width: displaySize.width, height: displaySize.height, alignment: .center)
                    .shadow(
                        color: Color.black.opacity(theme.isDark ? 0.45 : (invertForLight ? 0.0 : 0.22)),
                        radius: theme.isDark ? 10 : 4,
                        x: 0,
                        y: theme.isDark ? 3 : 1
                    )
                    .accessibilityLabel(game.title)
            } else {
                Text(game.title)
                    .font(.system(size: MinimalSymmetricHeroBarSpec.titleFontSize * s, weight: .semibold))
                    .tracking(MinimalSymmetricHeroBarSpec.titleTracking * s)
                    .foregroundStyle(theme.primaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(MinimalSymmetricHeroBarSpec.titleMinimumScaleFactor)
                    .truncationMode(.tail)
                    .frame(maxWidth: titleMaxWidth)
                    .padding(.horizontal, viewport.horizontalPadding)
            }
        }
        .frame(height: slotHeight, alignment: .center)
    }

    // MARK: - Controls (Pure Flat 2D, Zero Shadows)

    private func stepCircleButton(
        pointsRight: Bool,
        isDimmed: Bool,
        scale s: CGFloat,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        let diameter = (38.0 * s).rounded()
        let glyphSize = (15.0 * s).rounded()
        return Button(action: action) {
            HeroChevronGlyph(pointsRight: pointsRight)
                .stroke(
                    theme.primaryInk,
                    style: StrokeStyle(lineWidth: 1.9 * min(1.15, max(0.92, s)), lineCap: .round, lineJoin: .round)
                )
                .frame(width: glyphSize, height: glyphSize)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(theme.softActionFill))
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.92))
        .opacity(isDimmed ? CarouselLayoutEngine.dimmedStepOpacity : 1.0)
        .disabled(isDimmed)
        .allowsHitTesting(!isDimmed)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isDimmed ? "Boundary reached" : "Available")
    }

    private func tuneIconButton(scale s: CGFloat) -> some View {
        let diameter = (42.0 * s).rounded()
        let glyphSize = (16.0 * s).rounded()
        return Button {
            onTune?()
        } label: {
            HeroSlidersGlyph()
                .frame(width: glyphSize, height: glyphSize)
                .foregroundStyle(theme.primaryInk)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(theme.softActionFill))
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.92))
        .accessibilityLabel("Check & Tune")
        .help("Check & Tune (I)")
    }

    /// Locked flat matte monochrome Cancel pill (no X icon, no red tint).
    private func cancelInstallPillButton(scale s: CGFloat) -> some View {
        let height = (42.0 * s).rounded()
        return Button {
            onCancelInstall?()
        } label: {
            Text("Cancel")
                .font(.system(size: 13.5 * s, weight: .medium))
                .foregroundStyle(theme.primaryInk)
                .padding(.horizontal, (18.0 * s).rounded())
                .frame(height: height)
                .background(
                    Capsule()
                        .fill(theme.softActionFill)
                        .overlay(
                            Capsule()
                                .strokeBorder(theme.pillSurfaceBorder, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
        .accessibilityLabel("Cancel install")
    }

    private func playPillButton(scale s: CGFloat) -> some View {
        let playGlyph = (13.0 * s).rounded()
        let downloadGlyph = (15.0 * s).rounded()
        let isInstalling = isActiveInstall
        let useMattePauseSurface = isInstalling && !isInstallPaused
        let labelColor = useMattePauseSurface ? theme.primaryInk : theme.ctaForeground
        let pillLabel: String = {
            if isInstalling {
                return isInstallPaused ? "Resume" : "Pause"
            }
            return game.primaryActionLabel
        }()

        return Button {
            if isInstalling {
                onTogglePauseInstall?()
            } else {
                onPlay?()
            }
        } label: {
            HStack(spacing: (10.0 * s).rounded()) {
                if isInstalling {
                    if isInstallPaused {
                        StripPlayTriangleGlyph()
                            .fill(labelColor)
                            .frame(width: (11.0 * s).rounded(), height: (11.0 * s).rounded())
                    } else {
                        StripPauseBarsGlyph()
                            .fill(labelColor)
                            .frame(width: (11.0 * s).rounded(), height: (11.0 * s).rounded())
                    }
                } else if game.installed {
                    HeroPlayTriangleGlyph()
                        .fill(labelColor)
                        .frame(width: playGlyph, height: playGlyph)
                } else {
                    HeroDownloadGlyph()
                        .stroke(
                            labelColor,
                            style: StrokeStyle(lineWidth: 2.0 * min(1.15, max(0.92, s)), lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: downloadGlyph, height: downloadGlyph)
                }
                Text(pillLabel)
                    .font(.system(size: 15.0 * s, weight: .semibold))
                    .foregroundStyle(labelColor)
            }
            .frame(
                width: (MinimalSymmetricHeroBarSpec.primaryPillWidth * s).rounded(),
                height: (MinimalSymmetricHeroBarSpec.primaryPillHeight * s).rounded()
            )
            .background {
                if useMattePauseSurface {
                    Capsule()
                        .fill(theme.softActionFill)
                        .overlay(
                            Capsule()
                                .strokeBorder(theme.pillSurfaceBorder, lineWidth: 1)
                        )
                } else {
                    Capsule().fill(theme.ctaBackground)
                }
            }
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.97))
        .accessibilityLabel(pillLabel)
    }
}

// MARK: - Crisp Native Vector Glyphs

private struct HeroPlayTriangleGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        path.move(to: CGPoint(x: 7.0 * sx, y: 4.8 * sy))
        path.addLine(to: CGPoint(x: 19.5 * sx, y: 12.0 * sy))
        path.addLine(to: CGPoint(x: 7.0 * sx, y: 19.2 * sy))
        path.closeSubpath()
        return path
    }
}

/// Crisp native Install download glyph (`24x24` viewBox: vertical stem, chevron, and flat tray).
public struct HeroDownloadGlyph: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()

        // Vertical stem: (12, 4.5) -> (12, 14.7)
        path.move(to: CGPoint(x: 12.0 * sx, y: 4.5 * sy))
        path.addLine(to: CGPoint(x: 12.0 * sx, y: 14.7 * sy))

        // Downward chevron: (7.8, 10.7) -> (12, 14.9) -> (16.2, 10.7)
        path.move(to: CGPoint(x: 7.8 * sx, y: 10.7 * sy))
        path.addLine(to: CGPoint(x: 12.0 * sx, y: 14.9 * sy))
        path.addLine(to: CGPoint(x: 16.2 * sx, y: 10.7 * sy))

        // Flat tray: (5.2, 19) -> (18.8, 19)
        path.move(to: CGPoint(x: 5.2 * sx, y: 19.0 * sy))
        path.addLine(to: CGPoint(x: 18.8 * sx, y: 19.0 * sy))

        return path
    }
}

private struct HeroChevronGlyph: Shape {
    let pointsRight: Bool

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        if pointsRight {
            path.move(to: CGPoint(x: 9.5 * sx, y: 6.0 * sy))
            path.addLine(to: CGPoint(x: 15.5 * sx, y: 12.0 * sy))
            path.addLine(to: CGPoint(x: 9.5 * sx, y: 18.0 * sy))
        } else {
            path.move(to: CGPoint(x: 14.5 * sx, y: 6.0 * sy))
            path.addLine(to: CGPoint(x: 8.5 * sx, y: 12.0 * sy))
            path.addLine(to: CGPoint(x: 14.5 * sx, y: 18.0 * sy))
        }
        return path
    }
}

private struct ConditionalColorInvertModifier: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.colorInvert()
        } else {
            content
        }
    }
}

private struct HeroSlidersGlyph: View {
    var body: some View {
        Canvas { context, size in
            let sx = size.width / 24.0
            let sy = size.height / 24.0
            let lineWidth = 1.8 * min(sx, sy)

            var lines = Path()
            lines.move(to: CGPoint(x: 4.0 * sx, y: 7.5 * sy))
            lines.addLine(to: CGPoint(x: 14.0 * sx, y: 7.5 * sy))
            lines.move(to: CGPoint(x: 18.0 * sx, y: 7.5 * sy))
            lines.addLine(to: CGPoint(x: 20.0 * sx, y: 7.5 * sy))
            lines.move(to: CGPoint(x: 4.0 * sx, y: 16.5 * sy))
            lines.addLine(to: CGPoint(x: 8.0 * sx, y: 16.5 * sy))
            lines.move(to: CGPoint(x: 12.0 * sx, y: 16.5 * sy))
            lines.addLine(to: CGPoint(x: 20.0 * sx, y: 16.5 * sy))

            context.stroke(
                lines,
                with: .foreground,
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: 13.9 * sx, y: 5.4 * sy, width: 4.2 * sx, height: 4.2 * sy)),
                with: .foreground,
                lineWidth: lineWidth
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: 7.9 * sx, y: 14.4 * sy, width: 4.2 * sx, height: 4.2 * sy)),
                with: .foreground,
                lineWidth: lineWidth
            )
        }
    }
}
