import SwiftUI

// MARK: - Locked Notifications Bell & 03 Full-Height Bell Drawer (372pt, Manual Update Footer)

public enum NotificationActivityKind: String, Sendable, Equatable {
    case sync
    case controller
    case game
    case system
}

public struct NotificationActivityItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let kind: NotificationActivityKind
    public let title: String
    public let subtitle: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        kind: NotificationActivityKind,
        title: String,
        subtitle: String,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.timestamp = timestamp
    }

    public func relativeTimeLabel(now: Date = Date()) -> String {
        let elapsed = max(0, now.timeIntervalSince(timestamp))
        if elapsed < 60 { return "Just now" }
        let minutes = Int(elapsed / 60)
        if minutes < 60 { return "\(minutes)m" }
        let hours = Int(elapsed / 3600)
        if hours < 24 { return "\(hours)h" }
        let days = Int(elapsed / 86_400)
        return "\(days)d"
    }
}

public enum NotificationsDrawerSpec {
    public static let width: CGFloat = ControllersDrawerSpec.width
    public static let minHorizontalMargin: CGFloat = ControllersDrawerSpec.minHorizontalMargin
    public static let topInset: CGFloat = ControllersDrawerSpec.topInset
    public static let trailingInset: CGFloat = ControllersDrawerSpec.trailingInset
    public static let bottomInset: CGFloat = ControllersDrawerSpec.bottomInset
    public static let cornerRadius: CGFloat = ControllersDrawerSpec.cornerRadius

    public static let headerTitle: String = "Notifications"
    public static let emptyTitle: String = "No recent notifications"
    public static let emptySubtitle: String = "You are all caught up"
    public static let maxStoredItems: Int = 24
}

// MARK: - Crisp Native Bell Vector Glyph (Matches BootstrapControllerIconView Stroke Weight)

public struct NotificationBellIconView: View {
    public let size: CGFloat

    public init(size: CGFloat = 16.5) {
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height)
            let sx = s / 24.0
            let sy = s / 24.0
            let ox = (canvasSize.width - s) * 0.5
            let oy = (canvasSize.height - s) * 0.5
            let strokeW = 1.85 * min(sx, sy)

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: ox + x * sx, y: oy + y * sy)
            }

            var dome = Path()
            dome.move(to: pt(18.0, 8.2))
            dome.addCurve(to: pt(12.0, 2.5), control1: pt(18.0, 4.9), control2: pt(15.3, 2.5))
            dome.addCurve(to: pt(6.0, 8.2), control1: pt(8.7, 2.5), control2: pt(6.0, 4.9))
            dome.addCurve(to: pt(3.2, 16.8), control1: pt(6.0, 12.6), control2: pt(4.3, 15.2))
            dome.addLine(to: pt(20.8, 16.8))
            dome.addCurve(to: pt(18.0, 8.2), control1: pt(19.7, 15.2), control2: pt(18.0, 12.6))
            dome.closeSubpath()

            context.stroke(
                dome,
                with: .foreground,
                style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round)
            )

            var clapper = Path()
            clapper.move(to: pt(10.1, 20.1))
            clapper.addQuadCurve(to: pt(13.9, 20.1), control: pt(12.0, 21.8))
            context.stroke(
                clapper,
                with: .foreground,
                style: StrokeStyle(lineWidth: strokeW, lineCap: .round)
            )
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Locked Floating Right Notifications Drawer (03 Full-Height Bell Drawer)

public struct NotificationsSideDrawerView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let drawerWidth: CGFloat
    public let updateChecker: AutoUpdateChecker
    public let activities: [NotificationActivityItem]
    public let activeInstall: ActiveInstallSnapshot?
    public let consolePromptInputMode: ConsolePromptInputMode?
    public let onClose: () -> Void
    public let onClearActivities: () -> Void
    public let onUpdateAction: () -> Void
    public let onTogglePauseInstall: () -> Void
    public let onCancelInstall: () -> Void
    public let onPlayInstalledGame: () -> Void

    private enum CheckChoreoPhase {
        case idle
        case fadingOutSubtitle
        case tracing
        case settlingSubtitle
    }

    @State private var isCloseHovered = false
    @State private var checkPhase: CheckChoreoPhase = .idle
    @State private var isSubtitleVisible = true
    @State private var checkAnimationTask: Task<Void, Never>? = nil

    nonisolated public static let minimumCheckAnimationMs: Int = 950

    public init(
        drawerWidth: CGFloat = NotificationsDrawerSpec.width,
        updateChecker: AutoUpdateChecker,
        activities: [NotificationActivityItem] = [],
        activeInstall: ActiveInstallSnapshot? = nil,
        consolePromptInputMode: ConsolePromptInputMode? = nil,
        onClose: @escaping () -> Void,
        onClearActivities: @escaping () -> Void = {},
        onUpdateAction: @escaping () -> Void = {},
        onTogglePauseInstall: @escaping () -> Void = {},
        onCancelInstall: @escaping () -> Void = {},
        onPlayInstalledGame: @escaping () -> Void = {}
    ) {
        self.drawerWidth = drawerWidth
        self.updateChecker = updateChecker
        self.activities = activities
        self.activeInstall = activeInstall
        self.consolePromptInputMode = consolePromptInputMode
        self.onClose = onClose
        self.onClearActivities = onClearActivities
        self.onUpdateAction = onUpdateAction
        self.onTogglePauseInstall = onTogglePauseInstall
        self.onCancelInstall = onCancelInstall
        self.onPlayInstalledGame = onPlayInstalledGame
    }

    private var isDark: Bool { theme.isDark }
    private var primaryInk: Color { ControllersDrawerSpec.primaryInk(isDark: isDark) }
    private var mutedInk: Color { ControllersDrawerSpec.mutedInk(isDark: isDark) }
    private var hairline: Color { ControllersDrawerSpec.hairlineColor(isDark: isDark) }
    private var softBg: Color { ControllersDrawerSpec.softSurfaceFill(isDark: isDark) }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotificationsDrawerSpec.cornerRadius, style: .continuous)

        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(hairline)
                .frame(height: 1)

            // Top Art-Bleed Frosted Signal Bars download strip when an install is active or completed
            if let activeInstall {
                ArtBleedDownloadStripView(
                    snapshot: activeInstall,
                    onTogglePause: onTogglePauseInstall,
                    onCancel: onCancelInstall,
                    onPlay: onPlayInstalledGame
                )
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if activities.isEmpty {
                emptyStillnessBody
            } else {
                recentActivityFeed
            }

            Rectangle()
                .fill(hairline)
                .frame(height: 1)

            // Bottom-pinned monochrome manual update footer (zero Steam Navy card, zero loud green Up to date)
            bottomManualUpdateFooter

            if let inputMode = consolePromptInputMode {
                Rectangle()
                    .fill(hairline)
                    .frame(height: 1)

                HStack(spacing: 16) {
                    HStack(spacing: 6) {
                        ConsoleInputPromptView(glyph: .a, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                        Text("Check")
                    }
                    Spacer()
                    Button(action: onClose) {
                        HStack(spacing: 6) {
                            ConsoleInputPromptView(glyph: .b, inputMode: inputMode, size: 15, onLightSurface: false, compactKeyboard: true)
                            Text("Close")
                        }
                    }
                    .buttonStyle(.plain)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(mutedInk)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
            }
        }
        .frame(width: drawerWidth)
        .frame(maxHeight: .infinity)
        .background(shape.fill(ControllersDrawerSpec.surfaceFill(isDark: isDark)))
        .overlay(shape.strokeBorder(ControllersDrawerSpec.borderStroke(isDark: isDark), lineWidth: 1))
        .clipShape(shape)
        .animation(isSnapshot ? nil : SteaMetalTheme.Motion.glide, value: activeInstall?.game.id)
        .onDisappear {
            checkAnimationTask?.cancel()
            checkAnimationTask = nil
            checkPhase = .idle
            isSubtitleVisible = true
        }
    }

    // MARK: - Header (Notifications | Optional Clear + Bare Quiet X)

    private var headerBar: some View {
        HStack(spacing: 12) {
            Text(NotificationsDrawerSpec.headerTitle)
                .font(.system(size: ControllersDrawerSpec.headerTitleSize, weight: .semibold, design: .rounded))
                .tracking(ControllersDrawerSpec.headerTitleTracking)
                .foregroundStyle(primaryInk)

            Spacer(minLength: 8)

            if !activities.isEmpty {
                Button(action: onClearActivities) {
                    Text("Clear")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(mutedInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear notifications")
            }

            Button(action: onClose) {
                DrawerBareCloseCross()
                    .stroke(
                        primaryInk,
                        style: StrokeStyle(lineWidth: ControllersDrawerSpec.closeStrokeWidth, lineCap: .round)
                    )
                    .frame(width: ControllersDrawerSpec.closeGlyphSize, height: ControllersDrawerSpec.closeGlyphSize)
                    .opacity(isCloseHovered ? 0.96 : ControllersDrawerSpec.closeBaseOpacity)
                    .frame(width: ControllersDrawerSpec.closeHitTarget, height: ControllersDrawerSpec.closeHitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                guard !isSnapshot else { return }
                withAnimation(.easeOut(duration: 0.14)) {
                    isCloseHovered = hovering
                }
            }
            .accessibilityLabel("Close Notifications")
        }
        .padding(.top, ControllersDrawerSpec.headerTopPadding)
        .padding(.horizontal, ControllersDrawerSpec.headerHorizontalPadding)
        .padding(.bottom, ControllersDrawerSpec.headerDividerSpacing)
    }

    // MARK: - Bottom-Pinned Monochrome Manual Update Footer (Perimeter Pill Trace)

    private var isVisuallyTracingCheck: Bool {
        if checkPhase == .tracing { return true }
        if checkPhase == .idle, case .checking = updateChecker.status { return true }
        return false
    }

    private func handleUpdateCardButtonTap() {
        let canTriggerCheck: Bool
        switch updateChecker.status {
        case .idle, .upToDate, .offlineSilent, .failed:
            canTriggerCheck = true
        case .checking, .updateAvailable, .downloading, .verifying, .staged:
            canTriggerCheck = false
        }

        guard canTriggerCheck else {
            onUpdateAction()
            return
        }

        if isSnapshot {
            onUpdateAction()
            return
        }

        guard checkPhase == .idle else { return }
        checkAnimationTask?.cancel()
        checkAnimationTask = Task { @MainActor in
            // Beat 1 (140ms): Subtitle fades out completely before Perimeter Pill Trace begins
            checkPhase = .fadingOutSubtitle
            withAnimation(.easeOut(duration: 0.14)) {
                isSubtitleVisible = false
            }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }

            // Beat 2 (minimum 950ms + real network duration): Crisp Perimeter Pill Trace
            withAnimation(.easeInOut(duration: 0.20)) {
                checkPhase = .tracing
            }
            onUpdateAction()

            try? await Task.sleep(for: .milliseconds(Self.minimumCheckAnimationMs))
            while !Task.isCancelled {
                if case .checking = updateChecker.status {
                    try? await Task.sleep(for: .milliseconds(50))
                } else {
                    break
                }
            }
            guard !Task.isCancelled else { return }

            // Beat 3: Settle trace cleanly, then fade updated subtitle smoothly in
            withAnimation(.easeInOut(duration: 0.20)) {
                checkPhase = .settlingSubtitle
            }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            checkPhase = .idle
            withAnimation(.easeIn(duration: 0.20)) {
                isSubtitleVisible = true
            }
        }
    }

    private var bottomManualUpdateFooter: some View {
        let state = resolvedFooterState

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(softBg)
                    .frame(width: 34, height: 34)
                BrandIconView(size: 20)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(state.title)
                    .font(.system(size: 13.0, weight: .semibold, design: .rounded))
                    .tracking(-0.18)
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)

                Text(state.subtitle)
                    .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(state.subtitleColor)
                    .lineLimit(1)
                    .opacity(isSubtitleVisible && !state.hideSubtitle ? 1.0 : 0.0)
                    .animation(isSnapshot ? nil : .easeInOut(duration: 0.16), value: isSubtitleVisible)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let buttonTitle = state.buttonTitle {
                Button(action: handleUpdateCardButtonTap) {
                    Text(buttonTitle)
                        .font(.system(size: 12.0, weight: state.isPrimaryButton ? .semibold : .medium))
                        .foregroundStyle(
                            state.isPrimaryButton
                                ? theme.ctaForeground
                                : primaryInk.opacity(state.isTracingPill ? 0.88 : 1.0)
                        )
                        .lineLimit(1)
                        .frame(width: 86, height: 30)
                        .background(
                            Capsule()
                                .fill(state.isPrimaryButton ? theme.ctaBackground : softBg)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            state.isPrimaryButton ? Color.clear : theme.pillSurfaceBorder,
                                            lineWidth: 1
                                        )
                                )
                        )
                        .overlay {
                            if state.isTracingPill {
                                notificationPillCometOverlay
                                    .allowsHitTesting(false)
                            }
                        }
                }
                .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.95))
                .disabled(state.isTracingPill)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var notificationPillCometOverlay: some View {
        if isSnapshot {
            notificationCometCapsule(angleDegrees: -35)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let degrees = (timeline.date.timeIntervalSinceReferenceDate * 270.0)
                    .truncatingRemainder(dividingBy: 360.0)
                notificationCometCapsule(angleDegrees: degrees)
            }
        }
    }

    private func notificationCometCapsule(angleDegrees: Double) -> some View {
        let glow = primaryInk.opacity(0.92)
        return Capsule()
            .strokeBorder(
                AngularGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .clear, location: 0.56),
                        .init(color: glow.opacity(0.32), location: 0.76),
                        .init(color: glow, location: 0.94),
                        .init(color: .clear, location: 1.0)
                    ]),
                    center: .center,
                    angle: .degrees(angleDegrees)
                ),
                lineWidth: 1.5
            )
    }

    private struct UpdateFooterState {
        let title: String
        let subtitle: String
        let subtitleColor: Color
        let hideSubtitle: Bool
        let isTracingPill: Bool
        let buttonTitle: String?
        let isPrimaryButton: Bool
    }

    private var resolvedFooterState: UpdateFooterState {
        let muted = mutedInk

        if isVisuallyTracingCheck {
            return UpdateFooterState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: "Up to date",
                subtitleColor: muted,
                hideSubtitle: true,
                isTracingPill: true,
                buttonTitle: "Checking",
                isPrimaryButton: false
            )
        }

        switch updateChecker.status {
        case .checking:
            return UpdateFooterState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: "Up to date",
                subtitleColor: muted,
                hideSubtitle: true,
                isTracingPill: true,
                buttonTitle: "Checking",
                isPrimaryButton: false
            )

        case .updateAvailable(let info):
            return UpdateFooterState(
                title: "SteaMetal \(info.version)",
                subtitle: "New version ready",
                subtitleColor: muted,
                hideSubtitle: false,
                isTracingPill: false,
                buttonTitle: "Update",
                isPrimaryButton: true
            )

        case .downloading(let info, let progress):
            let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
            return UpdateFooterState(
                title: "SteaMetal \(info.version)",
                subtitle: "Downloading \(pct)%",
                subtitleColor: muted,
                hideSubtitle: false,
                isTracingPill: true,
                buttonTitle: "Updating",
                isPrimaryButton: false
            )

        case .verifying(let info):
            return UpdateFooterState(
                title: "SteaMetal \(info.version)",
                subtitle: "Verifying",
                subtitleColor: muted,
                hideSubtitle: false,
                isTracingPill: true,
                buttonTitle: "Updating",
                isPrimaryButton: false
            )

        case .staged(let info, _):
            return UpdateFooterState(
                title: "SteaMetal \(info.version)",
                subtitle: "Installed",
                subtitleColor: primaryInk.opacity(0.76),
                hideSubtitle: false,
                isTracingPill: false,
                buttonTitle: "Restart",
                isPrimaryButton: true
            )

        case .failed(let message):
            return UpdateFooterState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: message,
                subtitleColor: muted,
                hideSubtitle: false,
                isTracingPill: false,
                buttonTitle: "Retry",
                isPrimaryButton: false
            )

        case .idle, .upToDate, .offlineSilent:
            return UpdateFooterState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: "Up to date",
                subtitleColor: muted,
                hideSubtitle: false,
                isTracingPill: false,
                buttonTitle: "Check",
                isPrimaryButton: false
            )
        }
    }

    // MARK: - Optically Centered Empty Stillness

    private var emptyStillnessBody: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 24)

            Capsule()
                .fill(hairline)
                .frame(width: 24, height: 1.5)
                .padding(.bottom, 6)

            Text(NotificationsDrawerSpec.emptyTitle)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(mutedInk)

            Text(NotificationsDrawerSpec.emptySubtitle)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(primaryInk.opacity(0.36))

            Spacer(minLength: 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    // MARK: - Bare-Icon Monochrome Recent Hairline Activity Feed

    private var recentActivityFeed: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Array(activities.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            Rectangle()
                                .fill(hairline)
                                .frame(height: 1)
                        }
                        activityRow(item)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func activityRow(_ item: NotificationActivityItem) -> some View {
        HStack(spacing: 12) {
            activityGlyph(for: item.kind)
                .foregroundStyle(mutedInk)
                .frame(width: 22, height: 22, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13.0, weight: .semibold, design: .rounded))
                    .tracking(-0.18)
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)

                Text(item.subtitle)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(isSnapshot ? "2m" : item.relativeTimeLabel())
                .font(.system(size: 11, weight: .regular).monospacedDigit())
                .foregroundStyle(primaryInk.opacity(0.36))
                .lineLimit(1)
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func activityGlyph(for kind: NotificationActivityKind) -> some View {
        switch kind {
        case .sync:
            NotificationSyncArrowsGlyph()
                .stroke(style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round))
                .frame(width: 14, height: 14)
        case .controller:
            BootstrapControllerIconView(size: 16)
        case .game:
            NotificationPlayGlyph()
                .frame(width: 11, height: 11)
        case .system:
            NotificationBellIconView(size: 15)
        }
    }
}

private struct DrawerBareCloseCross: Shape {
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

private struct NotificationSyncArrowsGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        path.addArc(
            center: CGPoint(x: 12.0 * sx, y: 12.0 * sy),
            radius: 7.8 * min(sx, sy),
            startAngle: .degrees(-42),
            endAngle: .degrees(265),
            clockwise: false
        )
        path.move(to: CGPoint(x: 19.6 * sx, y: 4.5 * sy))
        path.addLine(to: CGPoint(x: 19.6 * sx, y: 9.2 * sy))
        path.addLine(to: CGPoint(x: 14.9 * sx, y: 9.2 * sy))
        return path
    }
}

private struct NotificationPlayGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        path.move(to: CGPoint(x: 6.5 * sx, y: 4.0 * sy))
        path.addLine(to: CGPoint(x: 20.0 * sx, y: 12.0 * sy))
        path.addLine(to: CGPoint(x: 6.5 * sx, y: 20.0 * sy))
        path.closeSubpath()
        return path
    }
}
