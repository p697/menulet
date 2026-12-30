import CoreGraphics
import Foundation
import SwiftUI
@testable import Ink

/// Temporary: what each layer holds at the moment a plate comes out empty.
@MainActor enum BlankPlateProbe {
    nonisolated static func ink(_ image: CGImage?) -> String {
        guard let image else { return "nil" }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let c = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return "no context" }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var opaque = 0, dark = 0
        for i in stride(from: 0, to: pixels.count, by: 4) { if pixels[i + 3] > 24 { opaque += 1 }; if pixels[i + 3] > 24, pixels[i + 1] < 200 { dark += 1 } }
        return "\(w)x\(h) opaque \(opaque) dark \(dark)"
    }

    static func report(_ kind: ProduceIllustration.Kind, _ image: CGImage, took: Duration) {
        guard let key = CoastArt.motif(kind.rawValue) else { return print("BLANK \(kind) no key") }
        print("BLANK \(kind) key \(key) took \(took) first: \(ink(image))")
        print("BLANK   kept night: \(ink(CoastArt.night(key))) small: \(ink(CoastArt.night(key, small: true)))")
        print("BLANK   master: \(ink(CoastArt.master(key)))")
        print("BLANK   fresh night: \(ink(NightPrint.make(key)))")
        for n in 1...3 {
            let view = ProduceIllustration(kind).frame(width: 100, height: 100).environment(\.inkTheme, .night).environment(\.isStaticRender, true)
            print("BLANK   again \(n): \(ink(try? Proof.image(view, scale: 2)))")
        }
        let plain = Image(decorative: CoastArt.night(key, now: true)!, scale: 1).resizable().frame(width: 100, height: 100)
        print("BLANK   plain image: \(ink(try? Proof.image(plain, scale: 2)))")
    }
}
