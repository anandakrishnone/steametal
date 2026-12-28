#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation

// Renders SteaMetal's locked macOS AppIcon.iconset (16..1024px) and locked
// `03 · Twin Silk Streams` Steam Navy DMG Retina backdrops (1x 660x384 & 2x 1320x768).
// Usage: swift scripts/render-dmg-assets.swift <output-dir>

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift render-dmg-assets.swift <output-dir>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconsetDir = outDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func makeBitmap(width: Int, height: Int) -> NSBitmapImageRep {
    NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
}

func writePNG(_ rep: NSBitmapImageRep, to url: URL) throws {
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "SteaMetalDMG", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encode failed"])
    }
    try data.write(to: url)
}

// MARK: - Canonical Locked SteaMetal Vector Paths (120x120 space)

func makeLeftDiscPillar() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 10, y: 132))
    p.addLine(to: CGPoint(x: 10, y: 29))
    p.addLine(to: CGPoint(x: 38.4, y: 29))
    p.addCurve(to: CGPoint(x: 43.7, y: 32.3), control1: CGPoint(x: 40.7, y: 29), control2: CGPoint(x: 42.6, y: 30.2))
    p.addLine(to: CGPoint(x: 61.5, y: 67.5))
    p.addLine(to: CGPoint(x: 50.5, y: 82))
    p.addLine(to: CGPoint(x: 40, y: 57.5))
    p.addLine(to: CGPoint(x: 40, y: 132))
    p.closeSubpath()
    return p
}

func makeRightDiscPillar() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 67.6, y: 37.6))
    p.addLine(to: CGPoint(x: 71.8, y: 30.8))
    p.addCurve(to: CGPoint(x: 75.5, y: 29), control1: CGPoint(x: 72.7, y: 29.6), control2: CGPoint(x: 74.0, y: 29))
    p.addLine(to: CGPoint(x: 110, y: 29))
    p.addLine(to: CGPoint(x: 110, y: 132))
    p.addLine(to: CGPoint(x: 80, y: 132))
    p.addLine(to: CGPoint(x: 80, y: 58.5))
    p.closeSubpath()
    return p
}

func makeGlyphLeftPillar() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 24, y: 86.2))
    p.addLine(to: CGPoint(x: 24, y: 33.8))
    p.addCurve(to: CGPoint(x: 29.2, y: 29), control1: CGPoint(x: 24, y: 30.8), control2: CGPoint(x: 26.2, y: 29))
    p.addLine(to: CGPoint(x: 38.4, y: 29))
    p.addCurve(to: CGPoint(x: 43.7, y: 32.3), control1: CGPoint(x: 40.7, y: 29), control2: CGPoint(x: 42.6, y: 30.2))
    p.addLine(to: CGPoint(x: 61.5, y: 67.5))
    p.addLine(to: CGPoint(x: 50.5, y: 82))
    p.addLine(to: CGPoint(x: 40, y: 57.5))
    p.addLine(to: CGPoint(x: 40, y: 86.2))
    p.addCurve(to: CGPoint(x: 35.2, y: 91), control1: CGPoint(x: 40, y: 89.0), control2: CGPoint(x: 37.8, y: 91))
    p.addLine(to: CGPoint(x: 28.8, y: 91))
    p.addCurve(to: CGPoint(x: 24, y: 86.2), control1: CGPoint(x: 26.2, y: 91), control2: CGPoint(x: 24, y: 89.0))
    p.closeSubpath()
    return p
}

func makeGlyphRightPillar() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 67.6, y: 37.6))
    p.addLine(to: CGPoint(x: 71.8, y: 30.8))
    p.addCurve(to: CGPoint(x: 75.5, y: 29), control1: CGPoint(x: 72.7, y: 29.6), control2: CGPoint(x: 74.0, y: 29))
    p.addLine(to: CGPoint(x: 91.2, y: 29))
    p.addCurve(to: CGPoint(x: 96, y: 33.8), control1: CGPoint(x: 94.0, y: 29), control2: CGPoint(x: 96, y: 31.0))
    p.addLine(to: CGPoint(x: 96, y: 86.2))
    p.addCurve(to: CGPoint(x: 91.2, y: 91), control1: CGPoint(x: 96, y: 89.0), control2: CGPoint(x: 93.8, y: 91))
    p.addLine(to: CGPoint(x: 84.8, y: 91))
    p.addCurve(to: CGPoint(x: 80, y: 86.2), control1: CGPoint(x: 82.2, y: 91), control2: CGPoint(x: 80, y: 89.0))
    p.addLine(to: CGPoint(x: 80, y: 58.5))
    p.closeSubpath()
    return p
}

func makeCrankPath() -> CGPath {
    let p = CGMutablePath()
    p.addEllipse(in: CGRect(x: 58.2 - 14.0, y: 76.8 - 14.0, width: 28.0, height: 28.0))
    p.addEllipse(in: CGRect(x: 75.2 - 10.2, y: 49.2 - 10.2, width: 20.4, height: 20.4))
    p.move(to: CGPoint(x: 49.4, y: 71.4))
    p.addQuadCurve(to: CGPoint(x: 68.8, y: 45.2), control: CGPoint(x: 60.2, y: 59.2))
    p.addLine(to: CGPoint(x: 81.6, y: 53.0))
    p.addQuadCurve(to: CGPoint(x: 67.2, y: 82.0), control: CGPoint(x: 73.6, y: 67.2))
    p.closeSubpath()
    return p
}

let discLeft = makeLeftDiscPillar()
let discRight = makeRightDiscPillar()
let glyphLeft = makeGlyphLeftPillar()
let glyphRight = makeGlyphRightPillar()
let crankPath = makeCrankPath()

func drawBrandGlyph(in ctx: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor, alpha: CGFloat) {
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.translateBy(x: x, y: y)
    let scale = size / 88.0
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: -16, y: -20)

    // Outer M pillars with 6.8pt halo cutout around piston crank
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setFillColor(color)
    ctx.addPath(glyphLeft)
    ctx.addPath(glyphRight)
    ctx.fillPath()
    ctx.setBlendMode(.destinationOut)
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    ctx.addPath(crankPath)
    ctx.fillPath()
    ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    ctx.setLineWidth(6.8)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(crankPath)
    ctx.strokePath()
    ctx.endTransparencyLayer()

    // Floating Steam crank with joint holes & center dot
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setBlendMode(.normal)
    ctx.setFillColor(color)
    ctx.addPath(crankPath)
    ctx.fillPath()
    ctx.setBlendMode(.destinationOut)
    ctx.fillEllipse(in: CGRect(x: 58.2 - 6.2, y: 76.8 - 6.2, width: 12.4, height: 12.4))
    ctx.fillEllipse(in: CGRect(x: 75.2 - 6.4, y: 49.2 - 6.4, width: 12.8, height: 12.8))
    ctx.setBlendMode(.normal)
    ctx.setFillColor(color)
    ctx.fillEllipse(in: CGRect(x: 75.2 - 3.4, y: 49.2 - 3.4, width: 6.8, height: 6.8))
    ctx.endTransparencyLayer()

    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

// MARK: - 1. Render AppIcon.iconset (Canonical Pure Round 1.07x SteaMetal Disc)

func renderAppIcon(pixelSize: Int) -> NSBitmapImageRep {
    let rep = makeBitmap(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let sz = CGFloat(pixelSize)
    ctx.translateBy(x: 0, y: sz)
    ctx.scaleBy(x: 1, y: -1)

    let iconSide = sz * (840.0 / 1024.0)
    let offset = (sz - iconSide) * 0.5
    let unit = iconSide / 120.0

    // Authentic subtle macOS Finder drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -sz * 0.0175),
        blur: sz * 0.033,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.40)
    )
    let outerDisc = CGRect(
        x: offset + (60 - 58.2) * unit,
        y: offset + (60 - 58.2) * unit,
        width: 116.4 * unit,
        height: 116.4 * unit
    )
    ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0))
    ctx.fillEllipse(in: outerDisc)
    ctx.restoreGState()

    ctx.translateBy(x: offset, y: offset)
    ctx.scaleBy(x: unit, y: unit)

    let discRect = CGRect(x: 60 - 58.2, y: 60 - 58.2, width: 116.4, height: 116.4)
    let discPath = CGPath(ellipseIn: discRect, transform: nil)

    ctx.saveGState()
    ctx.addPath(discPath)
    ctx.clip()

    let cs = CGColorSpaceCreateDeviceRGB()
    let grad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0x1B / 255.0, green: 0x1E / 255.0, blue: 0x26 / 255.0, alpha: 1.0),
            CGColor(red: 0x0C / 255.0, green: 0x0E / 255.0, blue: 0x13 / 255.0, alpha: 1.0)
        ] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: 16, y: 8),
        end: CGPoint(x: 104, y: 112),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    let zoomScale: CGFloat = 1.07
    let ratio: CGFloat = 58.2 / 46.5
    let innerScale = zoomScale * ratio
    let ty = min(2.5, 43.5 - 30.8 * zoomScale) * ratio

    ctx.translateBy(x: 60, y: 60 + ty)
    ctx.scaleBy(x: innerScale, y: innerScale)
    ctx.translateBy(x: -60, y: -60)

    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setFillColor(CGColor(red: 0xCA / 255.0, green: 0xD0 / 255.0, blue: 0xDC / 255.0, alpha: 1.0))
    ctx.addPath(discLeft)
    ctx.addPath(discRight)
    ctx.fillPath()
    ctx.setBlendMode(.destinationOut)
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    ctx.addPath(crankPath)
    ctx.fillPath()
    ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    ctx.setLineWidth(6.8)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(crankPath)
    ctx.strokePath()
    ctx.endTransparencyLayer()

    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setBlendMode(.normal)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.addPath(crankPath)
    ctx.fillPath()
    ctx.setBlendMode(.destinationOut)
    ctx.fillEllipse(in: CGRect(x: 58.2 - 6.2, y: 76.8 - 6.2, width: 12.4, height: 12.4))
    ctx.fillEllipse(in: CGRect(x: 75.2 - 6.4, y: 49.2 - 6.4, width: 12.8, height: 12.8))
    ctx.setBlendMode(.normal)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: 75.2 - 3.4, y: 49.2 - 3.4, width: 6.8, height: 6.8))
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.setLineWidth(1.8)
    ctx.addPath(discPath)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let iconSpecs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in iconSpecs {
    let rep = renderAppIcon(pixelSize: px)
    try writePNG(rep, to: iconsetDir.appendingPathComponent(filename))
}

// MARK: - 2. Render Locked `03 · Twin Silk Streams` Steam Navy DMG Backdrop (1x & 2x Retina)

func drawCenteredText(
    in ctx: CGContext,
    text: String,
    x: CGFloat,
    y: CGFloat,
    fontSize: CGFloat,
    weight: NSFont.Weight,
    rounded: Bool,
    tracking: CGFloat,
    color: NSColor,
    alignCenter: Bool = true
) {
    let baseFont = NSFont.systemFont(ofSize: fontSize, weight: weight)
    let font: NSFont
    if rounded, let desc = baseFont.fontDescriptor.withDesign(.rounded), let rf = NSFont(descriptor: desc, size: fontSize) {
        font = rf
    } else {
        font = baseFont
    }
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .kern: tracking
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    let bounds = CTLineGetBoundsWithOptions(line, [])
    ctx.saveGState()
    // Flip back to upright CoreText coordinate space around baseline
    let drawX = alignCenter ? (x - bounds.width * 0.5) : x
    ctx.translateBy(x: drawX, y: y)
    ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = .zero
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func renderTwinSilkStreamsBackdrop(scale: Int) -> NSBitmapImageRep {
    let wPt: CGFloat = 660
    let hPt: CGFloat = 384
    let rep = makeBitmap(width: Int(wPt) * scale, height: Int(hPt) * scale)

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    ctx.translateBy(x: 0, y: hPt)
    ctx.scaleBy(x: 1, y: -1)

    let cs = CGColorSpaceCreateDeviceRGB()

    // 1. Serene Steam Navy Radial Studio Field (#1B3457 -> #13243D -> #0B1524)
    let fieldGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0x1B / 255.0, green: 0x34 / 255.0, blue: 0x57 / 255.0, alpha: 1.0),
            CGColor(red: 0x13 / 255.0, green: 0x24 / 255.0, blue: 0x3D / 255.0, alpha: 1.0),
            CGColor(red: 0x0B / 255.0, green: 0x15 / 255.0, blue: 0x24 / 255.0, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 0.56, 1.0]
    )!
    ctx.drawRadialGradient(
        fieldGrad,
        startCenter: CGPoint(x: wPt * 0.5, y: hPt * 0.22),
        startRadius: 0,
        endCenter: CGPoint(x: wPt * 0.5, y: hPt * 0.22),
        endRadius: wPt * 0.78,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // 2. Whisper-Soft Blind-Embossed Monumental SteaMetal M Piston Watermark
    drawBrandGlyph(
        in: ctx,
        x: -38,
        y: 66,
        size: 336,
        color: CGColor(red: 1, green: 1, blue: 1, alpha: 1),
        alpha: 0.026
    )

    // 3. Twin Silk Streams (Two Intertwining 6-Strand Curvilinear S-Ribbons with Soft Edge Fade)
    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for i in 0..<6 {
        let t = CGFloat(i) / 5.0
        let bell = sin(t * .pi)
        let op1 = 0.030 + 0.075 * bell
        let off = (CGFloat(i) - 2.5) * 9.5

        // Primary upward-sweeping ribbon (cubic + smooth cubic S-curve matching SVG exactly)
        let p1 = CGMutablePath()
        p1.move(to: CGPoint(x: -24, y: 292 + off * 1.1))
        let cp2_1 = CGPoint(x: 245, y: 118 + off * 1.3)
        let end1 = CGPoint(x: 425, y: 128 + off * 0.9)
        p1.addCurve(to: end1, control1: CGPoint(x: 150, y: 268 + off * 0.7), control2: cp2_1)
        let reflected1 = CGPoint(x: 2 * end1.x - cp2_1.x, y: 2 * end1.y - cp2_1.y)
        p1.addCurve(to: CGPoint(x: 684, y: 196 + off * 0.8), control1: reflected1, control2: CGPoint(x: 600, y: 222 + off))

        ctx.setStrokeColor(CGColor(red: 0xDC / 255.0, green: 0xE9 / 255.0, blue: 1.0, alpha: op1))
        ctx.setLineWidth(0.85)
        ctx.addPath(p1)
        ctx.strokePath()

        // Secondary counter-ribbon
        let off2 = (CGFloat(i) - 2.5) * 11.0
        let p2 = CGMutablePath()
        p2.move(to: CGPoint(x: -24, y: 112 + off2))
        let cp2_2 = CGPoint(x: 315, y: 272 + off2 * 0.8)
        let end2 = CGPoint(x: 495, y: 258 + off2)
        p2.addCurve(to: end2, control1: CGPoint(x: 165, y: 92 + off2 * 1.2), control2: cp2_2)
        let reflected2 = CGPoint(x: 2 * end2.x - cp2_2.x, y: 2 * end2.y - cp2_2.y)
        p2.addCurve(to: CGPoint(x: 684, y: 168 + off2), control1: reflected2, control2: CGPoint(x: 620, y: 182 + off2 * 0.7))

        ctx.setStrokeColor(CGColor(red: 0xC9 / 255.0, green: 0xDD / 255.0, blue: 1.0, alpha: op1 * 0.72))
        ctx.setLineWidth(0.80)
        ctx.addPath(p2)
        ctx.strokePath()
    }

    // Soft horizontal edge fade mask via destinationIn gradient
    ctx.setBlendMode(.destinationIn)
    let fadeGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
            CGColor(red: 1, green: 1, blue: 1, alpha: 1.0),
            CGColor(red: 1, green: 1, blue: 1, alpha: 1.0),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 0.18, 0.82, 1.0]
    )!
    ctx.drawLinearGradient(fadeGrad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: wPt, y: 0), options: [])
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 4. Quiet Centered SteaMetal Wordmark Lockup (dynamically measured for true optical center)
    let wordBaseFont = NSFont.systemFont(ofSize: 16.5, weight: .semibold)
    let wordFont = wordBaseFont.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 16.5) } ?? wordBaseFont
    let wordLine = CTLineCreateWithAttributedString(NSAttributedString(string: "SteaMetal", attributes: [
        .font: wordFont,
        .kern: CGFloat(-0.3)
    ]))
    let wordBounds = CTLineGetBoundsWithOptions(wordLine, [])
    let glyphSize: CGFloat = 19.0
    let lockupGap: CGFloat = 8.0
    let lockupWidth = glyphSize + lockupGap + wordBounds.width
    let lockupStartX = (wPt - lockupWidth) * 0.5

    drawBrandGlyph(
        in: ctx,
        x: lockupStartX,
        y: 34,
        size: glyphSize,
        color: CGColor(red: 0xF5 / 255.0, green: 0xF7 / 255.0, blue: 0xFB / 255.0, alpha: 1.0),
        alpha: 0.94
    )
    drawCenteredText(
        in: ctx,
        text: "SteaMetal",
        x: lockupStartX + glyphSize + lockupGap,
        y: 49.0,
        fontSize: 16.5,
        weight: .semibold,
        rounded: true,
        tracking: -0.3,
        color: NSColor(calibratedRed: 0xF5 / 255.0, green: 0xF7 / 255.0, blue: 0xFB / 255.0, alpha: 1.0),
        alignCenter: false
    )

    // 5. Delicate Sweeping Curved Drag Arc (278,180 -> Q 330,158 -> 380,180)
    ctx.saveGState()
    let arcPath = CGMutablePath()
    arcPath.move(to: CGPoint(x: 278, y: 180))
    arcPath.addQuadCurve(to: CGPoint(x: 380, y: 180), control: CGPoint(x: 330, y: 158))
    let strokedArc = arcPath.copy(strokingWithWidth: 1.5, lineCap: .round, lineJoin: .round, miterLimit: 4)
    ctx.addPath(strokedArc)
    ctx.clip()
    let arcGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.12),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.48),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.82)
        ] as CFArray,
        locations: [0.0, 0.62, 1.0]
    )!
    ctx.drawLinearGradient(arcGrad, start: CGPoint(x: 276, y: 176), end: CGPoint(x: 384, y: 176), options: [])
    ctx.restoreGState()

    let head = CGMutablePath()
    head.move(to: CGPoint(x: 373, y: 173))
    head.addLine(to: CGPoint(x: 381.5, y: 180.5))
    head.addLine(to: CGPoint(x: 372, y: 185))
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.82))
    ctx.setLineWidth(1.5)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(head)
    ctx.strokePath()

    // 6. Calm Single-Line Bottom Guidance
    drawCenteredText(
        in: ctx,
        text: "Drag SteaMetal into Applications",
        x: 330,
        y: 348,
        fontSize: 12.0,
        weight: .medium,
        rounded: false,
        tracking: 0.0,
        color: NSColor(calibratedRed: 0xF5 / 255.0, green: 0xF7 / 255.0, blue: 0xFB / 255.0, alpha: 0.48),
        alignCenter: true
    )

    NSGraphicsContext.restoreGraphicsState()
    // Set logical point size AFTER drawing so PNG DPI metadata marks 1x (72 DPI) & 2x (144 DPI) for tiffutil
    rep.size = NSSize(width: wPt, height: hPt)
    return rep
}

try writePNG(renderTwinSilkStreamsBackdrop(scale: 1), to: outDir.appendingPathComponent("backdrop_1x.png"))
try writePNG(renderTwinSilkStreamsBackdrop(scale: 2), to: outDir.appendingPathComponent("backdrop_2x.png"))
print("Rendered AppIcon.iconset (10 sizes) + Twin Silk Streams DMG backdrops (1x & 2x Retina) -> \(outDir.path)")
