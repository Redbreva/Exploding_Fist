import AppKit
import BBCFrame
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
        store.preferences.displayMode = .nextGen2027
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

        // 00: Hi-Res Title Attract screen
        scene.debugPump(p1: .neutral, seconds: 0.5)
        shoot("00_hires_title")
        scene.pressKey(12)
        shoot("08_classic_title")
        scene.pressKey(12)
        scene.debugPump(p1: .neutral, seconds: 10)
        shoot("09_demo")

        // 01: BG 1 Great Buddha combat + Yin-Yangs + HUD
        scene.session.startNewGame()
        scene.session.debugSelectStage(.greatBuddha)
        scene.debugPump(p1: FighterControlInput(right: true), seconds: 1.75)
        scene.debugPump(p1: FighterControlInput(right: true, fire: true), seconds: 0.16)
        shoot("01_hires_bg1_buddha")

        // 02: BG 2 Pagoda, Red Torii & Mt Fuji + P1 flying kick vs P2
        scene.session.startNewGame()
        scene.session.debugSelectStage(.pagodaBridge)
        scene.debugPump(p1: FighterControlInput(right: true), seconds: 1.65)
        scene.debugPump(p1: FighterControlInput(up: true, fire: true), seconds: 0.44)
        shoot("02_hires_bg2_fuji")

        // 03: BG 3 Indoor Dojo combat
        scene.session.startNewGame()
        scene.session.debugSelectStage(.dojoCourtyard)
        scene.debugPump(p1: FighterControlInput(up: true, right: true), seconds: 1.8)
        shoot("03_hires_bg3_dojo")

        // 04: Charging Bull Bonus Round on BG 1
        scene.session.startBullBonusDirect(atRank: 3)
        scene.debugPump(p1: .neutral, seconds: 1.35)
        shoot("04_hires_bull_bonus")

        // 05: High Scores overlay (Japanese parchment card)
        scene.pressKey(11)
        scene.pressKey(5)
        shoot("05_hires_high_scores")
        scene.pressKey(5)

        // 06: Controls overlay
        scene.pressKey(6)
        shoot("06_hires_controls")
        scene.pressKey(6)

        // 07: Classic 1985 ZX Spectrum mode via F12 toggle
        scene.session.startNewGame()
        scene.session.debugSelectStage(.pagodaBridge)
        scene.pressKey(12)
        scene.debugPump(p1: FighterControlInput(right: true), seconds: 1.65)
        scene.debugPump(p1: FighterControlInput(up: true, fire: true), seconds: 0.44)
        shoot("07_classic_1985_f12")
        scene.pressKey(12)

        // 120-frame Hi-Res Apple Silicon GPU frame-pacing benchmark
        let benchDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
        benchDesc.usage = [.renderTarget, .shaderRead]
        benchDesc.storageMode = .private
        if let benchTex = device.makeTexture(descriptor: benchDesc) {
            scene.session.startNewGame()
            scene.session.debugSelectStage(.pagodaBridge)
            let start = CACurrentMediaTime()
            for _ in 0..<120 {
                scene.debugPump(p1: FighterControlInput(right: true), seconds: 1.0 / 60.0)
                if let cb = renderer.queue.makeCommandBuffer() {
                    scene.buildAndRender(picturePx: picturePx, to: benchTex, commandBuffer: cb)
                    cb.commit()
                    cb.waitUntilCompleted()
                }
            }
            let elapsedMs = (CACurrentMediaTime() - start) * 1000.0
            print(String(format: "hires 120-frame avg: %.3f ms/frame", elapsedMs / 120.0))
        }
    }
}
