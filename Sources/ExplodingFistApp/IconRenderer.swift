import AppKit
import CoreGraphics
import ExplodingFistCore
import ImageIO
import UniformTypeIdentifiers

/// Procedural 1024×1024 macOS app icon for `v0.5`: authentic 1985 ZX Spectrum colour identity,
/// Sinclair diagonal rainbow stripe, Yin-Yang crest, and pixel-accurate `Frame 10` flying kick silhouette.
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

        // Classic Spectrum sky-cyan upper backdrop + warm yellow floor band
        ctx.setFillColor(CGColor(red: 0.0, green: 0.92, blue: 0.95, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 240, width: size, height: size - 240))
        ctx.setFillColor(CGColor(red: 1.0, green: 0.94, blue: 0.0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: 240))
        ctx.setFillColor(CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 234, width: size, height: 14))

        // Classic Sinclair ZX Spectrum 4 diagonal colour stripes in top-right corner
        let stripeColors: [CGColor] = [
            CGColor(red: 1.0, green: 0.0, blue: 0.0, alpha: 1),
            CGColor(red: 1.0, green: 1.0, blue: 0.0, alpha: 1),
            CGColor(red: 0.0, green: 0.92, blue: 0.0, alpha: 1),
            CGColor(red: 0.0, green: 0.35, blue: 1.0, alpha: 1)
        ]
        for (i, col) in stripeColors.enumerated() {
            let offset = CGFloat(i) * 44
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 680 + offset, y: 1024))
            p.addLine(to: CGPoint(x: 724 + offset, y: 1024))
            p.addLine(to: CGPoint(x: 1024, y: 724 - offset))
            p.addLine(to: CGPoint(x: 1024, y: 680 - offset))
            p.closeSubpath()
            ctx.setFillColor(col)
            ctx.addPath(p)
            ctx.fillPath()
        }

        // Crisp Yin-Yang disc backdrop
        let cx: CGFloat = 512, cy: CGFloat = 560, r: CGFloat = 310
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.clip()
        ctx.setFillColor(CGColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1))
        ctx.fill(CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1))
        ctx.fill(CGRect(x: cx - r, y: cy - r, width: r, height: r * 2))
        ctx.fillEllipse(in: CGRect(x: cx - r / 2, y: cy, width: r, height: r))
        ctx.setFillColor(CGColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: cx - r / 2, y: cy - r, width: r, height: r))
        ctx.fillEllipse(in: CGRect(x: cx - 34, y: cy + r / 2 - 34, width: 68, height: 68))
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: cx - 34, y: cy - r / 2 - 34, width: 68, height: 68))
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1))
        ctx.setLineWidth(14)
        ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))

        // Stamp authentic ZX Spectrum Frame 10 (Flying Kick) scaled cleanly 12x as red/black pixel art
        let frame = ZXSpectrumAssets.fighterFrames[10]
        let pxScale: CGFloat = 12.0
        let ox: CGFloat = 185
        let topY: CGFloat = 910
        ctx.setFillColor(CGColor(red: 0.84, green: 0.06, blue: 0.08, alpha: 1))
        for piece in frame.pieces where piece.pieceY != 0xFF {
            for (li, line) in piece.scanlines.enumerated() {
                let sy = piece.pieceY + li
                for (bi, byte) in line.bytes.enumerated() {
                    let bx = (line.indent + bi) * 8
                    for bit in 0..<8 {
                        if (byte & UInt8(0x80 >> bit)) != 0 {
                            let rx = ox + CGFloat(bx + bit) * pxScale
                            let ry = topY - CGFloat(sy + 1) * pxScale
                            ctx.fill(CGRect(x: rx, y: ry, width: pxScale, height: pxScale))
                        }
                    }
                }
            }
        }

        // Crisp black outer rim
        ctx.setStrokeColor(CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1))
        ctx.setLineWidth(24)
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
