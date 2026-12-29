import AppleShims
import BBCFrame
import ExplodingFistCore

func makeGame() -> PaintedGame { Player() }

/// The strip's lettering, which Export.swift drew on a Mac with the Mac game's Atlas.
final class Atlas {
    let picture: CGImage
    var width: Int { picture.width }
    var height: Int { picture.height }
    private let white: AtlasRect
    let glyphs: [FontStyle: [Character: Glyph]]
    func rect(_ name: String) -> AtlasRect { white }

    static func build() -> Atlas { Atlas() }
    private init() {
        picture = NSImage(contentsOf: URL(fileURLWithPath: "glyphs.png"))!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let lines = try! String(decoding: Array(Bytes(contentsOf: URL(fileURLWithPath: "glyphs.txt"))), as: UTF8.self).split(separator: "\n").map { $0.split(separator: " ").map { Double(String($0))! } }
        func place(_ v: ArraySlice<Double>) -> AtlasRect { AtlasRect(uv: SIMD4(v.map { Float($0) }), pixelSize: .zero) }
        white = place(lines[1][...])
        glyphs = [.mono: Dictionary(uniqueKeysWithValues: lines[2...].map { v in
            (Character(UnicodeScalar(UInt32(v[0]))!), Glyph(rect: place(v[1...4]), advance: v[5], cell: CGSize(width: v[6], height: v[7]), descentPad: v[8], pad: v[9]))
        })]
    }
}

/// What the Mac's GameView, window and AppDelegate do.
final class Player: PaintedGame, GameSceneHost {
    let input = InputManager(), audio = AudioEngine(), renderer = Renderer(device: MTLCreateSystemDefaultDevice() ?? { fatalError("The Way of the Exploding Fist needs WebGL 2.") }())!
    let scene: GameScene
    private var lastTime = WebClock.now, layout = FrameLayout.fit(FrameLayout.logical), size = FrameLayout.logical
    private var target: MTLTexture!

    init() {
        scene = GameScene(renderer: renderer, audio: audio, input: input)
        scene.host = self
        audio.start()
        input.ensureControllerDiscovery()
    }
    func toggleFullscreen() { js_fullscreen() }
    func quitApp() {}

    func drawFrame(_ ctx: CGContext, _ size: CGSize) {
        self.size = size
        layout = FrameLayout.fit(size)
        scene.stripRect = layout.strip
        scene.hostViewSize = size
        scene.update(dt: WebClock.now - lastTime)
        lastTime = WebClock.now
        let dots = ctx.convertToDeviceSpace(size)
        show(picture(scene, renderer, layout, size, Int(dots.width.rounded()), Int(dots.height.rounded())), ctx, size)
    }
    /// The page counts y down, and a CGContext puts the top of a picture where y is greatest.
    func show(_ i: CGImage, _ ctx: CGContext, _ size: CGSize) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(i, in: CGRect(origin: .zero, size: size))
        ctx.restoreGState()
    }

    /// The game drawn with WebGL, off the screen, at this many dots.
    func picture(_ scene: GameScene, _ renderer: Renderer, _ layout: FrameLayout, _ size: CGSize, _ w: Int, _ h: Int) -> CGImage {
        if target?.width != w || target?.height != h {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: w, height: h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            target = renderer.device.makeTexture(descriptor: d)
        }
        let buffer = renderer.device.makeBuffer(length: w * h * 4, options: .storageModeShared)!, commands = renderer.queue.makeCommandBuffer()!
        scene.buildAndRender(picturePx: layout.picturePixels(viewSize: size, targetWidth: w, targetHeight: h), to: target, commandBuffer: commands)
        let copy = commands.makeBlitCommandEncoder()!
        copy.copy(from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1), to: buffer,
                  destinationOffset: 0, destinationBytesPerRow: w * 4, destinationBytesPerImage: w * h * 4)
        copy.endEncoding()
        commands.commit()
        let provider = CGDataProvider(dataInfo: nil, data: buffer.contents(), size: w * h * 4) { _, _, _ in _ = buffer }!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    // MARK: Keys, mouse and controllers

    private var shifts = (left: false, right: false)
    private func shift(_ k: WebKey, _ down: Bool) -> Bool {
        if k.keyCode == InputManager.K.leftShift { shifts.left = down } else if k.keyCode == InputManager.K.rightShift { shifts.right = down } else { return false }
        input.flagsChanged(NSEvent.ModifierFlags(rawValue: (shifts.left || shifts.right ? 1 : 0) | (shifts.left ? 2 : 0) | (shifts.right ? 4 : 0)))
        return true
    }
    func keyDown(_ k: WebKey) { if !shift(k, true) { input.keyDown(k.keyCode, characters: k.characters, isRepeat: k.isARepeat) } }
    func keyUp(_ k: WebKey) { if !shift(k, false) { input.keyUp(k.keyCode) } }
    /// look.js says which Shift it is.
    func modifiers(shift: Bool, control: Bool) {}
    func mouse(_ kind: Int32, _ button: Int, _ p: CGPoint) {
        let at = CGPoint(x: p.x, y: size.height - p.y)
        switch kind {
        case 0: scene.stripHover = KeyStrip.hit(layout.strip, at)
        case 1: if button == 0, let f = KeyStrip.fKeyNumber(at: at, in: layout.strip) { scene.pressKey(f) }
        case 3: scene.stripHover = nil
        default: break
        }
    }
    /// As in the Mac's menu: Toggle Full Screen.
    func command(_ letter: String) -> Bool { if letter == "f" { js_fullscreen() }; return letter == "f" }
    func leave() { shifts = (false, false); scene.pauseIfPlaying() }
    func fullscreen(_ on: Bool) {}
    /// The digits are for typing in a name.
    var numberKeysInPlay: Int { scene.session.phase == .nameEntry && scene.session.overlay == .none ? 10 : 0 }

    // MARK: Tests

    /// 0 the score, 1 half points, 2 the rank, 3 the opponent's half points, 4 the title page, a fight or typing a name, 7 where the player is,
    /// 8 their move, 9 which way they face, 10 which page is over the picture, 11 sound, 12 music, 13 the control scheme, 14 the number of players,
    /// 15 the effects, 16 the Classic colours, 17 to 19 where the other fighter is, their move and which way they face, 20 the seconds left,
    /// 21 the best score, 22 how many controllers, 23 letters typed, 24 which stage of play, 25 the stage, 26 the bull's round.
    func testState(_ which: Int32) -> Double {
        let s = scene.session, n: Int
        switch which {
        case 0: n = s.scores[0]
        case 1: n = s.scoring.halfPoints[0]
        case 2: n = s.rankIndex
        case 3: n = s.scoring.halfPoints[1]
        case 4: n = s.phase == .titleAttract ? 0 : s.phase == .nameEntry ? 2 : 1
        case 5: n = s.displayMode == .nextGen2027 ? 0 : 2
        case 6: n = s.phase == .paused ? 1 : 0
        case 7: n = s.fighter0.x
        case 8: n = s.fighter0.move
        case 9: n = s.fighter0.facing.rawValue
        case 10: n = s.overlay == .none ? 0 : s.overlay == .highScores ? 1 : 2
        case 11: n = s.soundEnabled ? 1 : 0
        case 12: n = s.musicEnabled ? 1 : 0
        case 13: n = s.controlScheme.rawValue
        case 14: n = s.isTwoPlayer ? 2 : 1
        case 15: n = s.hiresFXEnabled ? 1 : 0
        case 16: n = s.classicPalette.rawValue
        case 17: n = s.fighter1.x
        case 18: n = s.fighter1.move
        case 19: n = s.fighter1.facing.rawValue
        case 20: n = s.scoring.timeRemainingSeconds
        case 21: n = s.scoreStore.highScore1P
        case 22: n = input.activeControllers().count
        case 23: n = s.nameEntryBuffer.count
        case 24: n = switch s.phase { case .titleAttract: 0; case .bowIn: 1; case .fighting: 2; case .pointAward: 3; case .decisionBanner: 4; case .timeBonus: 5; case .boutTransition: 6; case .bullBonus: 7; case .nameEntry: 8; case .paused: 9 }
        case 25: n = s.stage.rawValue
        default: n = s.bull.finished ? 2 : s.phase == .bullBonus ? 1 : 0
        }
        return Double(n)
    }

    /// 0 a new game, at the moment the fight begins, 1 the bull's round, 2 the title page, 3 the same as 1 with the bull stopped by a blow at
    /// the right moment, 4 a stage of the four, 5 a whole game, up to typing a name.
    func testSet(_ which: Int32, _ value: Int) {
        let s = scene.session
        switch which {
        case 0:
            s.startNewGame()
            while s.phase != .fighting { s.step(p1: .neutral, p2: .neutral) }
        case 1: s.startBullBonusDirect(atRank: 3)
        case 2: s.startDemoLoop()
        case 3:
            // The Mac's --trace does the same.
            s.startBullBonusDirect(atRank: 3)
            for t in 0..<180 { s.step(p1: FighterControlInput(down: t >= 75 && t < 110, right: t >= 96 && t < 110), p2: .neutral) }
        case 5:
            // The points for the bull are enough for a name, however the next fight goes.
            testSet(3, 0)
            for _ in 0..<100_000 where s.phase != .nameEntry { s.step(p1: .neutral, p2: .neutral) }
        default: s.debugSelectStage(StageID(rawValue: value)!)
        }
        _ = s.drainEvents()
    }
}

/// A second player's controller: see readPad in the shared page.
@_expose(wasm, "pad2_connect") @_cdecl("pad2_connect")
public func pad2Connect(_ kind: Int32) { GCController.webConnectSecond(kind: kind) }
@_expose(wasm, "pad2_update") @_cdecl("pad2_update")
public func pad2Update() { GCController.webUpdateSecond(UnsafeRawPointer(inbox).assumingMemoryBound(to: Float.self)) }

// MARK: The Mac's proofs, run in the browser

/// Draws the moments that the Mac's --snapshot saves, up to the n-th, counting from 1, and says how many there are.
@_expose(wasm, "test_picture") @_cdecl("test_picture")
public func testPicture(_ n: Int32) -> Int32 {
    let player = game as! Player, renderer = Renderer(device: player.renderer.device)!, store = HighScoreStore(loadFromDisk: false), size = FrameLayout.logical
    store.preferences.displayMode = .nextGen2027
    let input = InputManager(), audio = AudioEngine()
    audio.masterMuted = true
    let scene = GameScene(renderer: renderer, audio: audio, input: input, store: store), layout = FrameLayout.fit(size)
    scene.stripRect = layout.strip
    scene.hostViewSize = size
    var count: Int32 = 0
    Snapshot.run(scene) { _ in
        count += 1
        guard count <= n else { return }
        canvas.begin(scaleX: 2, scaleY: 2)
        player.show(player.picture(scene, renderer, layout, size, 2048, 1664), canvas, size)
        canvas.show()
    }
    return count
}

/// Leaves what the Mac's --trace prints in the inbox, and says how long it is.
@_expose(wasm, "test_trace") @_cdecl("test_trace")
public func testTrace() -> Int32 {
    let text = Array(Trace.run().utf8)
    text.withUnsafeBytes { inbox.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    return Int32(text.count)
}
