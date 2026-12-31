import SwiftUI

// MARK: - Locked Element 03: Open Editorial Top Header Bar

public enum HomeNavTab: String, CaseIterable, Sendable, Identifiable {
    case library = "Library"
    case performance = "Performance"
    case system = "System"

    public var id: String { rawValue }
}

/// Standalone right-side header action cluster (`Console`, Notifications Bell, Controller Circle, `All Games`)
/// shared between `HomeHeaderView` and the unblurred top-right overlay layer shown above floating side drawers.
public struct HomeHeaderRightActionsView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    public let isAllGamesOpen: Bool
    public let isNotificationsPanelOpen: Bool
    public let hasNotificationBadge: Bool
    public let isUpdateReadyBadge: Bool
    public let activeInstallProgress: Double?
    public let isControllersPanelOpen: Bool
    public let gameCount: Int
    public let isControllerConnected: Bool
    public let controllerPromptStyle: ControllerPromptStyle
    public let onEnterConsoleMode: () -> Void
    public let onToggleNotifications: () -> Void
    public let onToggleControllers: () -> Void
    public let onOpenAllGames: () -> Void

    public init(
        isAllGamesOpen: Bool,
        isNotificationsPanelOpen: Bool = false,
        hasNotificationBadge: Bool = false,
        isUpdateReadyBadge: Bool = false,
        activeInstallProgress: Double? = nil,
        isControllersPanelOpen: Bool = false,
        gameCount: Int = 1,
        isControllerConnected: Bool = false,
        controllerPromptStyle: ControllerPromptStyle = .xbox,
        onEnterConsoleMode: @escaping () -> Void = {},
        onToggleNotifications: @escaping () -> Void = {},
        onToggleControllers: @escaping () -> Void = {},
        onOpenAllGames: @escaping () -> Void = {}
    ) {
        self.isAllGamesOpen = isAllGamesOpen
        self.isNotificationsPanelOpen = isNotificationsPanelOpen
        self.hasNotificationBadge = hasNotificationBadge
        self.isUpdateReadyBadge = isUpdateReadyBadge
        self.activeInstallProgress = activeInstallProgress
        self.isControllersPanelOpen = isControllersPanelOpen
        self.gameCount = gameCount
        self.isControllerConnected = isControllerConnected
        self.controllerPromptStyle = controllerPromptStyle
        self.onEnterConsoleMode = onEnterConsoleMode
        self.onToggleNotifications = onToggleNotifications
        self.onToggleControllers = onToggleControllers
        self.onOpenAllGames = onOpenAllGames
    }

    public var body: some View {
        let showAllGames = CarouselLayoutEngine.shouldShowAllGamesButton(
            isAllGamesOpen: isAllGamesOpen,
            gameCount: gameCount
        )

        let clusterSpacing: CGFloat = viewport.size.width < 960 ? 6 : 8
        let allGamesPad: CGFloat = viewport.size.width < 980 ? 11 : 14

        return HStack(spacing: clusterSpacing) {
            consoleModeEntryPill
            notificationsIconCircleButton
            controllerIconCircleButton

            if showAllGames {
                Button(action: onOpenAllGames) {
                    HStack(spacing: 7) {
                        HeaderAllGamesGlyph()
                            .frame(width: 13.5, height: 13.5)
                        Text("All Games")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .foregroundStyle(theme.primaryInk)
                    .padding(.horizontal, allGamesPad)
                    .frame(height: 36)
                    .background(
                        Capsule()
                            .fill(theme.pillSurfaceFill)
                            .overlay(
                                Capsule()
                                    .strokeBorder(theme.pillSurfaceBorder, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .help("Open All Games (/)")
            }
        }
        .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: showAllGames)
    }

    private var consoleModeEntryPill: some View {
        let leadingPad: CGFloat = viewport.size.width < 980 ? 11 : 14
        let trailingPad: CGFloat = viewport.size.width < 980
            ? (isControllerConnected ? 9 : 11)
            : (isControllerConnected ? 11 : 14)

        return Button(action: onEnterConsoleMode) {
            HStack(spacing: 6) {
                Text("Console")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.primaryInk)

                if isControllerConnected {
                    GamepadGlyphView(
                        glyph: .home,
                        style: controllerPromptStyle,
                        size: 15,
                        onLightSurface: !theme.isDark,
                        lightSurfaceTint: theme.primaryInk,
                        darkSurfaceTint: theme.primaryInk
                    )
                }
            }
            .padding(.leading, leadingPad)
            .padding(.trailing, trailingPad)
            .frame(height: 36)
            .background(
                Capsule()
                    .fill(theme.pillSurfaceFill)
                    .overlay(
                        Capsule()
                            .strokeBorder(theme.pillSurfaceBorder, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
        .accessibilityLabel("Enter Console Mode")
        .help("Enter Console Mode (Shift+Cmd+C)")
    }

    private var notificationsIconCircleButton: some View {
        let clampedRing = activeInstallProgress.map { max(0.0, min(1.0, $0)) }
        let useHighContrastOpenLight = isNotificationsPanelOpen && !theme.isDark
        let bellFill: Color = {
            if useHighContrastOpenLight {
                return clampedRing == nil ? theme.primaryInk : theme.primaryInk.opacity(0.11)
            }
            return isNotificationsPanelOpen ? theme.heroIconActiveFill : theme.pillSurfaceFill
        }()
        let bellInk: Color = {
            if useHighContrastOpenLight && clampedRing == nil {
                return Color.white
            }
            return isNotificationsPanelOpen ? theme.heroIconActiveInk : theme.primaryInk
        }()
        let ringStroke = isNotificationsPanelOpen ? (useHighContrastOpenLight ? theme.primaryInk : theme.heroIconActiveInk) : theme.primaryInk
        let ringTrack = ringStroke.opacity(0.20)

        return Button(action: onToggleNotifications) {
            ZStack {
                NotificationBellIconView(size: 16.5)
                    .foregroundStyle(bellInk)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(bellFill)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        (hasNotificationBadge && clampedRing == nil)
                                            ? theme.primaryInk.opacity(0.45)
                                            : (useHighContrastOpenLight ? theme.primaryInk.opacity(0.32) : theme.pillSurfaceBorder),
                                        lineWidth: (hasNotificationBadge && clampedRing == nil) ? 1.4 : 1
                                    )
                            )
                    )

                // Locked monochrome circular progress ring directly around the Bell while downloading
                if let progress = clampedRing {
                    Circle()
                        .stroke(ringTrack, lineWidth: 1.8)
                        .frame(width: 36, height: 36)
                    Circle()
                        .trim(from: 0, to: CGFloat(progress))
                        .stroke(ringStroke, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 36, height: 36)
                        .animation(isSnapshot ? nil : .easeOut(duration: 0.22), value: progress)
                }
            }
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.94))
        .accessibilityLabel("Notifications")
        .accessibilityValue(isNotificationsPanelOpen ? "Open" : "Closed")
        .help("Notifications (N)")
    }

    private var controllerIconCircleButton: some View {
        Button(action: onToggleControllers) {
            BootstrapControllerIconView(size: BootstrapControllerIconGeometry.lockedHeaderIconSize)
                .foregroundStyle(isControllersPanelOpen ? theme.heroIconActiveInk : theme.primaryInk)
                .frame(width: 36, height: 36)
                .background(
                    Circle()
                        .fill(isControllersPanelOpen ? theme.heroIconActiveFill : theme.pillSurfaceFill)
                        .overlay(
                            Circle()
                                .strokeBorder(theme.pillSurfaceBorder, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.94))
        .accessibilityLabel("Controllers")
        .accessibilityValue(isControllersPanelOpen ? "Open" : "Closed")
        .help("Controllers (C)")
    }
}

/// Locked Open Editorial Home Header (`Left Back` flow + `Bootstrap Sculpt` Icon Circle):
/// - Strict 3-column symmetric layout so center editorial nav is dead-center at `x = 50%`
/// - Left: Pure round `36x36` locked `1.07x` BrandIconView + `"SteaMetal"` (`15pt` semibold)
/// - Center: Borderless typography nav (`Library`, `Performance`, `System`) with `2pt` sliding underline
/// - Right: Clean `HStack(spacing: 8)` holding the locked `36x36` Controller `Icon Circle`
///   (`Bootstrap Sculpt` at `21.25pt`) directly left of `[All Games]`, which collapses cleanly
///   inside All Games leaving the Controller circle calmly right-aligned
public struct HomeHeaderView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    @Binding public var activeTab: HomeNavTab
    public let isAllGamesOpen: Bool
    public let isNotificationsPanelOpen: Bool
    public let hasNotificationBadge: Bool
    public let isUpdateReadyBadge: Bool
    public let activeInstallProgress: Double?
    public let isControllersPanelOpen: Bool
    public let gameCount: Int
    public let isControllerConnected: Bool
    public let controllerPromptStyle: ControllerPromptStyle
    public let hideRightActions: Bool
    public let onEnterConsoleMode: () -> Void
    public let onSelectLibraryCarousel: () -> Void
    public let onToggleNotifications: () -> Void
    public let onToggleControllers: () -> Void
    public let onOpenAllGames: () -> Void

    @State private var brandAssemblyOffset: CGFloat = 0
    @Namespace private var navUnderlineNamespace

    public init(
        activeTab: Binding<HomeNavTab>,
        isAllGamesOpen: Bool,
        isNotificationsPanelOpen: Bool = false,
        hasNotificationBadge: Bool = false,
        isUpdateReadyBadge: Bool = false,
        activeInstallProgress: Double? = nil,
        isControllersPanelOpen: Bool = false,
        gameCount: Int = 1,
        isControllerConnected: Bool = false,
        controllerPromptStyle: ControllerPromptStyle = .xbox,
        hideRightActions: Bool = false,
        onEnterConsoleMode: @escaping () -> Void = {},
        onSelectLibraryCarousel: @escaping () -> Void,
        onToggleNotifications: @escaping () -> Void = {},
        onToggleControllers: @escaping () -> Void = {},
        onOpenAllGames: @escaping () -> Void
    ) {
        self._activeTab = activeTab
        self.isAllGamesOpen = isAllGamesOpen
        self.isNotificationsPanelOpen = isNotificationsPanelOpen
        self.hasNotificationBadge = hasNotificationBadge
        self.isUpdateReadyBadge = isUpdateReadyBadge
        self.activeInstallProgress = activeInstallProgress
        self.isControllersPanelOpen = isControllersPanelOpen
        self.gameCount = gameCount
        self.isControllerConnected = isControllerConnected
        self.controllerPromptStyle = controllerPromptStyle
        self.hideRightActions = hideRightActions
        self.onEnterConsoleMode = onEnterConsoleMode
        self.onSelectLibraryCarousel = onSelectLibraryCarousel
        self.onToggleNotifications = onToggleNotifications
        self.onToggleControllers = onToggleControllers
        self.onOpenAllGames = onOpenAllGames
    }

    public var body: some View {
        ZStack {
            // Left & Right columns aligned to opposite outer edges
            HStack(spacing: 16) {
                brandButton
                Spacer(minLength: 16)
                HomeHeaderRightActionsView(
                    isAllGamesOpen: isAllGamesOpen,
                    isNotificationsPanelOpen: isNotificationsPanelOpen,
                    hasNotificationBadge: hasNotificationBadge,
                    isUpdateReadyBadge: isUpdateReadyBadge,
                    activeInstallProgress: activeInstallProgress,
                    isControllersPanelOpen: isControllersPanelOpen,
                    gameCount: gameCount,
                    isControllerConnected: isControllerConnected,
                    controllerPromptStyle: controllerPromptStyle,
                    onEnterConsoleMode: onEnterConsoleMode,
                    onToggleNotifications: onToggleNotifications,
                    onToggleControllers: onToggleControllers,
                    onOpenAllGames: onOpenAllGames
                )
                .opacity(hideRightActions ? 0 : 1)
                .allowsHitTesting(!hideRightActions)
            }

            // Center column mathematically dead-center at x = 50%
            editorialNav
        }
        .frame(height: 44)
    }

    // MARK: - Left: Brand Identity

    private var brandButton: some View {
        Button(action: triggerBrandAssembly) {
            HStack(spacing: 12) {
                BrandIconView(size: 36, assemblyOffset: brandAssemblyOffset)
                Text("SteaMetal")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.30)
                    .foregroundStyle(theme.primaryInk)
            }
        }
        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.97))
    }

    // MARK: - Center: Borderless Open Editorial Nav + Sliding 2pt Hairline Underline

    private var editorialNav: some View {
        let navSpacing: CGFloat = viewport.size.width < 980 ? 16 : (viewport.size.width < 1080 ? 22 : 28)
        let navFontSize: CGFloat = viewport.size.width < 960 ? 12.5 : 13.5

        return HStack(spacing: navSpacing) {
            ForEach(HomeNavTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    if isSnapshot {
                        activeTab = tab
                    } else {
                        withAnimation(SteaMetalTheme.Motion.glide) {
                            activeTab = tab
                        }
                    }
                    if tab == .library && isAllGamesOpen {
                        onSelectLibraryCarousel()
                    }
                } label: {
                    VStack(spacing: 5) {
                        Text(tab.rawValue)
                            .font(.system(size: navFontSize, weight: .medium))
                            .foregroundStyle(theme.primaryInk.opacity(isSelected ? 1.0 : 0.56))
                            .padding(.top, 4)

                        ZStack {
                            Capsule()
                                .fill(Color.clear)
                                .frame(height: 2)

                            if isSelected {
                                Capsule()
                                    .fill(theme.primaryInk)
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "editorialNavUnderline", in: navUnderlineNamespace)
                            }
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func triggerBrandAssembly() {
        guard !isSnapshot else { return }
        withAnimation(SteaMetalTheme.Motion.tactile) {
            brandAssemblyOffset = 1.0
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(SteaMetalTheme.Motion.assembly) {
                brandAssemblyOffset = 0.0
            }
        }
    }
}

// MARK: - Crisp All Games Grid-Search Glyph

private struct HeaderAllGamesGlyph: View {
    var body: some View {
        Canvas { context, size in
            let sx = size.width / 24.0
            let sy = size.height / 24.0
            let strokeW = 1.75 * min(sx, sy)

            context.stroke(
                Path(roundedRect: CGRect(x: 3.0 * sx, y: 3.0 * sy, width: 7.2 * sx, height: 7.2 * sy), cornerRadius: 2.0 * sx),
                with: .foreground,
                lineWidth: strokeW
            )
            context.stroke(
                Path(roundedRect: CGRect(x: 13.8 * sx, y: 3.0 * sy, width: 7.2 * sx, height: 7.2 * sy), cornerRadius: 2.0 * sx),
                with: .foreground,
                lineWidth: strokeW
            )
            context.stroke(
                Path(roundedRect: CGRect(x: 3.0 * sx, y: 13.8 * sy, width: 7.2 * sx, height: 7.2 * sy), cornerRadius: 2.0 * sx),
                with: .foreground,
                lineWidth: strokeW
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: 14.0 * sx, y: 14.0 * sy, width: 6.4 * sx, height: 6.4 * sy)),
                with: .foreground,
                lineWidth: strokeW
            )
            var handle = Path()
            handle.move(to: CGPoint(x: 19.8 * sx, y: 19.8 * sy))
            handle.addLine(to: CGPoint(x: 21.5 * sx, y: 21.5 * sy))
            context.stroke(
                handle,
                with: .foreground,
                style: StrokeStyle(lineWidth: strokeW, lineCap: .round)
            )
        }
    }
}
