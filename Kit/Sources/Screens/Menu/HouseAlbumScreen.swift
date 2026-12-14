import Catalog
import Foundation
import Ink
import SwiftUI

/// The reader's own volume. It has no effect on the catalog, guest menus or
/// counts of drinks made at home. A practice stamp is never a journal entry.
public struct HouseAlbum: Sendable {
    public enum Route: Sendable, Equatable {
        case recipe(Recipe)
        case log(UUID)
        case invite(CoastLetter)
        case reply(CoastLetter)
        case freestyle
        case newLog
        case trial(Recipe)
    }

    enum Chapter: String, CaseIterable, Sendable {
        case creations, journal, practiced, letters

        var title: String {
            switch self {
            case .creations: CoastOrder.tr("我的创作")
            case .journal: L10n.tr("记录")
            case .practiced: CoastOrder.tr("已试调")
            case .letters: CoastOrder.tr("酒馆来信")
            }
        }
    }

    enum Page: Sendable {
        case creation(Recipe)
        case entry(LogEntry)
        case practice(Recipe)
        case letter(CoastLetter, received: Bool)

        var route: Route {
            switch self {
            case .creation(let recipe), .practice(let recipe): .recipe(recipe)
            case .entry(let entry): .log(entry.id)
            case .letter(let letter, let received): received ? .reply(letter) : .invite(letter)
            }
        }

        var action: String {
            switch self {
            case .creation, .practice: L10n.tr("查看配方")
            case .entry: L10n.tr("查看详情")
            case .letter(_, let received): CoastOrder.tr(received ? "打开回信" : "打开来信")
            }
        }

        var identifier: String {
            if case .letter(_, let received) = self { return received ? "house.reply" : "house.invite" }
            return "house.open"
        }
    }

    let catalog: Catalog
    private let creations: [Recipe]
    private let entries: [LogEntry]
    private let practice: [Recipe]
    private let replies: Set<String>

    public init(catalog: Catalog, creations: [Recipe], entries: [LogEntry], practiced: [String], replies: Set<String>) {
        self.catalog = catalog
        // Already newest first. Keep the arrays by value, without mapping, sorting,
        // hashing photos, or walking the reader's library to construct a page.
        self.creations = creations
        self.entries = entries
        self.replies = replies
        // Only a fixed edition can be stamped. Retain the exact played version.
        practice = practiced.prefix(Catalog.shared.recipes.count).compactMap { id in
            guard let original = Catalog.shared.recipe(id), catalog.recipe(id) == original else { return nil }
            return original
        }
    }

    /// Empty pages lead straight to their own activity. A full stack of mail
    /// can be read again without accidentally starting an already answered brief.
    var correspondence: Page? {
        guard let letter = CoastLetter.all.first(where: { !replies.contains($0.id) }) ?? CoastLetter.all.first else { return nil }
        return .letter(letter, received: replies.contains(letter.id))
    }

    func starter(in chapter: Chapter) -> Route {
        if chapter == .journal { return .newLog }
        if chapter == .practiced, let classic = catalog.recipe("tequila_sunrise") { return .trial(classic) }
        return .freestyle
    }

    var firstChapter: Chapter {
        if !creations.isEmpty { return .creations }
        if !entries.isEmpty { return .journal }
        if !practice.isEmpty { return .practiced }
        if CoastLetter.all.contains(where: { replies.contains($0.id) }) { return .letters }
        return .creations
    }

    func firstPage(in chapter: Chapter) -> Int {
        guard chapter == .letters else { return 0 }
        return CoastLetter.all.firstIndex(where: { replies.contains($0.id) }) ?? 0
    }

    func count(in chapter: Chapter) -> Int {
        switch chapter {
        case .creations: creations.count
        case .journal: entries.count
        case .practiced: practice.count
        case .letters: CoastLetter.all.count
        }
    }

    func page(in chapter: Chapter, at index: Int) -> Page? {
        guard (0..<count(in: chapter)).contains(index) else { return nil }
        switch chapter {
        case .creations: return .creation(creations[index])
        case .journal: return .entry(entries[index])
        case .practiced: return .practice(practice[index])
        case .letters:
            let letter = CoastLetter.all[index]
            return .letter(letter, received: replies.contains(letter.id))
        }
    }
}

/// The host supplies navigation. A single mounted leaf keeps even a very long
/// journal inexpensive and prevents the bar from drawing hidden glasses.
public struct HouseAlbumScreen: View {
    private let album: HouseAlbum
    private let creationsOnly: Bool
    private let open: (HouseAlbum.Route) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var section: HouseAlbum.Chapter
    @State private var marks: [HouseAlbum.Chapter: Int] = [:]
    @State private var forward = true

    public init(album: HouseAlbum, open: @escaping (HouseAlbum.Route) -> Void) {
        self.album = album
        creationsOnly = false
        self.open = open
        _section = State(initialValue: album.firstChapter)
    }

    /// The bar can open right at the drink just made. Other chapters
    /// (particularly private journal entries) stay in the home reader.
    public init(catalog: Catalog, creations: [Recipe], page: Int, open: @escaping (HouseAlbum.Route) -> Void) {
        album = HouseAlbum(catalog: catalog, creations: creations, entries: [], practiced: [], replies: [])
        creationsOnly = true
        self.open = open
        _section = State(initialValue: .creations)
        _marks = State(initialValue: [.creations: max(0, page)])
    }

    private var rtl: Bool { direction == .rightToLeft }
    private var count: Int { album.count(in: section) }
    private var number: Int { min(marks[section] ?? album.firstPage(in: section), max(count - 1, 0)) }
    private var turn: Animation? { reduced ? nil : .easeInOut(duration: 0.3) }

    public var body: some View {
        GeometryReader { viewport in
            VStack(spacing: 0) {
                if !creationsOnly { bookmarks(width: min(viewport.size.width, 990)) }
                FolioRule().padding(.horizontal, 16)
                GeometryReader { surface in
                    content(size: surface.size)
                }
                if count > 0 { controls }
            }
            .frame(maxWidth: 990)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PaperBackground())
        .foregroundStyle(theme.ink)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(verbatim: CoastOrder.tr(creationsOnly ? "我的创作" : "我的酒谱"))
                    .font(InkFont.headline(22)).foregroundStyle(theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("house.title")
            }
        }
        .sensoryFeedback(.selection, trigger: number)
    }

    private func bookmarks(width: CGFloat) -> some View {
        ScrollViewReader { reader in
            InkScroll(.horizontal) {
                HStack(spacing: 5) {
                    ForEach(HouseAlbum.Chapter.allCases, id: \.self) { chapter in
                        Button {
                            guard chapter != section else { return }
                            forward = true
                            withAnimation(turn) {
                                section = chapter
                                reader.scrollTo(chapter, anchor: .center)
                            }
                        } label: {
                            Text(verbatim: chapter.title)
                                .font(InkFont.item(15))
                                .foregroundStyle(chapter == section ? theme.accent : theme.ink)
                                .fixedSize()
                                .padding(.horizontal, 9).padding(.vertical, 8)
                                .frame(minWidth: 44, minHeight: 44)
                                .padding(.bottom, 4)
                                .background {
                                    if chapter == section {
                                        Ribbon().fill(theme.accent.opacity(theme.isNight ? 0.2 : 0.1))
                                            .overlay(alignment: .top) { theme.accent.frame(height: 1.5) }
                                    }
                                }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(chapter == section ? .isSelected : [])
                        .accessibilityIdentifier("house.topic." + chapter.rawValue)
                        .id(chapter)
                    }
                }
                .frame(minWidth: max(0, width - 24))
                .padding(.horizontal, 12).padding(.bottom, 6)
            }
            .fixedSize(horizontal: false, vertical: true)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onAppear { reader.scrollTo(section, anchor: .center) }
        }
    }

    private struct Ribbon: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                            CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.midX, y: rect.maxY - 6),
                            CGPoint(x: rect.minX, y: rect.maxY)])
                p.closeSubpath()
            }
        }
    }

    private func content(size: CGSize) -> some View {
        let wide = size.width >= 610 && size.width > size.height * 0.94 && !typeSize.isAccessibilitySize
        let available = max(0, size.height - 24)
        let artHeight = wide ? min(472, max(155, available * 0.87), size.width * 0.46)
                             : min(432, max(140, available * 0.5), size.width * 0.88)
        let layout = wide ? AnyLayout(HStackLayout(spacing: 28)) : AnyLayout(VStackLayout(spacing: 12))
        return ZStack {
            InkScroll {
                Group {
                    if let page = album.page(in: section, at: number) {
                        Button { open(page.route) } label: {
                            layout {
                                HouseIllustration(page: page, catalog: album.catalog, height: artHeight)
                                    .frame(maxWidth: .infinity).frame(height: artHeight)
                                    .accessibilityHidden(true)
                                HouseInscription(page: page, catalog: album.catalog)
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.horizontal, wide ? 26 : 20)
                            .contentShape(.rect)
                        }
                        .buttonStyle(FolioActivation())
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(.default) { open(page.route) }
                        .accessibilityIdentifier(page.identifier)
                    } else {
                        firstLeaf(layout: layout, height: artHeight)
                            .padding(.horizontal, 22)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: available)
                .padding(.vertical, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(section.rawValue + "-" + String(number))
            .transition(transition)
        }
        .contentShape(.rect)
        .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
            let swipe = value.translation
            guard abs(swipe.width) > max(38, abs(swipe.height) * 1.5) else { return }
            flip(to: number + ((swipe.width < 0) != rtl ? 1 : -1))
        })
        .accessibilityScrollAction { edge in
            if edge == .leading { flip(to: number - 1) }
            if edge == .trailing { flip(to: number + 1) }
        }
        .clipped()
    }

    private var transition: AnyTransition {
        guard !reduced else { return .identity }
        let dx: CGFloat = forward != rtl ? 1 : -1
        return .asymmetric(insertion: .offset(x: 36 * dx).combined(with: .opacity),
                           removal: .offset(x: -24 * dx).combined(with: .opacity))
    }

    private func firstLeaf(layout: AnyLayout, height: CGFloat) -> some View {
        let starter = album.starter(in: section)
        let letter = !creationsOnly && section == .creations ? album.correspondence : nil
        return layout {
            Group {
                if case .trial(let recipe) = starter {
                    FolioDrink(recipe: recipe)
                } else if let letter {
                    HouseIllustration(page: letter, catalog: album.catalog, height: height)
                } else {
                    FolioPlate("post0").padding(.horizontal, 15)
                }
            }
            .frame(maxWidth: .infinity).frame(height: height)
            .contentShape(.rect)
            .onTapGesture { open(letter?.route ?? starter) }
            .accessibilityHidden(true)
            VStack(spacing: 14) {
                switch starter {
                case .trial(let recipe):
                    Text(verbatim: recipe.name).font(InkFont.title(27))
                    Text(verbatim: recipe.tagline).font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
                    start(starter, title: L10n.tr("去试调"), icon: "wineglass", id: "house.trial")
                case .newLog:
                    Text(verbatim: L10n.tr("调完一杯，拍下来记在这里。")).font(InkFont.headline(21))
                    start(starter, title: L10n.tr("记一杯"), icon: "square.and.pencil", id: "house.newLog")
                default:
                    Text(verbatim: CoastOrder.tr("你调的每一杯，都能在这里留一页。")).font(InkFont.headline(21))
                    start(starter, title: CoastOrder.tr("调一杯"), icon: "wineglass", id: "house.freestyle")
                    if let letter, case .letter(let sender, let received) = letter {
                        Button { open(letter.route) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: received ? "envelope.open" : "envelope")
                                Text(verbatim: CoastOrder.tr(CoastOrder.guests[sender.guest]) + " · " + letter.action)
                            }
                            .font(InkFont.item(16)).foregroundStyle(theme.accent)
                            .frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(letter.identifier)
                    }
                }
            }
            .multilineTextAlignment(.center).lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
    }

    private func start(_ route: HouseAlbum.Route, title: String, icon: String, id: String) -> some View {
        Button { open(route) } label: {
            Label(title, systemImage: icon).labelStyle(InkLabelStyle()).frame(minWidth: 130)
        }
        .buttonStyle(.ink)
        .padding(.top, 6)
        .accessibilityIdentifier(id)
    }

    private func flip(to next: Int) {
        guard (0..<count).contains(next), next != number else { return }
        forward = next > number
        withAnimation(turn) { marks[section] = next }
    }

    private var controls: some View {
        VStack(spacing: 2) {
            FolioRule()
            HStack(spacing: 0) {
                Button { open(section == .journal ? .newLog : .freestyle) } label: {
                    action(section == .journal ? L10n.tr("记一杯") : CoastOrder.tr("调一杯"), icon: "plus")
                }
                .accessibilityIdentifier(section == .journal ? "house.newLog" : "house.freestyle")
                .frame(maxWidth: .infinity, alignment: count > 1 ? .leading : .center)
                if count > 1 {
                    HStack(spacing: 0) {
                        Button { flip(to: number - 1) } label: {
                            Image(systemName: "chevron.backward").frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .disabled(number == 0)
                        .accessibilityLabel(CoastOrder.tr("上一页"))
                        .accessibilityIdentifier("house.previous")
                        .keyboardShortcut(rtl ? .rightArrow : .leftArrow, modifiers: [])
                        progress
                        Button { flip(to: number + 1) } label: {
                            Image(systemName: "chevron.forward").frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .disabled(number == count - 1)
                        .accessibilityLabel(CoastOrder.tr("下一页"))
                        .accessibilityIdentifier("house.next")
                        .keyboardShortcut(rtl ? .leftArrow : .rightArrow, modifiers: [])
                    }
                    .layoutPriority(1)
                    Button {
                        guard count > 1 else { return }
                        flip(to: (number + Int.random(in: 1..<count)) % count)
                    } label: {
                        action(CoastOrder.tr("随手翻"), icon: "sparkles")
                    }
                    .accessibilityIdentifier("house.random")
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.inkSoft)
        }
        .padding(.horizontal, 16)
    }

    private var progress: some View {
        let page = (number + 1).formatted(.number.locale(L10n.locale))
        let total = count.formatted(.number.locale(L10n.locale))
        return Text(verbatim: "\(page) / \(total)")
            .font(InkFont.item(16)).foregroundStyle(theme.accent)
            .lineLimit(1).minimumScaleFactor(0.68)
            .frame(minWidth: 56, maxWidth: 100)
            .accessibilityLabel(L10n.tr("第 {0} / {1} 张", number + 1, count))
            .accessibilityIdentifier("house.page")
            .accessibilityAdjustableAction { step in
                switch step {
                case .increment: flip(to: number + 1)
                case .decrement: flip(to: number - 1)
                @unknown default: break
                }
            }
    }

    private func action(_ title: String, icon: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Label(title, systemImage: icon).font(InkFont.item(15)).fixedSize()
            Image(systemName: icon)
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
        .accessibilityLabel(title)
    }
}

/// A letter stays folded until its postcard has really been earned. The seal
/// belongs to the sender; the full illustration and note belong to the reply.
private struct Envelope: View {
    let guest: Int
    let height: CGFloat
    @Environment(\.inkTheme) private var theme

    var body: some View {
        GeometryReader { box in
            let side = min(height, box.size.width)
            let paper = theme.paperShade, ink = theme.inkFaint
            ZStack {
                CoastArt("guest\(guest)").scaledToFit()
                    .frame(width: side * 0.85, height: side * 0.85)
                    .offset(y: -side * 0.07)
                Canvas { context, size in
                    let w = size.width, h = size.height
                    let crease = CGPoint(x: w * 0.5, y: h * 0.64)
                    var pocket = Path()
                    pocket.addLines([.zero, crease, CGPoint(x: w, y: 0),
                                     CGPoint(x: w, y: h), CGPoint(x: 0, y: h)])
                    pocket.closeSubpath()
                    context.fill(pocket, with: .color(paper))
                    context.stroke(pocket, with: .color(ink), lineWidth: 0.8)
                    var fold = Path()
                    fold.move(to: CGPoint(x: 0, y: h))
                    fold.addLine(to: CGPoint(x: w * 0.39, y: h * 0.5))
                    fold.move(to: CGPoint(x: w, y: h))
                    fold.addLine(to: CGPoint(x: w * 0.61, y: h * 0.5))
                    context.stroke(fold, with: .color(ink.opacity(0.7)), lineWidth: 0.7)
                }
                .frame(width: side * 0.84, height: side * 0.33)
                .overlay {
                    CoastArt("seal\(guest)").scaledToFit()
                        .frame(width: side * 0.19, height: side * 0.19)
                        .rotationEffect(.degrees(-9))
                }
                .shadow(color: .black.opacity(0.09), radius: 3, y: 2)
                .offset(y: side * 0.3)
            }
            .rotationEffect(.degrees(-2))
            .frame(width: box.size.width, height: box.size.height)
        }
    }
}

private struct HouseIllustration: View {
    let page: HouseAlbum.Page
    let catalog: Catalog
    let height: CGFloat
    @Environment(\.inkTheme) private var theme
    @Environment(\.folioImageRenderer) private var render

    @ViewBuilder var body: some View {
        switch page {
        case .creation(let recipe):
            painting(recipe)
        case .practice(let recipe):
            FolioDrink(recipe: recipe)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 30)).foregroundStyle(theme.accent)
                        .rotationEffect(.degrees(-9)).padding(8)
                }
        case .entry(let entry):
            if let photo = entry.photo, !photo.isEmpty {
                JournalPhoto(data: photo, id: entry.id.uuidString, side: height, contentMode: .fit)
                    .padding(7)
                    .background(InkTheme.day.shine)
                    .overlay { Rectangle().strokeBorder(theme.inkFaint.opacity(0.42), lineWidth: 0.5) }
                    .shadow(color: .black.opacity(0.13), radius: 6, y: 3)
                    .rotationEffect(.degrees(-2))
                    .padding(10)
            } else if let snapshot = entry.snapshot {
                painting(snapshot.recipe)
            } else if let id = entry.recipeID, let recipe = catalog.recipe(id), FolioDrink.isInEdition(recipe) {
                // A familiar illustration can identify a drink. Never borrow a
                // present-day version, quantities or tasting note for an old log.
                FolioDrink(recipe: recipe)
            } else {
                FolioPlate("post0").padding(12)
            }
        case .letter(let letter, false):
            Envelope(guest: letter.guest, height: height)
        case .letter(let letter, true):
            postcard(letter)
        }
    }

    @ViewBuilder private func painting(_ recipe: Recipe) -> some View {
        if recipe.isPersonal, let render, theme.artStyle == .riso {
            PersonalPlate(recipe: recipe, height: height, render: render)
                .frame(height: height)
        } else {
            FolioDrink(recipe: recipe)
        }
    }

    private func postcard(_ letter: CoastLetter) -> some View {
        GeometryReader { box in
            let width = max(1, min(box.size.width - 36, height * 1.3))
            CoastArt("reply\(letter.guest)").scaledToFit()
                .frame(width: width, height: width * 2 / 3)
                .overlay { Rectangle().strokeBorder(theme.ink.opacity(0.22), lineWidth: 0.6) }
                .padding(7)
                .background(InkTheme.day.paper)
                .shadow(color: .black.opacity(0.16), radius: 5, y: 3)
                .overlay(alignment: .bottomTrailing) {
                    CoastArt("seal\(letter.guest)").scaledToFit()
                        .frame(width: width * 0.18, height: width * 0.18)
                        .rotationEffect(.degrees(10))
                        .offset(y: width * 0.03)
                }
                .rotationEffect(.degrees(-1.5))
                .frame(width: box.size.width, height: box.size.height)
        }
    }
}

private struct HouseInscription: View {
    let page: HouseAlbum.Page
    let catalog: Catalog
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 10) {
            switch page {
            case .creation(let recipe):
                recipeName(recipe)
                Text(verbatim: recipe.method.name + " · " + recipe.glass.name)
                    .font(InkFont.caption(15)).foregroundStyle(theme.inkSoft)
                let ingredients = recipe.items.prefix(4).compactMap { catalog[$0.ingredient]?.name }
                if !ingredients.isEmpty {
                    HandRule(seed: 72, color: theme.inkFaint.opacity(0.7)).frame(width: 56)
                    writing(ingredients.joined(separator: " · ") + (recipe.items.count > 4 ? " …" : ""))
                }
            case .practice(let recipe):
                recipeName(recipe)
                if !recipe.tagline.isEmpty { writing(recipe.tagline) }
            case .entry(let entry):
                Text(verbatim: L10n.date(entry.date, template: "yMMMd"))
                    .font(InkFont.caption(15)).foregroundStyle(theme.inkSoft)
                title(entry.title)
                if entry.rating > 0 { JournalStars(rating: entry.rating, size: 15) }
                if !entry.note.isEmpty { writing(entry.note) }
                if let snapshot = entry.snapshot {
                    Text(verbatim: L10n.tr("当时的配方 · {0} · {1} 杯", snapshot.recipe.versionName, snapshot.servings))
                        .font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                }
            case .letter(let letter, let received):
                title(CoastOrder.tr(CoastOrder.guests[letter.guest]))
                writing(CoastOrder.tr(received ? letter.note : letter.wish))
            }
            HStack(spacing: 8) {
                Text(verbatim: page.action).font(InkFont.item(17))
                Image(systemName: "arrow.forward").font(.system(size: 14))
            }
            .foregroundStyle(theme.accent)
            .frame(minHeight: 44)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440)
    }

    private func recipeName(_ recipe: Recipe) -> some View {
        VStack(spacing: 3) {
            title(recipe.name)
            if recipe.cocktailID != recipe.id {
                Text(verbatim: recipe.versionName).font(InkFont.caption(14)).foregroundStyle(theme.accent)
            } else {
                OriginalName(recipe.name, original: recipe.nameEn)
                    .font(InkFont.english(22)).foregroundStyle(theme.inkSoft)
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).font(InkFont.title(30))
            .foregroundStyle(theme.ink)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
            .minimumScaleFactor(0.78)
    }

    private func writing(_ text: String) -> some View {
        let preview = text.prefix(220)
        return Text(verbatim: String(preview) + (preview.endIndex < text.endIndex ? "…" : ""))
            .font(InkFont.body(17))
            .foregroundStyle(theme.ink)
            .lineSpacing(4)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 4)
    }
}
