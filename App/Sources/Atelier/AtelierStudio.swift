import CoreGraphics
import Foundation
import Metal

/// A single immutable library and label plate. Command queues are thread-safe.
/// Mutable scratch buffers always belong to one canvas, never to this instance.
final class AtelierStudio: @unchecked Sendable {
    static let loading = Task.detached(priority: .utility) { AtelierStudio() }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let trace: MTLComputePipelineState
    private let paint: MTLComputePipelineState
    private let atlas: MTLBuffer
    private let ice: AtelierIce
    private static let widths = 1...960
    private static let sampleCounts = 1...2

    /// On short screens the emerging bottle can reach both edges. Spread
    /// the same number of pixels across the wider paper, with no stretching
    /// or new memory tier. The 720 live tier remains at most 720 × 960.
    static func viewport(_ size: CGSize, scale: CGFloat, limit: Int) -> (width: Int, height: Int) {
        let aspect = min(4 / 3, size.height / size.width)
        let area = limit * (limit * 4 / 3)
        let budget = min(CGFloat(Self.widths.upperBound), sqrt(CGFloat(area) / aspect))
        let requested = min(size.width * scale, budget)
        let width = max(240, min(Int(ceil(requested / 12)), Int(budget / 12)) * 12)
        let height = max(1, min(area / width, Int((CGFloat(width) * aspect).rounded())))
        return (width, height)
    }

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
            let queue = device.makeCommandQueue(),
            let library = device.makeDefaultLibrary(),
            let tracing = library.makeFunction(name: "atelierTrace"),
            let painting = library.makeFunction(name: "atelierPaint"),
            let trace = try? device.makeComputePipelineState(function: tracing),
            let paint = try? device.makeComputePipelineState(function: painting),
            let atlas = AtelierLabels.makeAtlas(device),
            let ice = AtelierIce.load()
        else { return nil }
        self.device = device
        self.queue = queue
        self.trace = trace
        self.paint = paint
        self.atlas = atlas
        self.ice = ice
    }

    func paper(width: Int, height requested: Int? = nil) -> MTLBuffer? {
        guard Self.widths.contains(width) else { return nil }
        let height = requested ?? width * 4 / 3
        guard (1...(width * 4 / 3)).contains(height) else { return nil }
        return device.makeBuffer(length: width * height * 4, options: .storageModePrivate)
    }

    /// The first pass stores the refracted scene and coverage in linear memory.
    /// The second writes premultiplied ink directly to the drawable or export.
    func encode(
        _ scene: AtelierUniforms, width: Int, samples: Int,
        raw: MTLBuffer, target: MTLTexture
    ) -> MTLCommandBuffer? {
        guard Self.widths.contains(width), Self.sampleCounts.contains(samples) else { return nil }
        let height = target.height
        guard target.width == width, (1...(width * 4 / 3)).contains(height),
            raw.length >= width * height * 4, let command = queue.makeCommandBuffer()
        else { return nil }
        let uniforms = scene.packed(width: width, height: height, samples: samples, iceBook: ice)
        let grid = MTLSize(width: width, height: height, depth: 1)
        let tile = MTLSize(width: 16, height: 8, depth: 1)
        for pass in 0...1 {
            guard let encoder = command.makeComputeCommandEncoder() else { return nil }
            encoder.setComputePipelineState(pass == 0 ? trace : paint)
            encoder.setBuffer(raw, offset: 0, index: 0)
            uniforms.withUnsafeBytes { bytes in
                if let addr = bytes.baseAddress { encoder.setBytes(addr, length: bytes.count, index: 1) }
            }
            if pass == 0 {
                encoder.setBuffer(atlas, offset: 0, index: 2)
            } else {
                encoder.setTexture(target, index: 0)
            }
            encoder.dispatchThreads(grid, threadsPerThreadgroup: tile)
            encoder.endEncoding()
        }
        return command
    }

    /// Export is the only path that reads pixels back to the CPU. The caller
    /// awaits a background task, so waiting for the GPU never stalls input.
    func image(_ scene: AtelierUniforms, width: Int = 960, samples: Int = 2) -> CGImage? {
        guard Self.widths.contains(width), Self.sampleCounts.contains(samples) else { return nil }
        let height = width * 4 / 3
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width,
            height: height, mipmapped: false)
        desc.usage = .shaderWrite
        desc.storageMode = .shared
        guard let raw = paper(width: width), let output = device.makeTexture(descriptor: desc),
            let command = encode(scene, width: width, samples: samples, raw: raw, target: output)
        else { return nil }
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed, let profile = CGColorSpace(name: CGColorSpace.sRGB),
            let bitmap = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width,
                space: profile,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
            let pixels = bitmap.data
        else { return nil }
        output.getBytes(pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return bitmap.makeImage()
    }
}
