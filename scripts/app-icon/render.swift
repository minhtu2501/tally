import AppKit
import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Color & Geometry Helpers

private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

private func rgba(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: srgb,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255,
            CGFloat((hex >> 8) & 0xFF) / 255,
            CGFloat(hex & 0xFF) / 255,
            alpha,
        ]
    )!
}

private func nsColor(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Apple's native continuous rounded-rectangle (squircle) path in top-left coordinates.
private func continuousRoundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

private func pillPath(_ rect: CGRect) -> CGPath {
    let r = min(rect.width, rect.height) / 2
    return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
}

private func makeGradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(
        colorsSpace: srgb,
        colors: stops.map(\.1) as CFArray,
        locations: stops.map(\.0)
    )!
}

private func fillLinearGradient(
    in ctx: CGContext,
    path: CGPath,
    from start: CGPoint,
    to end: CGPoint,
    stops: [(CGFloat, CGColor)]
) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(
        makeGradient(stops),
        start: start,
        end: end,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()
}

private func fillRadialGradient(
    in ctx: CGContext,
    path: CGPath,
    center: CGPoint,
    startRadius: CGFloat,
    endRadius: CGFloat,
    stops: [(CGFloat, CGColor)]
) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawRadialGradient(
        makeGradient(stops),
        startCenter: center,
        startRadius: startRadius,
        endCenter: center,
        endRadius: endRadius,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()
}

/// Draws `draw` inside a CoreGraphics transparency layer casting a crisp downward shadow
/// without bleeding a dark fringe around anti-aliased or translucent edges.
private func withShadowLayer(
    in ctx: CGContext,
    dy: CGFloat,
    dx: CGFloat = 0,
    blur: CGFloat,
    color: CGColor,
    draw: () -> Void
) {
    ctx.saveGState()
    // CGContext shadow offsets are in device (unflipped) space: negative height casts downward.
    ctx.setShadow(offset: CGSize(width: dx, height: -dy), blur: blur, color: color)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    draw()
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

private func renderImage(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: srgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx)
    return ctx.makeImage()!
}

private func downsample(_ image: CGImage, to size: Int) -> CGImage {
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: srgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return ctx.makeImage()!
}

private func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "AppIconRender", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try data.write(to: url, options: .atomic)
}

// MARK: - Shared Obsidian Squircle Backdrop & Amber Seal

private func drawObsidianBackground(in ctx: CGContext, rect: CGRect, squircle: CGPath) {
    fillLinearGradient(
        in: ctx,
        path: squircle,
        from: CGPoint(x: rect.midX, y: rect.minY),
        to: CGPoint(x: rect.midX, y: rect.maxY),
        stops: [
            (0.0, rgba(0x2A2D38)),
            (0.50, rgba(0x1C1E27)),
            (1.0, rgba(0x111319)),
        ]
    )
    fillRadialGradient(
        in: ctx,
        path: squircle,
        center: CGPoint(x: rect.minX + rect.width * 0.39, y: rect.minY + rect.height * 0.26),
        startRadius: rect.width * 0.04,
        endRadius: rect.width * 0.68,
        stops: [
            (0.0, rgba(0x5B6488, 0.14)),
            (1.0, rgba(0x5B6488, 0.0)),
        ]
    )
}

private func drawSquircleRimLighting(
    in ctx: CGContext,
    rect: CGRect,
    cornerRadius: CGFloat,
    squircle: CGPath,
    topSheenAlpha: CGFloat,
    topBevelAlpha: CGFloat,
    outerStrokeAlpha: CGFloat,
    strokeWidth: CGFloat
) {
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Gentle top specular sheen
    ctx.drawLinearGradient(
        makeGradient([
            (0.0, rgba(0xFFFFFF, topSheenAlpha)),
            (0.35, rgba(0xFFFFFF, topSheenAlpha * 0.20)),
            (1.0, rgba(0xFFFFFF, 0.0)),
        ]),
        start: CGPoint(x: rect.midX, y: rect.minY),
        end: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.22),
        options: []
    )

    // Inner top bevel stroke
    let inset = max(0.5, strokeWidth * 0.75)
    let innerPath = continuousRoundedRect(rect.insetBy(dx: inset, dy: inset), radius: max(1, cornerRadius - inset))
    ctx.saveGState()
    ctx.setLineWidth(strokeWidth * 1.5)
    ctx.addPath(innerPath)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(
        makeGradient([
            (0.0, rgba(0xFFFFFF, topBevelAlpha)),
            (0.38, rgba(0xFFFFFF, topBevelAlpha * 0.18)),
            (1.0, rgba(0x000000, 0.12)),
        ]),
        start: CGPoint(x: rect.midX, y: rect.minY),
        end: CGPoint(x: rect.midX, y: rect.maxY),
        options: []
    )
    ctx.restoreGState()

    // Crisp hairline border along the silhouette
    ctx.addPath(squircle)
    ctx.setStrokeColor(rgba(0xFFFFFF, outerStrokeAlpha))
    ctx.setLineWidth(strokeWidth * 2) // clipped to inner half
    ctx.strokePath()

    ctx.restoreGState()
}

private func fillAmberSealGradient(in ctx: CGContext, rect: CGRect, path: CGPath) {
    fillLinearGradient(
        in: ctx,
        path: path,
        from: CGPoint(x: rect.midX - rect.width * 0.11, y: rect.minY),
        to: CGPoint(x: rect.midX + rect.width * 0.11, y: rect.maxY),
        stops: [
            (0.0, rgba(0xFDE068)),
            (0.35, rgba(0xF59E0B)),
            (1.0, rgba(0xD97706)),
        ]
    )
}

// MARK: - Full Detail Icon (1024 px Master -> 128, 256, 512, 1024 px)

/// Full-resolution Obsidian Sheet & Equals icon (macOS HIG 824 px squircle on 1024 px canvas).
private func renderFullMaster() -> CGImage {
    let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 185.4

    return renderImage(width: 1024, height: 1024) { ctx in
        let squircle = continuousRoundedRect(iconRect, radius: cornerRadius)

        // Two-stage macOS ambient + contact drop shadow
        let insetSquircle = continuousRoundedRect(iconRect.insetBy(dx: 2, dy: 2), radius: cornerRadius - 2)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 30, color: rgba(0x000000, 0.24))
        ctx.setFillColor(rgba(0x000000, 1))
        ctx.addPath(insetSquircle)
        ctx.fillPath()
        ctx.restoreGState()

        withShadowLayer(in: ctx, dy: 4, blur: 8, color: rgba(0x000000, 0.14)) {
            ctx.saveGState()
            ctx.addPath(squircle)
            ctx.clip()

            drawObsidianBackground(in: ctx, rect: iconRect, squircle: squircle)

            // Elevated warm-parchment calculation sheet
            let sheetRect = CGRect(x: 186, y: 202, width: 516, height: 590)
            let sheetPath = continuousRoundedRect(sheetRect, radius: 68)

            withShadowLayer(in: ctx, dy: 22, blur: 36, color: rgba(0x000000, 0.56)) {
                fillLinearGradient(
                    in: ctx,
                    path: sheetPath,
                    from: CGPoint(x: sheetRect.midX, y: sheetRect.minY),
                    to: CGPoint(x: sheetRect.midX, y: sheetRect.maxY),
                    stops: [
                        (0.0, rgba(0xFFFDF8)),
                        (0.65, rgba(0xF8F2E7)),
                        (1.0, rgba(0xECE1CE)),
                    ]
                )

                ctx.saveGState()
                ctx.addPath(sheetPath)
                ctx.clip()

                // Subtle warm top highlight on sheet
                ctx.setFillColor(rgba(0xFFFFFF, 0.78))
                ctx.fill(CGRect(x: sheetRect.minX, y: sheetRect.minY, width: sheetRect.width, height: 5))

                // Subtle vertical divider echoing Tally's left/right layout
                let sheetSplitX: CGFloat = 514
                ctx.setFillColor(rgba(0x8C7B65, 0.24))
                ctx.fill(CGRect(x: sheetSplitX, y: sheetRect.minY + 46, width: 3, height: sheetRect.height - 92))

                let rowX: CGFloat = 246
                let pillH: CGFloat = 42

                // Row 1: espresso ink + cobalt blue number | right result bar
                ctx.setFillColor(rgba(0x2B251F))
                ctx.addPath(pillPath(CGRect(x: rowX, y: 292, width: 122, height: pillH))); ctx.fillPath()
                ctx.setFillColor(rgba(0x186BC7))
                ctx.addPath(pillPath(CGRect(x: rowX + 140, y: 292, width: 92, height: pillH))); ctx.fillPath()
                ctx.setFillColor(rgba(0x8C8070, 0.56))
                ctx.addPath(pillPath(CGRect(x: sheetSplitX + 34, y: 292, width: 96, height: pillH))); ctx.fillPath()

                // Row 2: espresso ink + teal unit | right result bar
                ctx.setFillColor(rgba(0x2B251F))
                ctx.addPath(pillPath(CGRect(x: rowX, y: 402, width: 92, height: pillH))); ctx.fillPath()
                ctx.setFillColor(rgba(0x0E8A7E))
                ctx.addPath(pillPath(CGRect(x: rowX + 110, y: 402, width: 112, height: pillH))); ctx.fillPath()
                ctx.setFillColor(rgba(0x8C8070, 0.56))
                ctx.addPath(pillPath(CGRect(x: sheetSplitX + 54, y: 402, width: 76, height: pillH))); ctx.fillPath()

                // Row 3: violet keyword + ink
                ctx.setFillColor(rgba(0x7446C8))
                ctx.addPath(pillPath(CGRect(x: rowX, y: 512, width: 146, height: pillH))); ctx.fillPath()
                ctx.setFillColor(rgba(0x2B251F, 0.72))
                ctx.addPath(pillPath(CGRect(x: rowX + 164, y: 512, width: 68, height: pillH))); ctx.fillPath()

                // Summation rule + bold total stroke
                ctx.setFillColor(rgba(0x9A8C78, 0.48))
                ctx.addPath(pillPath(CGRect(x: rowX, y: 604, width: 244, height: 8))); ctx.fillPath()
                ctx.setFillColor(rgba(0x241F1A))
                ctx.addPath(pillPath(CGRect(x: rowX, y: 656, width: 184, height: 48))); ctx.fillPath()

                ctx.restoreGState()
            }

            // Overlapping luminous Amber circular `=` seal
            let sealCenter = CGPoint(x: 706, y: 686)
            let sealRadius: CGFloat = 152
            let sealRect = CGRect(
                x: sealCenter.x - sealRadius,
                y: sealCenter.y - sealRadius,
                width: sealRadius * 2,
                height: sealRadius * 2
            )
            let sealPath = CGPath(ellipseIn: sealRect, transform: nil)

            withShadowLayer(in: ctx, dy: 16, blur: 28, color: rgba(0x000000, 0.50)) {
                fillAmberSealGradient(in: ctx, rect: sealRect, path: sealPath)

                // Smooth inner specular ring
                ctx.saveGState()
                ctx.addPath(sealPath)
                ctx.clip()
                let sealInner = CGPath(ellipseIn: sealRect.insetBy(dx: 2, dy: 2), transform: nil)
                ctx.setLineWidth(4)
                ctx.addPath(sealInner)
                ctx.replacePathWithStrokedPath()
                ctx.clip()
                ctx.drawLinearGradient(
                    makeGradient([
                        (0.0, rgba(0xFFFFFF, 0.62)),
                        (0.45, rgba(0xFFFFFF, 0.08)),
                        (1.0, rgba(0x78350F, 0.28)),
                    ]),
                    start: CGPoint(x: sealCenter.x, y: sealRect.minY),
                    end: CGPoint(x: sealCenter.x, y: sealRect.maxY),
                    options: []
                )
                ctx.restoreGState()

                // Pure-white `=` bars
                let eqW: CGFloat = 146
                let eqH: CGFloat = 34
                let eqGap: CGFloat = 34
                let eqTop = pillPath(CGRect(x: sealCenter.x - eqW / 2, y: sealCenter.y - eqGap / 2 - eqH, width: eqW, height: eqH))
                let eqBot = pillPath(CGRect(x: sealCenter.x - eqW / 2, y: sealCenter.y + eqGap / 2, width: eqW, height: eqH))

                withShadowLayer(in: ctx, dy: 5, blur: 9, color: rgba(0x78350F, 0.34)) {
                    ctx.setFillColor(rgba(0xFFFFFF))
                    ctx.addPath(eqTop); ctx.fillPath()
                    ctx.addPath(eqBot); ctx.fillPath()
                }
            }

            ctx.restoreGState()

            drawSquircleRimLighting(
                in: ctx,
                rect: iconRect,
                cornerRadius: cornerRadius,
                squircle: squircle,
                topSheenAlpha: 0.10,
                topBevelAlpha: 0.30,
                outerStrokeAlpha: 0.14,
                strokeWidth: 2
            )
        }
    }
}

// MARK: - Optical Compact Variant (64 px — 32x32@2x)

/// Simplified 64 px variant: 3 bolder calculation rows without fragile hairlines and a slightly
/// larger amber `=` seal so Retina 32 pt icons read crisply in Finder and Dock stacks.
private func renderCompact64() -> CGImage {
    let iconRect = CGRect(x: 6, y: 6, width: 52, height: 52)
    let cornerRadius: CGFloat = 11.7

    return renderImage(width: 64, height: 64) { ctx in
        let squircle = continuousRoundedRect(iconRect, radius: cornerRadius)

        withShadowLayer(in: ctx, dy: 1.2, blur: 2.2, color: rgba(0x000000, 0.30)) {
            ctx.saveGState()
            ctx.addPath(squircle)
            ctx.clip()

            drawObsidianBackground(in: ctx, rect: iconRect, squircle: squircle)

            // Warm parchment sheet (slightly larger proportion than 1024 master)
            let sheetRect = CGRect(x: 11, y: 12, width: 34, height: 38)
            let sheetPath = continuousRoundedRect(sheetRect, radius: 5)

            withShadowLayer(in: ctx, dy: 1.5, blur: 2.6, color: rgba(0x000000, 0.50)) {
                fillLinearGradient(
                    in: ctx,
                    path: sheetPath,
                    from: CGPoint(x: sheetRect.midX, y: sheetRect.minY),
                    to: CGPoint(x: sheetRect.midX, y: sheetRect.maxY),
                    stops: [
                        (0.0, rgba(0xFFFDF8)),
                        (0.65, rgba(0xF8F2E7)),
                        (1.0, rgba(0xECE1CE)),
                    ]
                )

                ctx.saveGState()
                ctx.addPath(sheetPath)
                ctx.clip()

                // 3 crisp, generous rows snapped cleanly to pixels
                // Row 1: ink + cobalt blue
                ctx.setFillColor(rgba(0x2B251F))
                ctx.addPath(pillPath(CGRect(x: 15, y: 18, width: 10, height: 4))); ctx.fillPath()
                ctx.setFillColor(rgba(0x186BC7))
                ctx.addPath(pillPath(CGRect(x: 27, y: 18, width: 10, height: 4))); ctx.fillPath()

                // Row 2: ink + teal
                ctx.setFillColor(rgba(0x2B251F))
                ctx.addPath(pillPath(CGRect(x: 15, y: 26, width: 8, height: 4))); ctx.fillPath()
                ctx.setFillColor(rgba(0x0E8A7E))
                ctx.addPath(pillPath(CGRect(x: 25, y: 26, width: 11, height: 4))); ctx.fillPath()

                // Row 3: violet keyword + dark total stroke cleanly left of seal
                ctx.setFillColor(rgba(0x7446C8))
                ctx.addPath(pillPath(CGRect(x: 15, y: 34, width: 12, height: 4))); ctx.fillPath()

                ctx.setFillColor(rgba(0x241F1A))
                ctx.addPath(pillPath(CGRect(x: 15, y: 42, width: 13, height: 4))); ctx.fillPath()

                ctx.restoreGState()
            }

            // Larger overlapping Amber `=` seal (23 px diameter)
            let sealRect = CGRect(x: 33, y: 32, width: 23, height: 23)
            let sealPath = CGPath(ellipseIn: sealRect, transform: nil)

            withShadowLayer(in: ctx, dy: 1.4, blur: 2.4, color: rgba(0x000000, 0.48)) {
                fillAmberSealGradient(in: ctx, rect: sealRect, path: sealPath)

                // Pixel-snapped crisp pure-white `=` bars (3 px thick, 3 px gap)
                let eqTop = pillPath(CGRect(x: 39, y: 39, width: 11, height: 3))
                let eqBot = pillPath(CGRect(x: 39, y: 45, width: 11, height: 3))
                withShadowLayer(in: ctx, dy: 0.6, blur: 1.0, color: rgba(0x78350F, 0.36)) {
                    ctx.setFillColor(rgba(0xFFFFFF))
                    ctx.addPath(eqTop); ctx.fillPath()
                    ctx.addPath(eqBot); ctx.fillPath()
                }
            }

            ctx.restoreGState()

            drawSquircleRimLighting(
                in: ctx,
                rect: iconRect,
                cornerRadius: cornerRadius,
                squircle: squircle,
                topSheenAlpha: 0.10,
                topBevelAlpha: 0.28,
                outerStrokeAlpha: 0.16,
                strokeWidth: 0.8
            )
        }
    }
}

// MARK: - Optical Small Variant (32 px — 16x16@2x & 32x32@1x)

/// Hand-tuned 32 px variant: two bold syntax rows on the cream sheet plus a large 14 px amber
/// circular seal with pixel-exact 2 px white `=` bars and a crisp 2 px amber gap between them.
private func renderSmall32() -> CGImage {
    let iconRect = CGRect(x: 3, y: 3, width: 26, height: 26)
    let cornerRadius: CGFloat = 5.85

    return renderImage(width: 32, height: 32) { ctx in
        let squircle = continuousRoundedRect(iconRect, radius: cornerRadius)

        withShadowLayer(in: ctx, dy: 0.5, blur: 0.9, color: rgba(0x000000, 0.28)) {
            ctx.saveGState()
            ctx.addPath(squircle)
            ctx.clip()

            drawObsidianBackground(in: ctx, rect: iconRect, squircle: squircle)

            // Generous warm parchment sheet
            let sheetRect = CGRect(x: 6, y: 6, width: 17, height: 19)
            let sheetPath = continuousRoundedRect(sheetRect, radius: 2.5)

            withShadowLayer(in: ctx, dy: 0.9, blur: 1.4, color: rgba(0x000000, 0.48)) {
                fillLinearGradient(
                    in: ctx,
                    path: sheetPath,
                    from: CGPoint(x: sheetRect.midX, y: sheetRect.minY),
                    to: CGPoint(x: sheetRect.midX, y: sheetRect.maxY),
                    stops: [
                        (0.0, rgba(0xFFFDF8)),
                        (0.70, rgba(0xF6EFE2)),
                        (1.0, rgba(0xE8DCC7)),
                    ]
                )

                ctx.saveGState()
                ctx.addPath(sheetPath)
                ctx.clip()

                // Row 1 (y: 9..11): crisp 2 px ink + cobalt blue
                ctx.setFillColor(rgba(0x2B251F))
                ctx.addPath(pillPath(CGRect(x: 8, y: 9, width: 5, height: 2))); ctx.fillPath()
                ctx.setFillColor(rgba(0x186BC7))
                ctx.addPath(pillPath(CGRect(x: 14, y: 9, width: 6, height: 2))); ctx.fillPath()

                // Row 2 (y: 14..16): crisp 2 px ink + teal
                ctx.setFillColor(rgba(0x2B251F))
                ctx.addPath(pillPath(CGRect(x: 8, y: 14, width: 4, height: 2))); ctx.fillPath()
                ctx.setFillColor(rgba(0x0E8A7E))
                ctx.addPath(pillPath(CGRect(x: 13, y: 14, width: 6, height: 2))); ctx.fillPath()

                // Bottom total bar cleanly visible left of the amber seal (y: 19..21)
                ctx.setFillColor(rgba(0x7446C8))
                ctx.addPath(pillPath(CGRect(x: 8, y: 19, width: 5, height: 2))); ctx.fillPath()

                ctx.restoreGState()
            }

            // Large luminous Amber circular `=` seal (14x14 px at x: 14..28, y: 14..28, center 21, 21)
            let sealRect = CGRect(x: 14, y: 14, width: 14, height: 14)
            let sealPath = CGPath(ellipseIn: sealRect, transform: nil)

            withShadowLayer(in: ctx, dy: 0.8, blur: 1.4, color: rgba(0x000000, 0.48)) {
                fillAmberSealGradient(in: ctx, rect: sealRect, path: sealPath)

                // Pixel-exact centered `=` bars: y=18..20 (white), y=20..22 (2px amber gap), y=22..24 (white)
                ctx.setFillColor(rgba(0xFFFFFF))
                ctx.addPath(pillPath(CGRect(x: 17, y: 18, width: 8, height: 2))); ctx.fillPath()
                ctx.addPath(pillPath(CGRect(x: 17, y: 22, width: 8, height: 2))); ctx.fillPath()
            }

            ctx.restoreGState()

            drawSquircleRimLighting(
                in: ctx,
                rect: iconRect,
                cornerRadius: cornerRadius,
                squircle: squircle,
                topSheenAlpha: 0.10,
                topBevelAlpha: 0.28,
                outerStrokeAlpha: 0.18,
                strokeWidth: 0.6
            )
        }
    }
}

// MARK: - Optical Micro Variant (16 px — 16x16@1x)

/// Pixel-grid-aligned 16 px icon: crisp 14 px obsidian squircle, warm parchment sheet with two
/// 1 px syntax lines, and an 8 px amber circular seal containing two pixel-exact 1 px white `=` bars.
private func renderMicro16() -> CGImage {
    let iconRect = CGRect(x: 1, y: 1, width: 14, height: 14)
    let cornerRadius: CGFloat = 3.2

    return renderImage(width: 16, height: 16) { ctx in
        let squircle = continuousRoundedRect(iconRect, radius: cornerRadius)

        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()

        drawObsidianBackground(in: ctx, rect: iconRect, squircle: squircle)

        // Warm parchment sheet (x: 3..12, y: 3..13 -> 9x10 px)
        let sheetRect = CGRect(x: 3, y: 3, width: 9, height: 10)
        let sheetPath = continuousRoundedRect(sheetRect, radius: 1.5)
        fillLinearGradient(
            in: ctx,
            path: sheetPath,
            from: CGPoint(x: sheetRect.midX, y: sheetRect.minY),
            to: CGPoint(x: sheetRect.midX, y: sheetRect.maxY),
            stops: [
                (0.0, rgba(0xFFFDF8)),
                (1.0, rgba(0xEFE5D3)),
            ]
        )

        // Pixel-exact 1 px syntax rows inside the cream sheet (2 spacious rows so 16 px stays crisp)
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        // Row 1 (y = 5): dark ink + cobalt blue
        ctx.setFillColor(rgba(0x2B251F))
        ctx.fill(CGRect(x: 4, y: 5, width: 3, height: 1))
        ctx.setFillColor(rgba(0x186BC7))
        ctx.fill(CGRect(x: 8, y: 5, width: 3, height: 1))

        // Row 2 (y = 8): dark ink + teal
        ctx.setFillColor(rgba(0x2B251F))
        ctx.fill(CGRect(x: 4, y: 8, width: 2, height: 1))
        ctx.setFillColor(rgba(0x0E8A7E))
        ctx.fill(CGRect(x: 7, y: 8, width: 2, height: 1))
        ctx.restoreGState()

        // Symmetric 7x7 Amber circular `=` seal in bottom-right (x: 8..15, y: 8..15, center 11.5)
        let sealRect = CGRect(x: 8, y: 8, width: 7, height: 7)
        let sealPath = CGPath(ellipseIn: sealRect, transform: nil)
        withShadowLayer(in: ctx, dy: 0.5, blur: 0.8, color: rgba(0x000000, 0.45)) {
            fillAmberSealGradient(in: ctx, rect: sealRect, path: sealPath)
        }

        // Mathematically centered pixel-exact `=` bars inside the 7x7 seal:
        // x: 10..13 (3 px wide, 2 px amber margin each side), y = 10 & y = 12 (1 px pure amber gap at y = 11)
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setFillColor(rgba(0xFFFFFF))
        ctx.fill(CGRect(x: 10, y: 10, width: 3, height: 1))
        ctx.fill(CGRect(x: 10, y: 12, width: 3, height: 1))
        ctx.restoreGState()

        ctx.restoreGState()

        // Subtle rim so the 16 px dark icon reads cleanly on dark Finder/Dock surfaces
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()
        ctx.addPath(squircle)
        ctx.setStrokeColor(rgba(0xFFFFFF, 0.20))
        ctx.setLineWidth(1.0)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: - Asset Catalog Generation

private let rootCatalogJSON = """
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""

private let appIconSetJSON = """
{
  "images" : [
    {
      "filename" : "icon_16x16.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "16x16"
    },
    {
      "filename" : "icon_16x16@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "16x16"
    },
    {
      "filename" : "icon_32x32.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "32x32"
    },
    {
      "filename" : "icon_32x32@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "32x32"
    },
    {
      "filename" : "icon_128x128.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "128x128"
    },
    {
      "filename" : "icon_128x128@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "128x128"
    },
    {
      "filename" : "icon_256x256.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "256x256"
    },
    {
      "filename" : "icon_256x256@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "256x256"
    },
    {
      "filename" : "icon_512x512.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "512x512"
    },
    {
      "filename" : "icon_512x512@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "512x512"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""

// MARK: - Optional Pixel-Check Sheet (--preview <output.png>)

private func drawText(
    _ text: String,
    at point: CGPoint,
    font: NSFont,
    color: NSColor,
    in ctx: CGContext
) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    str.draw(at: point)
    NSGraphicsContext.restoreGraphicsState()
}

private func drawFlipped(_ image: CGImage, in rect: CGRect, nearest: Bool = false, ctx: CGContext) {
    ctx.saveGState()
    ctx.interpolationQuality = nearest ? .none : .high
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
    ctx.restoreGState()
}

private func renderPreviewSheet(icons: [Int: CGImage], to url: URL) throws {
    let w = 1120
    let h = 1140
    let img = renderImage(width: w, height: h) { ctx in
        ctx.setFillColor(rgba(0xE2E5EB))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        drawText(
            "Tally AppIcon — Optical Size & Pixel Check (16, 32, 64, 128, 512 px)",
            at: CGPoint(x: 32, y: 22),
            font: .systemFont(ofSize: 22, weight: .semibold),
            color: nsColor(0x181B22),
            in: ctx
        )

        let panels: [(String, UInt32, UInt32, CGFloat)] = [
            ("Light Background", 0xF4F5F7, 0x181B22, 66),
            ("Dark Background", 0x1C1E24, 0xF3F5F8, 600),
        ]

        for (label, bgHex, fgHex, y0) in panels {
            let panelRect = CGRect(x: 32, y: y0, width: CGFloat(w - 64), height: 506)
            let pPath = continuousRoundedRect(panelRect, radius: 18)
            ctx.setFillColor(rgba(bgHex))
            ctx.addPath(pPath); ctx.fillPath()

            drawText(label, at: CGPoint(x: 52, y: y0 + 18), font: .systemFont(ofSize: 15, weight: .semibold), color: nsColor(fgHex, 0.72), in: ctx)

            // Left: 512 px at 256 pt display (crisp) + 128 px native
            drawFlipped(icons[512]!, in: CGRect(x: 52, y: y0 + 56, width: 256, height: 256), ctx: ctx)
            drawText("512 px (shown 256)", at: CGPoint(x: 52, y: y0 + 320), font: .monospacedDigitSystemFont(ofSize: 12, weight: .medium), color: nsColor(fgHex, 0.65), in: ctx)

            drawFlipped(icons[128]!, in: CGRect(x: 344, y: y0 + 120, width: 128, height: 128), ctx: ctx)
            drawText("128 px (1:1)", at: CGPoint(x: 344, y: y0 + 258), font: .monospacedDigitSystemFont(ofSize: 12, weight: .medium), color: nsColor(fgHex, 0.65), in: ctx)

            // Right: 64, 32, 16 native 1:1 row AND nearest-neighbor zoomed pixel inspection!
            let smallSpecs: [(Int, String, CGFloat, CGFloat)] = [
                (64, "64 px (32@2x)", 520, 2),
                (32, "32 px (16@2x / 32@1x)", 710, 4),
                (16, "16 px (16@1x)", 900, 8),
            ]
            for (sz, title, x, zoom) in smallSpecs {
                let s = CGFloat(sz)
                drawText(title, at: CGPoint(x: x, y: y0 + 54), font: .monospacedDigitSystemFont(ofSize: 12, weight: .medium), color: nsColor(fgHex, 0.75), in: ctx)
                // 1:1 native
                drawFlipped(icons[sz]!, in: CGRect(x: x, y: y0 + 82, width: s, height: s), ctx: ctx)
                drawText("1:1", at: CGPoint(x: x + s + 8, y: y0 + 82), font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: nsColor(fgHex, 0.55), in: ctx)
                // Zoomed pixel grid (128x128)
                let zoomedSize = s * zoom
                let zRect = CGRect(x: x, y: y0 + 180, width: zoomedSize, height: zoomedSize)
                drawFlipped(icons[sz]!, in: zRect, nearest: true, ctx: ctx)
                ctx.setStrokeColor(rgba(fgHex, 0.16))
                ctx.setLineWidth(1)
                ctx.stroke(zRect)
                drawText("\(Int(zoom))x pixels", at: CGPoint(x: x, y: y0 + 318), font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: nsColor(fgHex, 0.55), in: ctx)
            }
        }
    }
    try writePNG(img, to: url)
}

// MARK: - Main

let args = CommandLine.arguments
let repoRoot = URL(fileURLWithPath: args.count > 1 ? args[1] : FileManager.default.currentDirectoryPath, isDirectory: true)
var previewPath: String? = nil
if let idx = args.firstIndex(of: "--preview"), idx + 1 < args.count {
    previewPath = args[idx + 1]
}

let catalogDir = repoRoot.appendingPathComponent("Tally/Assets.xcassets", isDirectory: true)
let iconSetDir = catalogDir.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconSetDir, withIntermediateDirectories: true)

let master1024 = renderFullMaster()
let icon512 = downsample(master1024, to: 512)
let icon256 = downsample(master1024, to: 256)
let icon128 = downsample(master1024, to: 128)
let icon64 = renderCompact64()
let icon32 = renderSmall32()
let icon16 = renderMicro16()

let files: [(String, CGImage)] = [
    ("icon_16x16.png", icon16),
    ("icon_16x16@2x.png", icon32),
    ("icon_32x32.png", icon32),
    ("icon_32x32@2x.png", icon64),
    ("icon_128x128.png", icon128),
    ("icon_128x128@2x.png", icon256),
    ("icon_256x256.png", icon256),
    ("icon_256x256@2x.png", icon512),
    ("icon_512x512.png", icon512),
    ("icon_512x512@2x.png", master1024),
]

for (name, image) in files {
    try writePNG(image, to: iconSetDir.appendingPathComponent(name))
}

try (rootCatalogJSON + "\n").write(to: catalogDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
try (appIconSetJSON + "\n").write(to: iconSetDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

let readmeIconURL = repoRoot.appendingPathComponent("docs/media/app-icon.png")
try FileManager.default.createDirectory(at: readmeIconURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try writePNG(icon128, to: readmeIconURL)

if let previewPath {
    try renderPreviewSheet(
        icons: [16: icon16, 32: icon32, 64: icon64, 128: icon128, 512: icon512],
        to: URL(fileURLWithPath: previewPath)
    )
}

print("Rendered AppIcon.appiconset (\(files.count) PNGs) and docs/media/app-icon.png")
