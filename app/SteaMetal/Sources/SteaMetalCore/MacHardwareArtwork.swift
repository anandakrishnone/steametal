import AppKit
import CoreGraphics
import Darwin
import Foundation
import UniformTypeIdentifiers

// MARK: - Dynamic Native Mac Hardware Identity & Retina Portrait Compositor

public struct MacDeviceIdentity: Sendable, Equatable {
    public let modelIdentifier: String
    public let utTypeIdentifier: String
    public let displayName: String
    public let macOSDisplayVersion: String
    public let isHeadlessDesktop: Bool

    public init(
        modelIdentifier: String,
        utTypeIdentifier: String,
        displayName: String,
        macOSDisplayVersion: String,
        isHeadlessDesktop: Bool
    ) {
        self.modelIdentifier = modelIdentifier
        self.utTypeIdentifier = utTypeIdentifier
        self.displayName = displayName
        self.macOSDisplayVersion = macOSDisplayVersion
        self.isHeadlessDesktop = isHeadlessDesktop
    }

    public static func detectCurrent(hardware: MacHardwareSpec = .detectCurrent()) -> MacDeviceIdentity {
        let model = MacHardwareArtwork.currentModelIdentifier()
        return resolve(modelIdentifier: model, hardware: hardware)
    }

    public static func resolve(
        modelIdentifier: String,
        hardware: MacHardwareSpec,
        osVersion: OperatingSystemVersion? = nil
    ) -> MacDeviceIdentity {
        let tagClass = UTTagClass(rawValue: "com.apple.device-model-code")
        let utType = UTType(tag: modelIdentifier, tagClass: tagClass, conformingTo: nil)
        let utID = utType?.identifier.lowercased() ?? ""
        let localized = utType?.localizedDescription ?? ""

        let isHeadless = utID.contains("macmini")
            || utID.contains("macstudio")
            || utID.contains("macpro")
            || localized.lowercased().contains("mac mini")
            || localized.lowercased().contains("mac studio")
            || localized.lowercased().contains("mac pro")

        let shortChip = shortChipLabel(from: hardware.chipName)
        let baseModelName = resolveHumanModelName(utIdentifier: utID, localizedDescription: localized)
        let displayName = shortChip.isEmpty ? baseModelName : "\(baseModelName) (\(shortChip))"

        let version = osVersion ?? ProcessInfo.processInfo.operatingSystemVersion
        let osDisplay = formatMacOSDisplayVersion(version)

        return MacDeviceIdentity(
            modelIdentifier: modelIdentifier,
            utTypeIdentifier: utID,
            displayName: displayName,
            macOSDisplayVersion: osDisplay,
            isHeadlessDesktop: isHeadless
        )
    }

    public static func shortChipLabel(from chipName: String) -> String {
        let trimmed = chipName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("apple ") {
            return String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    public static func formatMacOSDisplayVersion(_ ver: OperatingSystemVersion) -> String {
        let versionStr: String
        if ver.patchVersion > 0 {
            versionStr = "\(ver.majorVersion).\(ver.minorVersion).\(ver.patchVersion)"
        } else {
            versionStr = "\(ver.majorVersion).\(ver.minorVersion)"
        }
        if let marketingName = marketingName(forMajorVersion: ver.majorVersion) {
            return "macOS \(marketingName) (\(versionStr))"
        }
        return "macOS \(versionStr)"
    }

    public static func marketingName(forMajorVersion major: Int) -> String? {
        switch major {
        case 14: return "Sonoma"
        case 15: return "Sequoia"
        case 26: return "Tahoe"
        case 27: return "Golden Gate"
        default: return nil
        }
    }

    private static func resolveHumanModelName(utIdentifier: String, localizedDescription: String) -> String {
        let id = utIdentifier.lowercased()
        if id.contains("macbookpro") {
            if id.contains("-16-") || id.contains("16inch") { return "MacBook Pro 16\"" }
            if id.contains("-14-") || id.contains("14inch") { return "MacBook Pro 14\"" }
            if id.contains("-13-") || id.contains("13inch") { return "MacBook Pro 13\"" }
            return "MacBook Pro"
        }
        if id.contains("macbookair") {
            if id.contains("-15-") || id.contains("15inch") { return "MacBook Air 15\"" }
            if id.contains("-13-") || id.contains("13inch") { return "MacBook Air 13\"" }
            return "MacBook Air"
        }
        if id.contains("imac") {
            if id.contains("-24-") || id.contains("24inch") { return "iMac 24\"" }
            return "iMac"
        }
        if id.contains("macmini") { return "Mac mini" }
        if id.contains("macstudio") { return "Mac Studio" }
        if id.contains("macpro") { return "Mac Pro" }
        if !localizedDescription.isEmpty { return localizedDescription }
        return "Mac"
    }
}

/// Loads the host Mac's native CoreTypes hardware icon at Retina resolution, replaces Apple's
/// flat blue placeholder display on screen-bearing Macs with native macOS dark wallpaper
/// (zero blue fringe around the notch/bezel), and trims transparent outer padding cleanly.
@MainActor
public final class MacHardwareArtwork {
    public static let shared = MacHardwareArtwork()

    private static let preferredWallpapers: [String] = [
        "/System/Library/Desktop Pictures/.thumbnails/Grid Magenta Dark.heic",
        "/System/Library/Desktop Pictures/.thumbnails/Pro Black.heic"
    ]

    private var cache: [String: NSImage] = [:]

    private init() {}

    nonisolated public static func currentModelIdentifier() -> String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else {
            return "Mac16,1"
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else {
            return "Mac16,1"
        }
        let parsed = String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
        return parsed.isEmpty ? "Mac16,1" : parsed
    }

    public func portrait(
        forModelIdentifier modelIdentifier: String? = nil,
        pixelSize: Int = 1024
    ) -> NSImage {
        let model = modelIdentifier ?? Self.currentModelIdentifier()
        let key = "\(model)_\(pixelSize)"
        if let cached = cache[key] {
            return cached
        }
        let rendered = Self.renderPortrait(modelIdentifier: model, pixelSize: pixelSize)
        cache[key] = rendered
        return rendered
    }

    public static func renderPortrait(
        modelIdentifier: String? = nil,
        pixelSize: Int = 1024
    ) -> NSImage {
        let model = modelIdentifier ?? currentModelIdentifier()
        let tagClass = UTTagClass(rawValue: "com.apple.device-model-code")
        let utType = UTType(tag: model, tagClass: tagClass, conformingTo: nil)
        let utID = utType?.identifier.lowercased() ?? ""
        let isHeadless = utID.contains("macmini") || utID.contains("macstudio") || utID.contains("macpro")

        let sourceIcon: NSImage = {
            if let utType {
                return NSWorkspace.shared.icon(for: utType)
            }
            return NSImage(named: NSImage.computerName) ?? NSImage(size: NSSize(width: 512, height: 512))
        }()

        guard var pixels = rasterizeRGBA(image: sourceIcon, width: pixelSize, height: pixelSize) else {
            return sourceIcon
        }

        if !isHeadless {
            compositeNativeWallpaperIntoDisplay(
                pixels: &pixels,
                width: pixelSize,
                height: pixelSize
            )
        }

        return buildTrimmedRetinaImage(
            pixels: &pixels,
            width: pixelSize,
            height: pixelSize,
            marginPixels: 12
        ) ?? sourceIcon
    }

    // MARK: - Pixel Rasterization & Anti-Aliased Display Compositor

    private static func rasterizeRGBA(image: NSImage, width: Int, height: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        ctx.interpolationQuality = .high
        let drawRect = CGRect(x: 0, y: 0, width: width, height: height)
        var proposed = NSRect(x: 0, y: 0, width: width, height: height)
        if let cgImg = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil) {
            ctx.draw(cgImg, in: drawRect)
        } else {
            NSGraphicsContext.saveGraphicsState()
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.current = nsCtx
            image.draw(in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .copy, fraction: 1.0)
            NSGraphicsContext.restoreGraphicsState()
        }

        return buffer
    }

    private static func compositeNativeWallpaperIntoDisplay(
        pixels: inout [UInt8],
        width: Int,
        height: Int
    ) {
        // 1. Find opaque outer bounds so we restrict display detection to the upper screen region
        var opaqueTop = height
        var opaqueBottom = 0
        var opaqueLeft = width
        var opaqueRight = 0
        for y in 0..<height {
            let rowOff = y * width * 4
            for x in 0..<width {
                if pixels[rowOff + x * 4 + 3] > 20 {
                    if y < opaqueTop { opaqueTop = y }
                    if y > opaqueBottom { opaqueBottom = y }
                    if x < opaqueLeft { opaqueLeft = x }
                    if x > opaqueRight { opaqueRight = x }
                }
            }
        }
        guard opaqueRight > opaqueLeft, opaqueBottom > opaqueTop else { return }

        let iconW = opaqueRight - opaqueLeft
        let iconH = opaqueBottom - opaqueTop
        let screenSearchBottom = opaqueTop + Int(Double(iconH) * 0.86)

        // 2. Locate Apple CoreTypes flat blue display pixels (b - r > 12 && b > 35)
        var minX = width
        var maxX = 0
        var minY = height
        var maxY = 0
        var blueCount = 0
        var blueDeltaSum: Double = 0

        for y in opaqueTop..<min(height, screenSearchBottom) {
            let rowOff = y * width * 4
            for x in opaqueLeft...opaqueRight {
                let idx = rowOff + x * 4
                let a = Int(pixels[idx + 3])
                guard a > 200 else { continue }
                let r = Int(pixels[idx])
                let b = Int(pixels[idx + 2])
                let diff = b - r
                if diff > 18 && b > 45 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                    blueCount += 1
                    blueDeltaSum += Double(diff)
                }
            }
        }

        let screenW = maxX - minX + 1
        let screenH = maxY - minY + 1
        guard blueCount > 4000,
              screenW > Int(Double(iconW) * 0.30),
              screenH > Int(Double(iconH) * 0.25) else {
            return
        }

        let typicalBlueDelta = max(36.0, blueDeltaSum / Double(blueCount))

        // 3. Load and aspect-fill native dark macOS wallpaper (or smooth obsidian-magenta fallback)
        let wallPixels = loadWallpaperRGBA(targetWidth: screenW, targetHeight: screenH)

        // 4. Anti-aliased zero-blue-fringe screen replacement across the exact notched display bezel
        let pad = 2
        let yStart = max(opaqueTop, minY - pad)
        let yEnd = min(min(height - 1, screenSearchBottom), maxY + pad)
        let xStart = max(opaqueLeft, minX - pad)
        let xEnd = min(opaqueRight, maxX + pad)

        for y in yStart...yEnd {
            let rowOff = y * width * 4
            let wy = max(0, min(screenH - 1, y - minY))
            let wRowOff = wy * screenW * 4

            for x in xStart...xEnd {
                let idx = rowOff + x * 4
                let a = Int(pixels[idx + 3])
                guard a > 180 else { continue }

                let r = Int(pixels[idx])
                let g = Int(pixels[idx + 1])
                let b = Int(pixels[idx + 2])
                let diff = b - r

                // Touch only blue display pixels and their anti-aliased notch/bezel transition pixels
                guard diff > 8 && b > 26 else { continue }

                let coverage: Double
                if diff > 26 && b > 52 {
                    coverage = 1.0
                } else {
                    coverage = max(0.0, min(1.0, (Double(diff) - 6.0) / max(22.0, typicalBlueDelta * 0.55)))
                }

                let wx = max(0, min(screenW - 1, x - minX))
                let wIdx = wRowOff + wx * 4
                let wr = Double(wallPixels[wIdx])
                let wg = Double(wallPixels[wIdx + 1])
                let wb = Double(wallPixels[wIdx + 2])

                // Neutral dark bezel base eliminates any residual blue fringe on anti-aliased edges
                let bezelBase = Double(min(r, g)) * 0.45
                let outR = bezelBase * (1.0 - coverage) + wr * coverage
                let outG = bezelBase * (1.0 - coverage) + wg * coverage
                let outB = bezelBase * (1.0 - coverage) + wb * coverage

                pixels[idx] = UInt8(max(0, min(255, Int(outR.rounded()))))
                pixels[idx + 1] = UInt8(max(0, min(255, Int(outG.rounded()))))
                pixels[idx + 2] = UInt8(max(0, min(255, Int(outB.rounded()))))
            }
        }
    }

    private static func loadWallpaperRGBA(targetWidth: Int, targetHeight: Int) -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: targetWidth * targetHeight * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(
            data: &buffer,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: targetWidth * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return buffer
        }

        ctx.interpolationQuality = .high

        for path in preferredWallpapers {
            guard FileManager.default.fileExists(atPath: path),
                  let nsImage = NSImage(contentsOfFile: path) else {
                continue
            }
            var rect = NSRect(origin: .zero, size: nsImage.size)
            if let cgImg = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
                let srcW = CGFloat(cgImg.width)
                let srcH = CGFloat(cgImg.height)
                let dstW = CGFloat(targetWidth)
                let dstH = CGFloat(targetHeight)
                let scale = max(dstW / max(1, srcW), dstH / max(1, srcH))
                let drawW = srcW * scale
                let drawH = srcH * scale
                let drawRect = CGRect(
                    x: (dstW - drawW) * 0.5,
                    y: (dstH - drawH) * 0.5,
                    width: drawW,
                    height: drawH
                )
                ctx.draw(cgImg, in: drawRect)
                return buffer
            }
        }

        // Crisp fallback: deep obsidian-magenta studio gradient if system wallpapers are unavailable
        let colors = [
            CGColor(srgbRed: 0.04, green: 0.03, blue: 0.08, alpha: 1.0),
            CGColor(srgbRed: 0.28, green: 0.07, blue: 0.34, alpha: 1.0),
            CGColor(srgbRed: 0.14, green: 0.10, blue: 0.38, alpha: 1.0),
            CGColor(srgbRed: 0.03, green: 0.03, blue: 0.06, alpha: 1.0)
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.42, 0.72, 1.0]
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: CGFloat(targetHeight)),
                end: CGPoint(x: CGFloat(targetWidth), y: 0),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        return buffer
    }

    private static func buildTrimmedRetinaImage(
        pixels: inout [UInt8],
        width: Int,
        height: Int,
        marginPixels: Int
    ) -> NSImage? {
        var minX = width
        var maxX = 0
        var minY = height
        var maxY = 0
        for y in 0..<height {
            let rowOff = y * width * 4
            for x in 0..<width {
                if pixels[rowOff + x * 4 + 3] > 4 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
        guard maxX > minX, maxY > minY else { return nil }

        let cropLeft = max(0, minX - marginPixels)
        let cropTop = max(0, minY - marginPixels)
        let cropRight = min(width - 1, maxX + marginPixels)
        let cropBottom = min(height - 1, maxY + marginPixels)
        let cropRect = CGRect(
            x: cropLeft,
            y: cropTop,
            width: cropRight - cropLeft + 1,
            height: cropBottom - cropTop + 1
        )

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ),
        let fullCG = ctx.makeImage(),
        let cropped = fullCG.cropping(to: cropRect) else {
            return nil
        }

        let pointSize = NSSize(
            width: CGFloat(cropped.width) / 2.0,
            height: CGFloat(cropped.height) / 2.0
        )
        return NSImage(cgImage: cropped, size: pointSize)
    }
}
