import Catalog
import Engine
import Ink
import SwiftUI

extension CoastSession {
    /// Matching quantities can reveal an original painting before the
    /// user's own ice, technique and garnish have all been added.
    var previewsOriginal: Bool {
        guard referencePlate != nil, let discovery else { return false }
        return cup.ice != discovery.recipe.ice || Set(cup.garnishes) != Set(discovery.recipe.garnish)
    }

    /// The original is a *reference* while discovering a classic. The live
    /// sketch, saved recipe and export always describe the user's actual cup.
    /// Never replace a custom decoration, a hand placement or a different glass.
    var referencePlate: String? {
        guard usesPaper, !writing, !served, movie == nil, reach.item == nil else { return nil }
        if let linkedRecipe, isTrial, let recipe = catalog.recipe(linkedRecipe) {
            return FolioPlate.original(for: recipe)
        }
        guard isFree, let discovery, discovery.sameRatio, draft.savedID == nil,
              discovery.recipe.glass == cup.glass, cup.garnishSides?.isEmpty != false,
              cup.garnishes.allSatisfy(discovery.recipe.garnish.contains),
              !cup.hasIce || cup.ice == discovery.recipe.ice else { return nil }
        return FolioPlate.original(for: discovery.recipe)
    }
}

extension CoastSession {
    /// A finished glass that is the original recipe, down to its ice and garnish, is shown as the original painting.
    /// Anything the maker changed keeps the portrait of their own glass.
    var finishedPlate: String? {
        guard usesPaper, !writing, served else { return nil }
        if isTrial { return linkedRecipe.flatMap(catalog.recipe).flatMap(FolioPlate.original) }
        guard isFree, let recipe = discovery?.recipe, isAsWritten(cup) else { return nil }
        return FolioPlate.original(for: recipe)
    }

    /// Same amounts, glass, ice and garnish as the bundled recipe, with nothing placed by hand.
    func isAsWritten(_ cup: CoastCup) -> Bool {
        guard let discovery, discovery.sameRatio else { return false }
        let recipe = discovery.recipe
        return recipe.glass == cup.glass && cup.ice == recipe.ice && Set(cup.garnishes) == Set(recipe.garnish)
            && cup.garnishSides?.isEmpty != false
    }

    /// Ice and garnish the original still waits for, in the order they go in.
    var wanting: [String] {
        guard let recipe = discovery?.recipe else { return [] }
        return (cup.ice == recipe.ice ? [] : [recipe.ice.name]) + recipe.garnish.filter { !cup.garnishes.contains($0) }.map(\.name)
    }

    /// The page already shows the original, so serving puts its last ice and garnish in the glass as well.
    /// All of it goes in or none does; nothing poured is ever changed.
    func finishedAsWritten() -> CoastCup? {
        guard previewsOriginal, let recipe = discovery?.recipe else { return nil }
        var next = cup
        if next.ice != recipe.ice { try? next.apply(.ice(recipe.ice), in: catalog) }
        for garnish in recipe.garnish where !next.garnishes.contains(garnish) { try? next.apply(.garnish(garnish), in: catalog) }
        return next != cup && next.volume == cup.volume && isAsWritten(next) ? next : nil
    }
}

/// Amounts live on the paper next to the glass. The full list with every
/// measure, ice, solids and decoration is always a tap away.
struct CoastMargin: View {
    let game: CoastSession
    let size: CGSize
    let rim: CGRect
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let w = min(94, max(52, size.width * 0.205))
        let cut = game.practice == nil ? CGFloat(0) : 92
        let room = max(0, size.height - cut)
        let height = max(0, room - 92)
        let count = max(1, min(4, Int(height / 43)))
        let tip = min(size.height * 0.39, rim.minY - 32)
        ZStack {
            if game.isFree, game.cup.ingredientCount == 0, game.movie == nil, game.notice == nil, tip > 12 {
                Text(L10n.tr("按住一格，倒一点"))
                    .font(InkFont.body(size.width > 360 ? 19 : 17))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(2).minimumScaleFactor(0.78)
                    .multilineTextAlignment(.center)
                    .frame(width: size.width * 0.65)
                    .position(x: size.width / 2, y: max(26, tip))
                    .allowsHitTesting(false)
            }
            if game.isFree, room > 210, game.cup.volume > 0, game.notice == nil {
                signature
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, size.width > 380 ? 24 : 15).padding(.top, 13)
            }
            if game.previewsOriginal, !game.wanting.isEmpty {
                Button { game.present(.formula) } label: {
                    HStack(spacing: 3) {
                        Text(L10n.tr("还差{0}", game.wanting.joined(separator: " · "))).font(InkFont.item(15))
                            .multilineTextAlignment(.trailing).lineLimit(3).minimumScaleFactor(0.8)
                        Image(systemName: "chevron.forward").font(.caption2)
                    }
                    .foregroundStyle(theme.inkSoft)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("bar.preview")
                .frame(maxWidth: size.width * 0.52, alignment: .trailing)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 16).padding(.top, 4)
            }
            // During a hand pour the journal stays empty until release. The
            // live measure must be visible for that very first drop as well.
            if game.isFree, game.cup.ingredientCount == 0, !game.cup.hasIce,
               game.movie?.phase != .holding {
                browseGlasses
            } else {
                HStack(alignment: .bottom, spacing: 0) {
                    VStack(spacing: 4) {
                        if room > 120 && (game.cup.volume > 0 || game.prefersMuddler || game.practice != nil) { mix }
                        glass
                    }
                    .frame(width: w)
                    Spacer(minLength: 0)
                    meter(count: count)
                        .frame(width: w)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.horizontal, 4)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// The empty bowl can be slid away to either side. Once it holds
    /// something we leave that gesture to stirring and make transfers explicit.
    private var browseGlasses: some View {
        let list = CoastCup.glasses
        let position = list.firstIndex(of: game.cup.glass) ?? 0
        let previous = list[(position + list.count - 1) % list.count]
        let next = list[(position + 1) % list.count]
        return ZStack(alignment: .bottom) {
            Button { game.present(.glass) } label: {
                Color.clear.contentShape(Rectangle())
            }
            .accessibilityLabel(CoastOrder.tr("换杯"))
            .accessibilityValue(game.cup.glass.name)
            .accessibilityIdentifier("bar.glass")
            .highPriorityGesture(DragGesture(minimumDistance: 18).onEnded { drag in
                let x = drag.translation.width
                guard abs(x) > 38, abs(x) > abs(drag.translation.height) * 1.3 else { return }
                game.receive(.glass((x < 0) != L10n.isRTL ? next : previous))
            })
            HStack {
                neighbour(previous, trailing: false)
                Spacer(minLength: 0)
                neighbour(next, trailing: true)
            }
            .padding(.bottom, 24)
        }
        .frame(height: max(44, min(size.height, size.height - rim.minY + 16)))
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func neighbour(_ choice: Glassware, trailing: Bool) -> some View {
        let right = trailing != L10n.isRTL
        return Button { game.receive(.glass(choice)) } label: {
            CoastGlassPrint(glass: choice)
                .frame(width: 76, height: 104)
                // The page can end in the middle of the paper, beside a crease or a camera, so the pencil fades out before it.
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.37), .init(color: .clear, location: 0.525)],
                                   startPoint: right ? .leading : .trailing, endPoint: right ? .trailing : .leading)
                        .padding(-40)
                }
                .offset(x: right ? 20 : -20, y: -3)
                .frame(width: 48, height: 98)
                .opacity(0.57)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(CoastOrder.tr("换杯") + " " + choice.name)
        .accessibilityIdentifier(trailing ? "bar.glass.next" : "bar.glass.previous")
    }

    private var glass: some View {
        Button { game.present(.glass) } label: {
            CoastGlassPrint(glass: otherGlass, miniature: true)
                .frame(width: 45, height: 62)
                .offset(y: -7)
                .opacity(0.55)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(CoastOrder.tr("换杯"))
        .accessibilityValue(game.cup.glass.name)
        .accessibilityIdentifier("bar.glass")
    }

    private var otherGlass: Glassware { game.cup.glass == .rocks ? .highball : .rocks }

    private var mix: some View {
        let press = game.prefersMuddler
        let shake = game.prefersShaker
        let label = L10n.tr(press ? "捣压" : shake ? "摇和" : "搅拌")
        return Button {
            if press { game.receive(.muddle) } else { game.receive(.mix(shake ? .shake : .stir)) }
        } label: {
            VStack(spacing: 0) {
                FolioPlate(press ? "tool-muddler" : shake ? "tool-shaker" : "obj1")
                    .frame(width: 38, height: 38)
                    .rotationEffect(.degrees(press ? -12 : 14))
                Text(label).font(InkFont.item(13)).lineLimit(1).minimumScaleFactor(0.72)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .mixingOptions(game)
        .disabled(!press && game.cup.volume == 0)
        .accessibilityLabel(label)
        .accessibilityIdentifier("bar.mix")
    }

    private var signature: some View {
        let recipe = game.discovery?.recipe
        let name = game.draft.pendingTitle ?? (game.draft.name.isEmpty ? recipe?.name : game.draft.name)
        let ink = Color(hex: recipe?.look.colors.first ?? CoastPigment(game.cup, catalog: game.catalog).upper)
        let maxLetters = max(1, min(6, Int((size.height - 194) / 26)))
        let bright = game.discovery?.sameRatio == true || game.discovery == nil || game.draft.pendingTitle != nil
        return VStack(alignment: .leading, spacing: 7) {
            LinearGradient(colors: [ink.opacity(0.72), ink], startPoint: .top, endPoint: .bottom)
                .mask { CoastArt("menu-bloom-0") }
                .frame(width: 38, height: 38)
            if let name {
                if L10n.isChinese && name.count <= maxLetters {
                    HStack(alignment: .top, spacing: 2) {
                        Text(verbatim: name.map(String.init).joined(separator: "\n"))
                            .font(InkFont.title(23))
                            .multilineTextAlignment(.center)
                            .lineSpacing(-1)
                            .fixedSize()
                            .padding(.leading, 4)
                        if let recipe, recipe.name == name, game.referencePlate != nil {
                            let length = CGFloat(max(3, name.count)) * 25
                            Text(verbatim: recipe.nameEn)
                                .font(InkFont.english(15)).foregroundStyle(theme.inkSoft)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: length, alignment: .leading)
                                .rotationEffect(.degrees(90))
                                .frame(width: 17, height: length)
                                .padding(.top, 3)
                        }
                    }
                } else {
                    Text(verbatim: name)
                        .font(InkFont.title(21))
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .frame(maxWidth: size.width * 0.54, alignment: .leading)
                }
            }
        }
        .opacity(bright ? 1 : 0.58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name ?? game.title)
        .accessibilityIdentifier(game.referencePlate.map { "bar.original." + $0 } ?? "bar.signature")
        .allowsHitTesting(false)
    }

    @ViewBuilder private func meter(count: Int) -> some View {
        if let movie = game.movie, case let .pour(id, _) = movie.move {
            TimelineView(.animation(minimumInterval: 1 / 24)) { _ in
                let extra = movie.amount(at: max(0, CoastSession.now - movie.start))
                notes(movie.before, id: id, addition: extra, count: count)
            }
        } else {
            notes(game.cup, id: nil, addition: 0, count: count)
        }
    }

    private func notes(_ cup: CoastCup, id: IngredientID?, addition: Double, count: Int) -> some View {
        var ids = cup.measures.map(\.id)
        if let id {
            ids.removeAll { $0 == id }
            ids.append(id)
        }
        let total = cup.volume + addition
        let info = ids.map { key in
            let name = game.catalog[key]?.name ?? key.rawValue
            let ml = cup.amount(key) + (key == id ? addition : 0)
            return name + " " + CoastVolume.label(ml, id: key, live: id == key)
        }.joined(separator: L10n.clauseSeparator)
        return VStack(alignment: .leading, spacing: 0) {
            if ids.count == 1 {
                Text(CoastVolume.live(total))
                    .font(InkFont.hand(20)).handRoom()
                    .foregroundStyle(id == nil ? theme.ink : theme.accent)
                    .accessibilityIdentifier("bar.total")
            }
            if !ids.isEmpty, size.height > 165 {
                Button { game.present(.formula) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(ids.suffix(count).reversed()), id: \.self) { key in
                            note(key, dose: cup.amount(key) + (key == id ? addition : 0),
                                 live: key == id, showDose: ids.count > 1)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: ids.count == 1 ? .topLeading : .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(CoastOrder.tr("杯中") + " " + info)
                .accessibilityIdentifier("bar.contents")
            }
            if ids.count > 1 {
                Text(CoastVolume.live(total))
                    .font(InkFont.hand(18)).handRoom()
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("bar.total")
                    .padding(.top, 6)
            }
            Button { game.present(.formula) } label: {
                HStack(spacing: 3) {
                    Text(L10n.tr("配方")).font(InkFont.item(14))
                    Image(systemName: "chevron.forward").font(.caption2)
                }
                .foregroundStyle(theme.inkSoft)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("bar.ledger")
        }
        .lineLimit(1).minimumScaleFactor(0.65)
    }

    private func note(_ key: IngredientID, dose: Double, live: Bool, showDose: Bool) -> some View {
        let ingredient = game.catalog[key]
        return VStack(alignment: .leading, spacing: 0) {
            if showDose {
                Text(CoastVolume.label(dose, id: key, live: live))
                    .font(InkFont.hand(18)).handRoom()
                    .foregroundStyle(live ? theme.accent : theme.ink)
                    .accessibilityIdentifier(live ? "bar.pouring" : "bar.amount." + key.rawValue)
            }
            HStack(spacing: 3) {
                Circle().fill(Color(hex: ingredient?.color ?? "#E2DBC6"))
                    .overlay { Circle().strokeBorder(theme.inkSoft.opacity(0.4), lineWidth: 0.6) }
                    .frame(width: 7, height: 7)
                Text(verbatim: ingredient?.name ?? key.rawValue)
                    .font(InkFont.item(13))
            }
        }
        .frame(height: showDose ? 41 : 19)
    }
}

/// The wash travels out from the drink. No repeating clock after the paper dries.
struct CoastBloom: View {
    let plate: String
    let reduced: Bool
    @State private var spread: CGFloat = 0

    var body: some View {
        FolioPlate(plate)
            .mask {
                GeometryReader { area in
                    RadialGradient(colors: [.white, .white.opacity(0.94), .clear],
                                   center: .init(x: 0.5, y: 0.62),
                                   startRadius: area.size.width * spread * 0.78,
                                   endRadius: area.size.width * (spread * 0.78 + 0.16))
                }
            }
            .onAppear {
                withAnimation(reduced ? nil : .easeOut(duration: 0.84)) { spread = 1 }
            }
    }
}
