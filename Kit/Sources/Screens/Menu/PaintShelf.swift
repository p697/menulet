import Catalog
import Engine
import Ink
import SwiftUI

/// A photo of the shelf at home, from the shutter to the last bottle named.
public struct ShelfPhoto {
    public enum Stage: Equatable {
        /// What is happening to the picture, in words.
        case reading(String)
        case failed(String, canRetry: Bool)
        case found
    }

    /// A bottle the picture did not settle: what its label said, and the best guess there is.
    public struct Question: Identifiable, Equatable {
        public let id: String
        public let label: String
        public let guess: Ingredient?

        public init(id: String, label: String, guess: Ingredient?) {
            self.id = id
            self.label = label
            self.guess = guess
        }
    }

    public var id: UUID
    public var stage: Stage
    public var picture: Image?
    /// Bottles this picture put on the shelf, then those that already stood there.
    public var fresh: [Ingredient]
    public var known: [Ingredient]
    public var question: Question?

    public init(id: UUID, stage: Stage, picture: Image? = nil, fresh: [Ingredient] = [], known: [Ingredient] = [], question: Question? = nil) {
        self.id = id
        self.stage = stage
        self.picture = picture
        self.fresh = fresh
        self.known = known
        self.question = question
    }
}

/// What the shelf asks the app to do.
public struct ShelfActions {
    /// Puts one on the shelf, or takes it off.
    public var toggle: (Ingredient) -> Void = { _ in }
    /// Everyday things that go in together.
    public var stock: ([IngredientID]) -> Void = { _ in }
    /// Takes those off again, but none that has been given a bottle of its own since.
    public var unstock: ([IngredientID]) -> Void = { _ in }
    /// Nil where there is no camera.
    public var takePhoto: (() -> Void)?
    public var choosePhoto: () -> Void = {}
    /// A list or a screenshot from another app.
    public var bringList: () -> Void = {}
    /// Something the paintbox has no pan for.
    public var custom: (String) -> Void = { _ in }
    public var retryPhoto: () -> Void = {}
    public var closePhoto: () -> Void = {}
    /// An answer to the photo's question: this one, or nil for none of them.
    public var answer: (Ingredient?) -> Void = { _ in }
    /// Looks the unsettled bottle up by hand.
    public var identify: () -> Void = {}
    public init() {}
}

/// A finger on the edge of the shelf, in points down from where it took hold, measured on the screen: the shelf moves under it.
enum ShelfSlide {
    case moved(CGFloat)
    case `let`(CGFloat, speed: CGFloat)
}

/// A drag can be taken away without ever ending. Whichever way the finger goes, the shelf hears that it was let go.
private struct ShelfDrag: ViewModifier {
    let slide: (ShelfSlide) -> Void
    let mask: GestureMask
    /// On its way by itself it stops under the first touch.
    let isGliding: Bool
    @GestureState private var held = false
    @State private var last = (down: CGFloat.zero, speed: CGFloat.zero, time: Date.distantPast)

    func body(content: Content) -> some View {
        content.highPriorityGesture(
            DragGesture(minimumDistance: isGliding ? 0 : 10, coordinateSpace: .global)
                .updating($held) { _, held, _ in held = true }
                .onChanged {
                    last = ($0.translation.height, $0.velocity.height, $0.time)
                    slide(.moved(last.down))
                }
                .onEnded { slide(.let($0.translation.height, speed: FingerRest.isRest($0.time.timeIntervalSince(last.time)) ? 0 : $0.velocity.height)) },
            including: mask)
            .onChange(of: held) { _, held in if !held { slide(.let(last.down, speed: last.speed)) } }
    }
}

private extension View {
    func slidesShelf(_ slide: @escaping (ShelfSlide) -> Void, including mask: GestureMask = .all, isGliding: Bool) -> some View {
        modifier(ShelfDrag(slide: slide, mask: mask, isGliding: isGliding))
    }
}

/// What of the closed shelf lies under the card: its head and one row of what is there.
enum ShelfEdge {
    static let height: CGFloat = 98
}

/// How the shelf is divided, by where each thing stands at home.
enum ShelfPart: CaseIterable {
    case spirit, liqueur, wine, mixer, kitchen

    static func of(_ kind: IngredientKind) -> Self {
        switch kind {
        case .spirit: .spirit
        case .liqueur, .bitters: .liqueur
        case .wine: .wine
        case .juice, .soda, .tea: .mixer
        case .syrup, .dairy, .fruit, .herb, .pantry: .kitchen
        }
    }

    var title: String {
        switch self {
        case .spirit: L10n.tr("基酒")
        case .liqueur: L10n.tr("利口酒")
        case .wine: L10n.tr("葡萄酒")
        case .mixer: L10n.tr("果汁气泡")
        case .kitchen: L10n.tr("厨房")
        }
    }
}

/// 酒架: the one place for what is at home. Every ingredient is a pan of paint, wet when it is there and dry when it is not;
/// nothing is counted, dated or rated. The card above lights up as pans do.
struct PaintShelf: View {
    let ingredients: [Ingredient]
    let supply: ColourPantry
    let suggested: Ingredient?
    let photo: ShelfPhoto?
    /// How far it is up: at 0 only its edge shows, which is the way in; at 1 all of it does.
    var rise = 1.0
    var isGliding = false
    /// What is still under the edge may wait until somebody could come for it.
    var isLaid = true
    /// Looking one up; the page around makes room for that.
    @Binding var searching: Bool
    @Binding var stocked: [IngredientID]
    /// The everyday things were offered and taken, or not wanted. Until then nobody is told to buy anything.
    @Binding var answeredEveryday: Bool
    /// The shelf goes along with a finger on its head, and is told how it was let go.
    let slide: (ShelfSlide) -> Void
    let actions: ShelfActions
    var open: () -> Void = {}
    let close: () -> Void

    @State private var part = ShelfPart.spirit
    @State private var query = ""
    /// How much of the shelf the keyboard covers.
    @State private var keyboard: CGFloat = 0
    @State private var pointed: IngredientID?
    @State private var choosingPhoto = false
    /// Pans of the photo that have had their turn to light up.
    @State private var lit: Set<IngredientID> = []
    @State private var gained = 0
    @FocusState private var writing: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var isReading: Bool { if case .reading = photo?.stage { true } else { false } }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let photo {
                switch photo.stage {
                case .reading(let words): PhotoReading(picture: photo.picture, words: words)
                case .failed(let words, let canRetry): failure(words, canRetry: canRetry)
                case .found: found(photo)
                }
            } else {
                Group {
                    parts
                    if isLaid { pans } else { Spacer(minLength: 0) }
                    // Lying down, the shelf keeps no buttons that VoiceOver could still come across.
                    if rise > 0 { foot }
                }
                .opacity(min(max(rise * 1.7 - 0.25, 0), 1)).allowsHitTesting(isUp).accessibilityHidden(!isUp)
            }
        }
        .overlay(alignment: .top) { if rise < 1, photo == nil { edge } }
        .overlayPreferenceValue(PanPlaces.self) { places in if !moving.isEmpty { travellers(places) } }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .frame(maxWidth: 820).frame(maxWidth: .infinity)
        // One sheet, lying on the card's, that goes on under the page's navigation.
        .background { PaperBackground().shadow(color: .black.opacity(theme.isNight ? 0.5 : 0.13), radius: 7, y: -2).padding(.bottom, -Self.under).mask { Rectangle().padding(.top, -20).padding(.bottom, -Self.under) } }
        .modifier(KeyboardRoom(covered: $keyboard))
        .onChange(of: searching) { _, on in if !on { query = ""; writing = false } }
        .onChange(of: supply.ready.count) { before, now in gain(now - before) }
        .task(id: gained) {
            guard gained != 0 else { return }
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { gained = 0 }
        }
        .task(id: photo?.id) {
            lit = []
            if photo != nil { searching = false }
        }
        .sensoryFeedback(.selection, trigger: lit.count) { before, now in now > before }
    }

    private func gain(_ more: Int) {
        guard more != 0 else { return }
        withAnimation(reduced ? nil : .easeOut(duration: 0.2)) { gained = more }
    }

    // MARK: Edge

    static let under: CGFloat = 160
    private var isUp: Bool { rise > 0.5 }
    /// The words of the edge are gone before those of the open shelf come: two of them in one place cannot be read.
    private var before: Double { 1 - min(max(rise * 6 - 0.3, 0), 1) }
    private var turned: Double { min(max(rise * 6 - 1.5, 0), 1) }
    private var own: [Ingredient] { ingredients.filter { supply.owned.contains($0.id) } }
    /// Pans that lie on the edge and have their place in the open part too. While the sheet is on its way they go from one to the other.
    private var moving: Set<IngredientID> {
        guard rise > 0, rise < 1, isLaid, photo == nil, !searching, !reduced, !typeSize.isAccessibilitySize else { return [] }
        return Set(own.prefix(ShelfRow.count).map(\.id)).intersection(shown.map(\.id))
    }

    private func travellers(_ places: [PanPlaces.Spot: Anchor<CGRect>]) -> some View {
        let moving = moving
        return GeometryReader { sheet in
            ForEach(own.filter { moving.contains($0.id) }) { ingredient in
                if let from = places[.init(id: ingredient.id, isOnEdge: true)].map({ sheet[$0] }) {
                    // Scrolled out of sight or not laid out, there is no place to go to, and it fades like the rest of the row.
                    let to = places[.init(id: ingredient.id, isOnEdge: false)].map { sheet[$0] }.flatMap { $0.minY > ShelfEdge.height ? $0 : nil }
                    let end = to ?? from
                    PaintPan(ingredient, wet: true).frame(width: end.width, height: end.height)
                        .scaleEffect((from.width + (end.width - from.width) * rise) / max(end.width, 1))
                        .position(x: from.midX + (end.midX - from.midX) * rise, y: from.midY + (end.midY - from.midY) * rise)
                        .opacity(to == nil ? 1 - min(rise * 3, 1) : 1)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// What shows of the closed shelf, over the place where the parts will be: a row of what is there.
    private var edge: some View {
        let own = own
        return Button(action: open) {
            ShelfRow(ingredients: ingredients, own: own, hidden: moving).padding(.top, 50).frame(height: ShelfEdge.height, alignment: .top).contentShape(.rect)
        }
        .opacity(1 - min(max(rise * 3, 0), 1))
        .slidesShelf(slide, isGliding: isGliding)
        .allowsHitTesting(!isUp)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("酒架") + L10n.listSeparator + L10n.count("{0} 样材料", own.count))
        .accessibilityHint(L10n.tr("打开")).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("colours.shelf").accessibilityHidden(isUp)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(L10n.tr("酒架")).font(InkFont.display(24)).accessibilityAddTraits(.isHeader)
            ZStack(alignment: .leadingFirstTextBaseline) {
                Text(L10n.count("能调 {0} 杯", supply.ready.count))
                    .contentTransition(.numericText()).accessibilityIdentifier("shelf.count").opacity(turned)
                if before > 0 {
                    let count = own.count
                    Text(count == 0 ? L10n.tr("还空着，拍一张就能填满") : L10n.count("{0} 样材料", count)).opacity(before).accessibilityHidden(true)
                }
            }
            .font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
            if gained != 0 {
                Text(verbatim: gained > 0 ? "+\(gained)" : "\(gained)").font(InkFont.item(17)).foregroundStyle(theme.accent)
                    .transition(.opacity).accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            ZStack(alignment: .trailingFirstTextBaseline) {
                if rise > 0 { HStack(alignment: .firstTextBaseline, spacing: 9) { tools }.opacity(turned) }
                if before > 0 { Text(L10n.tr("打开")).font(InkFont.body(15)).foregroundStyle(theme.accent).opacity(before).accessibilityHidden(true) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 19).frame(height: typeSize.isAccessibilitySize ? nil : 52).frame(minHeight: 52)
        .contentShape(.rect).slidesShelf(slide, including: photo == nil && !searching ? .all : .subviews, isGliding: isGliding)
        .accessibilityHidden(!isUp)
    }

    @ViewBuilder private var tools: some View {
        if photo == nil {
            Button { choosingPhoto = true } label: {
                Image(systemName: "camera").font(.system(size: 19)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("拍一张，认出有哪些酒")).accessibilityIdentifier("shelf.camera")
            .paperMenu(L10n.tr("把酒放进来"), isPresented: $choosingPhoto) {
                if let takePhoto = actions.takePhoto {
                    Button(L10n.tr("拍一张"), systemImage: "camera", action: takePhoto).accessibilityIdentifier("shelf.take")
                }
                Button(L10n.tr("从相册选"), systemImage: "photo", action: actions.choosePhoto).accessibilityIdentifier("shelf.choose")
                Button(L10n.tr("从别的 App 搬过来"), systemImage: "square.and.arrow.down", action: actions.bringList)
                    .accessibilityIdentifier("shelf.import")
            }
        }
        Group {
            if isReading {
                InkCloseButton(action: actions.closePhoto)
            } else {
                Button { photo == nil ? close() : actions.closePhoto() } label: {
                    Text(photo == nil ? L10n.tr("好了") : L10n.tr("看全部")).font(InkFont.item(17))
                        .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
            }
        }
        .accessibilityIdentifier("pan.done")
    }

    private var parts: some View {
        HStack(spacing: 0) {
            if searching {
                TextField(L10n.tr("找一样材料"), text: $query).font(InkFont.body(17)).focused($writing)
                    .submitLabel(.done).autocorrectionDisabled()
                    .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("shelf.query")
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 18) {
                        ForEach(ShelfPart.allCases, id: \.self) { item in
                            Button { pointed = nil; part = item } label: {
                                Text(item.title).font(InkFont.body(16)).foregroundStyle(item == part ? theme.ink : theme.inkSoft)
                                    .overlay(alignment: .bottom) {
                                        if item == part { PaintStroke(RGB(hex: "#AE4028"), seed: 91).frame(height: 5).offset(y: 6) }
                                    }
                                    .frame(minHeight: 44).contentShape(.rect)
                            }
                            .accessibilityAddTraits(item == part ? .isSelected : [])
                            .accessibilityIdentifier("shelf.part.\(item)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            Button {
                searching.toggle()
                writing = searching
            } label: {
                Image(systemName: searching ? "xmark" : "magnifyingglass").font(.system(size: 17)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(searching ? L10n.tr("清空") : L10n.tr("找一样材料")).accessibilityIdentifier("shelf.search")
        }
        .padding(.leading, 19).padding(.trailing, 8)
    }

    // MARK: Pans

    private var sought: String { searching ? query.trimmingCharacters(in: .whitespaces) : "" }

    private var shown: [Ingredient] {
        let key = L10n.searchKey(sought)
        guard !key.isEmpty else { return ingredients.filter { ShelfPart.of($0.kind) == part } }
        return ingredients.filter { $0.searchNames.contains { L10n.searchKey($0).contains(key) } }
    }

    private var pans: some View {
        ScrollViewReader { paper in
            ScrollView {
                let list = shown
                // Once answered it is no longer at the foot, but it still stands with the things it is about.
                if part == .kitchen, !searching, !offersEveryday, EverydayOffer.missing(supply).count > 3 {
                    EverydayOffer(supply: supply, actions: actions, stocked: $stocked)
                }
                if !sought.isEmpty, list.isEmpty {
                    Text(L10n.tr("没找到“{0}”", sought)).font(InkFont.body(17)).foregroundStyle(theme.inkSoft)
                        .lineLimit(2).multilineTextAlignment(.center)
                        .padding(.horizontal, 19).padding(.top, 22).accessibilityIdentifier("shelf.nothing")
                }
                PanGrid(ingredients: list, pointed: pointed, hidden: moving, isWet: { supply.owned.contains($0.id) }) { ingredient in
                    pointed = nil
                    stocked.removeAll { $0 == ingredient.id }
                    actions.toggle(ingredient)
                }
                if !sought.isEmpty {
                    Button { actions.custom(sought) } label: {
                        Text(L10n.tr("没有？自己加一样")).font(InkFont.body(16)).foregroundStyle(theme.accent)
                            .frame(minHeight: 48).contentShape(.rect)
                    }
                    .accessibilityIdentifier("shelf.custom")
                }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
            .contentMargins(.bottom, 18 + keyboard, for: .scrollContent)
            .overlay(alignment: .bottom) { PaperFade(edge: .bottom).frame(height: 30) }
            .onChange(of: pointed) { _, id in
                guard let id else { return }
                // The part it stands in may only just have been laid out.
                Task { withAnimation(reduced ? nil : .easeOut(duration: 0.3)) { paper.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private var offersEveryday: Bool {
        !searching && (!EverydayOffer.added(stocked, supply).isEmpty || !answeredEveryday && EverydayOffer.stands(supply))
    }

    /// What to do next, the free thing before the one that costs money.
    @ViewBuilder private var foot: some View {
        if offersEveryday {
            EverydayOffer(supply: supply, actions: actions, stocked: $stocked) { answeredEveryday = true }
        } else if let suggested, let next = supply.next, !next.unlocks.isEmpty, !supply.owned.contains(suggested.id), !searching,
           ingredients.contains(where: { $0.id == suggested.id }) {
            Button {
                part = ShelfPart.of(suggested.kind)
                pointed = suggested.id
            } label: {
                Text(L10n.count("买{1}，能多调 {0} 杯", next.unlocks.count, suggested.name))
                    .font(InkFont.body(16)).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
            }
            .padding(.horizontal, 19).accessibilityIdentifier("pan.next")
        }
    }

    // MARK: Photo

    private func failure(_ words: String, canRetry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: words).font(InkFont.body(17)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 26) {
                if canRetry {
                    Button(action: actions.retryPhoto) { Text(L10n.tr("重试")).font(InkFont.item(17)).frame(minHeight: 44).contentShape(.rect) }
                }
                Button { choosingPhoto = false; actions.closePhoto() } label: {
                    Text(L10n.tr("自己点")).font(InkFont.item(17)).frame(minHeight: 44).contentShape(.rect)
                }
            }
            .foregroundStyle(theme.accent)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 19).padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func found(_ photo: ShelfPhoto) -> some View {
        let all = photo.fresh + photo.known
        return VStack(alignment: .leading, spacing: 0) {
            Text(all.isEmpty ? L10n.tr("没认出酒来，换个亮一点的角度再拍一张")
                 : photo.fresh.isEmpty ? L10n.tr("这些家里都有了") : L10n.count("认出了 {0} 样", all.count) + L10n.listSeparator + L10n.count("新添 {0} 样", photo.fresh.count))
                .font(InkFont.body(17)).padding(.horizontal, 19).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("shelf.found")
            ScrollView {
                PanGrid(ingredients: all, pointed: nil, isWet: { ingredient in
                    supply.owned.contains(ingredient.id) && (lit.contains(ingredient.id) || !photo.fresh.contains { $0.id == ingredient.id })
                }) { actions.toggle($0) }
            }
            .scrollIndicators(.hidden).contentMargins(.bottom, 18, for: .scrollContent)
            .overlay(alignment: .bottom) { PaperFade(edge: .bottom).frame(height: 30) }
            if let question = photo.question {
                ask(question)
            } else if !all.isEmpty {
                Text(L10n.tr("认错了，点一下去掉")).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    .padding(.horizontal, 19).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            }
        }
        .task(id: photo.fresh.map(\.id)) {
            // One pan after another, like someone naming them.
            for ingredient in photo.fresh where !lit.contains(ingredient.id) {
                if !reduced { try? await Task.sleep(for: .milliseconds(260)) }
                guard !Task.isCancelled else { return }
                lit.insert(ingredient.id)
            }
        }
    }

    private func ask(_ question: ShelfPhoto.Question) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(question.label.isEmpty ? L10n.tr("有一瓶没看清，是什么？") : L10n.tr("「{0}」是什么酒？", question.label))
                .font(InkFont.body(16)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 24) {
                if let guess = question.guess {
                    Button { actions.answer(guess) } label: { choice(guess.name) }.accessibilityIdentifier("shelf.guess")
                }
                Button(action: actions.identify) { choice(L10n.tr("找一找")) }.accessibilityIdentifier("shelf.identify")
                Button { actions.answer(nil) } label: { choice(L10n.tr("跳过")) }.foregroundStyle(theme.inkSoft).accessibilityIdentifier("shelf.skip")
            }
            .foregroundStyle(theme.accent)
        }
        .padding(.horizontal, 19).padding(.top, 10).padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choice(_ words: String) -> some View {
        Text(verbatim: words).font(InkFont.item(17)).lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 44).contentShape(.rect)
    }
}

/// The things most kitchens have, in one tap: named before they are added, and taken back the same way.
public struct EverydayOffer: View {
    let supply: ColourPantry
    let actions: ShelfActions
    @Binding var stocked: [IngredientID]
    /// Called when they are taken or not wanted. Without it there is nothing to say no to.
    var answered: (() -> Void)?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced

    public static let answeredKey = "shelf.everyday.answered"
    static let height: CGFloat = 56

    nonisolated static func missing(_ supply: ColourPantry) -> [IngredientID] { Kitchen.items().filter { !supply.owned.contains($0) } }
    nonisolated static func added(_ stocked: [IngredientID], _ supply: ColourPantry) -> [IngredientID] { stocked.filter(supply.owned.contains) }
    /// Worth saying: the everyday things are not there, and they would make more of what is. An empty shelf begins with them.
    nonisolated static func stands(_ supply: ColourPantry) -> Bool { missing(supply).count > 3 && (supply.owned.isEmpty || supply.everyday != 0) }

    public var body: some View {
        let missing = Self.missing(supply), added = Self.added(stocked, supply)
        HStack(spacing: 14) {
            if !added.isEmpty {
                Text(L10n.count("新添 {0} 样", added.count)).foregroundStyle(theme.inkSoft)
                Button { change { actions.unstock(added); stocked = [] } } label: {
                    Text(L10n.tr("撤销")).foregroundStyle(theme.accent).frame(minHeight: 44).contentShape(.rect)
                }
                .accessibilityIdentifier("shelf.everyday.undo")
                Spacer(minLength: 0)
            } else {
                Button {
                    change { stocked = missing; actions.stock(missing); answered?() }
                    InkFeedback.added()
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            Text(verbatim: "＋ " + L10n.tr("常见的都放上")).foregroundStyle(theme.accent)
                            if let more = supply.everyday, more > 0 { Text(L10n.count("多调 {0} 杯", more)).font(InkFont.body(15)).foregroundStyle(theme.inkSoft) }
                        }
                        .lineLimit(1).minimumScaleFactor(0.5)
                        Text(verbatim: missing.compactMap { Catalog.shared[$0]?.panName }.joined(separator: L10n.listSeparator))
                            .font(InkFont.body(13)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.leading)
                            // Enough to know what is meant; all of them are seen once they are there.
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .accessibilityIdentifier("shelf.everyday")
                if let answered {
                    Button { change(answered) } label: {
                        Image(systemName: "xmark").font(.system(size: 14)).foregroundStyle(theme.inkSoft).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .padding(.trailing, -14)
                    .accessibilityLabel(L10n.tr("跳过")).accessibilityIdentifier("shelf.everyday.skip")
                }
            }
        }
        .buttonStyle(.plain).font(InkFont.body(16)).padding(.horizontal, 19).padding(.bottom, 6)
        .frame(minHeight: Self.height)
    }

    private func change(_ make: () -> Void) { withAnimation(reduced ? nil : .easeInOut(duration: 0.38), make) }
}

/// How far the keyboard reaches up over a view that stays where it is.
private struct KeyboardRoom: ViewModifier {
    @Binding var covered: CGFloat
    @State private var bottom: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bottom = $0 }
            #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                // Put away, it stands below the screen; floating on iPad, it leaves the shelf alone.
                covered = frame.width > 0 && frame.minY > 0 ? max(0, bottom - frame.minY) : 0
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in covered = 0 }
            #endif
    }
}

/// One thing at home, or the place for it: a pan of paint when it is there, and when it is not only the ring it would stand in.
private struct ShelfPan: View {
    let ingredient: Ingredient
    let wet: Bool

    var body: some View {
        PaintPan(ingredient, wet: true).opacity(wet ? 1 : 0)
            .overlay { if !wet { EmptyPan(seed: ingredient.id.rawValue).padding(.horizontal, 5).padding(.vertical, 5) } }
    }
}

/// Where the pans lie, on the edge of the shelf and in its open part.
private struct PanPlaces: PreferenceKey {
    struct Spot: Hashable { let id: IngredientID, isOnEdge: Bool }
    static var defaultValue: [Spot: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Spot: Anchor<CGRect>], nextValue: () -> [Spot: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

private extension View {
    func placesPan(_ id: IngredientID, onEdge: Bool) -> some View {
        anchorPreference(key: PanPlaces.self, value: .bounds) { [.init(id: id, isOnEdge: onEdge): $0] }
    }
}

private struct EmptyPan: View {
    let seed: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        InkLine(pen: Pen(width: 1.1, wobble: 0.5, wavelength: 34, taper: 6, overshoot: 1.5, pressure: 0.2), seed: InkRandom.hash(seed), color: theme.inkFaint) { rect in
            Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: rect.height * 0.2)
        }
        .accessibilityHidden(true)
    }
}

/// A pan comes up under the finger that touches it, and goes back down when it is let go.
private struct PanPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        let up = configuration.isPressed && !reduced
        configuration.label
            .scaleEffect(up ? 1.1 : 1, anchor: .bottom).offset(y: up ? -5 : 0)
            .opacity(configuration.isPressed && reduced ? 0.6 : 1)
            .animation(reduced ? nil : up ? .easeOut(duration: 0.1) : .spring(response: 0.3, dampingFraction: 0.55), value: up)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: configuration.isPressed) { _, down in down }
    }
}

/// Pans four to a phone's row, more where there is more room. In the largest type each has a line to itself.
struct PanGrid: View {
    let ingredients: [Ingredient]
    let pointed: IngredientID?
    /// Pans somebody else is drawing for the moment.
    var hidden: Set<IngredientID> = []
    let isWet: (Ingredient) -> Bool
    let tap: (Ingredient) -> Void
    @State private var width: CGFloat = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        // A page with room to spare gets bigger pans instead of empty paper.
        let large = typeSize.isAccessibilitySize, roomy = width > 700
        let columns = large ? 1 : max(4, Int(width / (roomy ? 112 : 98)))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: columns), spacing: large ? 2 : roomy ? 14 : 8) {
            ForEach(ingredients) { ingredient in
                let wet = isWet(ingredient)
                Button { tap(ingredient) } label: {
                    Group {
                        if large {
                            HStack(spacing: 14) {
                                ShelfPan(ingredient: ingredient, wet: wet).frame(width: 52, height: 50)
                                Text(verbatim: ingredient.name).font(InkFont.body(17)).frame(maxWidth: .infinity, alignment: .leading)
                                if wet { Image(systemName: "checkmark") }
                            }
                            .padding(.horizontal, 6)
                        } else {
                            VStack(spacing: 2) {
                                ShelfPan(ingredient: ingredient, wet: wet).frame(width: roomy ? 76 : 54, height: roomy ? 72 : 51)
                                    .opacity(hidden.contains(ingredient.id) ? 0 : 1).placesPan(ingredient.id, onEdge: false)
                                // Both lines are kept free, so the pans of a row stand level whatever they are called.
                                Text(verbatim: ingredient.panName).font(InkFont.body(roomy ? 15 : 13)).multilineTextAlignment(.center)
                                    .lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8)
                                    .overlay(alignment: .bottom) {
                                        if pointed == ingredient.id { PaintStroke(RGB(hex: ingredient.color), seed: 35).frame(height: 4).offset(y: 4) }
                                    }
                            }
                            .frame(maxWidth: .infinity)
                            .scaleEffect(pointed == ingredient.id && !reduced ? 1.1 : 1)
                            .animation(reduced ? nil : .spring(response: 0.34, dampingFraction: 0.6), value: pointed)
                        }
                    }
                    .foregroundStyle(wet || pointed == ingredient.id ? theme.ink : theme.inkSoft).contentShape(.rect)
                }
                .id(ingredient.id)
                .accessibilityLabel(ingredient.name)
                .accessibilityAddTraits(wet ? .isSelected : [])
                .accessibilityIdentifier("pan." + ingredient.id.rawValue)
            }
        }
        .buttonStyle(PanPress()).padding(.horizontal, 14).padding(.vertical, 6)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// The picture while it is being read: light passes over it, down and up again.
private struct PhotoReading: View {
    let picture: Image?
    let words: String
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.overlay {
                if let picture { picture.resizable().scaledToFill() }
            }
            .overlay {
                if !reduced, picture != nil {
                    GeometryReader { page in
                        Rectangle().fill(LinearGradient(colors: [.clear, .white.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom))
                            .frame(height: 110)
                            .phaseAnimator([false, true]) { light, low in light.offset(y: low ? page.size.height : -110) } animation: { _ in .easeInOut(duration: 1.5) }
                    }
                }
            }
            .clipped().accessibilityHidden(true)
            Text(verbatim: words).font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 19).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
    }
}

/// What is at home side by side, or empty places while there is nothing. It runs off the edge of the page without making the page any wider.
private struct ShelfRow: View {
    static let count = 24
    let ingredients, own: [Ingredient]
    var hidden: Set<IngredientID> = []

    var body: some View {
        Color.clear.frame(height: 47).overlay(alignment: .leading) {
            HStack(spacing: 5) {
                ForEach(own.isEmpty ? Array(ingredients.prefix(Self.count)) : Array(own.prefix(Self.count))) { ingredient in
                    ShelfPan(ingredient: ingredient, wet: !own.isEmpty).frame(width: 46, height: 43)
                        .opacity(hidden.contains(ingredient.id) ? 0 : 1).placesPan(ingredient.id, onEdge: true)
                }
            }
            .fixedSize().padding(.leading, 14)
        }
        .clipped()
    }
}

/// In the largest type the shelf is a page of its own, and this is the way to it.
struct ShelfLedge: View {
    let ingredients: [Ingredient]
    let supply: ColourPantry
    let open: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let own = ingredients.filter { supply.owned.contains($0.id) }
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.tr("酒架")).font(InkFont.item(18))
                    Text(own.isEmpty ? L10n.tr("还空着，拍一张就能填满") : L10n.count("{0} 样材料", own.count)).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    Spacer(minLength: 0)
                    Text(L10n.tr("打开")).font(InkFont.body(15)).foregroundStyle(theme.accent)
                }
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 19).frame(minHeight: 34)
                ShelfRow(ingredients: ingredients, own: own)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("酒架") + L10n.listSeparator + L10n.count("{0} 样材料", own.count))
        .accessibilityHint(L10n.tr("打开")).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("colours.shelf")
    }
}
