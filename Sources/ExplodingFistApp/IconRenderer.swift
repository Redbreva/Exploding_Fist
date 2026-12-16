import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Procedural 1024×1024 macOS app icon for `v0.5`: crisp 1985 Yin-Yang crest + iconic karate silhouette
/// in C64 indigo/gold framing. (Updated in Milestone 2 for the 2027 photorealistic icon.)
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: size * 4, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }

        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        let corner: CGFloat = 216
        let pathMask = CGPath(roundedRect: bounds.insetBy(dx: 24, dy: 24), cornerWidth: corner, cornerHeight: corner, transform: nil)
        ctx.addPath(pathMask)
        ctx.clip()

        // C64 Indigo -> Sunset Crimson gradient backdrop
        let grad = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 0.14, green: 0.10, blue: 0.34, alpha: 1),
            CGColor(red: 0.42, green: 0.22, blue: 0.56, alpha: 1),
            CGColor(red: 0.72, green: 0.24, blue: 0.18, alpha: 1)
        ] as CFArray, locations: [0.0, 0.58, 1.0])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])

        // Rising Sun / Yin-Yang Halo
        let cx: CGFloat = 512, cy: CGFloat = 540, r: CGFloat = 310
        ctx.setFillColor(CGColor(red: 0.94, green: 0.80, blue: 0.32, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: cx - r - 12, y: cy - r - 12, width: (r + 12) * 2, height: (r + 12) * 2))

        // White left half + Obsidian right half of Yin-Yang
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.clip()
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.11, alpha: 1))
        ctx.fill(CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.setFillColor(CGColor(red: 0.96, green: 0.95, blue: 0.91, alpha: 1))
        ctx.fill(CGRect(x: cx - r, y: cy - r, width: r, height: r * 2))
        ctx.fillEllipse(in: CGRect(x: cx - r / 2, y: cy, width: r, height: r))
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.11, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: cx - r / 2, y: cy - r, width: r, height: r))
        // Dots
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.11, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: cx - 34, y: cy + r / 2 - 34, width: 68, height: 68))
        ctx.setFillColor(CGColor(red: 0.96, green: 0.95, blue: 0.91, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: cx - 34, y: cy - r / 2 - 34, width: 68, height: 68))
        ctx.restoreGState()

        // Bold dynamic Exploding Fist silhouette overlay
        ctx.setFillColor(CGColor(red: 0.78, green: 0.15, blue: 0.14, alpha: 0.96))
        ctx.setStrokeColor(CGColor(red: 0.98, green: 0.88, blue: 0.44, alpha: 1))
        ctx.setLineWidth(14)

        // Striking flying kick silhouette across center
        let sil = CGMutablePath()
        sil.move(to: CGPoint(x: 240, y: 310))
        sil.addLine(to: CGPoint(x: 430, y: 455))
        sil.addLine(to: CGPoint(x: 810, y: 550)) // Extended kick foot
        sil.addLine(to: CGPoint(x: 790, y: 615))
        sil.addLine(to: CGPoint(x: 470, y: 540))
        sil.addLine(to: CGPoint(x: 410, y: 685)) // Head/shoulder
        sil.addLine(to: CGPoint(x: 320, y: 645))
        sil.addLine(to: CGPoint(x: 350, y: 510))
        sil.addLine(to: CGPoint(x: 195, y: 365))
        sil.closeSubpath()
        ctx.addPath(sil)
        ctx.drawPath(using: .fillStroke)

        // Golden floor band at bottom
        ctx.setFillColor(CGColor(red: 0.72, green: 0.78, blue: 0.44, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: 150))
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.11, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 144, width: size, height: 12))

        // Crisp border rim
        ctx.setStrokeColor(CGColor(red: 0.94, green: 0.80, blue: 0.32, alpha: 1))
        ctx.setLineWidth(20)
        ctx.addPath(pathMask)
        ctx.strokePath()

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
