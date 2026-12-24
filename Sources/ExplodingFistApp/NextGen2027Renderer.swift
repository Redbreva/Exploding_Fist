import AppKit
import CoreGraphics
import CoreText
import ExplodingFistCore
import ImageIO
import Metal
import simd

/// Milestone 2 (`v1.0`) Hi-Res Hand-Illustrated Metal Renderer.
/// Renders Mark's Nano Banana colored-pencil backdrops (`1024×768`), 59-frame P1 Charcoal-Black Gi &
/// P2 Warm-Cream Gi sprite atlases (`1792×2240`), Charging Bull atlas (`840×448`), dynamic contact
/// shadows, stage-specific ambient effects (sakura, pond ripples, dojo sunbeams/lantern glow),
/// brush-ink impact FX, and cached Japanese-parchment HUD & overlays at locked Apple Silicon frame rates.
final class NextGen2027Renderer: GameRenderer {
    private let device: MTLDevice
    private let linearSampler: MTLSamplerState
    private let backdropPSO: MTLRenderPipelineState
    private let spritePSO: MTLRenderPipelineState

    // Textures
    private var backdropTextures: [MTLTexture] = [] // [0] Buddha, [1] Mt Fuji, [2] Dojo
    private var titleTexture: MTLTexture?
    private var p1Atlas: MTLTexture?
    private var p2Atlas: MTLTexture?
    private var bullAtlas: MTLTexture?
    private var hudTexture: MTLTexture?
    private var whiteTexture: MTLTexture?

    // GPU Triple-Buffered Instance Storage
    private let maxInstances = 1024
    private var instanceBuffers: [MTLBuffer] = []
    private var bufferIndex = 0
    private let lock = NSLock()

    // Cached HUD state
    private struct HUDKey: Equatable {
        var phase: SessionPhase
        var overlay: OverlayPage
        var stage: StageID
        var isTwoPlayer: Bool
        var isDemo: Bool
        var rankTitle: String
        var boutInStage: Int
        var score0: Int
        var score1: Int
        var highScore: Int
        var hp0: Int
        var hp1: Int
        var timeSec: Int
        var banner: String?
        var subBanner: String?
        var controlScheme: ControlScheme
        var padGlyph: PadGlyphStyle
        var nameBuffer: String
        var highScoreTop: [HighScoreEntry]
        var titleHero: Bool
        var judgeVisible: Bool
        var judgeWinner: Int?
    }
    private var lastHUDKey: HUDKey?
    private var hudPixels = [UInt8](repeating: 0, count: 1024 * 768 * 4)

    // Atmospheric & Combat FX State (purely visual)
    private struct AmbientParticle {
        var x: Float
        var y: Float
        var vx: Float
        var vy: Float
        var size: Float
        var phase: Float
        var speed: Float
    }
    private struct BurstParticle {
        var x: Float
        var y: Float
        var vx: Float
        var vy: Float
        var age: Float
        var life: Float
        var size: Float
        var kind: Float // 2 = spark/dust, 3 = ring
        var r: Float
        var g: Float
        var b: Float
        var a: Float
    }
    private var ambient: [AmbientParticle] = []
    private var bursts: [BurstParticle] = []
    private var lastTickTime: Double = -1
    private var prevHit0: Int = 0
    private var prevHit1: Int = 0
    private var prevBullPhase: BullBonusRound.Phase = .charging
    private var shakeMag: Float = 0

    // Backdrop Uniform Struct matching Shaders.swift
    private struct HiResBackdropU {
        var time: Float
        var fxEnabled: Float
        var stageKind: Int32
        var shakeX: Float
        var shakeY: Float
        var pad: SIMD3<Float> = .zero
    }

    init?(device: MTLDevice, library: MTLLibrary, outputFormat: MTLPixelFormat, linearSampler: MTLSamplerState) {
        self.device = device
        self.linearSampler = linearSampler

        // 1. Backdrop Pipeline
        let bgDesc = MTLRenderPipelineDescriptor()
        bgDesc.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        bgDesc.fragmentFunction = library.makeFunction(name: "hiresBackdropFragment")
        bgDesc.colorAttachments[0].pixelFormat = outputFormat

        // 2. Premultiplied Sprite / FX Pipeline
        let spDesc = MTLRenderPipelineDescriptor()
        spDesc.vertexFunction = library.makeFunction(name: "spriteVertex")
        spDesc.fragmentFunction = library.makeFunction(name: "spriteFragment")
        spDesc.colorAttachments[0].pixelFormat = outputFormat
        spDesc.colorAttachments[0].isBlendingEnabled = true
        spDesc.colorAttachments[0].rgbBlendOperation = .add
        spDesc.colorAttachments[0].alphaBlendOperation = .add
        spDesc.colorAttachments[0].sourceRGBBlendFactor = .one
        spDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        spDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        spDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        do {
            self.backdropPSO = try device.makeRenderPipelineState(descriptor: bgDesc)
            self.spritePSO = try device.makeRenderPipelineState(descriptor: spDesc)
        } catch {
            print("NextGen2027Renderer PSO error: \(error)")
            return nil
        }

        for _ in 0..<3 {
            if let buf = device.makeBuffer(length: maxInstances * MemoryLayout<SpriteInstance>.stride, options: .storageModeShared) {
                instanceBuffers.append(buf)
            }
        }

        // White 4x4 fallback texture
        let wDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: 4, height: 4, mipmapped: false)
        wDesc.usage = [.shaderRead]
        if let wt = device.makeTexture(descriptor: wDesc) {
            let whiteBytes = [UInt8](repeating: 255, count: 4 * 4 * 4)
            wt.replace(region: MTLRegionMake2D(0, 0, 4, 4), mipmapLevel: 0, withBytes: whiteBytes, bytesPerRow: 16)
            self.whiteTexture = wt
        }

        // HUD Overlay Texture (1024x768)
        let hDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: 1024, height: 768, mipmapped: false)
        hDesc.usage = [.shaderRead]
        self.hudTexture = device.makeTexture(descriptor: hDesc)

        // Load Hi-Res Textures
        let bgNames = ["bg1_buddha", "bg2_fuji", "bg3_dojo"]
        for n in bgNames {
            if let tex = Self.loadTexture(device: device, name: n, ext: "jpg") {
                backdropTextures.append(tex)
            }
        }
        self.titleTexture = Self.loadTexture(device: device, name: "title_hires", ext: "jpg")
        self.p1Atlas = Self.loadTexture(device: device, name: "p1_atlas", ext: "png")
        self.p2Atlas = Self.loadTexture(device: device, name: "p2_atlas", ext: "png")
        self.bullAtlas = Self.loadTexture(device: device, name: "bull_atlas", ext: "png")

        // Seed 24 reusable ambient particles
        for i in 0..<24 {
            let fi = Float(i)
            ambient.append(AmbientParticle(
                x: (fi * 173.0).truncatingRemainder(dividingBy: 1024.0),
                y: (fi * 97.0).truncatingRemainder(dividingBy: 720.0),
                vx: -18.0 - Float(i % 5) * 6.0,
                vy: 14.0 + Float(i % 4) * 5.0,
                size: 5.0 + Float(i % 4) * 2.5,
                phase: fi * 0.71,
                speed: 1.2 + Float(i % 3) * 0.4
            ))
        }
    }

    static func resourceURL(name: String, ext: String) -> URL? {
        if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "HiRes") {
            return u
        }
        if let resDir = Bundle.main.resourceURL {
            let candidate = resDir.appendingPathComponent("HiRes/\(name).\(ext)")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        #if SWIFT_PACKAGE
        if let u = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "HiRes") {
            return u
        }
        if let u = Bundle.module.url(forResource: name, withExtension: ext) {
            return u
        }
        #endif
        return nil
    }

    private static func loadTexture(device: MTLDevice, name: String, ext: String) -> MTLTexture? {
        guard let url = resourceURL(name: name, ext: ext),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            print("NextGen2027Renderer missing resource: \(name).\(ext)")
            return nil
        }
        let w = cgImg.width
        let h = cgImg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w * 4, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: w, height: h))

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: true)
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * 4)
        if let q = device.makeCommandQueue(), let cb = q.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: tex)
            blit.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
        }
        return tex
    }

    // MARK: - GameRenderer Entry Point

    func renderPicture(snapshot s: RenderSnapshot, picturePx: SIMD4<Float>,
                       to target: MTLTexture, commandBuffer cb: MTLCommandBuffer,
                       encoder enc: MTLRenderCommandEncoder) {
        let isTitleHero = (s.phase == .titleAttract) && (s.elapsedSeconds.truncatingRemainder(dividingBy: 18.0) < 9) && (s.overlay == .none)
        let stageIdx = max(0, min(2, s.stage.zxBackgroundIndex))

        // Update particles & strike impacts cleanly
        stepEffects(snapshot: s, isTitleHero: isTitleHero, stageIdx: stageIdx)

        // 1. Draw Backdrop (`bg1_buddha` / `bg2_fuji` / `bg3_dojo` or `title_hires`)
        let bgTex: MTLTexture? = isTitleHero ? (titleTexture ?? backdropTextures.first) : (stageIdx < backdropTextures.count ? backdropTextures[stageIdx] : backdropTextures.first)
        if let bgTex {
            var u = HiResBackdropU(
                time: Float(s.elapsedSeconds),
                fxEnabled: (s.hiresFXEnabled && !isTitleHero && s.overlay == .none) ? 1.0 : 0.0,
                stageKind: isTitleHero ? 3 : Int32(stageIdx),
                shakeX: shakeMag > 0.05 ? sinf(Float(s.elapsedSeconds) * 92.0) * shakeMag : 0.0,
                shakeY: shakeMag > 0.05 ? cosf(Float(s.elapsedSeconds) * 76.0) * shakeMag * 0.7 : 0.0
            )
            enc.setRenderPipelineState(backdropPSO)
            enc.setFragmentTexture(bgTex, index: 0)
            enc.setFragmentSamplerState(linearSampler, index: 0)
            enc.setFragmentBytes(&u, length: MemoryLayout<HiResBackdropU>.stride, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }

        // Pre-pass: gather shadows, fighters, bull, ambient/burst FX, and HUD overlay
        lock.lock()
        let buf = instanceBuffers[bufferIndex]
        bufferIndex = (bufferIndex + 1) % instanceBuffers.count
        lock.unlock()

        var fxItems: [SpriteInstance] = []
        var p1Item: SpriteInstance?
        var p2Item: SpriteInstance?
        var bullItem: SpriteInstance?
        var foregroundFX: [SpriteInstance] = []

        if !isTitleHero && s.overlay == .none && s.phase != .nameEntry {
            let f0x = mapFighterX(s.fighter0.x, prevX: s.fighter0.prevX, alpha: s.alpha)
            let f0y = mapFighterY(s.fighter0.y, prevY: s.fighter0.prevY, alpha: s.alpha)
            let air0 = max(0, Float(FistConstants.floorY - s.fighter0.y) * 8.0)

            // P1 Shadow + Sprite
            fxItems.append(makeShadow(centerX: f0x + 112.0, floorY: 706.0, airHeight: air0))
            p1Item = makeFighterInstance(frame: s.fighter0.frame, topX: f0x, topY: f0y,
                                         facingLeft: s.fighter0.facing == .left, hitFlash: s.fighter0.hitReaction != 0)

            if s.phase == .bullBonus && s.bull.active {
                let bx = mapBullX(s.bull.x, prevX: s.bull.prevX, alpha: s.alpha)
                let by: Float = 492.0 + Float(s.bull.y - FistConstants.floorY) * 8.0
                fxItems.append(makeShadow(centerX: bx + 140.0, floorY: 710.0, airHeight: 0, width: 175.0))
                bullItem = makeBullInstance(frame: s.bull.frame, topX: bx, topY: by)
            } else {
                let f1x = mapFighterX(s.fighter1.x, prevX: s.fighter1.prevX, alpha: s.alpha)
                let f1y = mapFighterY(s.fighter1.y, prevY: s.fighter1.prevY, alpha: s.alpha)
                let air1 = max(0, Float(FistConstants.floorY - s.fighter1.y) * 8.0)
                fxItems.append(makeShadow(centerX: f1x + 112.0, floorY: 706.0, airHeight: air1))
                p2Item = makeFighterInstance(frame: s.fighter1.frame, topX: f1x, topY: f1y,
                                             facingLeft: s.fighter1.facing == .left, hitFlash: s.fighter1.hitReaction != 0)
            }

            // Atmospheric & Combat FX
            if s.hiresFXEnabled {
                appendAmbientFX(stageIdx: stageIdx, time: Float(s.elapsedSeconds), into: &foregroundFX)
                appendBurstFX(into: &foregroundFX)
            }
        }

        // Update cached HUD texture if any displayed field changed
        updateHUDTextureIfNeeded(s: s, isTitleHero: isTitleHero)

        // Upload & draw batched sprite passes (`1024 × 768` Y-up coordinates)
        var xform = SIMD4<Float>(512.0, 384.0, 2.0 / 1024.0, 2.0 / 768.0)
        enc.setRenderPipelineState(spritePSO)
        enc.setVertexBytes(&xform, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
        enc.setFragmentSamplerState(linearSampler, index: 0)

        var allItems: [SpriteInstance] = []
        allItems.reserveCapacity(128)

        let shadowRange = 0..<fxItems.count
        allItems.append(contentsOf: fxItems)

        // Order fighters cleanly (attacker on top!)
        let p1First = !(s.fighter0.isAttacking && !s.fighter1.isAttacking)
        var spriteDraws: [(Range<Int>, MTLTexture?)] = []

        func appendOne(_ inst: SpriteInstance?, _ tex: MTLTexture?) {
            guard let inst, let tex else { return }
            let start = allItems.count
            allItems.append(inst)
            spriteDraws.append((start..<(start + 1), tex))
        }

        if p1First {
            appendOne(p1Item, p1Atlas)
            appendOne(p2Item, p2Atlas)
            appendOne(bullItem, bullAtlas)
        } else {
            appendOne(p2Item, p2Atlas)
            appendOne(bullItem, bullAtlas)
            appendOne(p1Item, p1Atlas)
        }

        let fgStart = allItems.count
        allItems.append(contentsOf: foregroundFX)
        let fgRange = fgStart..<allItems.count

        let hudStart = allItems.count
        if hudTexture != nil {
            allItems.append(SpriteInstance(
                posSize: SIMD4(512.0, 384.0, 1024.0, 768.0),
                uv: SIMD4(0, 0, 1, 1),
                color: SIMD4(1, 1, 1, 1),
                extra: .zero
            ))
        }
        let hudRange = hudStart..<allItems.count

        let count = min(allItems.count, maxInstances)
        if count > 0 {
            allItems.prefix(count).withUnsafeBytes { raw in
                buf.contents().copyMemory(from: raw.baseAddress!, byteCount: count * MemoryLayout<SpriteInstance>.stride)
            }
            enc.setVertexBuffer(buf, offset: 0, index: 0)

            if !shadowRange.isEmpty, let wt = whiteTexture {
                enc.setFragmentTexture(wt, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: shadowRange.count, baseInstance: shadowRange.lowerBound)
            }
            for (range, tex) in spriteDraws {
                if let tex, !range.isEmpty {
                    enc.setFragmentTexture(tex, index: 0)
                    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: range.count, baseInstance: range.lowerBound)
                }
            }
            if !fgRange.isEmpty, let wt = whiteTexture {
                enc.setFragmentTexture(wt, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: fgRange.count, baseInstance: fgRange.lowerBound)
            }
            if !hudRange.isEmpty, let hTex = hudTexture {
                enc.setFragmentTexture(hTex, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: hudRange.count, baseInstance: hudRange.lowerBound)
            }
        }
    }

    // MARK: - Sprite & Shadow Geometry (`4×` aligned to ZX Spectrum simulation)

    private func mapFighterX(_ x: Int, prevX: Int, alpha: Double) -> Float {
        let interp = Double(prevX) + Double(x - prevX) * alpha
        let zx = max(0.0, min(198.0, interp * 1.32))
        return Float(zx * 4.0)
    }

    private func mapFighterY(_ y: Int, prevY: Int, alpha: Double) -> Float {
        let interp = Double(prevY) + Double(y - prevY) * alpha
        return 438.0 + Float(interp - Double(FistConstants.floorY)) * 8.0
    }

    private func mapBullX(_ x: Int, prevX: Int, alpha: Double) -> Float {
        let interp = Double(prevX) + Double(x - prevX) * alpha
        let zx = max(-45.0, min(252.0, interp * 1.32))
        return Float(zx * 4.0) - 28.0
    }

    private func makeShadow(centerX: Float, floorY: Float, airHeight: Float, width: Float = 132.0) -> SpriteInstance {
        let scale = max(0.55, 1.0 - airHeight / 220.0)
        let alpha = 0.42 * expf(-airHeight / 95.0)
        let cy = 768.0 - floorY
        return SpriteInstance(
            posSize: SIMD4(centerX, cy, width * scale, 26.0 * scale),
            uv: SIMD4(0, 0, 1, 1),
            color: SIMD4(0.04, 0.03, 0.02, alpha),
            extra: SIMD4(0, 1.0, 0, 0)
        )
    }

    private func makeFighterInstance(frame: Int, topX: Float, topY: Float, facingLeft: Bool, hitFlash: Bool) -> SpriteInstance {
        let f = max(0, min(58, frame))
        let col = Float(f % 8)
        let row = Float(f / 8)
        let du: Float = 1.0 / 8.0
        let dv: Float = 1.0 / 8.0
        let u0 = col * du + 0.0005
        let u1 = (col + 1) * du - 0.0005
        let v0 = row * dv + 0.0005
        let v1 = (row + 1) * dv - 0.0005

        let uv = facingLeft ? SIMD4(u1, v0, u0, v1) : SIMD4(u0, v0, u1, v1)
        let tint: RGBA = hitFlash ? SIMD4(1.0, 0.86, 0.82, 1.0) : SIMD4(1.0, 1.0, 1.0, 1.0)
        let cx = topX + 112.0
        let cy = 768.0 - (topY + 140.0)
        return SpriteInstance(posSize: SIMD4(cx, cy, 224.0, 280.0), uv: uv, color: tint, extra: .zero)
    }

    private func makeBullInstance(frame: Int, topX: Float, topY: Float) -> SpriteInstance {
        let idx: Int
        switch frame {
        case 0x3B: idx = 0
        case 0x3C, 0x3F: idx = 1
        case 0x3D: idx = 2
        case 0x3E: idx = 3
        case 0x42: idx = 4
        case 0x40, 0x41: idx = 5
        default: idx = abs(frame) % 4
        }
        let col = Float(idx % 3)
        let row = Float(idx / 3)
        let u0 = col / 3.0 + 0.0005
        let u1 = (col + 1) / 3.0 - 0.0005
        let v0 = row / 2.0 + 0.0005
        let v1 = (row + 1) / 2.0 - 0.0005
        let cx = topX + 140.0
        let cy = 768.0 - (topY + 112.0)
        return SpriteInstance(posSize: SIMD4(cx, cy, 280.0, 224.0), uv: SIMD4(u0, v0, u1, v1), color: SIMD4(1, 1, 1, 1), extra: .zero)
    }

    // MARK: - Ambient & Strike Particles

    private func stepEffects(snapshot s: RenderSnapshot, isTitleHero: Bool, stageIdx: Int) {
        let now = s.elapsedSeconds
        let dt: Float
        if lastTickTime < 0 || now < lastTickTime {
            dt = 1.0 / 60.0
        } else {
            dt = Float(min(0.05, now - lastTickTime))
        }
        lastTickTime = now

        if isTitleHero || s.phase == .paused || s.overlay != .none {
            return
        }

        // Advance ambient petals / sun motes
        for i in ambient.indices {
            ambient[i].x += (ambient[i].vx + sinf(Float(now) * ambient[i].speed + ambient[i].phase) * 14.0) * dt
            ambient[i].y += ambient[i].vy * dt
            if ambient[i].x < -16 { ambient[i].x += 1056 }
            if ambient[i].y > 740 { ambient[i].y = -12; ambient[i].x = Float((i * 199 + Int(now * 60)) % 1024) }
        }

        // Detect new hits for shockwaves + dust + micro-shake
        if s.fighter0.hitReaction != 0 && prevHit0 == 0 {
            let hx = mapFighterX(s.fighter0.x, prevX: s.fighter0.prevX, alpha: 1.0) + 112.0
            spawnImpactBurst(x: hx, y: 545.0, crimson: true)
        }
        if s.fighter1.hitReaction != 0 && prevHit1 == 0 {
            let hx = mapFighterX(s.fighter1.x, prevX: s.fighter1.prevX, alpha: 1.0) + 112.0
            spawnImpactBurst(x: hx, y: 545.0, crimson: true)
        }
        if s.bull.active && s.bull.phase == .bullStopped && prevBullPhase == .charging {
            let bx = mapBullX(s.bull.x, prevX: s.bull.prevX, alpha: 1.0) + 50.0
            spawnImpactBurst(x: bx, y: 635.0, crimson: false)
        }
        prevHit0 = s.fighter0.hitReaction
        prevHit1 = s.fighter1.hitReaction
        prevBullPhase = s.bull.phase

        shakeMag = max(0, shakeMag - dt * 18.0)

        for i in bursts.indices.reversed() {
            bursts[i].age += dt
            if bursts[i].age >= bursts[i].life {
                bursts.remove(at: i)
                continue
            }
            bursts[i].x += bursts[i].vx * dt
            bursts[i].y += bursts[i].vy * dt
            if bursts[i].kind < 2.5 {
                bursts[i].vy += 120.0 * dt
            }
        }
    }

    private func spawnImpactBurst(x: Float, y: Float, crimson: Bool) {
        shakeMag = 4.2
        bursts.append(BurstParticle(x: x, y: y, vx: 0, vy: 0, age: 0, life: 0.28, size: 32, kind: 3.0,
                                    r: crimson ? 0.92 : 0.96, g: crimson ? 0.22 : 0.78, b: 0.14, a: 0.85))
        for k in 0..<10 {
            let ang = Float(k) * (2.0 * .pi / 10.0) + 0.25
            let spd = 90.0 + Float((k * 37) % 90)
            bursts.append(BurstParticle(
                x: x, y: y,
                vx: cosf(ang) * spd, vy: sinf(ang) * spd - 35.0,
                age: 0, life: 0.34,
                size: 7.0 + Float(k % 3) * 2.5,
                kind: 2.0,
                r: k % 2 == 0 ? 0.96 : 0.88, g: k % 2 == 0 ? 0.78 : 0.68, b: 0.44, a: 0.85
            ))
        }
        if bursts.count > 48 { bursts.removeFirst(bursts.count - 48) }
    }

    private func appendAmbientFX(stageIdx: Int, time: Float, into out: inout [SpriteInstance]) {
        for (i, p) in ambient.enumerated() {
            if stageIdx == 0 {
                // BG1 Buddha: drifting pink sakura petals
                let r: Float = (i % 3 == 0) ? 0.98 : 0.95
                let g: Float = 0.68 + Float(i % 2) * 0.10
                let b: Float = 0.78
                let w = p.size * (0.9 + 0.3 * sinf(time * 3.0 + p.phase))
                let h = p.size * 0.65
                out.append(SpriteInstance(
                    posSize: SIMD4(p.x, 768.0 - p.y, w, h),
                    uv: .zero,
                    color: SIMD4(r, g, b, 0.75),
                    extra: SIMD4(time * p.speed + p.phase, 2.0, 0, 0)
                ))
            } else if stageIdx == 2 {
                // BG3 Dojo: floating sunlit dust motes on right-hand sunbeam
                guard p.x > 460 else { continue }
                let a = 0.22 + 0.16 * sinf(time * 2.4 + p.phase)
                out.append(SpriteInstance(
                    posSize: SIMD4(p.x, 768.0 - p.y, p.size * 0.7, p.size * 0.7),
                    uv: .zero,
                    color: SIMD4(1.0, 0.92, 0.72, a),
                    extra: SIMD4(0, 2.0, 0, 0)
                ))
            } else {
                // BG2 Mt Fuji: soft sunlit pollen/breeze motes
                guard i < 14 else { continue }
                let a = 0.25 + 0.15 * sinf(time * 2.0 + p.phase)
                out.append(SpriteInstance(
                    posSize: SIMD4(p.x, 768.0 - p.y, p.size * 0.65, p.size * 0.65),
                    uv: .zero,
                    color: SIMD4(1.0, 0.96, 0.84, a),
                    extra: SIMD4(0, 2.0, 0, 0)
                ))
            }
        }
    }

    private func appendBurstFX(into out: inout [SpriteInstance]) {
        for b in bursts {
            let t = b.age / b.life
            if b.kind >= 2.5 {
                let sz = b.size + t * 120.0
                out.append(SpriteInstance(
                    posSize: SIMD4(b.x, 768.0 - b.y, sz, sz),
                    uv: .zero,
                    color: SIMD4(b.r, b.g, b.b, b.a * (1.0 - t)),
                    extra: SIMD4(0, 3.0, 0, 0)
                ))
            } else {
                let sz = b.size * (1.0 - 0.4 * t)
                out.append(SpriteInstance(
                    posSize: SIMD4(b.x, 768.0 - b.y, sz, sz),
                    uv: .zero,
                    color: SIMD4(b.r, b.g, b.b, b.a * (1.0 - t)),
                    extra: SIMD4(0, 2.0, 0, 0)
                ))
            }
        }
    }

    // MARK: - Cached Japanese-Parchment HUD & Overlays (`CGContext` -> `hudTexture`)

    private func updateHUDTextureIfNeeded(s: RenderSnapshot, isTitleHero: Bool) {
        let key = HUDKey(
            phase: s.phase,
            overlay: s.overlay,
            stage: s.stage,
            isTwoPlayer: s.isTwoPlayer,
            isDemo: s.isDemo,
            rankTitle: s.rankTitle,
            boutInStage: s.boutInStage,
            score0: s.scores[0],
            score1: s.scores[1],
            highScore: s.highScore,
            hp0: s.halfPoints[0],
            hp1: s.halfPoints[1],
            timeSec: s.timeRemainingSeconds,
            banner: s.bannerText,
            subBanner: s.subBannerText,
            controlScheme: s.controlScheme,
            padGlyph: s.padGlyphStyle,
            nameBuffer: s.nameEntryBuffer,
            highScoreTop: s.overlay == .highScores ? Array(s.highScores.prefix(10)) : [],
            titleHero: isTitleHero,
            judgeVisible: s.judgeVisible,
            judgeWinner: s.judgeWinnerIndex
        )
        guard key != lastHUDKey, let hTex = hudTexture else { return }
        lastHUDKey = key

        hudPixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            memset(base, 0, 1024 * 768 * 4)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            guard let ctx = CGContext(data: base, width: 1024, height: 768, bitsPerComponent: 8,
                                      bytesPerRow: 1024 * 4, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            if s.overlay == .highScores {
                drawHighScoresParchment(ctx, s: s)
            } else if s.overlay == .controls {
                drawControlsParchment(ctx, s: s)
            } else if s.phase == .nameEntry {
                drawNameEntryParchment(ctx, s: s)
            } else if isTitleHero {
                drawTitleHint(ctx, s: s)
            } else {
                drawTopParchmentHUD(ctx, s: s)
                if s.phase == .paused {
                    drawPausedParchment(ctx)
                } else if let banner = s.bannerText, !banner.isEmpty, s.phase != .titleAttract {
                    drawCalloutBanner(ctx, main: banner, sub: s.subBannerText)
                }
            }
        }
        hTex.replace(region: MTLRegionMake2D(0, 0, 1024, 768), mipmapLevel: 0, withBytes: hudPixels, bytesPerRow: 1024 * 4)
    }

    // CoreGraphics helper (converts top-left `yTop` cleanly into Y-up CGContext space)
    private func cgRect(x: CGFloat, yTop: CGFloat, w: CGFloat, h: CGFloat) -> CGRect {
        CGRect(x: x, y: 768.0 - yTop - h, width: w, height: h)
    }

    private func drawParchmentCard(_ ctx: CGContext, rect: CGRect, radius: CGFloat = 12, alpha: CGFloat = 0.88) {
        let p = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.96, green: 0.93, blue: 0.85, alpha: alpha))
        ctx.addPath(p)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.24, green: 0.17, blue: 0.11, alpha: 0.92))
        ctx.setLineWidth(2.4)
        ctx.addPath(p)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawText(_ ctx: CGContext, _ text: String, x: CGFloat, yTop: CGFloat, size: CGFloat,
                          weight: NSFont.Weight = .bold, color: NSColor, align: NSTextAlignment = .left,
                          width: CGFloat = 600, serif: Bool = false) {
        let font: NSFont
        if serif {
            font = NSFont(name: "Palatino-Bold", size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
        } else {
            font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        }
        let pStyle = NSMutableParagraphStyle()
        pStyle.alignment = align
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: pStyle
        ]
        let ns = NSAttributedString(string: text, attributes: attrs)
        let box = cgRect(x: x, yTop: yTop, w: width, h: size * 1.45)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ns.draw(in: box)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawTopParchmentHUD(_ ctx: CGContext, s: RenderSnapshot) {
        let ink = NSColor(calibratedRed: 0.14, green: 0.10, blue: 0.08, alpha: 1)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)

        // Left P1 card
        drawParchmentCard(ctx, rect: cgRect(x: 18, yTop: 14, w: 236, h: 78), radius: 10, alpha: 0.84)
        drawText(ctx, s.isTwoPlayer ? "P1" : "1P", x: 30, yTop: 20, size: 15, color: crimson)
        drawText(ctx, String(format: "%06d", s.scores[0]), x: 64, yTop: 18, size: 22, color: ink)
        drawText(ctx, s.isDemo ? "DEMO MODE" : (s.isTwoPlayer ? "BOUT \(s.boutInStage) OF 4" : s.rankTitle),
                 x: 30, yTop: 44, size: 14, color: ink, serif: true)
        drawYinYangRow(ctx, halfPoints: s.halfPoints[0], x: 30, yTop: 64)

        // Center Timer & Hi-Score Seal
        drawParchmentCard(ctx, rect: cgRect(x: 412, yTop: 14, w: 200, h: 66), radius: 10, alpha: 0.84)
        drawText(ctx, String(format: "%02d", max(0, s.timeRemainingSeconds)), x: 412, yTop: 16, size: 32,
                 color: s.timeRemainingSeconds <= 5 ? crimson : ink, align: .center, width: 200)
        drawText(ctx, String(format: "HI %06d", s.highScore), x: 412, yTop: 54, size: 13, color: ink, align: .center, width: 200)

        // Right P2 / CPU card
        drawParchmentCard(ctx, rect: cgRect(x: 770, yTop: 14, w: 236, h: 78), radius: 10, alpha: 0.84)
        drawText(ctx, s.isTwoPlayer ? "P2" : (s.isDemo ? "CPU 2" : "OPPONENT"), x: 782, yTop: 20, size: 14, color: crimson)
        if s.isTwoPlayer || s.isDemo {
            drawText(ctx, String(format: "%06d", s.scores[1]), x: 868, yTop: 18, size: 22, color: ink, align: .right, width: 124)
        } else {
            drawText(ctx, s.stage.title.uppercased(), x: 782, yTop: 42, size: 12, color: ink, serif: true)
        }
        drawYinYangRow(ctx, halfPoints: s.halfPoints[1], x: 782, yTop: 64)

        if s.phase == .titleAttract {
            drawTitleHint(ctx, s: s, yTop: 100)
        }

        // Judge Callout Seal above the referee when judge announces decision
        if s.judgeVisible {
            let jx: CGFloat = s.stage.judgeOnRight ? 765 : 68
            drawParchmentCard(ctx, rect: cgRect(x: jx, yTop: 432, w: 190, h: 34), radius: 8, alpha: 0.92)
            let msg = s.judgeWinnerIndex == 0
                ? (s.isTwoPlayer ? "JUDGE: P1" : "JUDGE: 1P")
                : (s.judgeWinnerIndex == 1 ? (s.isTwoPlayer ? "JUDGE: P2" : "JUDGE: OPP") : "DRAW")
            drawText(ctx, msg, x: jx, yTop: 439, size: 14, color: crimson, align: .center, width: 190)
        }
    }

    private func drawYinYangRow(_ ctx: CGContext, halfPoints: Int, x: CGFloat, yTop: CGFloat) {
        let hp = max(0, min(4, halfPoints))
        for slot in 0..<2 {
            let sx = x + CGFloat(slot) * 28.0
            let r: CGFloat = 10.5
            let cx = sx + r + 2
            let cy = 768.0 - (yTop + r)
            let slotPoints = max(0, min(2, hp - slot * 2))

            // Base outline disc
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(red: 0.22, green: 0.16, blue: 0.12, alpha: 0.9))
            ctx.setLineWidth(1.6)
            ctx.setFillColor(CGColor(red: 0.92, green: 0.88, blue: 0.79, alpha: 0.5))
            ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            if slotPoints >= 1 {
                ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                ctx.clip()
                ctx.setFillColor(CGColor(red: 0.12, green: 0.10, blue: 0.09, alpha: 1))
                ctx.fill(CGRect(x: cx - r, y: cy - r, width: r, height: r * 2))
                ctx.fillEllipse(in: CGRect(x: cx - r / 2, y: cy, width: r, height: r))
                ctx.setFillColor(CGColor(red: 0.98, green: 0.96, blue: 0.91, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: cx - r / 2, y: cy - r, width: r, height: r))
                if slotPoints >= 2 {
                    ctx.setFillColor(CGColor(red: 0.98, green: 0.96, blue: 0.91, alpha: 1))
                    ctx.fillEllipse(in: CGRect(x: cx - 2.2, y: cy + r / 2 - 2.2, width: 4.4, height: 4.4))
                    ctx.setFillColor(CGColor(red: 0.12, green: 0.10, blue: 0.09, alpha: 1))
                    ctx.fillEllipse(in: CGRect(x: cx - 2.2, y: cy - r / 2 - 2.2, width: 4.4, height: 4.4))
                } else {
                    // Half Yin-Yang wipes right side translucent
                    ctx.setFillColor(CGColor(red: 0.92, green: 0.88, blue: 0.79, alpha: 0.9))
                    ctx.fill(CGRect(x: cx, y: cy - r, width: r, height: r * 2))
                }
            }
            ctx.restoreGState()
        }
    }

    private func drawTitleHint(_ ctx: CGContext, s: RenderSnapshot, yTop: CGFloat = 690) {
        drawParchmentCard(ctx, rect: cgRect(x: 192, yTop: yTop, w: 640, h: 64), radius: 9, alpha: 0.92)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)
        let ink = NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.08, alpha: 1)
        let label = s.isTwoPlayer ? "2P VERSUS — PRESS F1 OR SPACE TO FIGHT" : "PRESS F1 OR SPACE TO BEGIN TOURNAMENT"
        drawText(ctx, label, x: 192, yTop: yTop + 7, size: 16, color: crimson, align: .center, width: 640)
        // The best three scores, side by side to leave the picture clear
        for (i, e) in s.highScores.prefix(3).enumerated() {
            let x = 212 + CGFloat(i) * 206
            drawText(ctx, "\(i + 1).  \(e.name)", x: x, yTop: yTop + 35, size: 15, color: ink, width: 120)
            drawText(ctx, "\(e.score)", x: x + 98, yTop: yTop + 35, size: 15, color: ink, align: .right, width: 90)
        }
    }

    private func drawCalloutBanner(_ ctx: CGContext, main: String, sub: String?) {
        let h: CGFloat = (sub != nil) ? 74 : 48
        drawParchmentCard(ctx, rect: cgRect(x: 262, yTop: 112, w: 500, h: h), radius: 12, alpha: 0.92)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)
        let ink = NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.08, alpha: 1)
        drawText(ctx, main, x: 262, yTop: 120, size: 24, color: crimson, align: .center, width: 500, serif: true)
        if let sub {
            drawText(ctx, sub, x: 262, yTop: 150, size: 15, color: ink, align: .center, width: 500)
        }
    }

    private func drawPausedParchment(_ ctx: CGContext) {
        ctx.setFillColor(CGColor(red: 0.05, green: 0.04, blue: 0.03, alpha: 0.45))
        ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
        drawParchmentCard(ctx, rect: cgRect(x: 312, yTop: 280, w: 400, h: 176), radius: 14, alpha: 0.95)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)
        let ink = NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.08, alpha: 1)
        drawText(ctx, "PAUSED", x: 312, yTop: 300, size: 32, color: crimson, align: .center, width: 400, serif: true)
        drawText(ctx, "Press F1 or P to Resume", x: 312, yTop: 356, size: 18, color: ink, align: .center, width: 400)
        drawText(ctx, "Press F11 for Title  •  F12 Classic 1985", x: 312, yTop: 392, size: 15, color: ink, align: .center, width: 400)
    }

    private func drawHighScoresParchment(_ ctx: CGContext, s: RenderSnapshot) {
        ctx.setFillColor(CGColor(red: 0.05, green: 0.04, blue: 0.03, alpha: 0.58))
        ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
        drawParchmentCard(ctx, rect: cgRect(x: 132, yTop: 54, w: 760, h: 660), radius: 16, alpha: 0.96)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)
        let ink = NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.08, alpha: 1)
        let gold = NSColor(calibratedRed: 0.56, green: 0.36, blue: 0.04, alpha: 1)

        drawText(ctx, "THE WAY OF THE EXPLODING FIST", x: 132, yTop: 76, size: 22, color: ink, align: .center, width: 760, serif: true)
        drawText(ctx, "GRAND MASTER HALL OF FAME", x: 132, yTop: 112, size: 28, color: crimson, align: .center, width: 760, serif: true)

        for (i, e) in s.highScores.prefix(10).enumerated() {
            let y = 174 + CGFloat(i) * 44
            let c = (i == 0) ? crimson : (i < 3 ? gold : ink)
            drawText(ctx, String(format: "%2d.", i + 1), x: 188, yTop: y, size: 22, color: c)
            drawText(ctx, e.name, x: 256, yTop: y, size: 22, color: c)
            drawText(ctx, e.rankTitle, x: 460, yTop: y, size: 20, color: c, serif: true)
            drawText(ctx, String(format: "%6d", e.score), x: 640, yTop: y, size: 22, color: c, align: .right, width: 180)
        }
        drawText(ctx, "PRESS F5 OR SPACE TO RETURN", x: 132, yTop: 654, size: 17, color: crimson, align: .center, width: 760)
    }

    private func drawControlsParchment(_ ctx: CGContext, s: RenderSnapshot) {
        ctx.setFillColor(CGColor(red: 0.05, green: 0.04, blue: 0.03, alpha: 0.58))
        ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
        drawParchmentCard(ctx, rect: cgRect(x: 82, yTop: 42, w: 860, h: 684), radius: 16, alpha: 0.96)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)
        let ink = NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.08, alpha: 1)
        let teal = NSColor(calibratedRed: 0.12, green: 0.36, blue: 0.44, alpha: 1)

        drawText(ctx, "18-MOVE MARTIAL ARTS SCROLL  (F8: \(s.controlScheme.title))",
                 x: 82, yTop: 64, size: 24, color: crimson, align: .center, width: 860, serif: true)

        let fireHint: String
        switch s.padGlyphStyle {
        case .playStation: fireHint = "Cross / Square / R1"
        case .xbox: fireHint = "A / X / RB"
        case .none: fireHint = "Space / F / Left Shift"
        }
        drawText(ctx, "1P Move: Arrows or WASD  •  Fire: \(fireHint)  •  Q/E: Spin-Turn  •  F12: Classic 1985 / Hi-Res",
                 x: 82, yTop: 106, size: 15, color: teal, align: .center, width: 860)

        drawText(ctx, "WITHOUT FIRE HELD", x: 120, yTop: 150, size: 19, color: crimson, serif: true)
        drawText(ctx, "WITH FIRE HELD", x: 540, yTop: 150, size: 19, color: crimson, serif: true)

        let leftCol = [
            "Forward / Back       Walk / Auto-Block",
            "Up                   Jump Straight Up",
            "Up + Forward         High Overhead Punch",
            "Down                 Crouch Duck",
            "Down + Forward (St)  Stepping Low Punch",
            "Down + Forward (Cr)  Crouch Low Punch (Bull!)",
            "Up + Back            Forward Somersault",
            "Down + Back          Backward Somersault",
            "Hold Back vs Strike  High / Low Block"
        ]
        let rightCol = [
            "Fire + Up            Flying Jump Kick (1000)",
            "Fire + Up + Fwd      High Kick (800)",
            "Fire + Forward       Mid Thrust Kick (200)",
            "Fire + Down + Fwd    Short Low Kick (200)",
            "Fire + Down          Forward Foot Sweep (400)",
            "Fire + Down + Back   Backwards Sweep (800)",
            "Fire + Up + Back     Roundhouse Behind (800)",
            "Fire + Back          Turn -> Back Kick (1000)",
            "Release Early        180° Spin Cancel"
        ]
        for i in 0..<leftCol.count {
            let y = 186 + CGFloat(i) * 44
            drawText(ctx, leftCol[i], x: 120, yTop: y, size: 15, color: ink)
            drawText(ctx, rightCol[i], x: 540, yTop: y, size: 15, color: ink)
        }

        drawText(ctx, "2P Keyboard: P1 uses WASD + QEZC + Space/LShift   •   P2 uses Arrows or IJKL + Return/Slash/RShift",
                 x: 82, yTop: 610, size: 15, color: teal, align: .center, width: 860)
        drawText(ctx, "PRESS F6 OR SPACE TO EXIT", x: 82, yTop: 662, size: 17, color: crimson, align: .center, width: 860)
    }

    private func drawNameEntryParchment(_ ctx: CGContext, s: RenderSnapshot) {
        ctx.setFillColor(CGColor(red: 0.05, green: 0.04, blue: 0.03, alpha: 0.62))
        ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
        drawParchmentCard(ctx, rect: cgRect(x: 212, yTop: 180, w: 600, h: 360), radius: 16, alpha: 0.96)
        let crimson = NSColor(calibratedRed: 0.68, green: 0.12, blue: 0.10, alpha: 1)
        let ink = NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.08, alpha: 1)

        drawText(ctx, "NEW GRAND MASTER RECORD!", x: 212, yTop: 216, size: 28, color: crimson, align: .center, width: 600, serif: true)
        drawText(ctx, "FINAL SCORE: \(s.scores[0])   (\(s.rankTitle))", x: 212, yTop: 266, size: 20, color: ink, align: .center, width: 600)
        drawText(ctx, "ENTER YOUR INITIALS (UP TO 6 LETTERS)", x: 212, yTop: 320, size: 16, color: ink, align: .center, width: 600)
        let padded = (s.nameEntryBuffer + String(repeating: "_", count: 6)).prefix(6)
        drawText(ctx, "[   \(padded)   ]", x: 212, yTop: 368, size: 36, color: crimson, align: .center, width: 600)
        drawText(ctx, "PRESS RETURN TO RECORD", x: 212, yTop: 468, size: 17, color: ink, align: .center, width: 600)
    }
}
