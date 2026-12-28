import SwiftUI
import AppKit

// MARK: - Real Open-Source Gamepad Prompt SVG Loader & Renderer

/// Canonical button prompt glyphs bundled in `Resources/GamepadGlyphs/`:
/// - Xbox (Kenney Outline, CC0 1.0): `xbox_{a,b,x,y,lb,rb,home,dpad}.svg`
/// - Switch (Kenney Outline, CC0 1.0): `sw_{a,b,x,y,lb,rb,home,dpad}.svg`
/// - PlayStation face buttons (Tabler Icons PS5 Outline, MIT): `ps_{a,b,x,y}.svg`
/// - PlayStation shoulders/D-pad (Kenney Outline, CC0 1.0) + standalone PS mark (Simple Icons, CC0 1.0): `ps_{lb,rb,dpad,home}.svg`
public enum GamepadPromptGlyph: String, Sendable, CaseIterable, Identifiable {
    case a
    case b
    case x
    case y
    case lb
    case rb
    case home
    case dpad

    public var id: String { rawValue }

    public var isFaceButton: Bool {
        switch self {
        case .a, .b, .x, .y:
            return true
        case .lb, .rb, .home, .dpad:
            return false
        }
    }

    public var isBumper: Bool {
        self == .lb || self == .rb
    }
}

public enum GamepadGlyphPack {
    public static func brandPrefix(for style: ControllerPromptStyle) -> String {
        switch style {
        case .playstation:
            return "ps"
        case .nintendo:
            return "sw"
        case .xbox, .auto:
            return "xbox"
        }
    }

    public static func resourceName(glyph: GamepadPromptGlyph, style: ControllerPromptStyle) -> String {
        "\(brandPrefix(for: style))_\(glyph.rawValue)"
    }

    /// All 24 bundled glyphs (Tabler Icons PS5 Outline, Kenney Outline, and Simple Icons) are monochrome
    /// template vectors that adapt cleanly across light, Silk-White, matte obsidian, and Steam Navy surfaces.
    public static func preservesOriginalColor(glyph: GamepadPromptGlyph, style: ControllerPromptStyle) -> Bool {
        false
    }

    public static func resourceURL(glyph: GamepadPromptGlyph, style: ControllerPromptStyle) -> URL? {
        let name = resourceName(glyph: glyph, style: style)
        if let direct = Bundle.module.url(
            forResource: name,
            withExtension: "svg",
            subdirectory: "GamepadGlyphs"
        ) {
            return direct
        }
        return Bundle.module.url(forResource: name, withExtension: "svg")
    }

    /// Optical frame sizing matching the locked Console Mode & Desktop Entry prototype proportions.
    public static func opticalSize(glyph: GamepadPromptGlyph, style: ControllerPromptStyle, baseSize: CGFloat) -> CGSize {
        if style == .playstation && glyph.isFaceButton {
            let side = (baseSize * 1.12).rounded()
            return CGSize(width: side, height: side)
        }
        if style == .playstation && glyph == .home {
            return CGSize(width: (baseSize * 1.05).rounded(), height: (baseSize * 0.90).rounded())
        }
        if glyph.isBumper {
            let side = (baseSize * 1.48).rounded()
            return CGSize(width: side, height: side)
        }
        let side = (baseSize * 1.32).rounded()
        return CGSize(width: side, height: side)
    }
}

@MainActor
public final class GamepadGlyphCache {
    public static let shared = GamepadGlyphCache()
    private var cache: [String: NSImage] = [:]

    private init() {}

    public func image(glyph: GamepadPromptGlyph, style: ControllerPromptStyle) -> NSImage? {
        let key = GamepadGlyphPack.resourceName(glyph: glyph, style: style)
        if let cached = cache[key] {
            return cached
        }
        guard let url = GamepadGlyphPack.resourceURL(glyph: glyph, style: style),
              let image = NSImage(contentsOf: url) else {
            return nil
        }
        image.isTemplate = !GamepadGlyphPack.preservesOriginalColor(glyph: glyph, style: style)
        cache[key] = image
        return image
    }
}

/// Renders a real bundled open-source gamepad SVG prompt at crisp Retina resolution.
/// All 24 monochrome Tabler PS5 Outline, Kenney Outline, and Simple Icons SVGs adapt cleanly
/// to dark, light, Silk-White, matte obsidian, and Steam Navy surfaces via template tinting.
public struct GamepadGlyphView: View {
    public let glyph: GamepadPromptGlyph
    public let style: ControllerPromptStyle
    public let size: CGFloat
    public let onLightSurface: Bool
    public let lightSurfaceTint: Color
    public let darkSurfaceTint: Color

    public init(
        glyph: GamepadPromptGlyph,
        style: ControllerPromptStyle,
        size: CGFloat = 20,
        onLightSurface: Bool = false,
        lightSurfaceTint: Color = Color(hex: 0x08090C),
        darkSurfaceTint: Color = Color(hex: 0xF5F7FB)
    ) {
        self.glyph = glyph
        self.style = style
        self.size = size
        self.onLightSurface = onLightSurface
        self.lightSurfaceTint = lightSurfaceTint
        self.darkSurfaceTint = darkSurfaceTint
    }

    public var body: some View {
        let optical = GamepadGlyphPack.opticalSize(glyph: glyph, style: style, baseSize: size)
        let preserveColor = GamepadGlyphPack.preservesOriginalColor(glyph: glyph, style: style)

        Group {
            if let nsImage = GamepadGlyphCache.shared.image(glyph: glyph, style: style) {
                if preserveColor {
                    Image(nsImage: nsImage)
                        .renderingMode(.original)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Image(nsImage: nsImage)
                        .renderingMode(.template)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .foregroundStyle(onLightSurface ? lightSurfaceTint : darkSurfaceTint)
                }
            } else {
                Text(fallbackLabel)
                    .font(.system(size: max(10, size * 0.58), weight: .semibold, design: .rounded))
                    .foregroundStyle(onLightSurface ? lightSurfaceTint : darkSurfaceTint)
            }
        }
        .frame(width: optical.width, height: optical.height)
        .accessibilityHidden(true)
    }

    private var fallbackLabel: String {
        switch glyph {
        case .a: return style == .playstation ? "×" : (style == .nintendo ? "B" : "A")
        case .b: return style == .playstation ? "○" : (style == .nintendo ? "A" : "B")
        case .x: return style == .playstation ? "□" : (style == .nintendo ? "Y" : "X")
        case .y: return style == .playstation ? "△" : (style == .nintendo ? "X" : "Y")
        case .lb: return style == .playstation ? "L1" : (style == .nintendo ? "L" : "LB")
        case .rb: return style == .playstation ? "R1" : (style == .nintendo ? "R" : "RB")
        case .home: return style == .playstation ? "PS" : (style == .nintendo ? "Home" : "Guide")
        case .dpad: return "D-Pad"
        }
    }
}

// MARK: - Locked 01 Magic Keycap Outline (Console Mode Keyboard Fallback When No Controller Is Connected)

public enum ConsolePromptInputMode: Sendable, Equatable {
    case gamepad(ControllerPromptStyle)
    case keyboard

    public var isKeyboard: Bool {
        if case .keyboard = self { return true }
        return false
    }
}

public enum ConsoleKeyboardPromptGlyph: String, Sendable, CaseIterable, Equatable, Identifiable {
    case previousTab
    case nextTab
    case confirm
    case check
    case menu
    case back
    case exitConsole
    case desktopShortcut
    case browseHorizontal
    case navigateVertical

    public var id: String { rawValue }

    public var keyLabel: String {
        switch self {
        case .previousTab: return "["
        case .nextTab: return "]"
        case .confirm: return "Return"
        case .check: return "I"
        case .menu: return "M"
        case .back, .exitConsole: return "Esc"
        case .desktopShortcut: return "⇧⌘C"
        case .browseHorizontal: return "← →"
        case .navigateVertical: return "↑ ↓"
        }
    }

    public var isWideKeycap: Bool {
        switch self {
        case .back, .exitConsole, .desktopShortcut:
            return true
        default:
            return false
        }
    }

    public static func from(
        gamepadGlyph: GamepadPromptGlyph,
        verticalArrows: Bool = false,
        useDesktopShortcut: Bool = false
    ) -> ConsoleKeyboardPromptGlyph {
        switch gamepadGlyph {
        case .lb: return .previousTab
        case .rb: return .nextTab
        case .a: return .confirm
        case .b: return .back
        case .x: return .check
        case .y: return .menu
        case .dpad: return verticalArrows ? .navigateVertical : .browseHorizontal
        case .home: return useDesktopShortcut ? .desktopShortcut : .exitConsole
        }
    }
}

public enum MagicKeycapOutlineSpec {
    public static let regularHeight: CGFloat = 21.0
    public static let regularMinWidth: CGFloat = 21.0
    public static let regularWideMinWidth: CGFloat = 28.0
    public static let regularCornerRadius: CGFloat = 5.5
    public static let regularBorderWidth: CGFloat = 1.45

    public static let compactHeight: CGFloat = 18.0
    public static let compactMinWidth: CGFloat = 18.0
    public static let compactWideMinWidth: CGFloat = 25.0
    public static let compactCornerRadius: CGFloat = 5.0
    public static let compactBorderWidth: CGFloat = 1.3

    public static let pairSpacing: CGFloat = 3.0
}

/// Locked `01 · Magic Keycap Outline`: pure rounded-square keycap outline matching Tabler PS5 Outline stroke weight.
public struct KeyboardKeycapPromptView: View {
    public let glyph: ConsoleKeyboardPromptGlyph
    public let compact: Bool
    public let onLightSurface: Bool
    public let customInk: Color?

    public init(
        glyph: ConsoleKeyboardPromptGlyph,
        compact: Bool = false,
        onLightSurface: Bool = false,
        customInk: Color? = nil
    ) {
        self.glyph = glyph
        self.compact = compact
        self.onLightSurface = onLightSurface
        self.customInk = customInk
    }

    private var height: CGFloat {
        compact ? MagicKeycapOutlineSpec.compactHeight : MagicKeycapOutlineSpec.regularHeight
    }

    private var cornerRadius: CGFloat {
        compact ? MagicKeycapOutlineSpec.compactCornerRadius : MagicKeycapOutlineSpec.regularCornerRadius
    }

    private var borderWidth: CGFloat {
        compact ? MagicKeycapOutlineSpec.compactBorderWidth : MagicKeycapOutlineSpec.regularBorderWidth
    }

    private var inkColor: Color {
        if let customInk { return customInk }
        if onLightSurface { return Color(hex: 0x080B10) }
        return compact ? Color(hex: 0xF5F7FB, opacity: 0.82) : Color(hex: 0xF5F7FB)
    }

    private var borderColor: Color {
        if let customInk { return customInk.opacity(compact ? 0.64 : 0.82) }
        if onLightSurface { return Color(hex: 0x080B10, opacity: 0.78) }
        return compact ? Color(hex: 0xF5F7FB, opacity: 0.54) : Color(hex: 0xF5F7FB, opacity: 0.84)
    }

    public var body: some View {
        Group {
            switch glyph {
            case .browseHorizontal:
                HStack(spacing: MagicKeycapOutlineSpec.pairSpacing) {
                    singleKeycap {
                        KeycapArrowShape(direction: .left)
                            .stroke(inkColor, style: StrokeStyle(lineWidth: compact ? 1.35 : 1.5, lineCap: .round, lineJoin: .round))
                            .frame(width: compact ? 8.5 : 9.5, height: compact ? 8.5 : 9.5)
                    }
                    singleKeycap {
                        KeycapArrowShape(direction: .right)
                            .stroke(inkColor, style: StrokeStyle(lineWidth: compact ? 1.35 : 1.5, lineCap: .round, lineJoin: .round))
                            .frame(width: compact ? 8.5 : 9.5, height: compact ? 8.5 : 9.5)
                    }
                }

            case .navigateVertical:
                HStack(spacing: MagicKeycapOutlineSpec.pairSpacing) {
                    singleKeycap {
                        KeycapArrowShape(direction: .up)
                            .stroke(inkColor, style: StrokeStyle(lineWidth: compact ? 1.35 : 1.5, lineCap: .round, lineJoin: .round))
                            .frame(width: compact ? 8.5 : 9.5, height: compact ? 8.5 : 9.5)
                    }
                    singleKeycap {
                        KeycapArrowShape(direction: .down)
                            .stroke(inkColor, style: StrokeStyle(lineWidth: compact ? 1.35 : 1.5, lineCap: .round, lineJoin: .round))
                            .frame(width: compact ? 8.5 : 9.5, height: compact ? 8.5 : 9.5)
                    }
                }

            case .confirm:
                singleKeycap {
                    KeycapReturnShape()
                        .stroke(inkColor, style: StrokeStyle(lineWidth: compact ? 1.35 : 1.55, lineCap: .round, lineJoin: .round))
                        .frame(width: compact ? 9.5 : 11.0, height: compact ? 8.5 : 9.5)
                }

            default:
                singleKeycap(isWide: glyph.isWideKeycap) {
                    Text(glyph.keyLabel)
                        .font(.system(size: compact ? 10.0 : 11.0, weight: .semibold, design: .rounded))
                        .tracking(-0.1)
                        .foregroundStyle(inkColor)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func singleKeycap<Content: View>(isWide: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        let minW: CGFloat = {
            if isWide {
                return compact ? MagicKeycapOutlineSpec.compactWideMinWidth : MagicKeycapOutlineSpec.regularWideMinWidth
            }
            return compact ? MagicKeycapOutlineSpec.compactMinWidth : MagicKeycapOutlineSpec.regularMinWidth
        }()
        let hPad: CGFloat = isWide ? (compact ? 5.0 : 6.0) : (compact ? 4.0 : 5.0)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return content()
            .padding(.horizontal, hPad)
            .frame(minWidth: minW, minHeight: height, maxHeight: height)
            .overlay(shape.strokeBorder(borderColor, lineWidth: borderWidth))
    }
}

/// Unified Console Mode prompt renderer switching seamlessly between native controller SVGs and locked `01 · Magic Keycap Outline`.
public struct ConsoleInputPromptView: View {
    public let glyph: GamepadPromptGlyph
    public let inputMode: ConsolePromptInputMode
    public let size: CGFloat
    public let onLightSurface: Bool
    public let compactKeyboard: Bool
    public let verticalArrows: Bool
    public let useDesktopShortcut: Bool
    public let lightSurfaceTint: Color
    public let darkSurfaceTint: Color

    public init(
        glyph: GamepadPromptGlyph,
        inputMode: ConsolePromptInputMode,
        size: CGFloat = 20,
        onLightSurface: Bool = false,
        compactKeyboard: Bool = false,
        verticalArrows: Bool = false,
        useDesktopShortcut: Bool = false,
        lightSurfaceTint: Color = Color(hex: 0x08090C),
        darkSurfaceTint: Color = Color(hex: 0xF5F7FB)
    ) {
        self.glyph = glyph
        self.inputMode = inputMode
        self.size = size
        self.onLightSurface = onLightSurface
        self.compactKeyboard = compactKeyboard
        self.verticalArrows = verticalArrows
        self.useDesktopShortcut = useDesktopShortcut
        self.lightSurfaceTint = lightSurfaceTint
        self.darkSurfaceTint = darkSurfaceTint
    }

    public var body: some View {
        switch inputMode {
        case .gamepad(let style):
            GamepadGlyphView(
                glyph: glyph,
                style: style,
                size: size,
                onLightSurface: onLightSurface,
                lightSurfaceTint: lightSurfaceTint,
                darkSurfaceTint: darkSurfaceTint
            )
        case .keyboard:
            KeyboardKeycapPromptView(
                glyph: ConsoleKeyboardPromptGlyph.from(
                    gamepadGlyph: glyph,
                    verticalArrows: verticalArrows,
                    useDesktopShortcut: useDesktopShortcut
                ),
                compact: compactKeyboard,
                onLightSurface: onLightSurface,
                customInk: onLightSurface
                    ? (lightSurfaceTint == Color(hex: 0x08090C) ? nil : lightSurfaceTint)
                    : (darkSurfaceTint == Color(hex: 0xF5F7FB) ? nil : darkSurfaceTint)
            )
        }
    }
}

/// Crisp Mac keyboard vector icon for Console Mode HUD & `[M]enu` when no game controller is connected.
public struct ConsoleKeyboardIconView: View {
    public let size: CGFloat

    public init(size: CGFloat = 16) {
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height)
            let sx = s / 24.0
            let sy = s / 24.0
            let ox = (canvasSize.width - s) * 0.5
            let oy = (canvasSize.height - s) * 0.5
            let strokeW = 1.75 * min(sx, sy)

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: ox + x * sx, y: oy + y * sy)
            }

            let frame = Path(
                roundedRect: CGRect(x: ox + 2.5 * sx, y: oy + 5.5 * sy, width: 19.0 * sx, height: 13.0 * sy),
                cornerRadius: 3.0 * min(sx, sy)
            )
            context.stroke(frame, with: .foreground, style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round))

            // Top key dots
            let dotR = 0.9 * min(sx, sy)
            for kx in [6.5, 10.1, 13.9, 17.5] as [CGFloat] {
                let c = pt(kx, 10.0)
                context.fill(
                    Path(ellipseIn: CGRect(x: c.x - dotR, y: c.y - dotR, width: dotR * 2, height: dotR * 2)),
                    with: .foreground
                )
            }

            // Spacebar stroke
            var bar = Path()
            bar.move(to: pt(8.0, 14.5))
            bar.addLine(to: pt(16.0, 14.5))
            context.stroke(bar, with: .foreground, style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct KeycapReturnShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 12.0
        let sy = rect.height / 10.0
        var path = Path()
        // Stem down from top-right, turning left into arrow shaft
        path.move(to: CGPoint(x: 10.2 * sx, y: 1.5 * sy))
        path.addLine(to: CGPoint(x: 10.2 * sx, y: 5.5 * sy))
        path.addQuadCurve(to: CGPoint(x: 8.6 * sx, y: 7.0 * sy), control: CGPoint(x: 10.2 * sx, y: 7.0 * sy))
        path.addLine(to: CGPoint(x: 2.0 * sx, y: 7.0 * sy))
        // Left-pointing arrowhead
        path.move(to: CGPoint(x: 4.4 * sx, y: 4.5 * sy))
        path.addLine(to: CGPoint(x: 1.8 * sx, y: 7.0 * sy))
        path.addLine(to: CGPoint(x: 4.4 * sx, y: 9.4 * sy))
        return path
    }
}

private enum KeycapArrowDirection {
    case left, right, up, down
}

private struct KeycapArrowShape: Shape {
    let direction: KeycapArrowDirection

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 10.0
        let sy = rect.height / 10.0
        var path = Path()
        switch direction {
        case .left:
            path.move(to: CGPoint(x: 8.2 * sx, y: 5.0 * sy))
            path.addLine(to: CGPoint(x: 1.8 * sx, y: 5.0 * sy))
            path.move(to: CGPoint(x: 4.6 * sx, y: 2.2 * sy))
            path.addLine(to: CGPoint(x: 1.8 * sx, y: 5.0 * sy))
            path.addLine(to: CGPoint(x: 4.6 * sx, y: 7.8 * sy))
        case .right:
            path.move(to: CGPoint(x: 1.8 * sx, y: 5.0 * sy))
            path.addLine(to: CGPoint(x: 8.2 * sx, y: 5.0 * sy))
            path.move(to: CGPoint(x: 5.4 * sx, y: 2.2 * sy))
            path.addLine(to: CGPoint(x: 8.2 * sx, y: 5.0 * sy))
            path.addLine(to: CGPoint(x: 5.4 * sx, y: 7.8 * sy))
        case .up:
            path.move(to: CGPoint(x: 5.0 * sx, y: 8.2 * sy))
            path.addLine(to: CGPoint(x: 5.0 * sx, y: 1.8 * sy))
            path.move(to: CGPoint(x: 2.2 * sx, y: 4.6 * sy))
            path.addLine(to: CGPoint(x: 5.0 * sx, y: 1.8 * sy))
            path.addLine(to: CGPoint(x: 7.8 * sx, y: 4.6 * sy))
        case .down:
            path.move(to: CGPoint(x: 5.0 * sx, y: 1.8 * sy))
            path.addLine(to: CGPoint(x: 5.0 * sx, y: 8.2 * sy))
            path.move(to: CGPoint(x: 2.2 * sx, y: 5.4 * sy))
            path.addLine(to: CGPoint(x: 5.0 * sx, y: 8.2 * sy))
            path.addLine(to: CGPoint(x: 7.8 * sx, y: 5.4 * sy))
        }
        return path
    }
}
