import SwiftUI

// MARK: - Locked Notifications Bell & 02 Steam Navy Hero Drawer (372pt, Manual Update Only)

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

    public static let steamNavyHex: UInt32 = 0x162A45
    public static let headerTitle: String = "Notifications"
    public static let emptyTitle: String = "No recent notifications"
    public static let emptySubtitle: String = "You're all caught up"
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

            // Bell dome & flared brim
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

            // Subtle clapper arc beneath brim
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

// MARK: - Locked Floating Right Notifications Drawer (02 Steam Navy Hero + Status Continuity)

public struct NotificationsSideDrawerView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot

    public let drawerWidth: CGFloat
    public let updateChecker: AutoUpdateChecker
    public let activities: [NotificationActivityItem]
    public let consolePromptInputMode: ConsolePromptInputMode?
    public let onClose: () -> Void
    public let onClearActivities: () -> Void
    public let onUpdateAction: () -> Void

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
        consolePromptInputMode: ConsolePromptInputMode? = nil,
        onClose: @escaping () -> Void,
        onClearActivities: @escaping () -> Void = {},
        onUpdateAction: @escaping () -> Void = {}
    ) {
        self.drawerWidth = drawerWidth
        self.updateChecker = updateChecker
        self.activities = activities
        self.consolePromptInputMode = consolePromptInputMode
        self.onClose = onClose
        self.onClearActivities = onClearActivities
        self.onUpdateAction = onUpdateAction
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

            // Pinned Steam Navy (#162A45) manual update card (seamless across Up to date -> Available -> Downloading -> Ready)
            pinnedSteamNavyUpdateCard
                .padding(.horizontal, 24)
                .padding(.top, 18)

            if activities.isEmpty {
                emptyStillnessBody
            } else {
                recentActivityFeed
            }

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
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
        }
        .frame(width: drawerWidth)
        .frame(maxHeight: .infinity)
        .background(shape.fill(ControllersDrawerSpec.surfaceFill(isDark: isDark)))
        .overlay(shape.strokeBorder(ControllersDrawerSpec.borderStroke(isDark: isDark), lineWidth: 1))
        .clipShape(shape)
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

    // MARK: - Pinned #162A45 Steam Navy Manual Update Card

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
            // Beat 1 (140ms): Fade subtitle cleanly out before starting orbit + perimeter trace
            checkPhase = .fadingOutSubtitle
            withAnimation(.easeOut(duration: 0.14)) {
                isSubtitleVisible = false
            }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }

            // Beat 2 (minimum 950ms + real network duration): Smooth orbiting ring + perimeter trace pill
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

            // Beat 3: Settle ring & pill cleanly, then fade updated subtitle smoothly in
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

    private var pinnedSteamNavyUpdateCard: some View {
        let state = resolvedCardState
        let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return HStack(spacing: 12) {
            // 38x38 circular BrandIcon ring vessel (smooth orbit during check, continuous progress during download)
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.16), lineWidth: 1.85)
                    .frame(width: 34, height: 34)

                if state.isOrbiting && !isSnapshot {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                        let degrees = (timeline.date.timeIntervalSinceReferenceDate * 270.0)
                            .truncatingRemainder(dividingBy: 360.0)
                        Circle()
                            .trim(from: 0, to: 0.34)
                            .stroke(
                                state.ringColor,
                                style: StrokeStyle(lineWidth: 1.85, lineCap: .round)
                            )
                            .rotationEffect(.degrees(degrees - 90))
                            .frame(width: 34, height: 34)
                    }
                    .transition(.opacity)
                } else {
                    Circle()
                        .trim(from: 0, to: CGFloat(max(0.0, min(1.0, state.ringProgress))))
                        .stroke(
                            state.ringColor,
                            style: StrokeStyle(lineWidth: 1.85, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 34, height: 34)
                        .animation(isSnapshot ? nil : .easeInOut(duration: 0.28), value: state.ringProgress)
                        .animation(isSnapshot ? nil : .easeInOut(duration: 0.24), value: state.ringColor)
                }

                BrandIconView(size: 24)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(state.title)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .tracking(-0.2)
                    .foregroundStyle(Color(hex: 0xF5F7FB))
                    .lineLimit(1)

                Text(state.subtitle)
                    .font(.system(size: 11.5, weight: state.subtitleIsEmerald ? .medium : .regular).monospacedDigit())
                    .foregroundStyle(state.subtitleColor)
                    .lineLimit(1)
                    .opacity(isSubtitleVisible && !state.hideSubtitle ? 1.0 : 0.0)
                    .animation(isSnapshot ? nil : .easeInOut(duration: 0.18), value: isSubtitleVisible)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let buttonTitle = state.buttonTitle {
                Button(action: handleUpdateCardButtonTap) {
                    Text(buttonTitle)
                        .font(.system(size: 11.5, weight: state.isPrimaryButton ? .semibold : .medium))
                        .foregroundStyle(
                            state.isPrimaryButton
                                ? Color(hex: 0x0D1829)
                                : Color(hex: 0xF5F7FB).opacity(state.isTracingPill ? 0.88 : 1.0)
                        )
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minWidth: 78)
                        .frame(height: 28)
                        .background(
                            Capsule()
                                .fill(state.isPrimaryButton ? Color(hex: 0xF5F7FB) : Color.white.opacity(0.10))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            state.isPrimaryButton ? Color.clear : Color.white.opacity(0.18),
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
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(cardShape.fill(Color(hex: NotificationsDrawerSpec.steamNavyHex)))
        .overlay(cardShape.strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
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
        let glow = Color(hex: 0xF5F7FB).opacity(0.92)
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

    private struct UpdateCardState {
        let title: String
        let subtitle: String
        let subtitleColor: Color
        let subtitleIsEmerald: Bool
        let hideSubtitle: Bool
        let ringProgress: Double
        let ringColor: Color
        let isOrbiting: Bool
        let isTracingPill: Bool
        let buttonTitle: String?
        let isPrimaryButton: Bool
    }

    private var resolvedCardState: UpdateCardState {
        let emerald = Color(hex: 0x34D399)
        let coral = Color(hex: 0xF26D78)
        let mutedWhite = Color(hex: 0xF5F7FB).opacity(0.66)

        if isVisuallyTracingCheck {
            return UpdateCardState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: "Up to date",
                subtitleColor: mutedWhite,
                subtitleIsEmerald: false,
                hideSubtitle: true,
                ringProgress: 0.34,
                ringColor: Color(hex: 0xF5F7FB).opacity(0.84),
                isOrbiting: true,
                isTracingPill: true,
                buttonTitle: "Checking",
                isPrimaryButton: false
            )
        }

        switch updateChecker.status {
        case .checking:
            return UpdateCardState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: "Up to date",
                subtitleColor: mutedWhite,
                subtitleIsEmerald: false,
                hideSubtitle: true,
                ringProgress: 0.34,
                ringColor: Color(hex: 0xF5F7FB).opacity(0.84),
                isOrbiting: true,
                isTracingPill: true,
                buttonTitle: "Checking",
                isPrimaryButton: false
            )

        case .updateAvailable(let info):
            return UpdateCardState(
                title: "SteaMetal \(info.version)",
                subtitle: "Update available",
                subtitleColor: mutedWhite,
                subtitleIsEmerald: false,
                hideSubtitle: false,
                ringProgress: 1.0,
                ringColor: Color(hex: 0xF5F7FB),
                isOrbiting: false,
                isTracingPill: false,
                buttonTitle: "Update",
                isPrimaryButton: true
            )

        case .downloading(let info, let progress):
            let pct = Int((max(0.0, min(1.0, progress)) * 100.0).rounded())
            return UpdateCardState(
                title: "SteaMetal \(info.version)",
                subtitle: "Downloading · \(pct)%",
                subtitleColor: mutedWhite,
                subtitleIsEmerald: false,
                hideSubtitle: false,
                ringProgress: max(0.06, progress),
                ringColor: Color(hex: 0xF5F7FB),
                isOrbiting: false,
                isTracingPill: false,
                buttonTitle: nil,
                isPrimaryButton: false
            )

        case .verifying(let info):
            return UpdateCardState(
                title: "SteaMetal \(info.version)",
                subtitle: "Verifying SHA-256...",
                subtitleColor: mutedWhite,
                subtitleIsEmerald: false,
                hideSubtitle: false,
                ringProgress: 1.0,
                ringColor: Color(hex: 0x4EA1FF),
                isOrbiting: true,
                isTracingPill: false,
                buttonTitle: nil,
                isPrimaryButton: false
            )

        case .staged(let info, _):
            return UpdateCardState(
                title: "SteaMetal \(info.version)",
                subtitle: "Ready to install",
                subtitleColor: emerald,
                subtitleIsEmerald: true,
                hideSubtitle: false,
                ringProgress: 1.0,
                ringColor: emerald,
                isOrbiting: false,
                isTracingPill: false,
                buttonTitle: "Restart",
                isPrimaryButton: true
            )

        case .failed(let message):
            return UpdateCardState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: message,
                subtitleColor: coral,
                subtitleIsEmerald: false,
                hideSubtitle: false,
                ringProgress: 1.0,
                ringColor: coral.opacity(0.82),
                isOrbiting: false,
                isTracingPill: false,
                buttonTitle: "Retry",
                isPrimaryButton: false
            )

        case .idle, .upToDate, .offlineSilent:
            return UpdateCardState(
                title: "SteaMetal \(updateChecker.currentVersion)",
                subtitle: "Up to date",
                subtitleColor: emerald,
                subtitleIsEmerald: true,
                hideSubtitle: false,
                ringProgress: 1.0,
                ringColor: emerald.opacity(0.78),
                isOrbiting: false,
                isTracingPill: false,
                buttonTitle: "Check",
                isPrimaryButton: false
            )
        }
    }

    // MARK: - Quiet Empty Stillness Below Steam Navy Card

    private var emptyStillnessBody: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 24)

            Capsule()
                .fill(hairline)
                .frame(width: 24, height: 1.5)
                .padding(.bottom, 4)

            Text(NotificationsDrawerSpec.emptyTitle)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(mutedInk)

            Text(NotificationsDrawerSpec.emptySubtitle)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(primaryInk.opacity(0.36))

            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    // MARK: - Recent Hairline Activity Feed

    private var recentActivityFeed: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("RECENT")
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.84)
                .foregroundStyle(primaryInk.opacity(0.36))
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 6)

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
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func activityRow(_ item: NotificationActivityItem) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(softBg)
                    .frame(width: 34, height: 34)
                activityGlyph(for: item.kind)
                    .foregroundStyle(primaryInk.opacity(0.88))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .tracking(-0.18)
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)

                Text(item.subtitle)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(mutedInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(isSnapshot ? "Just now" : item.relativeTimeLabel())
                .font(.system(size: 11, weight: .regular).monospacedDigit())
                .foregroundStyle(primaryInk.opacity(0.36))
                .lineLimit(1)
        }
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func activityGlyph(for kind: NotificationActivityKind) -> some View {
        switch kind {
        case .sync:
            NotificationCheckGlyph()
                .stroke(style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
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

private struct NotificationCheckGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        path.move(to: CGPoint(x: 4.5 * sx, y: 12.5 * sy))
        path.addLine(to: CGPoint(x: 9.5 * sx, y: 17.5 * sy))
        path.addLine(to: CGPoint(x: 19.5 * sx, y: 6.5 * sy))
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
