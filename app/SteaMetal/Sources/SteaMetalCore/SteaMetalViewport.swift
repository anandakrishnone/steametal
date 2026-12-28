import SwiftUI

public struct SteaMetalViewport: Sendable, Equatable {
    public static let referenceDesktopSize = CGSize(width: 1200, height: 780)
    public static let referenceConsoleSize = CGSize(width: 1440, height: 900)
    public static let `default` = SteaMetalViewport(size: referenceDesktopSize)

    public let size: CGSize

    public init(size: CGSize = SteaMetalViewport.referenceDesktopSize) {
        if size.width > 1 && size.height > 1 {
            self.size = size
        } else {
            self.size = Self.referenceDesktopSize
        }
    }

    public static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }

    /// Proportional Desktop UI scale (1.0 at the default 1200x780 window).
    public var scale: CGFloat {
        Self.clamp(
            min(size.width / Self.referenceDesktopSize.width, size.height / Self.referenceDesktopSize.height),
            0.84,
            1.26
        )
    }

    /// Proportional Console Mode scale (1.0 at 1440x900).
    public var consoleScale: CGFloat {
        Self.clamp(
            min(size.width / Self.referenceConsoleSize.width, size.height / Self.referenceConsoleSize.height),
            0.80,
            1.38
        )
    }

    /// Responsive outer horizontal margin across compact, laptop, and ultrawide screens.
    public var horizontalPadding: CGFloat {
        Self.clamp(size.width * 0.038, 28, 76)
    }

    /// Adaptive Desktop top navigation width.
    public var headerMaxWidth: CGFloat {
        min(max(320, size.width - horizontalPadding * 2), 1840)
    }

    /// Adaptive primary Desktop stage width (Performance, All Games, wide stages).
    public var contentMaxWidth: CGFloat {
        min(max(320, size.width - horizontalPadding * 2), 1680)
    }

    /// Proportional System editorial column width.
    public var editorialMaxWidth: CGFloat {
        min(
            max(320, size.width - horizontalPadding * 2),
            (540 * Self.clamp(scale, 0.90, 1.24)).rounded()
        )
    }

    /// Adaptive side drawer width for Controllers and Notifications panels.
    public var drawerWidth: CGFloat {
        min(
            max(300, (372 * Self.clamp(scale, 0.90, 1.16)).rounded()),
            max(280, size.width - 48)
        )
    }

    /// Safe uniform fit scale for centered modal overlays so they never clip on compact windows
    /// and enlarge proportionally on large external displays.
    public func modalFitScale(baseSize: CGSize) -> CGFloat {
        guard baseSize.width > 0 && baseSize.height > 0 else { return 1.0 }
        let availableWidth = max(1, size.width - 48)
        let availableHeight = max(1, size.height - 48)
        let preferred = Self.clamp(scale, 0.94, 1.20)
        let raw = min(preferred, availableWidth / baseSize.width, availableHeight / baseSize.height)
        return Self.clamp(raw, 0.65, 1.22)
    }

    /// Responsive All Games grid column count for a given available width.
    public static func allGamesColumns(for width: CGFloat) -> Int {
        if width < 680 {
            return 2
        } else if width < 980 {
            return 3
        } else if width < 1360 {
            return 4
        } else if width < 1760 {
            return 5
        } else {
            return 6
        }
    }

    /// Console Mode horizontal edge padding scaled proportionally to display size.
    public var consoleEdgePadding: CGFloat {
        (36 * Self.clamp(consoleScale, 0.85, 1.35)).rounded()
    }

    /// Spacing between Console Mode cinema shelf tiles.
    public var consoleShelfSpacing: CGFloat {
        14 * consoleScale
    }

    /// Exact 1/6th shelf tile width across the live monitor width (consistent for sparse and full libraries).
    public func consoleShelfTileWidth(forCount count: Int) -> CGFloat {
        _ = count
        let usable = size.width - consoleEdgePadding * 2 - CGFloat(5) * consoleShelfSpacing
        return max(120, usable / 6.0)
    }
}

private struct SteaMetalViewportKey: EnvironmentKey {
    static let defaultValue: SteaMetalViewport = .default
}

public extension EnvironmentValues {
    var steametalViewport: SteaMetalViewport {
        get { self[SteaMetalViewportKey.self] }
        set { self[SteaMetalViewportKey.self] = newValue }
    }
}
