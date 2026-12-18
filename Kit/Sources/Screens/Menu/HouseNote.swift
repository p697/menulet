import Catalog
import Ink
import SwiftUI

/// No journal text, personal recipes, or photos are loaded before the reader
/// deliberately opens this volume. Closing the sheet discards its snapshot.
struct AlbumReader: View {
    let book: DrinkAlbum
    let makeHouse: (@MainActor () -> HouseAlbum)?
    let close: () -> Void
    let open: (HouseAlbum.Route) -> Void
    @State private var personal: HouseAlbum?
    @State private var showPersonal = false
    @Environment(\.inkTheme) private var theme

    var body: some View {
        DrinkAlbumScreen(album: book, close: close, open: { open(.recipe($0)) })
            .inkToolbar {
                if let makeHouse {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            personal = makeHouse()
                            showPersonal = true
                        } label: {
                            ViewThatFits {
                                Text(verbatim: CoastOrder.tr("我的酒谱"))
                                    .font(InkFont.item(15)).fixedSize()
                                Image(systemName: "book.closed")
                            }
                            .foregroundStyle(theme.accent)
                        }
                        .accessibilityLabel(CoastOrder.tr("翻开我的酒谱"))
                        .accessibilityIdentifier("album.house")
                    }
                }
            }
            .navigationDestination(isPresented: $showPersonal) {
                if let personal { HouseAlbumScreen(album: personal, open: open).paperBack() }
            }
    }
}

/// This guest only asks for qualities. Tapping the note seats the player
/// directly at that table, including anything already in the glass.
struct HouseNote: View {
    let letter: CoastLetter?
    let open: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: open) {
            VStack(spacing: 0) {
                HandRule(seed: 69, color: theme.inkFaint)
                HStack(spacing: 12) {
                    if !type.isAccessibilitySize {
                        FolioPlate(letter.map { "guest" + String($0.guest) } ?? "post0")
                            .frame(width: 64, height: 62)
                            .rotationEffect(.degrees(-4))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if let letter {
                                Image(systemName: "envelope").font(.system(size: 14)).accessibilityHidden(true)
                                Text(verbatim: CoastOrder.tr(CoastOrder.guests[letter.guest]) + " · " + CoastOrder.tr("打开来信"))
                            } else {
                                Text(verbatim: CoastOrder.tr("翻开我的酒谱"))
                            }
                        }
                        .foregroundStyle(theme.accent).font(InkFont.headline(16))
                        .fixedSize(horizontal: false, vertical: true)
                        BalancedText(CoastOrder.tr(letter?.wish ?? "你调的每一杯，都能在这里留一页。")) {
                            $0.font(InkFont.body(15)).foregroundStyle(theme.ink)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward").foregroundStyle(theme.ink)
                        .font(.system(size: 15, weight: .medium)).accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 10)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(letter == nil ? "home.house" : "home.letter")
    }
}
