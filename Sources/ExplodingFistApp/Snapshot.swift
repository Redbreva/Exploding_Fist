import AppKit
import ExplodingFistCore
import ImageIO
import Metal
import UniformTypeIdentifiers

/// Headless 2048×1664 screenshot generator (`ExplodingFistApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let store = HighScoreStore(loadFromDisk: false)
        store.preferences.controlScheme = .keyboard
        let scene = GameScene(renderer: renderer, audio: audio, input: input, store: store)

        let points = FrameLayout.logical
        let px = (w: 2048, h: 1664)
        let layout = FrameLayout.fit(points)
        scene.stripRect = layout.strip
        scene.hostViewSize = points
        let picturePx = layout.picturePixels(viewSize: points, targetWidth: px.w, targetHeight: px.h)

        func shoot(_ name: String) {
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d),
                  let cb = renderer.queue.makeCommandBuffer() else { return }
            scene.buildAndRender(picturePx: picturePx, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()

            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8,
                                      bytesPerRow: px.w * 4, space: cs, bitmapInfo: info),
                  let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        // 00: Title / Attract Demo (C64 palette)
        scene.debugPump(p1: .neutral, seconds: 2.0)
        shoot("00_title_c64")

        // 01: High Scores overlay
        scene.pressKey(5)
        shoot("01_high_scores")
        scene.pressKey(5)

        // 02: Controls overlay
        scene.pressKey(6)
        shoot("02_controls")
        scene.pressKey(6)

        // 03: Active 1P Combat (C64 Dojo)
        scene.session.startNewGame()
        scene.debugPump(p1: FighterControlInput(right: true), seconds: 1.7)
        scene.debugPump(p1: FighterControlInput(up: true, fire: true), seconds: 0.44)
        shoot("03_combat_c64_flying_kick")

        // 04: Spectrum High-Contrast Palette
        scene.pressKey(9)
        scene.debugPump(p1: FighterControlInput(down: true, fire: true), seconds: 0.2)
        shoot("04_combat_spectrum")
        scene.pressKey(9)

        // 05: Charging Bull Bonus Round
        scene.session.startBullBonusDirect(atRank: 3)
        scene.debugPump(p1: .neutral, seconds: 1.35)
        shoot("05_bull_bonus")

        // 06: Paused
        scene.pressKey(2)
        shoot("06_paused")
    }
}
