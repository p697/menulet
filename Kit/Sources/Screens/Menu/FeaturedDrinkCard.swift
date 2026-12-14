import Catalog
import Engine
import Ink
import SwiftUI

/// A full page, with the illustration itself opening the recipe. One drink is mounted at
/// a time, including for a very full cabinet. The film is scored only when requested.
struct FeaturedDrinkCard: View {
    let drink: DrinkSummary
    let label: String
    let date: String
    let catalog: Catalog
    let pantry: Pantry
    let actions: MenuScreen.Actions
    let isFavorite: Bool
    let openAlbum: (() -> Void)?
    let swap: ((Int) -> Void)?

    private struct Film: Identifiable {
        let id: String
        let plan: MixingPlan
    }

    @State private var sourceID = "featured-drink-" + UUID().uuidString
    @State private var film: Film?
    @State private var favoriteTouches = 0
    @State private var followAfterFilm: Recipe?
    @Environment(\.openHomeBar) private var openBar
    @Environment(\.practicedCocktails) private var practiced
    @Environment(\.inkZoom) private var zoom
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction
    @Environment(\.isStaticRender) private var isStatic

    private var recipe: Recipe { drink.recipe }
    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            dateline.frame(maxWidth: 480)
            ZStack {
                Button(action: openRecipe) {
                    VStack(spacing: 0) {
                        title
                        portrait
                            .frame(maxWidth: 344)
                            .overlay(alignment: .bottomTrailing) {
                                if !large, let ratio = Self.ratio(for: recipe) {
                                    RatioNote(ratio: ratio)
                                        .padding(.bottom, 34)
                                        .padding(.trailing, 3)
                                }
                            }
                        if !recipe.tagline.isEmpty {
                            Text(verbatim: recipe.tagline)
                                .font(InkFont.body(15))
                                .foregroundStyle(theme.inkSoft)
                                .lineSpacing(3)
                                .lineLimit(large ? nil : 3)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 430)
                                .padding(.top, 4)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .contentShape(.rect)
                    .id(drink.id)
                    .transition(.opacity)
                }
                .buttonStyle(FolioActivation())
                .inkZoomSource(sourceID)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenTitle)
                .accessibilityHint(L10n.tr("看配方"))
                .accessibilityIdentifier("home.recipe")
                .accessibilityAction(.default, openRecipe)
                .accessibilityActions {
                    if let swap { Button(L10n.tr("换一杯")) { swap(1) } }
                }
                .simultaneousGesture(changePage)
            }
            controls
                .frame(maxWidth: 430)
                .padding(.top, 15)
        }
        .foregroundStyle(theme.ink)
        .frame(maxWidth: .infinity)
        .sheet(item: $film, onDismiss: {
            if let pending = followAfterFilm {
                followAfterFilm = nil
                (actions.follow ?? actions.open)(pending)
            }
        }) { current in
            NavigationStack {
                MixingPreviewScreen(plan: current.plan, close: { film = nil }, follow: {
                    followAfterFilm = recipe
                    film = nil
                })
            }
        }
    }

    @ViewBuilder private var portrait: some View {
        let drawing = FolioDrink(recipe: recipe)
            .scaleEffect(FolioDrink.hasPlate(for: recipe, theme: theme) ? 1.065 : 1)
        if isStatic || large {
            drawing.frame(height: large ? 130 : 246)
        } else {
            // A bottom tab bar and a short, resizable iPad window can leave little
            // room. Keep the two actions above the fold on a standard text setting.
            drawing.containerRelativeFrame(.vertical) { height, _ in
                min(336, max(125, min(height - 300, max(246, height / 3))))
            }
        }
    }

    private var changePage: some Gesture {
        DragGesture(minimumDistance: 26, coordinateSpace: .global).onEnded { gesture in
            let delta = gesture.translation
            guard abs(delta.width) > max(38, abs(delta.height) * 1.6) else { return }
            let forward = direction == .rightToLeft ? delta.width > 0 : delta.width < 0
            swap?(forward ? 1 : -1)
        }
    }

    private var dateline: some View {
        HStack(spacing: 0) {
            if let toggle = actions.toggleFavorite {
                Button {
                    toggle(recipe)
                    favoriteTouches += 1
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(isFavorite ? theme.accent : theme.ink)
                        .symbolEffect(.bounce, options: .nonRepeating, value: !reduceMotion && isFavorite)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorite ? L10n.tr("取消收藏") : L10n.tr("收藏"))
                .accessibilityIdentifier("home.favorite")
                .sensoryFeedback(.selection, trigger: favoriteTouches)
            }
            Spacer(minLength: 0)
            if let openAlbum {
                Button(action: openAlbum) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 7) {
                            stamp
                            Text(verbatim: "·").foregroundStyle(theme.inkFaint)
                            albumLink
                        }.fixedSize()
                        albumLink.fixedSize()
                        Image(systemName: "book").font(.system(size: 20))
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                }
                .foregroundStyle(theme.ink)
                .buttonStyle(.plain)
                .accessibilityLabel(CoastOrder.tr("翻画册"))
                .accessibilityValue(label)
                .accessibilityIdentifier("home.album")
                .help(date)
            } else if !large {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 7) {
                        stamp
                        Text(verbatim: "·").foregroundStyle(theme.inkFaint)
                        Text(verbatim: date).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
                    }.fixedSize()
                    stamp
                }
            }
            Spacer(minLength: 0)
            if let swap {
                Button { swap(1) } label: {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            Text(L10n.tr("换一杯")).font(InkFont.item(14))
                            Image(systemName: "arrow.forward").font(.system(size: 14))
                        }.fixedSize()
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17))
                    }
                    .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("换一杯"))
                .accessibilityIdentifier("home.next")
            }
        }
        .frame(minHeight: 44)
    }

    private var albumLink: some View {
        HStack(spacing: 5) {
            Image(systemName: "book").font(.system(size: 15, weight: .light))
            Text(verbatim: CoastOrder.tr("翻画册")).font(InkFont.item(14))
        }
    }

    private var stamp: some View {
        HStack(spacing: 5) {
            Image(systemName: "asterisk").font(.system(size: 10)).accessibilityHidden(true)
            Text(verbatim: label).font(InkFont.item(13))
        }
        .foregroundStyle(theme.accent)
    }

    private var title: some View {
        let echo = !large && !recipe.isPersonal && !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
        let headline = echo ? recipe.nameEn : recipe.name
        return VStack(spacing: 0) {
            Text(verbatim: headline)
                .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: large ? 32 : 56, relativeTo: .title) : InkFont.display(32))
                .lineLimit(large ? nil : 2)
                .minimumScaleFactor(0.65)
                .fixedSize(horizontal: false, vertical: true)
            if !large {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if echo { Text(verbatim: recipe.name).font(InkFont.item(18)) }
                        Text(verbatim: summary).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                        HStack(spacing: 3) {
                            Text(L10n.tr("看配方")).font(InkFont.item(14))
                            Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(theme.accent)
                        .accessibilityHidden(true)
                    }.fixedSize()
                    if needsStrengthNote {
                        VStack(spacing: 2) {
                            if echo { Text(verbatim: recipe.name).font(InkFont.item(18)) }
                            strengthNote
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else if echo {
                        Text(verbatim: recipe.name).font(InkFont.item(18)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else if needsStrengthNote {
                strengthNote
            }
        }
        .frame(maxWidth: 620)
    }

    // The compact title can drop the flavor line. Retain uncertain or trace
    // strength even at accessibility sizes and in longer translations.
    private var needsStrengthNote: Bool { !drink.strength.isKnown || drink.strength.isTrace }

    private var strengthNote: some View {
        Text(verbatim: drink.strength.label).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
    }

    private var spokenTitle: String {
        let title = L10n.tr("{0}：{1}。{2}", label, recipe.name, recipe.tagline)
        return needsStrengthNote ? title + L10n.listSeparator + drink.strength.spokenLabel : title
    }

    private var summary: String {
        (recipe.flavors.prefix(2).map(\.name) + [drink.strength.label]).joined(separator: " · ")
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { controlButtons }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 6) { controlButtons }
        }
    }

    @ViewBuilder private var controlButtons: some View {
        if !recipe.isPersonal, PreparationProgram.bundled[recipe.id] != nil {
            Button(action: play) {
                Label(L10n.tr("看调酒"), systemImage: "play.fill").labelStyle(InkLabelStyle())
            }
            .buttonStyle(InkButtonStyle(openBar.isAvailable ? .secondary : .primary))
            .accessibilityIdentifier("home.watch")
        } else {
            Button(action: openRecipe) {
                Label(L10n.tr("看配方"), systemImage: "book").labelStyle(InkLabelStyle())
            }
            .buttonStyle(.inkSecondary)
        }
        if openBar.isAvailable {
            Button { openBar(recipe) } label: {
                Label(L10n.tr("去试调"), systemImage: practiced.contains(recipe.cocktailID) ? "checkmark.seal" : "wineglass")
                    .labelStyle(InkLabelStyle())
                    .accessibilityValue(practiced.contains(recipe.cocktailID) ? CoastOrder.tr("已试调") : "")
            }
            .buttonStyle(.ink)
            .accessibilityIdentifier("home.mix")
        }
    }

    private func openRecipe() {
        zoom.from(sourceID) { actions.open(recipe) }
    }

    private func play() {
        let lines = Matcher(catalog: catalog).match(recipe, pantry: pantry).lines
        guard let plan = MixingPlan(recipe: recipe, lines: lines, catalog: catalog) else { return openRecipe() }
        film = Film(id: recipe.id, plan: plan)
    }

    /// A small, accurate margin note, only when the whole recipe is a short ratio by volume.
    nonisolated static func ratio(for recipe: Recipe) -> String? {
        guard recipe.items.count <= 12 else { return nil }
        let required = recipe.items.filter { !$0.optional }
        guard (2...3).contains(required.count),
              required.allSatisfy({ $0.amount.unit == .ml && (1...1000).contains($0.amount.value) && $0.amount.value.rounded() == $0.amount.value })
        else { return nil }
        let volumes = required.map { Int($0.amount.value) }
        let divisor = volumes.reduce(0) { a, b in
            var x = a, y = b
            while y != 0 { (x, y) = (y, x % y) }
            return x
        }
        let ratio = volumes.map { $0 / divisor }
        return ratio.allSatisfy { $0 < 10 } ? ratio.map(String.init).joined(separator: ":") : nil
    }
}

private struct RatioNote: View {
    let ratio: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: ratio)
                .tracking(1.5)
                .font(InkFont.hand(23))
                .fixedSize()
            Path { path in
                path.move(to: .init(x: 33, y: 1))
                path.addQuadCurve(to: .init(x: 2, y: 16), control: .init(x: 24, y: 15))
                path.move(to: .init(x: 7, y: 12))
                path.addLine(to: .init(x: 1, y: 16))
                path.addLine(to: .init(x: 8, y: 19))
            }
            .stroke(style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            .frame(width: 38, height: 20)
            .flipsForRightToLeftLayoutDirection(true)
        }
        .rotationEffect(.degrees(-6))
        .foregroundStyle(theme.accent)
        .accessibilityHidden(true)
    }
}

/// The native plain button fires when a horizontal drag ends inside its generous
/// bounds. A tap recognizer cancels on movement, leaving the swipe to turn the page.
struct FolioActivation: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .onTapGesture { configuration.trigger() }
    }
}
