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
///     POUR_PROOF=<dir> [POUR_ONLY=negroni,adonis] [POUR_LIGHT=lamp] [POUR_TILE=200] [POUR_MOMENTS=1,4,8] \
    ///         swift test -c release -Xswiftc -enable-testing --package-path Kit --filter PourTests
///
/// also writes sheets of every drink from the pencil drawing to its print, one to a row, and pour.csv.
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
            #expect(print.rim.isWhole, "\(job.id): the mouth of the empty glass stands \(print.rim.gap) off its wall, \(print.rim.off) beside it")
            tiles += print.pictures
        }
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try report.write(to: folder.appending(path: "pour.csv"), atomically: true, encoding: .utf8)
        let each = PourPress.moments.count, page = max(1, 4_000_000 / PourPress.tile / PourPress.tile / each) * each
        for (n, start) in stride(from: 0, to: tiles.count, by: page).enumerated() {
            try PourPress.sheet(Array(tiles[start..<min(tiles.count, start + page)]), names: recipes.dropFirst(start / each).prefix(page / each).map(\.id),
                                to: folder.appending(path: String(format: "sheet%02d.png", n)))
        }
    }

    /// From the last drops to the finished picture nothing jumps: no frame takes a much larger step than those around it.
    @Test(arguments: ["mojito", "negroni", "espresso_martini", "whiskey_sour"]) func theEndOfAPourIsOneChange(_ id: String) async throws {
        guard let press = try PourPress() else { return }
        let recipe = try #require(Catalog.shared.recipe(id)), drink = try #require(PaintDrink.of(recipe, catalog: .shared))
        let ending = try await press.ending(drink)
        // From the moment the picture starts to come up: the paper follows without a jump, and the glass changes in one wave
        // instead of settling and then moving again.
        let steps = Array(ending.steps.drop { $0.gate <= 0 }.dropFirst(2)), paper = steps.map(\.ground).max() ?? 0
        #expect(paper < 0.11, "\(id): the paper jumps by \(paper)")
        let means = stride(from: 0, to: max(0, steps.count - 11), by: 12).map { from in steps[from..<from + 12].reduce(0) { $0 + $1.glass } / 12 }
        if let peak = means.indices.max(by: { means[$0] < means[$1] }) {
            for (before, after) in zip(means[peak...], means[peak...].dropFirst()) {
                #expect(after <= before * 1.15 + 0.05, "\(id): it changes a second time, \(before) then \(after)")
            }
        }
        if let folder = ProcessInfo.processInfo.environment["POUR_ENDING"] {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try PourPress.strip(ending.pictures, to: URL(filePath: folder).appending(path: "\(id).png"))
            try ending.steps.enumerated().map { "\($0.offset),\($0.element.glass),\($0.element.ground),\($0.element.note)" }.joined(separator: "\n")
                .write(toFile: folder + "/\(id).csv", atomically: true, encoding: .utf8)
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

    init(_ wall: [Float], empty: [Float], full: [Float], level: Double, cut: PaintCut, rest: PaintRest, second: Bool) {
        let side = PourPress.side, size = Double(side)
        let halfway = rest.apart.map { Int(($0[0] + $0[1]) / 2 * size) }, columns = halfway.map { second ? $0..<side : 0..<$0 } ?? 0..<side
        func isPainted(_ x: Int, _ y: Int) -> Bool { empty[y * side + x] - full[y * side + x] > 0.10 }
        guard !rest.isOpaque, wall.contains(where: { $0 > 0 }) else {
            // Metal, wood and china hide the drink, all but what is seen through the mouth.
            let rim = rest.rim.map { $0 * size }
            for y in 0..<side { for x in 0..<side where isPainted(x, y) { area += 1; if hypot((Double(x) - rim[0]) / rim[2], (Double(y) - rim[1]) / rim[3]) > 1.1 { spill += 1 } } }
            return
        }
        for y in 0..<side { for x in 0..<side where isPainted(x, y) { area += 1; if wall[y * side + x] * Float(size) < -1 { spill += 1 } } }
        let floor = (cut.profile.last?[0] ?? 80) / 100 * size, row = level * size
        var rows = 0.0
        for y in Int(row + 2)..<max(Int(row + 3), Int(floor - 2)) {
            let room = columns.filter { wall[y * side + $0] > 0 }
            guard let first = room.first, let last = room.last, last - first > 24 else { continue }
            let found = room.filter { isPainted($0, y) }
            let a = Double((found.first ?? last) - first), b = Double(last - (found.last ?? first))
            left += a; right += b; uneven += abs(a - b); rows += 1
        }
        if rows > 0 { left /= rows; right /= rows; uneven /= rows }
        // The surface meets both walls at one height.
        let half = (rest.apart?[2] ?? cut.halfWidth(at: level * 100) / 100) * size, middle = (rest.apart?[second ? 1 : 0] ?? cut.middle(at: level * 100) / 100) * size
        func top(_ x: Double) -> Int? { (0..<side).first { isPainted(min(side - 1, max(0, Int(x.rounded()))), $0) } }
        if half > 14, let a = top(middle - half * 0.8), let b = top(middle + half * 0.8) { tilt = Double(abs(a - b)) }
    }

    var row: String { "\(area),\(spill)," + [left, right, uneven, tilt].map { String(format: "%.2f", $0) }.joined(separator: ",") }
    /// Nothing outside, no gap wider than a dry edge, and neither side drier than the other.
    var isTight: Bool { spill <= 4 && left < 3 && right < 3 && uneven < 1.6 && tilt <= 4 }
}

/// Whether the mouth of an empty glass sits on its walls. A mouth hidden by mint or crushed ice is easily measured in the wrong
/// place, and then it is drawn floating over the glass, or beside it.
struct RimFit: Sendable {
    /// The longest stretch below either end of the mouth without a wall, and how far beside that end the wall begins.
    private(set) var gap = 0, off = 0.0

    init(_ empty: [Float], cut: PaintCut, rest: PaintRest) {
        let side = PourPress.side, size = Double(side), reach = 8
        let paper = empty.prefix(side * 20).sorted()[side * 10], rim = rest.rim
        let end = max((cut.profile.first?[0] ?? 20) / 100 + 0.02, rim[1] + 0.05), half = (cut.halfWidth(at: end * 100) + 1.2) / 100, middle = cut.middle(at: end * 100) / 100
        for way in [-1.0, 1] {
            var run = 0, beside: [Double] = []
            for y in Int(rim[1] * size) + 2..<Int(end * size) {
                let t = (Double(y) / size - rim[1]) / (end - rim[1]), x = Int(((rim[0] + way * rim[2]) * (1 - t) + (middle + way * half) * t) * size)
                let line = (max(0, x - reach)...min(side - 1, x + reach)).map { (dark: Double(paper - empty[y * side + $0]), far: Double(abs($0 - x))) }
                if let wall = line.max(by: { $0.dark * (1 - 0.03 * $0.far) < $1.dark * (1 - 0.03 * $1.far) }), wall.dark > 0.05 { run = 0; beside.append(wall.far) } else { run += 1 }
                gap = max(gap, run)
            }
            let first = beside.prefix(6).sorted()
            off = max(off, first.isEmpty ? 99 : first[first.count / 2])
        }
    }

    var isWhole: Bool { gap <= 6 && off <= 7.5 }
}

/// Runs the app's own shader outside the app.
final class PourPress: @unchecked Sendable {
    static let side = 360
    /// Half the width of a proof in pixels, and which of its ten moments are wanted.
    static let tile = ProcessInfo.processInfo.environment["POUR_TILE"].flatMap { Int($0) } ?? 200
    static let moments = ProcessInfo.processInfo.environment["POUR_MOMENTS"].map { $0.split(separator: ",").compactMap { Int($0) } } ?? Array(0..<10)
    private let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLComputePipelineState

    /// What the shader is told for each picture of one drink.
    struct Job: Sendable {
        let id: String, glass: Glassware, cut: PaintCut, rest: PaintRest, levels: [Double], empty: Frame, plain: [(frame: Frame, second: Bool)], pictures: [Frame]

        @MainActor init(_ drink: PaintDrink, glass: Glassware, marks: [Double], light: PaintStage.Light?) {
            id = drink.id
            self.glass = glass
            cut = drink.cut
            rest = drink.rest
            // Of two glasses side by side it is the one being filled that is measured.
            levels = marks.map { poured in drink.rest.apart == nil ? drink.level(poured) : poured <= drink.marks[0] ? drink.sides(poured).0 : drink.sides(poured).1 }
            empty = PourPress.plain(drink, 0)
            plain = marks.map { (PourPress.plain(drink, $0), drink.rest.apart != nil && $0 > drink.marks[0]) }
            pictures = light.map { PourPress.scenes(drink, light: $0) } ?? []
        }
    }
    /// One frame as the shader gets it: its numbers, and the colour in the water.
    struct Frame: Sendable { var a: [Float], dye: Data }
    struct Print: @unchecked Sendable { let fits: [PourFit], rim: RimFit, pictures: [CGImage] }

    func print(_ job: Job) async throws -> Print {
        let image = await PaintSheet.load(job.id), sheet = try texture(#require(image)), wall = try #require(Self.wall(job.id)), empty = try draw(job.empty, sheet)
        return Print(fits: try zip(job.plain, job.levels).map { PourFit(wall, empty: empty, full: try draw($0.frame, sheet), level: $1, cut: job.cut, rest: job.rest, second: $0.second) }, rim: RimFit(empty, cut: job.cut, rest: job.rest),
                     pictures: try job.pictures.map { try picture($0, sheet) })
    }

    init?() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        let file = URL(filePath: #filePath).appending(path: "../../../../App/Sources/Atelier/Paint.metal").standardized
        let source = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "#include <SwiftUI/SwiftUI_Metal.h>", with: "")
            .replacingOccurrences(of: "[[ stitchable ]] ", with: "") + """

            kernel void press(device const float *a [[buffer(0)]], constant int &count [[buffer(1)]], constant float &scale [[buffer(2)]], device const void *dye [[buffer(3)]],
                              texture2d<half> image [[texture(0)]], texture2d<half, access::write> page [[texture(1)]], uint2 at [[thread_position_in_grid]]) {
                page.write(paintDrink((float2(at) + .5f) / scale, half4(1), a, count, dye, 0, image), at);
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

    private func run(_ frame: Frame, _ sheet: MTLTexture, width: Int, height: Int, scale: Float) throws -> [UInt8] {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        shape.usage = .shaderWrite
        shape.storageMode = .shared
        let page = try #require(device.makeTexture(descriptor: shape)), commands = try #require(queue.makeCommandBuffer()), pass = try #require(commands.makeComputeCommandEncoder())
        var count = Int32(frame.a.count), scale = scale
        let dye = try #require(frame.dye.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count) })
        pass.setComputePipelineState(pipeline)
        pass.setBytes(frame.a, length: frame.a.count * 4, index: 0)
        pass.setBuffer(dye, offset: 0, index: 3)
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

    @MainActor static func frame(_ glass: PourGlass, side: CGFloat, light: PaintStage.Light, scale: CGFloat) -> Frame {
        var pose = PaintStage.Pose()
        pose.light = light
        return Frame(a: PaintUniforms.make(glass, pose, size: CGSize(width: side, height: side), center: CGPoint(x: side / 2, y: side / 2), side: side, fade: side * 3, scale: scale), dye: glass.water.pack())
    }

    /// The pour as a hand makes it: the ice, five moments of the filling, the fruit, and the picture.
    @MainActor static func scenes(_ drink: PaintDrink, light: PaintStage.Light) -> [Frame] {
        let glass = PourGlass(drink)
        var frames: [Frame] = []
        func shoot() { frames.append(frame(glass, side: CGFloat(tile), light: light, scale: 2)) }
        func run(_ most: Double, until: () -> Bool = { false }) {
            var t = 0.0
            while t < most, !until() { _ = glass.step(1 / 60, held: true, auto: false); _ = glass.drain(); t += 1 / 60 }
        }
        shoot()
        glass.isHandheld = true
        glass.hold(at: nil)
        run(0.55); shoot()
        run(4) { glass.poured > 0.001 }; run(0.1); shoot()
        for mark in [0.25, 0.5, 0.75, 0.95] { run(6) { glass.poured >= mark }; shoot() }
        run(4) { glass.poured >= 1 && (glass.fruit.isEmpty || glass.fruit.last!.up < -0.02 && glass.fruit.last!.up > -0.2) }; shoot()
        glass.release()
        func rest(_ most: Double) { var t = 0.0; while t < most { _ = glass.step(1 / 60, held: false, auto: false); t += 1 / 60 } }
        rest(0.75); shoot()
        rest(6); shoot()
        return moments.map { frames[$0] }
    }

    struct Step { let glass, ground, gate: Double, note: String }

    /// Every frame from the last tenth of a pour until the glass is still: how much each changes, in the glass and round it.
    @MainActor func ending(_ drink: PaintDrink) async throws -> (steps: [Step], pictures: [CGImage]) {
        let image = await PaintSheet.load(drink.id), sheet = try texture(#require(image)), side = 240
        let glass = PourGlass(drink)
        glass.isHandheld = true
        glass.hold(at: nil)
        while glass.poured < 0.9 { _ = glass.step(1 / 60, held: true, auto: false); _ = glass.drain() }
        func nods(_ box: [Double], _ x: Double, _ y: Double) -> Bool { x > box[0] - 0.04 && x < box[2] + 0.04 && y > box[1] - 0.04 && y < box[3] + 0.04 }
        var last: [UInt8]?, steps: [Step] = [], pictures: [CGImage] = [], after = 0
        for n in 0..<600 {
            let moves = glass.step(1 / 60, held: glass.poured < 1, auto: false)
            let cues = glass.drain()
            if glass.poured >= 1 { after += 1 }
            let frame = Self.frame(glass, side: CGFloat(side), light: .noon, scale: 1), page = try run(frame, sheet, width: side, height: side, scale: 1)
            if let last {
                var inside = 0.0, outside = 0.0, a = 0, b = 0
                for y in 0..<side { for x in 0..<side {
                    let i = (y * side + x) * 4, d = Double((0..<3).reduce(0) { $0 + abs(Int(page[i + $1]) - Int(last[i + $1])) }) / 3
                    let row = Double(y) / Double(side) * 100, far = abs(Double(x) / Double(side) * 100 - drink.cut.cx)
                    if row > drink.cut.top, row < drink.cut.foot, far < drink.cut.halfWidth(at: row) + 3 { inside += d; a += 1 }
                    // A sprig nods once or twice where it has landed; that is no jump of the paper.
                    else if !drink.rest.fruit.contains(where: { nods($0, Double(x) / Double(side), Double(y) / Double(side)) }) { outside += d; b += 1 }
                } }
                steps.append(Step(glass: inside / Double(max(1, a)), ground: outside / Double(max(1, b)), gate: glass.gate,
                                  note: String(format: "poured %.3f gate %.3f loose %.2f damp %.2f wash %.2f finish %.2f %@", glass.poured, glass.gate, glass.loose, glass.damp, glass.wash, glass.finish, "\(cues)")))
            }
            last = page
            if n % 9 == 0 { pictures.append(try picture(Self.frame(glass, side: CGFloat(Self.tile), light: .noon, scale: 2), sheet)) }
            if !moves, after > 10 { break }
        }
        return (steps, pictures)
    }

    static func strip(_ tiles: [CGImage], to url: URL) throws {
        let columns = 10, rows = (tiles.count + columns - 1) / columns, side = tile
        let page = try #require(CGContext(data: nil, width: columns * side, height: rows * side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        for (n, tile) in tiles.enumerated() { page.draw(tile, in: CGRect(x: n % columns * side, y: page.height - (n / columns + 1) * side, width: side, height: side)) }
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(file, try #require(page.makeImage()), nil)
        #expect(CGImageDestinationFinalize(file))
    }

    /// Ink in place of the drink, no ice and no marks: only where the paint goes is left to see.
    @MainActor private static func plain(_ drink: PaintDrink, _ poured: Double) -> Frame {
        let glass = PourGlass(drink)
        glass.water.fill(SIMD3(repeating: 3.9))
        var frame = frame(glass, side: CGFloat(side), light: .noon, scale: 1)
        let level = drink.level(max(poured, 0.0001)), row = level * 100
        if drink.rest.apart == nil { frame.a[8] = Float(level) }
        frame.a[9] = Float(drink.cut.halfWidth(at: row) / 100); frame.a[10] = Float(drink.cut.roundness(at: row)); frame.a[31] = Float(drink.cut.middle(at: row) / 100)
        frame.a[13] = Float(poured)
        if drink.rest.apart != nil { let both = drink.sides(max(poured, 0.0001)); frame.a[8] = Float(both.0); frame.a[675] = Float(both.1) }
        frame.a[39] = poured > 0 ? 1 : 0
        frame.a[53] = 0
        frame.a[78] = 0
        for at in 24..<27 { frame.a[at] = 1 }
        return frame
    }

    /// The lightness of a plate alone on its sheet.
    private func draw(_ a: Frame, _ sheet: MTLTexture) throws -> [Float] {
        let bytes = try run(a, sheet, width: Self.side, height: Self.side, scale: 1)
        return (0..<Self.side * Self.side).map { (0.3 * Float(bytes[$0 * 4]) + 0.59 * Float(bytes[$0 * 4 + 1]) + 0.11 * Float(bytes[$0 * 4 + 2])) / 255 }
    }

    /// As it stands on the page, washes and all.
    private func picture(_ a: Frame, _ sheet: MTLTexture) throws -> CGImage {
        let wide = Self.tile * 2, bytes = try run(a, sheet, width: wide, height: wide, scale: 2)
        let page = try #require(CGContext(data: nil, width: wide, height: wide, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        bytes.withUnsafeBytes { page.data!.copyMemory(from: $0.baseAddress!, byteCount: bytes.count) }
        return try #require(page.makeImage())
    }

    static func sheet(_ tiles: [CGImage], names: [String], to url: URL) throws {
        let side = tile, columns = max(1, 20 / moments.count) * moments.count, rows = (tiles.count + columns - 1) / columns, label = 14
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
            let n = n * moments.count
            page.textPosition = CGPoint(x: n % columns * side + 4, y: page.height - (n / columns + 1) * (side + label) + 3)
            CTLineDraw(CTLineCreateWithAttributedString(text), page)
        }
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(file, try #require(page.makeImage()), nil)
        #expect(CGImageDestinationFinalize(file))
    }
}
