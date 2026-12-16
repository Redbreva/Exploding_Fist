import ExplodingFistCore
import Metal
import simd

/// Period-accurate 1985 ZX Spectrum ULA renderer (`v0.5`): rasterizes `256 × 192` RGBA into an `MTLTexture`
/// and blits with exact integer 4× nearest-neighbor scaling inside the 4:3 picture viewport.
final class Retro1985Renderer: GameRenderer {
    private let rasterizer = ClassicRasterizer()
    private let texture: MTLTexture
    private let pso: MTLRenderPipelineState
    private let nearestSampler: MTLSamplerState

    init?(device: MTLDevice, library: MTLLibrary, outputFormat: MTLPixelFormat, nearestSampler: MTLSamplerState) {
        self.nearestSampler = nearestSampler
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb,
            width: FistConstants.classicWidth,
            height: FistConstants.classicHeight,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        self.texture = tex

        let psoDesc = MTLRenderPipelineDescriptor()
        psoDesc.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        psoDesc.fragmentFunction = library.makeFunction(name: "classicBlitFragment")
        psoDesc.colorAttachments[0].pixelFormat = outputFormat
        do {
            self.pso = try device.makeRenderPipelineState(descriptor: psoDesc)
        } catch {
            print("Retro1985Renderer PSO error: \(error)")
            return nil
        }
    }

    func renderPicture(snapshot: RenderSnapshot, picturePx: SIMD4<Float>,
                       to target: MTLTexture, commandBuffer cb: MTLCommandBuffer,
                       encoder enc: MTLRenderCommandEncoder) {
        rasterizer.render(snapshot: snapshot)
        texture.replace(
            region: MTLRegionMake2D(0, 0, rasterizer.width, rasterizer.height),
            mipmapLevel: 0,
            withBytes: rasterizer.pixels,
            bytesPerRow: rasterizer.width * 4
        )
        enc.setRenderPipelineState(pso)
        enc.setFragmentTexture(texture, index: 0)
        enc.setFragmentSamplerState(nearestSampler, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}
