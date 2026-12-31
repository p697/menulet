import Catalog
import Ink
import SwiftUI

/// Where each painting hangs on the wall of the Plus page.
struct PlusPlaces: PreferenceKey {
    static let defaultValue: [DrinkMenu.PosterStyle: Anchor<CGRect>] = [:]
    static func reduce(value: inout [DrinkMenu.PosterStyle: Anchor<CGRect>], nextValue: () -> [DrinkMenu.PosterStyle: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// One painting taken off the wall, as wide as the page. The others lie to its left and right; pulled down, it goes back to where
/// it hung.
struct PlusLeaves: View {
    let menu: DrinkMenu
    let catalog: Catalog
    /// In the order they are leafed through, as they hang.
    let styles: [DrinkMenu.PosterStyle]
    let places: [DrinkMenu.PosterStyle: Anchor<CGRect>]
    @Binding var shown: DrinkMenu.PosterStyle?
    /// From its place on the wall, 0, to the page's width.
    @State private var grown: CGFloat = 0
    @State private var pull = CGSize.zero
    @State private var leaf: CGFloat = 0
    @State private var isAcross: Bool?
    @State private var isLeaving = false
    @State private var heights: [DrinkMenu.PosterStyle: CGFloat] = [:]
    @GestureState private var isHeld = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.layoutDirection) private var direction
    @Environment(\.inkTheme) private var theme

    private static let word: CGFloat = 46, gap: CGFloat = 22

    var body: some View {
        GeometryReader { page in
            let size = page.size, along = direction == .rightToLeft ? -1.0 : 1
            let low = max(0, min(1, pull.height / max(1, size.height)))
            ZStack {
                PaperBackground().opacity(grown * (1 - low * 1.4)).ignoresSafeArea()
                if let shown, let index = styles.firstIndex(of: shown) {
                    ForEach(max(0, index - 1)...min(styles.count - 1, index + 1), id: \.self) { i in
                        let style = styles[i], box = box(style, in: size), away = CGFloat(i - index)
                        let home = i == index ? places[style].map { page[$0] } : nil
                        let scale = (home.map { $0.width / box.width + (1 - $0.width / box.width) * grown } ?? 1) * (i == index ? 1 - low * 0.45 : 1)
                        let from = home ?? box
                        VStack(spacing: 0) {
                            MenuPicture(menu: painted(style), catalog: catalog, small: abs(i - index) > 0, measured: { heights[style] = $0 })
                                .environment(\.layoutDirection, direction)
                                .frame(width: box.width, height: box.height)
                                .scaleEffect(still ? 1 : scale)
                                .frame(height: box.height)
                            Text(verbatim: style.name).font(InkFont.item(21)).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                                .frame(height: Self.word, alignment: .bottom)
                                .opacity(max(0, grown * 2 - 1) * (1 - low * 4))
                        }
                        .frame(width: box.width)
                        .position(x: (still ? box.midX : from.midX + (box.midX - from.midX) * grown) + away * (size.width + Self.gap) * along + leaf + pull.width,
                                  y: (still ? box.midY : from.midY + (box.midY - from.midY) * grown) + Self.word / 2 + pull.height)
                        .opacity(i == index ? (still ? grown : 1) : grown == 1 && low == 0 ? 1 : 0)
                        .zIndex(i == index ? 1 : 0)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            // Places on the wall and the finger are both measured from the left, in every language.
            .environment(\.layoutDirection, .leftToRight)
            .contentShape(.rect)
            .onTapGesture { leave() }
            .highPriorityGesture(drag(size, along: along))
            .onChange(of: isHeld) { _, held in if !held, isAcross != nil { settle() } }
        }
        .onAppear { withAnimation(still ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.12)) { grown = 1 } }
        .sensoryFeedback(.selection, trigger: shown) { old, new in old != nil && new != nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown?.name ?? "")
        .accessibilityAddTraits([.isImage, .isModal])
        .accessibilityAdjustableAction { turn($0 == .increment ? 1 : -1) }
        .accessibilityAction(.escape) { leave() }
        .accessibilityAction { leave() }
        .accessibilityIdentifier("plus.painting")
    }

    /// Where a painting lies: as wide as the page, or as high.
    private func box(_ style: DrinkMenu.PosterStyle, in size: CGSize) -> CGRect {
        let aspect = DrinkMenuArtPage.size.width / (heights[style] ?? 634)
        let width = max(1, min(size.width - 40, (size.height - Self.word - 26) * aspect, 560)), height = width / aspect
        return CGRect(x: (size.width - width) / 2, y: (size.height - Self.word - height) / 2, width: width, height: height)
    }

    private func painted(_ style: DrinkMenu.PosterStyle) -> DrinkMenu {
        var menu = menu
        menu.selectedPosterStyle = style
        return menu
    }

    private func drag(_ size: CGSize, along: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($isHeld) { _, held, _ in held = true }
            .onChanged { value in
                guard grown == 1, !isLeaving else { return }
                let across = isAcross ?? (abs(value.translation.width) > abs(value.translation.height))
                isAcross = across
                if across {
                    // Past the first and the last one the page gives, but holds.
                    let end = shown == (value.translation.width * along > 0 ? styles.first : styles.last)
                    leaf = value.translation.width * (end ? 0.3 : 1)
                } else {
                    pull = value.translation.height > 0 ? value.translation : CGSize(width: 0, height: value.translation.height * 0.15)
                }
            }
            .onEnded { value in
                let across = isAcross
                isAcross = nil
                guard across != nil, !isLeaving else { return }
                if across == true {
                    let far = value.predictedEndTranslation.width
                    if abs(far) > size.width * 0.4, turn(far * along > 0 ? -1 : 1, from: leaf - (far > 0 ? 1 : -1) * (size.width + Self.gap)) { return }
                } else if pull.height > 90 || value.predictedEndTranslation.height > size.height * 0.45 {
                    leave()
                    return
                }
                settle()
            }
    }

    /// A drag the system took away ends like one that was let go of too early.
    private func settle() {
        isAcross = nil
        withAnimation(.spring(duration: 0.35, bounce: 0.1)) { (pull, leaf) = (.zero, 0) }
    }

    /// The next one, or the one before. `from` is how far beside its place it lies when it becomes the one in hand.
    @discardableResult private func turn(_ by: Int, from: CGFloat = 0) -> Bool {
        guard let shown, let index = styles.firstIndex(of: shown), styles.indices.contains(index + by), !isLeaving else { return false }
        self.shown = styles[index + by]
        leaf = from
        withAnimation(still ? .easeOut(duration: 0.2) : .spring(duration: 0.38, bounce: 0.06)) { leaf = 0 }
        return true
    }

    private func leave() {
        guard !isLeaving else { return }
        isLeaving = true
        withAnimation(still ? .easeOut(duration: 0.2) : .spring(duration: 0.36, bounce: 0.04)) { (grown, pull, leaf) = (0, .zero, 0) } completion: { shown = nil }
    }
}
