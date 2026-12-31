import Catalog
import Ink
import SwiftUI

/// A short title can occupy a cut-out in the grid or a column beside the seal.
/// Longer, multi-line and custom text has its own unlimited space outside the image.
@MainActor struct MenuCredit {
    let title: String
    let subtitle: String
    let scale: Double

    init?(_ menu: DrinkMenu) {
        guard menu.printsTitle else { return nil }
        title = menu.displayTitle
        subtitle = menu.displaySubtitle == menu.displayTitle ? "" : menu.displaySubtitle
        scale = menu.designOptions.textScale
    }

    var compact: Bool {
        func fits(_ text: String, units: Int) -> Bool {
            let width = text.unicodeScalars.reduce(0) { $0 + ($1.isASCII ? 1 : 2) }
            return !text.contains(where: \.isNewline) && width <= units
        }
        return fits(title, units: 25) && fits(subtitle, units: 30)
    }

    var vertical: Bool { title.count <= 9 && title.unicodeScalars.allSatisfy { $0.properties.isIdeographic } }

    /// A line that nearly fits is set a little smaller instead of leaving one word below. A longer one wraps, whole.
    @ViewBuilder private var echo: some View {
        if !subtitle.isEmpty {
            ViewThatFits(in: .horizontal) {
                line(1).lineLimit(1)
                line(0.8).lineLimit(1)
                line(1)
            }
            .opacity(0.8)
        }
    }

    private func line(_ size: CGFloat) -> some View {
        Text(verbatim: subtitle)
            .font(subtitle.utf8.allSatisfy { $0 < 128 } ? InkFont.english(18 * size) : InkFont.menuBody(15 * size))
    }

    func block(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(InkFont.menuTitle(size * scale))
            echo
        }
        .fixedSize(horizontal: false, vertical: true)
        .menuLine(.title)
    }

    var seal: some View {
        VStack(alignment: .trailing, spacing: 9) {
            Text(verbatim: vertical ? title.map(String.init).joined(separator: "\n") : title)
                .font(InkFont.menuTitle(21 * scale))
                .multilineTextAlignment(.trailing)
                .padding(.trailing, vertical ? 5 : 0)
            echo.multilineTextAlignment(.trailing)
        }
        .minimumScaleFactor(0.68)
        .menuLine(.title)
    }

    func cutout(_ box: CGRect) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(InkFont.menuTitle(min(34, box.width * 0.17) * scale))
                .lineLimit(3).minimumScaleFactor(0.49)
            echo.minimumScaleFactor(0.61)
        }
        .padding(.horizontal, 13).padding(.vertical, 8)
        .frame(width: box.width - 2, height: box.height - 2, alignment: .leading)
        .foregroundStyle(Color(hex: "#FDF5DC"))
        .background(Color(hex: "#893A36"))
        .menuLine(.title)
        .position(x: box.midX, y: box.midY)
    }
}
