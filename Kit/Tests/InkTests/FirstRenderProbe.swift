import SwiftUI
import Testing

@MainActor struct FirstRenderProbe {
    @Test func blackSquares() throws {
        var line = ""
        for _ in 0..<6 {
            let started = Date()
            let image = ImageRenderer(content: Color.black.frame(width: 20, height: 20)).cgImage
            var pixels = [UInt8](repeating: 0, count: 1600)
            if let image, let context = CGContext(data: &pixels, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                context.draw(image, in: CGRect(x: 0, y: 0, width: 20, height: 20))
            }
            line += (image == nil ? "nil" : pixels[803] > 200 ? "ink" : "BLANK") + String(format: "(%.2fs) ", Date().timeIntervalSince(started))
        }
        print("PROBE", line)
    }
}
