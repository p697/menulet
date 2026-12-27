import Catalog
import Engine
import Ink
import SwiftUI

struct CoastResult: View {
    let game: CoastSession
    @Environment(Router.self) private var router
    @Environment(AppModel.self) private var model

    /// A personal trial has a page of its own. The classic passport only
    /// knows the fixed edition, so returning there would show a different drink.
    private var creationPage: Int? {
        guard game.isTrial || (game.isFree && game.admirer == nil),
              let id = game.draft.savedID ?? game.draft.template else { return nil }
        return model.creationPage(id)
    }

    /// The visitors' book is only offered when it has a page for this glass.
    private var hasPage: Bool {
        !game.isFree || creationPage != nil || game.postcard != nil || game.admirer != nil || game.variation != nil
    }

    /// Freestyle ends in three plain words under the one button. A guest, a letter or a lesson names what comes next.
    private var plain: Bool { game.isFree && !game.finishedSet && game.nextPractice == nil }

    var body: some View {
        VStack(spacing: 4) {
            if let completed = game.completed, game.canLeaveAsPoured {
                HStack(spacing: 0) {
                    Text(verbatim: "+ " + completed.added.joined(separator: " · "))
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                    Button(action: game.leaveAsPoured) {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 14)).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .accessibilityLabel(CoastOrder.tr("撤销"))
                    .accessibilityIdentifier("bar.leaveAsPoured")
                }
                .font(InkFont.item(15)).foregroundStyle(BarInk.brown)
                .padding(.leading, 30)
                .accessibilityElement(children: .contain)
            }
            if hasPage { album }
            if game.usesPaper && game.draft.savedID != nil {
                Label(L10n.tr("已保存") + " · " + game.title, systemImage: "checkmark")
                    .lineLimit(1).font(InkFont.item(15))
                    .accessibilityIdentifier("bar.saved")
            }
            Button {
                if let id = game.linkedRecipe { router.visitRecipeFromBar(id) }
                else { game.present(.save) }
            } label: {
                Text(game.linkedRecipe == nil ? L10n.tr("收进色谱") : CoastOrder.tr("看配方"))
            }
            .buttonStyle(CoastButton())
            .frame(maxWidth: 260)
            .accessibilityIdentifier("bar.save")
            if !plain { next }
            HStack(spacing: 0) {
                word(CoastOrder.tr("继续调"), id: "bar.resume", action: game.resume)
                word(L10n.tr("分享"), id: "bar.share") { game.present(.share) }
                if plain { word(CoastOrder.tr("再来一杯"), id: "bar.continue", action: game.goOn) }
            }
        }
        .frame(maxWidth: 490)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .padding(.horizontal, 14)
        .background {
            if !game.usesPaper {
                LinearGradient(colors: [.clear, BarInk.chalk.opacity(0.92)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
        }
    }

    private func word(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(InkFont.item(16)).foregroundStyle(BarInk.forest)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var album: some View {
        Button {
            if creationPage != nil { game.present(.creations) }
            else if game.variation != nil { game.makeVariation() }
            else if game.admirer != nil { game.offerTaste() }
            else if game.postcard != nil { game.present(.reply) }
            else { game.present(game.isTrial ? .passport : .guests) }
        } label: {
            HStack(spacing: 6) {
                if creationPage != nil {
                    Image(systemName: "book.pages")
                    Text(CoastOrder.tr("我的创作"))
                } else if game.isTrial {
                    Image(systemName: game.completedPractice ? "checkmark.seal.fill" : "book.closed")
                    Text(CoastOrder.tr("试调册") + "  " + CoastVolume.isolated("\(game.book.marks.count)/\(CoastPassport.size)"))
                } else if let order = game.order, game.ready {
                    Text(CoastOrder.tr(game.award.contains(.served) ? "新杯垫" : "杯垫册"))
                    CoastStamps(stamp: game.collection.stamp(for: order), large: true)
                } else if let letter = game.postcard {
                    CoastArt("reply" + String(letter.guest)).scaledToFit()
                        .frame(width: 41, height: 28)
                        .padding(2).background(BarInk.chalk)
                        .shadow(color: BarInk.brown.opacity(0.15), radius: 1, y: 2)
                        .rotationEffect(.degrees(-7))
                    Text(CoastOrder.tr("打开回信"))
                } else if let admirer = game.admirer {
                    CoastArt("guest" + String(admirer.guest)).scaledToFit().frame(width: 34, height: 34)
                    Text(CoastOrder.tr(CoastOrder.guests[admirer.guest]) + " · " + CoastOrder.tr("请客"))
                } else if let guest = game.variation {
                    CoastArt("guest" + String(guest.guest)).scaledToFit()
                        .frame(width: 30, height: 30).accessibilityHidden(true)
                    Text(CoastOrder.tr(CoastOrder.guests[guest.guest]) + " · " + CoastOrder.tr("照这杯调"))
                        .lineLimit(1).minimumScaleFactor(0.77)
                } else if game.letter != nil {
                    Text(CoastOrder.tr("酒馆来信") + "  \(game.fulfilled.count)/\(CoastLetter.all.count)")
                } else {
                    Text(CoastOrder.tr("杯垫册") + "  \(game.collection.servedCount)/\(CoastOrder.all.count)")
                }
                Image(systemName: "chevron.forward").font(.caption2)
            }
            .font(InkFont.item(15))
            .foregroundStyle(BarInk.red)
            .frame(minHeight: 36)
        }
        .accessibilityIdentifier("bar.album")
        .symbolEffect(.bounce, value: game.newMark && !game.reduced)
    }

    private var next: some View {
        Button {
            if game.finishedSet { game.present(.guests) }
            else if let order = game.order, !game.ready { game.choose(order, blind: game.draft.blind) }
            else if let letter = game.letter, !game.ready { game.read(letter, restart: true) }
            else { game.goOn() }
        } label: {
            HStack(spacing: 5) {
                if game.finishedSet {
                    Label(CoastOrder.tr("已完成"), systemImage: "rosette")
                } else if let next = game.nextPractice {
                    Text(CoastOrder.tr("下一杯") + " · " + next.name)
                        .lineLimit(1).minimumScaleFactor(0.65)
                } else if let order = game.order, game.ready, let next = game.collection.after(order) {
                    CoastArt("guest\(next.guest)").scaledToFit().frame(width: 34, height: 34)
                    Text(CoastOrder.tr("下一位") + " · " + CoastOrder.tr(CoastOrder.guests[next.guest]))
                } else if game.letter != nil {
                    Text(CoastOrder.tr(game.ready ? "下一封" : "再试一次"))
                } else {
                    Text(CoastOrder.tr(game.visiting ? "再试一次" : game.isTrial ? "随心调" : "再来一杯"))
                }
                Image(systemName: "arrow.forward")
            }
            .font(InkFont.headline(17))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("bar.continue")
    }
}

struct CoastSave: View {
    let game: CoastSession
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var paywall = false
    @State private var failed = false
    @State private var id = "personal_" + UUID().uuidString.lowercased()

    private var name: Binding<String> {
        Binding(get: { game.enteredTitle }, set: { if !paywall { game.editTitle($0) } })
    }

    private var isClassic: Bool {
        game.isFree && game.discovery?.sameRatio == true && game.draft.name.isEmpty
    }

    private var suggestedTitle: String {
        let variant = game.isTrial || isClassic ? " · " + L10n.tr("我的版本") : ""
        return String((game.title + variant).prefix(60))
    }

    private var resolvedTitle: String {
        let entered = game.enteredTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return entered.isEmpty ? suggestedTitle : entered
    }

    @ViewBuilder private func portrait(height: CGFloat) -> some View {
        let cup = game.cup
        if let plate = game.finishedPlate {
            FolioPlate(plate).frame(height: height * 1.12).frame(maxWidth: .infinity).accessibilityHidden(true)
        } else {
            AtelierGlass(frame: CoastMotion.still(cup, catalog: game.catalog, bloom: 2.65))
                .aspectRatio(0.75, contentMode: .fit)
                .frame(height: height)
                .scaleEffect(cup.crown == nil ? 1.32 : 1.07)
                .offset(y: height * (cup.crown == nil ? -0.14 : -0.03))
                .frame(maxWidth: .infinity)
                .clipped()
                .accessibilityHidden(true)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                portrait(height: 143)
                Text(CoastOrder.tr("这一杯叫什么？"))
                    .font(InkFont.body(16)).foregroundStyle(BarInk.brown)
                    .accessibilityHidden(true)
                HStack(spacing: 0) {
                    Color.clear.frame(width: 44, height: 1)
                    TextField(CoastOrder.tr("这一杯叫什么？"), text: name,
                              prompt: Text(verbatim: suggestedTitle).foregroundStyle(BarInk.forest.opacity(0.78)))
                        .focused($editing)
                        .multilineTextAlignment(.center)
                        .font(InkFont.title(26)).submitLabel(.done)
                        .frame(minHeight: 46)
                        .onSubmit(save)
                        .accessibilityIdentifier("bar.name")
                    Button { editing = true } label: {
                        Image(systemName: "pencil.line").foregroundStyle(BarInk.red)
                            .frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .accessibilityLabel(L10n.tr("编辑"))
                    .accessibilityIdentifier("bar.rename")
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(editing ? BarInk.red : BarInk.brass).frame(height: editing ? 1.4 : 0.65)
                }
                Text(game.cup.measures.compactMap { game.catalog[$0.id]?.name }.joined(separator: " · "))
                    .font(InkFont.body(15)).foregroundStyle(BarInk.brown)
                    .multilineTextAlignment(.center)
                if failed { Text(CoastOrder.tr("保存失败，请重试。")).foregroundStyle(BarInk.red) }
                Button(isClassic ? L10n.tr("存为我的版本") : L10n.tr("收进色谱"), action: save)
                    .buttonStyle(CoastButton())
                    .accessibilityIdentifier("bar.confirmSave")
            }
            .padding(.horizontal, 25)
            .padding(.bottom, 18)
        }
        .scrollDismissesKeyboard(.interactively)
        .onDisappear {
            if game.isTrial, game.linkedRecipe == nil { game.keepTitle(game.enteredTitle) }
        }
        .sheet(isPresented: $paywall, onDismiss: { if plus.hasPlus { save() } }) {
            PlusPaywallSheet(reason: .recipes, creation: .init(resolvedTitle) { portrait(height: 178) })
        }
    }

    private func save() {
        guard !paywall, game.linkedRecipe == nil else { return }
        let typed = game.enteredTitle
        guard let recipe = game.personalRecipe(id: id, name: resolvedTitle, in: model.catalog) else { failed = true; return }
        do {
            try model.savePersonalRecipe(recipe, prefer: !game.isTrial, hasPlus: plus.hasPlus)
            game.didSave(recipe)
            dismiss()
        } catch is AppModel.PersonalRecipeLimit {
            game.keepTitle(typed)
            paywall = true
            editing = false
        } catch {
            game.keepTitle(typed)
            failed = true
        }
    }
}

struct CoastShare: View {
    let game: CoastSession
    @State private var card: UIImage?
    @State private var sharing = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 18) {
            if let card {
                Image(uiImage: card).resizable().scaledToFit()
                    .shadow(color: BarInk.brown.opacity(0.16), radius: 11, y: 6)
                Button { sharing = true } label: {
                    Label(CoastOrder.tr("分享酒卡"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(CoastButton())
                .accessibilityIdentifier("bar.export")
                .sheet(isPresented: $sharing) {
                    ActivitySheet(items: [card]) { sharing = false }
                }
            } else if failed {
                Text(CoastOrder.tr("保存失败，请重试。"))
            } else {
                ProgressView()
            }
        }
        .padding(22)
        .task {
            guard card == nil else { return }
            let plate = game.finishedPlate
            let frame = CoastMotion.still(game.cup, catalog: game.catalog, bloom: 2.65)
            let print = plate == nil ? await AtelierGlass.snapshot(frame) : nil
            guard !Task.isCancelled else { return }
            card = CoastCard(cup: game.cup, catalog: game.catalog, title: game.title,
                             guest: game.ready ? game.guestIndex : nil, plate: plate, print: print).postcardImage()
            failed = card == nil
        }
    }
}

extension View {
    @MainActor func postcardImage() -> UIImage? {
        let artwork = self
            .environment(\.inkTheme, .day)
            .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
            .dynamicTypeSize(.medium)
        let renderer = ImageRenderer(content: artwork)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

/// Reprint the live scene at a fixed size. All measures are real, not inferred from
/// a cocktail title, so a card can be used to repeat an experiment at home.
struct CoastCard: View {
    let cup: CoastCup
    let catalog: Catalog
    let title: String
    let guest: Int?
    /// The original painting, when the glass is exactly the recipe it was painted from.
    var plate: String? = nil
    let print: UIImage?

    var body: some View {
        let rows = cup.measures
        let count = cup.ingredientCount
        let height = 550.0 + Double(max(0, count - 3)) * 23 + (cup.layer == nil ? 0 : 42)
        let proof = CoastPigment(cup, catalog: catalog).strength
        VStack(spacing: 0) {
            HStack {
                Text("Menulet").font(InkFont.numeral(30))
                Spacer()
                Text(CoastOrder.tr("海岸酒馆")).font(InkFont.item(14))
            }
            .padding(.horizontal, 20)
            .frame(height: 46).padding(.top, 6)
            .overlay(alignment: .bottom) { rule }
            Text(title).font(InkFont.display(31)).lineLimit(1).minimumScaleFactor(0.48)
                .padding(.top, 15)
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let plate {
                        FolioPlate(plate).padding(.vertical, 4)
                    } else if let print {
                        Image(uiImage: print).resizable().scaledToFit()
                            .scaleEffect(cup.crown == nil ? 1.30 : 1.06)
                            .offset(y: cup.crown == nil ? -35 : -8)
                    } else if let recipe = cup.recipe(id: "personal_preview", name: title, catalog: catalog) {
                        DrinkIllustration(recipe)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                if let guest {
                    CoastArt("seal\(guest)").scaledToFit().frame(width: 59, height: 59)
                        .rotationEffect(.degrees(12)).padding(10)
                }
            }
            .frame(height: 244)
            HStack(spacing: 7) {
                Text(cup.glass.name)
                Text("·")
                Text(cup.ice.name)
                if let method = cup.technique { Text("·"); Text(method.name) }
                Text("·")
                Text(verbatim: proof.isKnown ? CoastVolume.isolated(proof.reading) : proof.reading)
            }
            .font(InkFont.item(14)).foregroundStyle(BarInk.red).lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.vertical, 7)
            rule
            Spacer(minLength: 6)
            if let mint = cup.mint {
                line(CoastOrder.tr("薄荷叶"), value: Serving.text(for: Amount(Double(mint.leaves), .leaf)), pressed: mint.pressed)
            }
            if let sugar = cup.sugar, let item = CoastPalette.Item.solid(sugar.key) {
                line(item.label(catalog), value: Serving.text(for: sugar.amount), pressed: sugar.pressed)
            }
            ForEach(rows) { row in
                line(catalog[row.id]?.name ?? "", value: CoastVolume.label(row.ml, id: row.id))
            }
            if !cup.garnishes.isEmpty {
                Text(cup.garnishes.map(\.name).joined(separator: " · "))
                    .font(InkFont.body(14)).foregroundStyle(BarInk.brown)
                    .lineLimit(1).padding(.top, 8)
            }
            if let note = cup.layerNote {
                Text(note).font(InkFont.body(14)).multilineTextAlignment(.center)
                    .foregroundStyle(BarInk.brown).lineLimit(2).minimumScaleFactor(0.79)
                    .padding(.top, 7)
            }
            Spacer(minLength: 7)
            rule
            Text("M E N U L E T    ✦    H O M E   B A R")
                .font(.system(size: 9, weight: .medium, design: .serif)).padding(.vertical, 10)
        }
        .padding(.horizontal, 18)
        .frame(width: 360, height: height)
        .foregroundStyle(BarInk.dark)
        .background { PaperBackground() }
        .overlay { Rectangle().inset(by: 6).stroke(BarInk.brass.opacity(0.7), lineWidth: 0.8) }
    }

    private func line(_ name: String, value: String, pressed: Bool = false) -> some View {
        HStack {
            Text(name + (pressed ? " · " + L10n.tr("捣压") : ""))
            Spacer()
            Text(value)
        }
        .font(InkFont.item(16)).frame(height: 23).lineLimit(1).minimumScaleFactor(0.55)
    }

    private var rule: some View {
        Rectangle().fill(BarInk.brass.opacity(0.68)).frame(height: 0.65)
    }
}
