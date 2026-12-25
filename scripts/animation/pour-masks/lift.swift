// The outline of every bottle, fruit and tool, for the night: Vision tells the thing from its paper and its shadow.
//
//     swiftc -O scripts/animation/pour-masks/lift.swift -o /tmp/lift
//     /tmp/lift <output dir> Kit/Sources/Ink/Resources/Coast/{i[0-9]*,tool-*,obj*}.*
//
// Writes grey png; bring them to 420 across as webp in Coast/outline.
import Vision
import CoreImage
import Foundation
let ctx = CIContext()
for p in CommandLine.arguments.dropFirst(2) {
    let u = URL(filePath: p); guard let im = CIImage(contentsOf: u) else { print("no", p); continue }
    let side = CIImage(color: .white).cropped(to: im.extent); let flat = im.composited(over: side).transformed(by: .init(scaleX: 1024 / im.extent.width, y: 1024 / im.extent.width))
    guard let cg = ctx.createCGImage(flat, from: flat.extent) else { continue }
    let r = VNGenerateForegroundInstanceMaskRequest(), h = VNImageRequestHandler(cgImage: cg)
    do { try h.perform([r]); guard let o = r.results?.first else { print("none", u.lastPathComponent); continue }
        let m = try o.generateScaledMaskForImage(forInstances: o.allInstances, from: h)
        let c = CIImage(cvPixelBuffer: m); try ctx.writePNGRepresentation(of: c, to: URL(filePath: CommandLine.arguments[1]).appending(path: u.deletingPathExtension().lastPathComponent + ".png"), format: .L8, colorSpace: CGColorSpace(name: CGColorSpace.linearGray)!)
    } catch { print(u.lastPathComponent, error) }
}
