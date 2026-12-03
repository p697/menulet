import SwiftUI
import Testing
@testable import Ink

@MainActor @Test func shareImageIsRenderedAtThreeTimesItsPointSize() throws {
    let image = try #require(renderShareImage(ThemeProbe().frame(width: 360, height: 450), theme: .day))
    #expect(image.width == 1080)
    #expect(image.height == 1350)
}

@MainActor @Test func shareImageRendersStaticallyInTheGivenTheme() throws {
    let day = try #require(renderShareImage(ThemeProbe().frame(width: 2, height: 2), theme: .day, scale: 1))
    let night = try #require(renderShareImage(ThemeProbe().frame(width: 2, height: 2), theme: .night, scale: 1))
    #expect(day.width == 2)
    #expect(red(of: day) > 0.9)
    #expect(red(of: night) < 0.15)
}

/// Share cards keep their designed punctuation whatever the sharer's text size: their fonts are chosen while drawing.
@MainActor @Test func shareImageDrawsItsFontsAsArtwork() throws {
    #expect(!InkFont.artwork)
    let image = try #require(renderShareImage(ArtworkProbe().frame(width: 2, height: 2), theme: .day, scale: 1))
    #expect(red(of: image) > 0.9)
}

/// Red when its body is drawn with `InkFont.artwork` set, blue otherwise.
private struct ArtworkProbe: View {
    var body: some View { InkFont.artwork ? Color.red : Color.blue }
}

/// Paper colour when rendered statically, pure blue otherwise, so a missing environment value shows up as red ≈ 0.
private struct ThemeProbe: View {
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic

    var body: some View { isStatic ? theme.paper : Color.blue }
}

private func red(of image: CGImage) -> Double {
    var pixel = [UInt8](repeating: 0, count: 4)
    pixel.withUnsafeMutableBytes { buffer in
        let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return Double(pixel[0]) / 255
}
