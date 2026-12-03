import Catalog
import Foundation
import ImageIO
import Ink
import SwiftUI

/// Places real device captures on a quiet paper page. Output keeps each capture's App Store pixel dimensions.
@MainActor
enum Marketing {
    static func run(from input: URL, to output: URL) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: input, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        var count = 0
        for file in files {
            let name = file.deletingPathExtension().lastPathComponent
            guard let copy = copy(for: name),
                  let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let capture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            let chinese = name.hasPrefix("zh-Hans-")
            guard chinese || name.hasPrefix("en-US-") else { continue }
            let image = L10n.$override.withValue(chinese ? "zh-Hans" : "en") {
                let renderer = ImageRenderer(content: MarketingPage(capture: capture, title: chinese ? copy.zh : copy.en,
                                                                     chinese: chinese, dark: name.contains("-dark-")))
                renderer.scale = 1
                renderer.isOpaque = true
                return renderer.cgImage
            }
            guard let image else { throw GalleryError.render(name) }
            let destinationURL = output.appendingPathComponent(file.lastPathComponent)
            guard let destination = CGImageDestinationCreateWithURL(destinationURL as CFURL, "public.png" as CFString, 1, nil) else {
                throw GalleryError.render(destinationURL.path)
            }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { throw GalleryError.render(destinationURL.path) }
            count += 1
            print(destinationURL.path)
        }
        guard count > 0 else { throw GalleryError.arguments("No en-US/zh-Hans store captures found in \(input.path)") }
    }

    private static func copy(for name: String) -> (en: String, zh: String)? {
        if name.hasSuffix("1-menu") { return ("A little menu.\nMade for your bar.", "一张小酒单\n从你家的酒柜开始") }
        if name.hasSuffix("2-recipe") { return ("Find your next\nfavorite drink.", "下一杯喜欢的\n就在这里") }
        if name.hasSuffix("3-cabinet") { return ("Your bottles,\nall in one place.", "家里有哪些酒\n一眼就知道") }
        if name.hasSuffix("4-tonight") { return ("See what you\ncan make tonight.", "今晚能调什么\n酒柜替你回答") }
        if name.hasSuffix("5-journal") { return ("A good drink\nis worth remembering.", "喜欢的这一杯\n值得记下来") }
        if name.hasSuffix("6-follow") { return ("One step\nat a time.", "跟着调\n一步一步来") }
        return nil
    }
}

private struct MarketingPage: View {
    let capture: CGImage
    let title: String
    let chinese: Bool
    let dark: Bool

    private var width: CGFloat { CGFloat(capture.width) }
    private var height: CGFloat { CGFloat(capture.height) }
    private var theme: InkTheme { dark ? .night : .day }

    var body: some View {
        VStack(spacing: height * 0.016) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "Menulet").font(.custom(InkFont.serif, size: width * 0.049))
                Spacer()
                Text(verbatim: "menulet.app").font(.custom(InkFont.sans, size: width * 0.024))
            }
            .foregroundStyle(theme.inkSoft)
            Text(verbatim: title)
                .font(chinese ? InkFont.display(width * 0.064) : .custom(InkFont.serif, size: width * 0.083))
                .lineSpacing(height * 0.003)
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.vertical, height * 0.006)
            Image(decorative: capture, scale: 1)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: width * 0.055))
                .overlay { RoundedRectangle(cornerRadius: width * 0.055).strokeBorder(theme.ink.opacity(0.2), lineWidth: 2) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, width * 0.075)
        .padding(.top, height * 0.034)
        .padding(.bottom, height * 0.025)
        .frame(width: width, height: height)
        .background(PaperBackground().environment(\.inkTheme, theme))
        .environment(\.inkTheme, theme)
        .environment(\.isStaticRender, true)
        .dynamicTypeSize(.large)
    }
}
