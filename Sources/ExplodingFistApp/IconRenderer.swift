import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Renders the `1024×1024` macOS App Icon (`v1.0` Hi-Res Remaster):
/// Mt. Fuji & Red Torii backdrop (`bg2_fuji.jpg`), golden-rimmed Yin-Yang crest,
/// and the P1 Charcoal-Black Gi Flying Kick (`Frame 0x0A`) from `p1_atlas.png`.
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: size,
                  height: size,
                  bitsPerComponent: 8,
                  bytesPerRow: size * 4,
                  space: cs,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return
        }

        let full = CGRect(x: 0, y: 0, width: size, height: size)
        ctx.clear(full)

        // macOS Big Sur+ rounded-square icon silhouette
        let inset: CGFloat = 20
        let iconRect = full.insetBy(dx: inset, dy: inset)
        let squircle = CGPath(roundedRect: iconRect, cornerWidth: 215, cornerHeight: 215, transform: nil)

        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()

        // 1. Mt. Fuji & Red Torii Backdrop (or graceful sunset gradient fallback)
        if let bgImg = loadCGImage(name: "bg2_fuji", ext: "jpg") {
            let bw = CGFloat(bgImg.width)
            let bh = CGFloat(bgImg.height)
            let scale = max(iconRect.width / bw, iconRect.height / bh)
            let dw = bw * scale
            let dh = bh * scale
            // Shift slightly so Mt. Fuji peak & Red Torii sit center-framed
            let drawRect = CGRect(
                x: iconRect.midX - dw * 0.47,
                y: iconRect.midY - dh * 0.50,
                width: dw,
                height: dh
            )
            ctx.draw(bgImg, in: drawRect)

            // Subtle warm vignette to frame hero silhouette cleanly
            let gradColors = [
                CGColor(red: 0.14, green: 0.08, blue: 0.04, alpha: 0.0),
                CGColor(red: 0.10, green: 0.05, blue: 0.02, alpha: 0.44),
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.42, 1.0]) {
                ctx.drawRadialGradient(
                    grad,
                    startCenter: CGPoint(x: 512, y: 540),
                    startRadius: 120,
                    endCenter: CGPoint(x: 512, y: 512),
                    endRadius: 680,
                    options: .drawsAfterEndLocation
                )
            }
        } else {
            let bgGrad = [
                CGColor(red: 0.94, green: 0.72, blue: 0.42, alpha: 1.0),
                CGColor(red: 0.68, green: 0.28, blue: 0.16, alpha: 1.0),
            ] as CFArray
            if let g = CGGradient(colorsSpace: cs, colors: bgGrad, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 0, y: 0), options: [])
            }
        }

        // 2. Golden-rimmed Yin-Yang crest centered behind the fighter
        drawYinYangCrest(ctx: ctx, cs: cs, center: CGPoint(x: 512, y: 545), radius: 228)

        // 3. Soft radial ground shadow beneath flying kick + brush-ink arc
        ctx.saveGState()
        let shadowColors = [
            CGColor(red: 0.05, green: 0.03, blue: 0.01, alpha: 0.42),
            CGColor(red: 0.05, green: 0.03, blue: 0.01, alpha: 0.0),
        ] as CFArray
        if let sGrad = CGGradient(colorsSpace: cs, colors: shadowColors, locations: [0.0, 1.0]) {
            ctx.saveGState()
            ctx.translateBy(x: 505, y: 168)
            ctx.scaleBy(x: 1.0, y: 0.16)
            ctx.drawRadialGradient(
                sGrad,
                startCenter: .zero,
                startRadius: 0,
                endCenter: .zero,
                endRadius: 270,
                options: []
            )
            ctx.restoreGState()
        }

        ctx.setStrokeColor(CGColor(red: 0.98, green: 0.90, blue: 0.65, alpha: 0.72))
        ctx.setLineWidth(12)
        ctx.setLineCap(.round)
        ctx.addArc(center: CGPoint(x: 470, y: 495), radius: 315, startAngle: -0.45, endAngle: 0.78, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // 4. P1 Charcoal-Black Gi Flying Kick (Frame 0x0A -> col 2, row 1 in 8x8 atlas)
        if let atlas = loadCGImage(name: "p1_atlas", ext: "png") {
            let cellW = atlas.width / 8
            let cellH = atlas.height / 8
            let cropRect = CGRect(x: 2 * cellW, y: 1 * cellH, width: cellW, height: cellH)
            if let frameImg = atlas.cropping(to: cropRect) {
                let targetH: CGFloat = 760
                let targetW = targetH * (CGFloat(cellW) / CGFloat(cellH))
                let drawRect = CGRect(
                    x: 512 - targetW * 0.50,
                    y: 512 - targetH * 0.53,
                    width: targetW,
                    height: targetH
                )
                ctx.interpolationQuality = .high
                ctx.draw(frameImg, in: drawRect)
            }
        }

        // 5. Crisp antique bronze / gold inner bezel ring
        ctx.addPath(squircle)
        ctx.setStrokeColor(CGColor(red: 0.90, green: 0.72, blue: 0.36, alpha: 0.85))
        ctx.setLineWidth(18)
        ctx.strokePath()

        ctx.addPath(squircle)
        ctx.setStrokeColor(CGColor(red: 0.14, green: 0.09, blue: 0.05, alpha: 0.92))
        ctx.setLineWidth(6)
        ctx.strokePath()

        ctx.restoreGState()

        guard let outImage = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return
        }
        CGImageDestinationAddImage(dest, outImage, nil)
        CGImageDestinationFinalize(dest)
    }

    private static func loadCGImage(name: String, ext: String) -> CGImage? {
        guard let url = NextGen2027Renderer.resourceURL(name: name, ext: ext),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private static func drawYinYangCrest(ctx: CGContext, cs: CGColorSpace, center: CGPoint, radius: CGFloat) {
        ctx.saveGState()

        // Outer soft golden halo
        let haloColors = [
            CGColor(red: 0.98, green: 0.82, blue: 0.38, alpha: 0.45),
            CGColor(red: 0.98, green: 0.82, blue: 0.38, alpha: 0.0),
        ] as CFArray
        if let halo = CGGradient(colorsSpace: cs, colors: haloColors, locations: [0.65, 1.0]) {
            ctx.drawRadialGradient(
                halo,
                startCenter: center,
                startRadius: radius * 0.78,
                endCenter: center,
                endRadius: radius * 1.24,
                options: []
            )
        }

        let circleRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.saveGState()
        ctx.addEllipse(in: circleRect)
        ctx.clip()

        // Cream Yang base
        ctx.setFillColor(CGColor(red: 0.96, green: 0.91, blue: 0.78, alpha: 0.88))
        ctx.fill(circleRect)

        // Charcoal Yin half (left half + top semicircle + bottom cutout)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 0.90))
        ctx.addArc(center: center, radius: radius, startAngle: .pi * 0.5, endAngle: .pi * 1.5, clockwise: false)
        ctx.addArc(
            center: CGPoint(x: center.x, y: center.y - radius * 0.5),
            radius: radius * 0.5,
            startAngle: .pi * 1.5,
            endAngle: .pi * 0.5,
            clockwise: true
        )
        ctx.addArc(
            center: CGPoint(x: center.x, y: center.y + radius * 0.5),
            radius: radius * 0.5,
            startAngle: .pi * 1.5,
            endAngle: .pi * 0.5,
            clockwise: false
        )
        ctx.fillPath()

        // Yang dot inside Yin (top) & Yin dot inside Yang (bottom)
        let dotR = radius * 0.165
        ctx.setFillColor(CGColor(red: 0.96, green: 0.91, blue: 0.78, alpha: 0.94))
        ctx.fillEllipse(in: CGRect(x: center.x - dotR, y: center.y + radius * 0.5 - dotR, width: dotR * 2, height: dotR * 2))

        ctx.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 0.94))
        ctx.fillEllipse(in: CGRect(x: center.x - dotR, y: center.y - radius * 0.5 - dotR, width: dotR * 2, height: dotR * 2))
        ctx.restoreGState()

        // Crisp double gold rim
        ctx.setStrokeColor(CGColor(red: 0.90, green: 0.70, blue: 0.28, alpha: 0.95))
        ctx.setLineWidth(11)
        ctx.strokeEllipse(in: circleRect)

        ctx.restoreGState()
    }
}
