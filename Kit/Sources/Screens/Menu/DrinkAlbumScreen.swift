import Catalog
import Ink
import SwiftUI

/// A small book, not a scrolling wall of thumbnails. Only the visible sheet is mounted.
struct DrinkAlbumScreen: View {
    let album: DrinkAlbum
    let close: () -> Void
    let open: (Recipe) -> Void

    var body: some View { DrinkAlbumPages(album: album, close: close, open: open).readsPaperFold() }
}

private struct DrinkAlbumPages: View {
    let album: DrinkAlbum
    let close: () -> Void
    let open: (Recipe) -> Void

    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @SceneStorage("menu.album.topic") private var heading = DrinkAlbum.Topic.all.rawValue
    @SceneStorage("menu.album.start") private var mark = 0
    @SceneStorage("menu.album.small") private var small = false
    @GestureState private var pull: CGFloat = 0
    @Environment(\.paperFold) private var paper
    @State private var forward = true

    private var topic: DrinkAlbum.Topic { DrinkAlbum.Topic(rawValue: heading) ?? .all }
    private var large: Bool { typeSize.isAccessibilitySize }
    private var rtl: Bool { direction == .rightToLeft }

    var body: some View {
        GeometryReader { viewport in
            let wide = viewport.size.width >= 585 && !large
            let spread = album.spread(topic: topic, position: mark, wide: wide, small: small, largeText: large)
            VStack(spacing: 0) {
                chapters(spread.topic, width: min(1120, viewport.size.width))
                FolioRule().padding(.horizontal, 18)
                canvas(spread, wide: wide)
                controls(spread)
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PaperBackground())
        .foregroundStyle(theme.ink)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .inkToolbar {
            ToolbarItem(placement: .principal) {
                Text(verbatim: CoastOrder.tr("鸡尾酒画册"))
                    .font(InkFont.headline(22)).foregroundStyle(theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("album.title")
            }
        }
        .sheetCloseButton(close, identifier: "album.close")
        .sensoryFeedback(.selection, trigger: mark)
    }

    private func chapters(_ selected: DrinkAlbum.Topic, width: CGFloat) -> some View {
        ScrollViewReader { reader in
            InkScroll(.horizontal) {
                HStack(spacing: 3) {
                    ForEach(album.topics, id: \.self) { section in
                        Button {
                            guard section != selected else { return }
                            forward = true
                            withAnimation(turn) {
                                heading = section.rawValue
                                mark = 0
                                reader.scrollTo(section, anchor: .center)
                            }
                        } label: {
                            Text(verbatim: section.name)
                                .font(InkFont.item(15))
                                .fixedSize()
                                .foregroundStyle(selected == section ? theme.accent : theme.ink)
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .background {
                                    if section == selected { HandCircle(color: theme.accent) }
                                }
                                .frame(minWidth: 44, minHeight: 48)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(section == selected ? .isSelected : [])
                        .accessibilityIdentifier("album.topic." + section.rawValue)
                        .id(section)
                    }
                }
                .frame(minWidth: max(0, width - 30))
                .padding(.horizontal, 15)
                .padding(.vertical, 3)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { reader.scrollTo(selected, anchor: .center) }
        }
    }

    private var turn: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.32) }

    private func flip(_ spread: DrinkAlbum.Spread, to next: Int) {
        guard (0..<spread.count).contains(next), next != spread.page else { return }
        forward = next > spread.page
        withAnimation(turn) {
            heading = spread.topic.rawValue
            mark = spread.position(for: next)
        }
    }

    private func drag(_ spread: DrinkAlbum.Spread) -> some Gesture {
        let sign: CGFloat = rtl ? -1 : 1
        let quiet = reduceMotion
        return DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .updating($pull) { value, state, _ in
                let shift = value.translation
                if !quiet, abs(shift.width) > abs(shift.height) * 1.5 {
                    state = min(24, max(-24, shift.width * 0.17))
                }
            }
            .onEnded { value in
                let shift = value.translation
                guard abs(shift.width) > max(40, abs(shift.height) * 1.5) else { return }
                flip(spread, to: spread.page + (shift.width * sign < 0 ? 1 : -1))
            }
    }

    private var turning: AnyTransition {
        guard !reduceMotion else { return .identity }
        let sign: CGFloat = forward != rtl ? 1 : -1
        return .asymmetric(
            insertion: .offset(x: 34 * sign).combined(with: .opacity),
            removal: .offset(x: -20 * sign).combined(with: .opacity)
        )
    }

    private func canvas(_ spread: DrinkAlbum.Spread, wide: Bool) -> some View {
        GeometryReader { surface in
            let height = max(210, surface.size.height - 24)
            let tall = wide && surface.size.height > surface.size.width * 1.04
            let seam = wide ? paper.span : nil
            let fold = wide && !small && (spread.topic == .variants ? spread.ids.count.isMultiple(of: 2) : !tall && spread.ids.count > 1)
            ZStack {
                if seam != nil {
                    Color.clear.paperGutter()
                } else if fold {
                    LinearGradient(colors: [.clear, theme.ink.opacity(0.05), theme.ink.opacity(0.12), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 20)
                        .allowsHitTesting(false)
                }
                InkScroll {
                    layout(spread, wide: wide, tall: tall, height: height, seam: seam)
                        .padding(.horizontal, seam != nil ? 0 : wide ? 24 : 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: surface.size.height)
                        .contentShape(.rect)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id("\(spread.topic.rawValue)-\(spread.page)-\(spread.stride)-\(small)")
                .offset(x: pull)
                .transition(turning)
            }
            .contentShape(.rect)
            .simultaneousGesture(drag(spread))
            .accessibilityScrollAction { edge in
                if edge == .leading { flip(spread, to: spread.page - 1) }
                if edge == .trailing { flip(spread, to: spread.page + 1) }
            }
        }
        .clipped()
    }

    @ViewBuilder private func layout(_ spread: DrinkAlbum.Spread, wide: Bool, tall: Bool, height: CGFloat,
                                     seam: ClosedRange<CGFloat>?) -> some View {
        if let seam {
            facingPages(spread, seam: seam, height: height)
        } else if small, spread.ids.count > 1 {
            let columns = large ? 1 : wide ? (tall && spread.topic != .variants ? 3 : 4) : 2
            grid(spread.ids, columns: columns, style: .thumbnail, height: height)
        } else if spread.topic == .variants {
            let style: AlbumDrawing.Style = wide && !tall ? .paired : .comparison
            grid(spread.ids, columns: large ? 1 : 2, style: style, height: height)
        } else if let first = spread.ids.first {
            let others = Array(spread.ids.dropFirst())
            if wide, !tall, !others.isEmpty {
                HStack(spacing: 36) {
                    drawing(first, .cover, height: height).frame(maxWidth: .infinity)
                    grid(others, columns: 2, style: .side, height: height)
                        .frame(maxWidth: .infinity)
                }
            } else if !others.isEmpty {
                let available = height - 22
                VStack(spacing: 8) {
                    drawing(first, .cover, height: available * 0.65)
                    HandRule(color: theme.inkFaint.opacity(0.55)).padding(.horizontal, 12)
                    grid(others, columns: tall ? 4 : 2, style: .side, height: available * 0.35)
                }
                .frame(maxWidth: tall ? 970 : 560)
            } else {
                drawing(first, .cover, height: height)
                    .frame(maxWidth: 580)
            }
        }
    }

    /// Lying open, each of iPhone Duo's halves is one page of the album and nothing is printed across the fold.
    private func facingPages(_ spread: DrinkAlbum.Spread, seam: ClosedRange<CGFloat>, height: CGFloat) -> some View {
        let ids = spread.ids
        let thumbnails = small && ids.count > 1
        let variants = spread.topic == .variants && !thumbnails
        // Read across the spread, as the columns are: the first half of each row lies on the left page.
        let left = thumbnails ? ids.enumerated().filter { $0.offset % 4 < 2 }.map(\.element)
            : variants ? ids.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) : Array(ids.prefix(1))
        let right = ids.filter { !left.contains($0) }
        return HStack(alignment: .top, spacing: seam.upperBound - seam.lowerBound) {
            Group {
                if thumbnails {
                    grid(left, columns: min(2, left.count), style: .thumbnail, height: height)
                } else if variants {
                    grid(left, columns: 1, style: .paired, height: height)
                } else if let first = left.first {
                    drawing(first, .cover, height: height)
                }
            }
            .padding(.horizontal, 20)
            .frame(width: seam.lowerBound)
            Group {
                if thumbnails {
                    grid(right, columns: 2, style: .thumbnail, height: height)
                } else if variants {
                    grid(right, columns: 1, style: .paired, height: height)
                } else if !right.isEmpty {
                    grid(right, columns: 2, style: .side, height: height)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
        }
    }

    private func grid(_ ids: [String], columns: Int, style: AlbumDrawing.Style, height: CGFloat) -> some View {
        let rows = (ids.count + columns - 1) / columns
        let gap: CGFloat = style == .thumbnail ? 10 : 14
        let cell = (height - CGFloat(rows - 1) * gap) / CGFloat(max(1, rows))
        return VStack(spacing: gap) {
            ForEach(0..<rows, id: \.self) { row in
                let start = row * columns
                let cells = ids[start..<min(ids.count, start + columns)]
                let reserve = cells.contains { album.versions.contains($0) }
                HStack(alignment: .center, spacing: 14) {
                    ForEach(cells, id: \.self) { id in
                        drawing(id, style, height: cell, reserveEdition: reserve)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    @ViewBuilder private func drawing(_ id: String, _ style: AlbumDrawing.Style, height: CGFloat, reserveEdition: Bool = false) -> some View {
        if let recipe = Catalog.shared.recipe(id), let number = album.numbers[id] {
            AlbumDrawing(recipe: recipe, number: number, style: style, height: height, reserveEdition: reserveEdition,
                         hasVersions: album.versions.contains(id), difference: album.differences[id],
                         practiced: album.practiced.contains(recipe.cocktailID)) { open(recipe) }
        }
    }

    private func controls(_ spread: DrinkAlbum.Spread) -> some View {
        let sizeTitle = CoastOrder.tr(small ? "看大图" : "看小图")
        let randomTitle = CoastOrder.tr("随手翻")
        return VStack(spacing: 2) {
            FolioRule()
            HStack(spacing: 0) {
                Button {
                    withAnimation(turn) { small.toggle() }
                } label: {
                    actionLabel(sizeTitle, symbol: small ? "book" : "square.grid.2x2")
                }
                .disabled(spread.count == 1 && spread.ids.count == 1)
                .accessibilityLabel(sizeTitle)
                .accessibilityIdentifier("album.size")
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 0) {
                    previous(spread)
                    progress(spread)
                    next(spread)
                }
                .layoutPriority(1)
                Button {
                    flip(spread, to: spread.randomPage())
                } label: {
                    actionLabel(randomTitle, symbol: "sparkles")
                }
                .disabled(spread.count < 2)
                .accessibilityLabel(randomTitle)
                .accessibilityIdentifier("album.shuffle")
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.ink)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 5)
    }

    private func previous(_ spread: DrinkAlbum.Spread) -> some View {
        Button { flip(spread, to: spread.page - 1) } label: {
            Image(systemName: "arrow.backward").frame(width: 44, height: 44).contentShape(.rect)
        }
        .disabled(spread.page <= 0)
        .accessibilityLabel(CoastOrder.tr("上一页"))
        .accessibilityIdentifier("album.previous")
        .keyboardShortcut(rtl ? .rightArrow : .leftArrow, modifiers: [])
    }

    private func next(_ spread: DrinkAlbum.Spread) -> some View {
        Button { flip(spread, to: spread.page + 1) } label: {
            Image(systemName: "arrow.forward").frame(width: 44, height: 44).contentShape(.rect)
        }
        .disabled(spread.page + 1 >= spread.count)
        .accessibilityLabel(CoastOrder.tr("下一页"))
        .accessibilityIdentifier("album.next")
        .keyboardShortcut(rtl ? .leftArrow : .rightArrow, modifiers: [])
    }

    private func progress(_ spread: DrinkAlbum.Spread) -> some View {
        let page = (spread.page + 1).formatted(.number.locale(L10n.locale))
        let count = spread.count.formatted(.number.locale(L10n.locale))
        return Text(verbatim: "\(page) / \(count)")
            .font(InkFont.item(17)).foregroundStyle(theme.accent)
            .lineLimit(1).minimumScaleFactor(0.68)
            .frame(minWidth: 62, maxWidth: 100)
            .accessibilityLabel(L10n.tr("第 {0} / {1} 张", spread.page + 1, spread.count))
            .accessibilityIdentifier("album.page")
            .accessibilityAdjustableAction { change in
                switch change {
                case .increment: flip(spread, to: spread.page + 1)
                case .decrement: flip(spread, to: spread.page - 1)
                @unknown default: break
                }
            }
    }

    private func actionLabel(_ title: String, symbol: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                Text(verbatim: title).font(InkFont.item(15))
            }.fixedSize()
            Image(systemName: symbol)
        }
        .font(.system(size: 17))
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
}

/// One original and its caption. The pigment samples are taken from this recipe's own palette.
private struct AlbumDrawing: View {
    enum Style { case cover, side, comparison, paired, thumbnail }

    let recipe: Recipe
    let number: Int
    let style: Style
    let height: CGFloat
    let reserveEdition: Bool
    let hasVersions: Bool
    let difference: String?
    let practiced: Bool
    let open: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var cover: Bool { style == .cover }
    private var comparing: Bool { style == .comparison || style == .paired }
    private var large: Bool { typeSize.isAccessibilitySize }
    private var title: Font {
        switch style {
        case .cover: InkFont.title(29)
        case .side: InkFont.item(18)
        case .comparison, .paired: InkFont.item(19)
        case .thumbnail: InkFont.item(16)
        }
    }

    var body: some View {
        Button(action: open) {
            if style == .paired {
                HStack(spacing: 8) {
                    image.frame(height: min(315, max(104, height - 8)))
                    caption.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, minHeight: height)
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            } else {
                CaptionedPlate(height: height, minimum: cover ? 115 : 60, gap: cover ? 5 : 3) {
                    image
                    caption
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
        }
        .buttonStyle(FolioActivation())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint(L10n.tr("看配方"))
        .accessibilityIdentifier("album.plate." + recipe.id)
        .accessibilityAction(.default, open)
    }

    private var image: some View {
        portrait
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                if cover && !large {
                    Text(verbatim: "№ " + String(format: "%03d", number))
                        .font(InkFont.hand(19)).rotationEffect(.degrees(-5))
                        .foregroundStyle(theme.inkSoft)
                        .padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if practiced { seal }
                else if cover && !large { palette.padding(7) }
            }
    }

    @ViewBuilder private var portrait: some View {
        if CoastArt.hasPortrait(recipe.id) {
            FolioPlate(recipe.id)
        } else {
            FolioDrink(recipe: recipe)
        }
    }

    private var caption: some View {
        VStack(alignment: style == .paired ? .leading : .center, spacing: 2) {
            Text(verbatim: recipe.name)
                .font(title)
                .lineLimit(large ? nil : 2)
                .minimumScaleFactor(0.78)
                .fixedSize(horizontal: false, vertical: true)
            if !large, style != .thumbnail, L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name) {
                Text(verbatim: recipe.nameEn)
                    .font(InkFont.english(cover ? 23 : 17))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(2).minimumScaleFactor(0.78)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if hasVersions || reserveEdition {
                // The names of neighboring glasses share a baseline even if only one has a version.
                Text(verbatim: hasVersions ? recipe.versionName : " ")
                    .font(InkFont.caption(cover ? 14 : 13))
                    .foregroundStyle(theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            if comparing, let difference {
                Text(verbatim: difference)
                    .font(InkFont.body(15))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
            if cover, !recipe.tagline.isEmpty {
                Text(verbatim: recipe.tagline)
                    .font(InkFont.body(15))
                    .foregroundStyle(theme.inkSoft)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.top, 6)
            }
        }
    }

    private var seal: some View {
        Image(systemName: "checkmark.seal")
            .font(.system(size: cover ? 28 : 20, weight: .medium))
            .foregroundStyle(theme.accent)
            .rotationEffect(.degrees(-9))
            .padding(3)
    }

    private var palette: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(3, recipe.look.colors.count), id: \.self) { index in
                Ellipse()
                    .fill(Color(hex: recipe.look.colors[index]).opacity(0.8))
                    .overlay { Ellipse().stroke(theme.inkFaint.opacity(0.35), lineWidth: 0.5) }
                    .frame(width: 14, height: index == 0 ? 11 : 13)
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -17 : 22))
            }
        }
    }

    private var spoken: String {
        var fields = [recipe.name]
        if hasVersions { fields.append(recipe.versionName) }
        if comparing, let difference { fields.append(difference) }
        if cover { fields.append(recipe.tagline) }
        if practiced { fields.append(CoastOrder.tr("已试调")) }
        return fields.joined(separator: L10n.listSeparator)
    }
}


/// Measure the real translated caption first, including all version notes. The drawing
/// takes the remaining height. Only scroll when even a small drawing cannot fit.
private struct CaptionedPlate: Layout {
    let height: CGFloat
    let minimum: CGFloat
    let gap: CGFloat

    private func fit(_ width: CGFloat, _ subviews: Subviews) -> (art: CGFloat, text: CGFloat) {
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let art = min(width, max(minimum, height - gap - text))
        return (art, text)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? height
        let sizes = fit(width, subviews)
        return CGSize(width: width, height: sizes.art + gap + sizes.text)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = fit(bounds.width, subviews)
        let top = bounds.midY - (sizes.art + gap + sizes.text) * 0.5
        subviews[0].place(at: CGPoint(x: bounds.midX, y: top), anchor: .top,
                          proposal: ProposedViewSize(width: bounds.width, height: sizes.art))
        subviews[1].place(at: CGPoint(x: bounds.midX, y: top + sizes.art + gap), anchor: .top,
                          proposal: ProposedViewSize(width: bounds.width, height: sizes.text))
    }
}
