import CoreGraphics
import SwiftUI
import Testing

/// Pictures for tests that look at pixels.
///
/// The first picture a process draws waits for the graphics to start. With the whole suite starting at once on a cloud
/// Mac that takes seconds, and now and then the picture comes back empty, whichever test happened to ask first. So a plain
/// black square goes first, until it shows. The pictures under test are drawn once and never again.
@MainActor enum Proof {
    static func image(_ view: some View, scale: CGFloat = 1) throws -> CGImage {
        try #require(isReady, "the graphics never started")
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    private static let isReady: Bool = {
        let started = ContinuousClock.now
        for attempt in 1...20 {
            let square = ImageRenderer(content: Color.black.frame(width: 8, height: 8)).cgImage
            let shows = square.map { isInked($0) } ?? false
            if attempt > 1 || !shows { print("first picture: attempt \(attempt) \(shows ? "drawn" : "empty") after \(started.duration(to: .now))") }
            if shows { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return false
    }()

    private nonisolated static func isInked(_ image: CGImage) -> Bool {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel[3] > 200
    }
}
