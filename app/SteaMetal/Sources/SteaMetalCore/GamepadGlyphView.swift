import SwiftUI
import AppKit

// MARK: - Real Open-Source Gamepad Prompt SVG Loader & Renderer

/// Canonical button prompt glyphs bundled in `Resources/GamepadGlyphs/`:
/// - Xbox (Kenney Outline, CC0 1.0): `xbox_{a,b,x,y,lb,rb,home,dpad}.svg`
/// - Switch (Kenney Outline, CC0 1.0): `sw_{a,b,x,y,lb,rb,home,dpad}.svg`
/// - PlayStation face buttons (AL2009man Matte, MIT): `ps_{a,b,x,y}.svg`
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

    /// AL2009man Matte PlayStation face buttons are full-color dark matte discs with colored symbols
    /// and must always render with `.original` mode (never monochrome inverted).
    public static func preservesOriginalColor(glyph: GamepadPromptGlyph, style: ControllerPromptStyle) -> Bool {
        style == .playstation && glyph.isFaceButton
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
        if preservesOriginalColor(glyph: glyph, style: style) {
            let side = (baseSize * 1.04).rounded()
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
/// Monochrome Kenney Outline and Simple Icons SVGs adapt cleanly to light/silk-white surfaces;
/// AL2009man Matte PlayStation face buttons preserve their authentic dark matte discs and colored symbols.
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
