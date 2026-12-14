import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct CoastSheet: View {
    let game: CoastSession
    let page: CoastSession.Sheet
    let visitCreation: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        CoastPage(page: page) {
            switch page {
            case .lessons: PaperLessons(game: game)
            case .guests:
                CoastAlbum(game: game, creationCount: model.creations.count)
                    .navigationDestination(for: CoastSession.Sheet.self) { destination in
                        if destination == .creations { creations }
                    }
            case .creations: creations
            case .glass: CoastGlasses(game: game)
            case .formula: CoastFormula(game: game)
            case .palette: CoastFinder(game: game)
            case .save: CoastSave(game: game)
            case .share: CoastShare(game: game)
            case .passport: CoastAlbumPage(game: game)
            case .reply:
                if let letter = game.postcard, let cup = game.reply(to: letter) {
                    CoastPostcard(letter: letter, cup: cup, catalog: game.catalog)
                }
            }
        }
    }

    private var creations: some View {
        let first = (game.draft.savedID ?? game.draft.template).flatMap(model.creationPage) ?? 0
        return HouseAlbumScreen(catalog: model.catalog, creations: model.creations, page: first) { route in
            if case .recipe(let recipe) = route { visitCreation(recipe.id) }
            game.sheet = nil
            if case .freestyle = route {
                if game.isFree && game.served { game.goOn() }
                else if !game.isFree { game.freestyle() }
            }
        }
    }
}

struct CoastPage<Content: View>: View {
    let page: CoastSession.Sheet
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .foregroundStyle(BarInk.dark)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .sheetCloseButton({ dismiss() }, identifier: "bar.sheet.close")
        }
        .environment(\.inkTheme, .day)
        .tint(BarInk.forest)
        .presentationBackground { BarInk.chalk }
        .preferredColorScheme(.light)
        .presentationDetents(page == .save ? [.fraction(0.61), .large] : [.large])
    }

    private var title: String {
        let key = switch page {
        case .lessons: "教程"
        case .guests: "海岸酒馆"
        case .glass: "换杯"
        case .formula: "杯中配方"
        case .palette: "找原料"
        case .save: "收进酒谱"
        case .share: "分享酒卡"
        case .passport: "试调册"
        case .reply: "客人的回信"
        case .creations: "我的创作"
        }
        return CoastOrder.tr(key)
    }
}

struct CoastButton: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(InkFont.headline(16))
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.68)
            .lineLimit(2)
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(prominent ? BarInk.ivory : BarInk.forest)
            .background(prominent ? BarInk.forest : BarInk.chalk.opacity(0.72), in: Capsule())
            .overlay(Capsule().stroke(BarInk.forest.opacity(prominent ? 0 : 0.55), lineWidth: 0.8))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct CoastAlbum: View {
    let game: CoastSession
    let creationCount: Int
    @State private var memory = false
    @State private var selected: CoastOrder?
    @State private var letters = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    if game.isTrial || game.letter != nil { game.freestyle() } else { game.changeMode() }
                    dismiss()
                } label: {
                    HStack {
                        FolioPlate(game.isFree ? "post1" : "post3").frame(width: 91, height: 57)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(CoastOrder.tr(game.isFree ? "接待客人" : "随心调"))
                                .font(InkFont.headline(22))
                            Text(CoastOrder.tr(game.isFree ? "海岸酒馆" : "调出一杯自己的颜色。"))
                                .font(InkFont.body(14))
                        }
                        Spacer()
                        Image(systemName: "arrow.forward")
                    }
                    .padding(10).background(BarInk.gilt.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bar.mode.switch")
                if creationCount > 0 {
                    NavigationLink(value: CoastSession.Sheet.creations) {
                        albumLink("我的创作", icon: "book.pages", count: String(creationCount))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.creations")
                }
                if !game.book.marks.isEmpty || game.isTrial {
                    NavigationLink {
                        CoastAlbumPage(game: game).navigationTitle(CoastOrder.tr("试调册"))
                    } label: {
                        albumLink("试调册", icon: "checkmark.seal", count: "\(game.book.marks.count) / \(CoastPassport.size)")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.passport")
                }
                HStack(spacing: 9) {
                    Button {
                        letters = false
                    } label: {
                        Text(CoastOrder.tr("杯垫册") + "  " + CoastVolume.isolated("\(game.collection.servedCount)/\(CoastOrder.all.count)"))
                    }
                    .buttonStyle(CoastButton(prominent: !letters))
                    .accessibilityIdentifier("bar.orders")
                    Button {
                        letters = true
                    } label: {
                        Label(CoastOrder.tr("酒馆来信"), systemImage: "envelope")
                    }
                    .buttonStyle(CoastButton(prominent: letters))
                    .accessibilityIdentifier("bar.letters")
                }
                if letters {
                    letterList
                } else {
                    if game.collection.servedCount > 0 {
                        book
                        stampGuide
                    }
                    Button { memory.toggle() } label: {
                        HStack {
                            Text(CoastOrder.tr("凭记忆调酒")).font(InkFont.item())
                            Spacer()
                            Toggle("", isOn: $memory).labelsHidden().allowsHitTesting(false)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(CoastOrder.tr("凭记忆调酒"))
                    .accessibilityAddTraits(memory ? .isSelected : [])
                    .accessibilityIdentifier("bar.blind")
                    ForEach(Array(CoastOrder.all.enumerated()), id: \.element.id) { index, order in
                        if index % CoastOrder.guests.count == 0 {
                            Text(CoastOrder.tr(index == 0 ? "本次来访" : "再次来访"))
                                .font(InkFont.caption(14))
                                .foregroundStyle(BarInk.brown)
                                .padding(.top, 6)
                        }
                        row(order)
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 21)
            .padding(.bottom, 28)
        }
        .onAppear {
            memory = game.draft.blind
            letters = game.letter != nil || (game.isFree && game.served)
            if game.served && game.ready { selected = game.order }
        }
    }

    private func albumLink(_ title: String, icon: String, count: String) -> some View {
        HStack {
            Image(systemName: icon)
            Text(CoastOrder.tr(title)).font(InkFont.headline(17))
            Spacer()
            Text(CoastVolume.isolated(count)).font(InkFont.english(21))
            Image(systemName: "chevron.forward").font(.caption)
        }
        .foregroundStyle(BarInk.red).padding(.horizontal, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var stampGuide: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(CoastOrder.tr("照着客人的心愿调一杯。"), systemImage: "checkmark.seal.fill")
                .foregroundStyle(BarInk.forest)
            Label(CoastOrder.tr("按住一瓶原料，在金色刻度松手。"), systemImage: "hand.point.up.left.fill")
                .foregroundStyle(BarInk.brown)
            Label(CoastOrder.tr("不看提示，凭记忆完成一杯。"), systemImage: "star.fill")
                .foregroundStyle(BarInk.red)
        }
        .font(InkFont.body(14.5))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pending: some View {
        Image(systemName: "pencil")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(BarInk.ivory)
            .frame(width: 23, height: 23)
            .background(BarInk.forest, in: Circle())
            .overlay(Circle().stroke(BarInk.ivory, lineWidth: 1.5))
            .accessibilityLabel(CoastOrder.tr("继续调"))
    }

    private var letterList: some View {
        Group {
            HStack {
                Text(CoastOrder.tr("自己选料，满足三个心愿")).font(InkFont.body(16))
                Spacer()
                Text(CoastVolume.isolated("\(game.fulfilled.count) / \(CoastLetter.all.count)")).font(InkFont.english(21))
            }.foregroundStyle(BarInk.brown)
            ForEach(CoastLetter.all) { letter in
                HStack(spacing: 8) {
                    let cup = game.reply(to: letter)
                    Button {
                        game.read(letter)
                        dismiss()
                    } label: {
                        HStack(spacing: 11) {
                            CoastArt("guest\(letter.guest)").scaledToFit().frame(width: 63, height: 63)
                                .overlay(alignment: .bottomTrailing) { if game.inProgress(letter) { pending } }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(CoastOrder.tr(letter.wish)).font(InkFont.item(16)).multilineTextAlignment(.leading)
                                Text(letter.needs.map(\.name).joined(separator: " · ")).font(InkFont.caption(13))
                                    .foregroundStyle(BarInk.brown)
                            }
                            Spacer(minLength: 0)
                            if cup == nil {
                                Image(systemName: game.fulfilled.contains(letter.id) ? "checkmark.seal.fill" : "envelope")
                                    .foregroundStyle(BarInk.forest)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.letter." + letter.id)
                    if let cup {
                        NavigationLink {
                            CoastPostcard(letter: letter, cup: cup, catalog: game.catalog)
                                .navigationTitle(CoastOrder.tr("客人的回信"))
                        } label: {
                            CoastArt("reply\(letter.guest)").scaledToFit().frame(width: 59, height: 40)
                                .padding(3).background(.white)
                                .shadow(color: BarInk.brown.opacity(0.23), radius: 3, y: 1)
                                .rotationEffect(.degrees(-5))
                        }
                        .accessibilityLabel(CoastOrder.tr("打开回信") + " · " + CoastOrder.tr(CoastOrder.guests[letter.guest]))
                        .accessibilityIdentifier("bar.reply." + letter.id)
                    }
                }
                Divider()
            }
        }
    }

    private var book: some View {
        VStack(spacing: 10) {
            HStack(spacing: 3) {
                ForEach(CoastOrder.guests.indices, id: \.self) { index in
                    let wins = CoastOrder.all.filter { $0.guest == index && game.collection.stamp(for: $0).contains(.served) }
                    Button {
                        withAnimation(game.reduced ? nil : .spring(duration: 0.35)) {
                            selected = selected?.guest == index ? nil : wins.last
                        }
                    } label: {
                        VStack(spacing: 5) {
                            CoastArt("seal\(index)").scaledToFit()
                            .saturation(wins.isEmpty ? 0 : 1)
                            .opacity(wins.isEmpty ? 0.18 : 1)
                            .shadow(color: BarInk.brown.opacity(0.17), radius: 2, y: 2)
                            .overlay(alignment: .bottomTrailing) {
                                if wins.count >= 2 {
                                    Image(systemName: "star.fill").font(.caption2)
                                        .foregroundStyle(BarInk.gilt)
                                        .padding(3).background(BarInk.forest, in: Circle())
                                }
                            }
                            HStack(spacing: 4) {
                                ForEach(0..<2, id: \.self) { i in
                                    Circle().fill(i < wins.count ? BarInk.forest : BarInk.brass.opacity(0.27))
                                        .frame(width: 5, height: 5)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(wins.isEmpty)
                    .accessibilityLabel(CoastOrder.tr(CoastOrder.guests[index]))
                    .accessibilityValue("\(wins.count)/2")
                    .accessibilityIdentifier("bar.seal.\(index)")
                }
            }
            if let selected {
                CoastKeepsake(game: game, order: selected) { chosen, blind in
                    game.choose(chosen, blind: blind)
                    dismiss()
                }
                .id(selected.id)
            }
        }
    }

    private func row(_ order: CoastOrder) -> some View {
        let stamp = game.collection.stamp(for: order)
        return Button {
            game.choose(order, blind: memory, restart: false)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                CoastArt("guest\(order.guest)").scaledToFit().frame(width: 66, height: 70)
                    .overlay(alignment: .bottomTrailing) { if game.inProgress(order, blind: memory) { pending } }
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(CoastOrder.tr(order.name)).font(InkFont.headline(19))
                        Spacer(minLength: 0)
                        CoastStamps(stamp: stamp)
                    }
                    Text(CoastOrder.tr(order.wish)).font(InkFont.body(14))
                        .foregroundStyle(BarInk.brown).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bar.order." + order.id)
    }
}

private struct CoastGlasses: View {
    let game: CoastSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 12) {
                ForEach(CoastCup.glasses, id: \.self) { glass in
                    let selected = game.cup.glass == glass
                    let suggested = game.targetGlass == glass && !selected
                    let ice = game.iceWhenTransferring(to: glass)
                    let capacity = CoastCup.capacity(glass, ice)
                    let enough = capacity >= game.cup.volume && game.cup.fitsSolids(in: glass)
                    Button {
                        game.receive(.glass(glass))
                        dismiss()
                    } label: {
                        VStack(spacing: 2) {
                            CoastGlassPrint(glass: glass)
                                .frame(width: 92, height: 79)
                            Text(glass.name).font(InkFont.headline(15)).lineLimit(1).minimumScaleFactor(0.69)
                            Text(CoastVolume.label(capacity)).font(InkFont.english(16))
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(selected ? BarInk.gilt.opacity(0.31) : BarInk.ivory.opacity(0.45),
                                    in: RoundedRectangle(cornerRadius: 15))
                        .overlay(RoundedRectangle(cornerRadius: 15)
                            .stroke(BarInk.brass.opacity(selected || suggested ? 1 : 0.22), lineWidth: suggested ? 2 : 1))
                        .overlay(alignment: .topTrailing) {
                            if suggested {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(BarInk.brass).font(.system(size: 17, weight: .medium))
                                    .padding(7).accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!enough)
                    .opacity(enough ? 1 : 0.45)
                    .accessibilityValue(suggested ? CoastOrder.tr("换杯") + " · " + glass.name : "")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("bar.glass." + glass.rawValue)
                }
            }
            if CoastCup.acceptsIce(game.cup.glass) {
                Divider().padding(.top, 5)
                HStack(alignment: .top, spacing: 5) {
                    ForEach([Ice.none, .cubes, .bigCube, .sphere, .crushed], id: \.self) { ice in
                        let selected = game.cup.ice == ice
                        let fits = game.cup.volume <= CoastCup.capacity(game.cup.glass, ice)
                        Button {
                            game.receive(.ice(ice))
                            dismiss()
                        } label: {
                            VStack(spacing: 1) {
                                CoastGlassPrint(glass: .rocks, ice: ice, miniature: true)
                                    .frame(height: 50)
                                Text(ice.name).font(InkFont.item(14))
                                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.72)
                                    .padding(.horizontal, 2)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 9)
                            .background(selected ? BarInk.gilt.opacity(0.31) : .clear, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(BarInk.brass.opacity(selected ? 1 : 0.21)))
                        }
                        .buttonStyle(.plain)
                        .disabled(!fits)
                        .opacity(fits ? 1 : 0.4)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("bar.ice." + ice.rawValue)
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .padding(.horizontal, 18)
    }
}

/// One static thumbnail per glass keeps the picker off the live render path.
struct CoastGlassPrint: View {
    let glass: Glassware
    var ice: Ice = .none
    var miniature = false
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .scaleEffect(miniature ? 1.74 : 1.53).offset(y: miniature ? -9 : -14)
            } else {
                DrinkIllustration(DrinkSpec(glass: glass, look: DrinkLook(colors: ["#FFFFFF"], fill: 0.01), ice: ice, garnish: [], seed: 1))
            }
        }
        .task(id: glass) { image = await AtelierGlass.swatch(glass, ice: ice) }
        .accessibilityHidden(true)
    }
}

private struct CoastFinder: View {
    let game: CoastSession
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [CoastPalette.Item] = []

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 89), spacing: 8)], spacing: 11) {
                ForEach(results) { item in
                    Button {
                        game.tap(item)
                        dismiss()
                    } label: {
                        VStack(spacing: 4) {
                            CoastIngredientArt(item: item, catalog: game.catalog).frame(width: 66, height: 81)
                            Text(item.label(game.catalog)).font(InkFont.item(15))
                                .lineLimit(2).minimumScaleFactor(0.72)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 123)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.pick." + item.id)
                }
            }
            .padding(14)
        }
        .searchable(text: $query, prompt: L10n.tr("搜索"))
        .overlay { if results.isEmpty && !query.isEmpty { ContentUnavailableView.search(text: query) } }
        .onChange(of: query, initial: true) { _, text in
            let key = L10n.searchKey(text)
            results = key.isEmpty ? game.palette.all : game.palette.all.filter { game.palette.words[$0]?.contains(key) == true }
        }
    }
}
