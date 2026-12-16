import ExplodingFistCore
import Metal
import simd

/// Decoupled renderer interface so Classic (`v0.5`) and Next-Gen 2027 (`v1.0`) share identical orchestration.
protocol GameRenderer {
    func renderPicture(snapshot: RenderSnapshot, picturePx: SIMD4<Float>,
                       to target: MTLTexture, commandBuffer cb: MTLCommandBuffer,
                       encoder: MTLRenderCommandEncoder)
}

/// Top-level Metal command coordinator: clears frame black, delegates the 4:3 picture viewport to the
/// active renderer (`Classic1985` or `NextGen2027`), and draws the BBC function-key strip over the target.
final class Renderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let atlas: Atlas
    let outputFormat: MTLPixelFormat = .bgra8Unorm_srgb

    private var atlasTexture: MTLTexture!
    private var overlayPSO: MTLRenderPipelineState!
    private var linearClamp: MTLSamplerState!
    private var nearestClamp: MTLSamplerState!
    private var library: MTLLibrary!

    private var retroRenderer: Retro1985Renderer!
    private var nextGenRenderer: NextGen2027Renderer?

    private let maxInstances = 4096
    private var instanceBuffers: [MTLBuffer] = []
    private var bufferIndex = 0
    private let inflight = DispatchSemaphore(value: 3)

    init?(device: MTLDevice) {
        self.device = device
        guard let q = device.makeCommandQueue() else { return nil }
        self.queue = q
        self.atlas = Atlas.build()

        do {
            self.library = try device.makeLibrary(source: shaderSource, options: nil)
        } catch {
            print("Metal shader compile error: \(error)")
            return nil
        }

        // Upload atlas texture
        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb, width: atlas.width, height: atlas.height, mipmapped: false)
        texDesc.usage = [.shaderRead]
        guard let aTex = device.makeTexture(descriptor: texDesc) else { return nil }
        aTex.replace(region: MTLRegionMake2D(0, 0, atlas.width, atlas.height), mipmapLevel: 0,
                     withBytes: atlas.pixels, bytesPerRow: atlas.width * 4)
        self.atlasTexture = aTex

        // Samplers
        let lDesc = MTLSamplerDescriptor()
        lDesc.minFilter = .linear; lDesc.magFilter = .linear
        lDesc.sAddressMode = .clampToEdge; lDesc.tAddressMode = .clampToEdge
        self.linearClamp = device.makeSamplerState(descriptor: lDesc)

        let nDesc = MTLSamplerDescriptor()
        nDesc.minFilter = .nearest; nDesc.magFilter = .nearest
        nDesc.sAddressMode = .clampToEdge; nDesc.tAddressMode = .clampToEdge
        self.nearestClamp = device.makeSamplerState(descriptor: nDesc)

        // Overlay PSO (alpha/premultiplied blending)
        let psoDesc = MTLRenderPipelineDescriptor()
        psoDesc.vertexFunction = library.makeFunction(name: "spriteVertex")
        psoDesc.fragmentFunction = library.makeFunction(name: "spriteFragment")
        psoDesc.colorAttachments[0].pixelFormat = outputFormat
        psoDesc.colorAttachments[0].isBlendingEnabled = true
        psoDesc.colorAttachments[0].rgbBlendOperation = .add
        psoDesc.colorAttachments[0].alphaBlendOperation = .add
        psoDesc.colorAttachments[0].sourceRGBBlendFactor = .one
        psoDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        psoDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        psoDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do {
            self.overlayPSO = try device.makeRenderPipelineState(descriptor: psoDesc)
        } catch {
            print("Overlay PSO error: \(error)")
            return nil
        }

        for _ in 0..<3 {
            if let buf = device.makeBuffer(length: maxInstances * MemoryLayout<SpriteInstance>.stride, options: .storageModeShared) {
                instanceBuffers.append(buf)
            }
        }

        guard let retro = Retro1985Renderer(device: device, library: library, outputFormat: outputFormat, nearestSampler: nearestClamp) else {
            return nil
        }
        self.retroRenderer = retro
        self.nextGenRenderer = NextGen2027Renderer(device: device, library: library, outputFormat: outputFormat, linearSampler: linearClamp)
    }

    func render(snapshot: RenderSnapshot, picturePx: SIMD4<Float>, overlay: [SpriteInstance],
                overlayXform: SIMD4<Float>, to target: MTLTexture, commandBuffer cb: MTLCommandBuffer) {
        inflight.wait()
        cb.addCompletedHandler { [weak self] _ in self?.inflight.signal() }

        let buf = instanceBuffers[bufferIndex]
        bufferIndex = (bufferIndex + 1) % instanceBuffers.count
        let count = min(overlay.count, maxInstances)
        if count > 0 {
            overlay.withUnsafeBytes { raw in
                buf.contents().copyMemory(from: raw.baseAddress!, byteCount: count * MemoryLayout<SpriteInstance>.stride)
            }
        }

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store

        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }

        // 1. Render 4:3 picture into exact picturePx viewport
        let px = Double(picturePx.x), py = Double(picturePx.y), pw = Double(picturePx.z), ph = Double(picturePx.w)
        if pw > 1 && ph > 1 {
            enc.setViewport(MTLViewport(originX: px, originY: py, width: pw, height: ph, znear: 0, zfar: 1))
            enc.setScissorRect(MTLScissorRect(x: max(0, Int(px)), y: max(0, Int(py)),
                                             width: min(target.width - max(0, Int(px)), Int(pw)),
                                             height: min(target.height - max(0, Int(py)), Int(ph))))
            if snapshot.displayMode == .nextGen2027, let nextGen = nextGenRenderer {
                nextGen.renderPicture(snapshot: snapshot, picturePx: picturePx, to: target, commandBuffer: cb, encoder: enc)
            } else {
                retroRenderer.renderPicture(snapshot: snapshot, picturePx: picturePx, to: target, commandBuffer: cb, encoder: enc)
            }
        }

        // 2. Composite BBC function-key strip over full target
        enc.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(target.width), height: Double(target.height), znear: 0, zfar: 1))
        enc.setScissorRect(MTLScissorRect(x: 0, y: 0, width: target.width, height: target.height))
        if count > 0 {
            enc.setRenderPipelineState(overlayPSO)
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            var xf = overlayXform
            enc.setVertexBytes(&xf, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            enc.setFragmentTexture(atlasTexture, index: 0)
            enc.setFragmentSamplerState(linearClamp, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: count)
        }
        enc.endEncoding()
    }
}
