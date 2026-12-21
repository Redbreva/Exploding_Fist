import AppKit
import BBCIconMask
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Renders the `1024×1024` macOS App Icon (`v1.0` Hi-Res Remaster):
/// Softened Mt. Fuji & Red Torii backdrop (`bg2_fuji.jpg`), subdued golden Yin-Yang crest,
/// and prominent P1 Charcoal-Black Gi Flying Kick (`Frame 0x0A`) from `p1_atlas.png`.
enum IconRenderer {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func write(to path: String) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        BBCIconMask.render(
            to: URL(fileURLWithPath: path),
            backgroundColor: CGColor(red: 0.14, green: 0.09, blue: 0.05, alpha: 1.0),
            rimColor: CGColor(red: 0.90, green: 0.72, blue: 0.36, alpha: 0.30),
            rimWidth: 8
        ) { ctx, outerRect in
            let iconRect = CGRect(x: 20, y: 20, width: 984, height: 984)
            let s = outerRect.width / 984.0
            ctx.saveGState()
            ctx.translateBy(x: outerRect.minX - 20 * s, y: outerRect.minY - 20 * s)
            ctx.scaleBy(x: s, y: s)

            // 1. Softened & slightly darkened Mt. Fuji & Red Torii backdrop
            if let rawBg = loadCGImage(name: "bg2_fuji", ext: "jpg") {
                let bgImg = softenBackground(rawBg, blurRadius: 7.0, saturation: 0.68, brightness: -0.07, contrast: 0.92) ?? rawBg
                let bw = CGFloat(bgImg.width)
                let bh = CGFloat(bgImg.height)
                let scale = max(iconRect.width / bw, iconRect.height / bh)
                let dw = bw * scale
                let dh = bh * scale
                let drawRect = CGRect(
                    x: iconRect.midX - dw * 0.47,
                    y: iconRect.midY - dh * 0.50,
                    width: dw,
                    height: dh
                )
                ctx.interpolationQuality = .high
                ctx.draw(bgImg, in: drawRect)

                // Warm radial vignette to calm background and spotlight the flying kick
                let gradColors = [
                    CGColor(red: 0.10, green: 0.06, blue: 0.03, alpha: 0.24),
                    CGColor(red: 0.08, green: 0.04, blue: 0.02, alpha: 0.58),
                ] as CFArray
                if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.35, 1.0]) {
                    ctx.drawRadialGradient(
                        grad,
                        startCenter: CGPoint(x: 512, y: 540),
                        startRadius: 110,
                        endCenter: CGPoint(x: 512, y: 512),
                        endRadius: 680,
                        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                    )
                }
            } else {
                let bgGrad = [
                    CGColor(red: 0.86, green: 0.66, blue: 0.38, alpha: 1.0),
                    CGColor(red: 0.58, green: 0.24, blue: 0.14, alpha: 1.0),
                ] as CFArray
                if let g = CGGradient(colorsSpace: cs, colors: bgGrad, locations: [0.0, 1.0]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 0, y: 0), options: [])
                }
            }

            // 2. Subdued golden-rimmed Yin-Yang crest behind the fighter
            drawYinYangCrest(ctx: ctx, cs: cs, center: CGPoint(x: 512, y: 545), radius: 224)

            // 3. Soft radial ground shadow beneath flying kick + subtle brush-ink arc
            ctx.saveGState()
            let shadowColors = [
                CGColor(red: 0.04, green: 0.02, blue: 0.01, alpha: 0.48),
                CGColor(red: 0.04, green: 0.02, blue: 0.01, alpha: 0.0),
            ] as CFArray
            if let sGrad = CGGradient(colorsSpace: cs, colors: shadowColors, locations: [0.0, 1.0]) {
                ctx.saveGState()
                ctx.translateBy(x: 505, y: 160)
                ctx.scaleBy(x: 1.0, y: 0.16)
                ctx.drawRadialGradient(
                    sGrad,
                    startCenter: .zero,
                    startRadius: 0,
                    endCenter: .zero,
                    endRadius: 285,
                    options: []
                )
                ctx.restoreGState()
            }

            ctx.setStrokeColor(CGColor(red: 0.98, green: 0.90, blue: 0.65, alpha: 0.62))
            ctx.setLineWidth(11)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: 470, y: 495), radius: 325, startAngle: -0.45, endAngle: 0.78, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()

            // 4. Prominent P1 Charcoal-Black Gi Flying Kick (Frame 0x0A -> col 2, row 1 in 8x8 atlas)
            if let atlas = loadCGImage(name: "p1_atlas", ext: "png") {
                let cellW = atlas.width / 8
                let cellH = atlas.height / 8
                let cropRect = CGRect(x: 2 * cellW, y: 1 * cellH, width: cellW, height: cellH)
                if let frameImg = atlas.cropping(to: cropRect) {
                    let targetH: CGFloat = 810
                    let targetW = targetH * (CGFloat(cellW) / CGFloat(cellH))
                    let drawRect = CGRect(
                        x: 512 - targetW * 0.50,
                        y: 512 - targetH * 0.53,
                        width: targetW,
                        height: targetH
                    )
                    ctx.saveGState()
                    ctx.setShadow(
                        offset: CGSize(width: 0, height: -10),
                        blur: 26,
                        color: CGColor(red: 0.04, green: 0.02, blue: 0.01, alpha: 0.55)
                    )
                    ctx.interpolationQuality = .high
                    ctx.draw(frameImg, in: drawRect)
                    ctx.restoreGState()
                }
            }

            ctx.restoreGState()
        }
    }

    private static func softenBackground(
        _ image: CGImage,
        blurRadius: Double,
        saturation: Double,
        brightness: Double,
        contrast: Double
    ) -> CGImage? {
        let input = CIImage(cgImage: image)
        let extent = input.extent
        let clamped = input.clampedToExtent()
        guard let blur = CIFilter(name: "CIGaussianBlur") else { return nil }
        blur.setValue(clamped, forKey: kCIInputImageKey)
        blur.setValue(blurRadius, forKey: kCIInputRadiusKey)
        guard let blurred = blur.outputImage?.cropped(to: extent),
              let color = CIFilter(name: "CIColorControls") else { return nil }
        color.setValue(blurred, forKey: kCIInputImageKey)
        color.setValue(saturation, forKey: kCIInputSaturationKey)
        color.setValue(brightness, forKey: kCIInputBrightnessKey)
        color.setValue(contrast, forKey: kCIInputContrastKey)
        guard let out = color.outputImage?.cropped(to: extent) else { return nil }
        return ciContext.createCGImage(out, from: extent)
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

        // Gentle golden halo
        let haloColors = [
            CGColor(red: 0.98, green: 0.82, blue: 0.38, alpha: 0.28),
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

        // Softened cream Yang base
        ctx.setFillColor(CGColor(red: 0.96, green: 0.91, blue: 0.78, alpha: 0.54))
        ctx.fill(circleRect)

        // Softened charcoal Yin half
        ctx.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 0.58))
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

        let dotR = radius * 0.165
        ctx.setFillColor(CGColor(red: 0.96, green: 0.91, blue: 0.78, alpha: 0.62))
        ctx.fillEllipse(in: CGRect(x: center.x - dotR, y: center.y + radius * 0.5 - dotR, width: dotR * 2, height: dotR * 2))

        ctx.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 0.64))
        ctx.fillEllipse(in: CGRect(x: center.x - dotR, y: center.y - radius * 0.5 - dotR, width: dotR * 2, height: dotR * 2))
        ctx.restoreGState()

        // Subdued gold rim
        ctx.setStrokeColor(CGColor(red: 0.90, green: 0.70, blue: 0.28, alpha: 0.58))
        ctx.setLineWidth(8)
        ctx.strokeEllipse(in: circleRect)

        ctx.restoreGState()
    }
}
