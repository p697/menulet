import Catalog
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Metal
import Testing
@testable import Ink

/// The drink stays in its glass: `Paint.metal` itself draws every print while it fills, and what it paints is measured
/// against the wall traced from the picture.
///
///     POUR_PROOF=<dir> [POUR_ONLY=negroni,adonis] [POUR_LIGHT=lamp] swift test --package-path Kit --filter PourTests
///
/// also writes sheets of every drink a quarter, half, three quarters and nearly full beside its print, and pour.csv.
@MainActor struct PourTests {
    static let marks = [0.25, 0.5, 0.75, 0.95]

    @Test func everyDrinkStaysInItsGlass() async throws {
        // A machine without a graphics device has nothing to draw with.
        guard let press = try PourPress() else { return }
        let environment = ProcessInfo.processInfo.environment, only = environment["POUR_ONLY"].map { Set($0.split(separator: ",").map(String.init)) }
        let recipes = Catalog.shared.recipes.filter { FolioPlate.original(for: $0) != nil && only?.contains($0.id) != false }
            .sorted { ($0.glass.rawValue, $0.id) < ($1.glass.rawValue, $1.id) }
        let folder = environment["POUR_PROOF"].map { URL(filePath: $0) }, light = environment["POUR_LIGHT"] == "lamp" ? PaintStage.Light.lamp : .noon
        let jobs = try recipes.map { recipe in
            PourPress.Job(try #require(PaintDrink.of(recipe, catalog: .shared)), glass: recipe.glass, marks: Self.marks, light: folder == nil ? nil : light)
        }
        // A drink to each core; the pictures come back in their own order.
        var prints = [PourPress.Print?](repeating: nil, count: jobs.count)
        try await withThrowingTaskGroup(of: (Int, PourPress.Print).self) { group in
            var next = 0
            func start() { if next < jobs.count { let n = next; next += 1; group.addTask { (n, try await press.print(jobs[n])) } } }
            for _ in 0..<ProcessInfo.processInfo.activeProcessorCount { start() }
            while let (n, print) = try await group.next() { prints[n] = print; start() }
        }
        var report = "id,glass,poured,area,spill,left,right,uneven,tilt\n", tiles: [CGImage] = []
        for (job, print) in zip(jobs, prints) {
            let print = try #require(print)
            for (poured, fit) in zip(Self.marks, print.fits) {
                report += "\(job.id),\(job.glass.rawValue),\(poured),\(fit.row)\n"
                #expect(fit.isTight, "\(job.id) at \(poured): \(fit.row)")
            }
            tiles += print.pictures
        }
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try report.write(to: folder.appending(path: "pour.csv"), atomically: true, encoding: .utf8)
        for (n, start) in stride(from: 0, to: tiles.count, by: 100).enumerated() {
            try PourPress.sheet(Array(tiles[start..<min(tiles.count, start + 100)]), names: recipes.dropFirst(start / 5).prefix(20).map(\.id),
                                to: folder.appending(path: String(format: "sheet%02d.png", n)))
        }
    }

    /// A level surface is level whichever way the phone was held when it came to rest.
    @Test func aStillGlassIsLevel() {
        let stage = PaintStage()
        stage.lean(to: 0)
        for _ in 0..<10 { stage.lean(to: 0.09) }
        #expect(stage.leaning > 0.03)
        for _ in 0..<120 { stage.lean(to: 0.09) }
        #expect(stage.leaning == 0)
    }
}

/// How well what was painted fits the room inside the wall, in pixels of a plate `PourPress.side` across.
struct PourFit: Sendable {
    var area = 0, spill = 0, left = 0.0, right = 0.0, uneven = 0.0, tilt = 0.0

    init(_ wall: [Float], empty: [Float], full: [Float], level: Double, cut: PaintCut) {
        let side = PourPress.side, size = Double(side)
        func isPainted(_ x: Int, _ y: Int) -> Bool { empty[y * side + x] - full[y * side + x] > 0.10 }
        guard wall.contains(where: { $0 > 0 }) else {
            // Metal, wood and china hide the drink.
            for y in 0..<side { for x in 0..<side where isPainted(x, y) { area += 1; spill += 1 } }
            return
        }
        for y in 0..<side { for x in 0..<side where isPainted(x, y) { area += 1; if wall[y * side + x] * Float(size) < -1 { spill += 1 } } }
        let floor = (cut.profile.last?[0] ?? 80) / 100 * size, row = level * size
        var rows = 0.0
        for y in Int(row + 2)..<max(Int(row + 3), Int(floor - 2)) {
            let room = (0..<side).filter { wall[y * side + $0] > 0 }
            guard let first = room.first, let last = room.last, last - first > 24 else { continue }
            let found = room.filter { isPainted($0, y) }
            let a = Double((found.first ?? last) - first), b = Double(last - (found.last ?? first))
            left += a; right += b; uneven += abs(a - b); rows += 1
        }
        if rows > 0 { left /= rows; right /= rows; uneven /= rows }
        // The surface meets both walls at one height.
        let half = cut.halfWidth(at: level * 100) / 100 * size, middle = cut.middle(at: level * 100) / 100 * size
        func top(_ x: Double) -> Int? { (0..<side).first { isPainted(min(side - 1, max(0, Int(x.rounded()))), $0) } }
        if half > 14, let a = top(middle - half * 0.8), let b = top(middle + half * 0.8) { tilt = Double(abs(a - b)) }
    }

    var row: String { "\(area),\(spill)," + [left, right, uneven, tilt].map { String(format: "%.2f", $0) }.joined(separator: ",") }
    /// Nothing outside, no gap wider than a dry edge, and neither side drier than the other.
    var isTight: Bool { spill <= 4 && left < 3 && right < 3 && uneven < 1.6 && tilt <= 4 }
}

/// Runs the app's own shader outside the app.
final class PourPress: @unchecked Sendable {
    static let side = 360
    private let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLComputePipelineState

    /// What the shader is told for each picture of one drink.
    struct Job: Sendable {
        let id: String, glass: Glassware, cut: PaintCut, levels: [Double], empty: [Float], plain: [[Float]], pictures: [[Float]]

        @MainActor init(_ drink: PaintDrink, glass: Glassware, marks: [Double], light: PaintStage.Light?) {
            id = drink.id
            self.glass = glass
            cut = drink.cut
            levels = marks.map(drink.level)
            empty = PourPress.plain(drink, 0)
            plain = marks.map { PourPress.plain(drink, $0) }
            pictures = light.map { light in (marks + [1]).map { PourPress.uniforms(drink, $0, side: 200, light: light, scale: 2) } } ?? []
        }
    }
    struct Print: @unchecked Sendable { let fits: [PourFit], pictures: [CGImage] }

    func print(_ job: Job) async throws -> Print {
        let image = await PaintSheet.load(job.id), sheet = try texture(#require(image)), wall = try #require(Self.wall(job.id)), empty = try draw(job.empty, sheet)
        return Print(fits: try zip(job.plain, job.levels).map { PourFit(wall, empty: empty, full: try draw($0, sheet), level: $1, cut: job.cut) },
                     pictures: try job.pictures.map { try picture($0, sheet) })
    }

    init?() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        let file = URL(filePath: #filePath).appending(path: "../../../../App/Sources/Atelier/Paint.metal").standardized
        let source = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "#include <SwiftUI/SwiftUI_Metal.h>", with: "")
            .replacingOccurrences(of: "[[ stitchable ]] ", with: "") + """

            kernel void press(device const float *a [[buffer(0)]], constant int &count [[buffer(1)]], constant float &scale [[buffer(2)]],
                              texture2d<half> image [[texture(0)]], texture2d<half, access::write> page [[texture(1)]], uint2 at [[thread_position_in_grid]]) {
                page.write(paintDrink((float2(at) + .5f) / scale, half4(1), a, count, image), at);
            }
            """
        let library = try device.makeLibrary(source: source, options: nil)
        self.device = device
        self.queue = queue
        pipeline = try device.makeComputePipelineState(function: #require(library.makeFunction(name: "press")))
    }

    /// How far inside the wall every pixel lies, in sides.
    static func wall(_ id: String) -> [Float]? {
        guard let url = Bundle.drinkArt.url(forResource: id, withExtension: "webp", subdirectory: "Coast/pour"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let bytes = pixels(image, side) else { return nil }
        return (0..<side * side).map { (Float(bytes[$0 * 4 + 1]) / 255 - 0.5) * 0.12 }
    }

    private static func pixels(_ image: CGImage, _ width: Int, _ height: Int? = nil) -> [UInt8]? {
        let height = height ?? width
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let done = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            page.interpolationQuality = .high
            page.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return done ? bytes : nil
    }

    private func texture(_ image: CGImage) throws -> MTLTexture {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: image.width, height: image.height, mipmapped: false)
        let texture = try #require(device.makeTexture(descriptor: shape)), bytes = try #require(Self.pixels(image, image.width, image.height))
        texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: image.width * 4)
        return texture
    }

    private func run(_ a: [Float], _ sheet: MTLTexture, width: Int, height: Int, scale: Float) throws -> [UInt8] {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        shape.usage = .shaderWrite
        shape.storageMode = .shared
        let page = try #require(device.makeTexture(descriptor: shape)), commands = try #require(queue.makeCommandBuffer()), pass = try #require(commands.makeComputeCommandEncoder())
        var count = Int32(a.count), scale = scale
        pass.setComputePipelineState(pipeline)
        pass.setBytes(a, length: a.count * 4, index: 0)
        pass.setBytes(&count, length: 4, index: 1)
        pass.setBytes(&scale, length: 4, index: 2)
        pass.setTexture(sheet, index: 0)
        pass.setTexture(page, index: 1)
        pass.dispatchThreads(MTLSize(width: width, height: height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        pass.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        page.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return bytes
    }

    @MainActor private static func uniforms(_ drink: PaintDrink, _ poured: Double, side: CGFloat, light: PaintStage.Light, scale: CGFloat) -> [Float] {
        var pose = PaintStage.Pose()
        pose.light = light
        if poured >= 1 { pose.gate = 1 }
        return PaintUniforms.make(drink, pose, poured: poured, size: CGSize(width: side, height: side), center: CGPoint(x: side / 2, y: side / 2), side: side, fade: side * 3, scale: scale)
    }

    /// Ink in place of the drink, and no washes: only where the paint goes is left to see.
    @MainActor private static func plain(_ drink: PaintDrink, _ poured: Double) -> [Float] {
        var a = uniforms(drink, poured, side: CGFloat(side), light: .noon, scale: 1)
        for at in 28..<34 { a[at] = 0.02 }
        for at in 34..<37 { a[at] = 1 }
        for wash in 0..<6 { a[43 + wash * 4 + 2] = 0 }
        a[22] = 0
        a[90] = 0
        return a
    }

    /// The lightness of a plate alone on its sheet.
    private func draw(_ a: [Float], _ sheet: MTLTexture) throws -> [Float] {
        let bytes = try run(a, sheet, width: Self.side, height: Self.side, scale: 1)
        return (0..<Self.side * Self.side).map { (0.3 * Float(bytes[$0 * 4]) + 0.59 * Float(bytes[$0 * 4 + 1]) + 0.11 * Float(bytes[$0 * 4 + 2])) / 255 }
    }

    /// As it stands on the page, washes and all.
    private func picture(_ a: [Float], _ sheet: MTLTexture) throws -> CGImage {
        let wide = 400, bytes = try run(a, sheet, width: wide, height: wide, scale: 2)
        let page = try #require(CGContext(data: nil, width: wide, height: wide, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        bytes.withUnsafeBytes { page.data!.copyMemory(from: $0.baseAddress!, byteCount: bytes.count) }
        return try #require(page.makeImage())
    }

    static func sheet(_ tiles: [CGImage], names: [String], to url: URL) throws {
        let side = 200, columns = 10, rows = (tiles.count + columns - 1) / columns, label = 14
        let page = try #require(CGContext(data: nil, width: columns * side, height: rows * (side + label), bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        page.setFillColor(.white)
        page.fill(CGRect(x: 0, y: 0, width: page.width, height: page.height))
        page.interpolationQuality = .high
        for (n, tile) in tiles.enumerated() {
            page.draw(tile, in: CGRect(x: n % columns * side, y: page.height - (n / columns + 1) * (side + label) + label, width: side, height: side))
        }
        for (n, name) in names.enumerated() {
            let text = NSAttributedString(string: name, attributes: [kCTFontAttributeName as NSAttributedString.Key: CTFontCreateWithName("Helvetica" as CFString, 11, nil)])
            page.textPosition = CGPoint(x: n % 2 * side * 5 + 4, y: page.height - (n / 2 + 1) * (side + label) + 3)
            CTLineDraw(CTLineCreateWithAttributedString(text), page)
        }
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(file, try #require(page.makeImage()), nil)
        #expect(CGImageDestinationFinalize(file))
    }
}
