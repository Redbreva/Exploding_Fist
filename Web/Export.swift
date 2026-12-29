import AppKit

// Saves the strip's lettering, as the game's own Atlas draws it, and a list of where each letter is: Export <folder>
let out = URL(fileURLWithPath: CommandLine.arguments[1]), atlas = Atlas.build()

// Only one of its three styles is ever used, so the others are left out, and what is below the last letter.
var letters = [UInt8](repeating: 0, count: atlas.pixels.count), last = 0
func keep(_ uv: SIMD4<Float>) {
    let (x0, y0, x1, y1) = (Int(uv.x * Float(atlas.width)), Int(uv.y * Float(atlas.height)), Int(uv.z * Float(atlas.width)), Int(uv.w * Float(atlas.height)))
    for y in y0..<y1 { for i in (y * atlas.width + x0) * 4..<(y * atlas.width + x1) * 4 { letters[i] = atlas.pixels[i] } }
    last = max(last, y1)
}
let white = atlas.rect("white").uv, table = atlas.glyphs[.mono]!
keep(white)
for g in table.values { keep(g.rect.uv) }
let tall = Float(atlas.height) / Float(last)
func place(_ uv: SIMD4<Float>) -> String { "\(uv.x) \(uv.y * tall) \(uv.z) \(uv.w * tall)" }
var lines = ["\(atlas.width) \(last)", place(white)]
for (c, g) in table.sorted(by: { $0.key < $1.key }) {
    lines.append("\(c.unicodeScalars.first!.value) \(place(g.rect.uv)) \(g.advance) \(g.cell.width) \(g.cell.height) \(g.descentPad) \(g.pad)")
}
try lines.joined(separator: "\n").write(to: out.appendingPathComponent("glyphs.txt"), atomically: true, encoding: .utf8)
let picture = letters.withUnsafeMutableBytes {
    CGContext(data: $0.baseAddress, width: atlas.width, height: last, bitsPerComponent: 8, bytesPerRow: atlas.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
}
try NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("glyphs.png"))
