import Catalog
import Engine
import Ink
import SwiftUI

/// A letter stays in the bar even if its author is now trying a different drink.
/// Only the small cup is stored. Both faces are printed on demand for this visit.
struct CoastPostcard: View {
    let letter: CoastLetter
    let cup: CoastCup
    let catalog: Catalog
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var face: UIImage?
    @State private var back: UIImage?
    @State private var flipped = false
    @State private var sharing = false
    @State private var failed = false

    private var prompt: String { CoastOrder.tr(flipped ? "翻到正面" : "翻到背面") }
    private var guest: String { CoastOrder.tr(CoastOrder.guests[letter.guest]) }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > 1.12 * proxy.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 15))
            if let face, let back {
                layout {
                    Button(action: turn) {
                        ZStack {
                            Image(uiImage: face).resizable().scaledToFit()
                                .modifier(CoastTurn(angle: flipped ? 180 : 0))
                            Image(uiImage: back).resizable().scaledToFit()
                                .modifier(CoastTurn(angle: flipped ? 0 : -180))
                        }
                        .shadow(color: BarInk.brown.opacity(0.2), radius: 9, y: 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.postcard")
                    .accessibilityLabel(guest + " · " + prompt)
                    .accessibilityValue(flipped ? spokenRecipe : CoastOrder.tr(letter.note))
                    .frame(maxWidth: 450, maxHeight: .infinity)
                    VStack(spacing: 8) {
                        Button(action: turn) {
                            Label(prompt, systemImage: "arrow.triangle.2.circlepath")
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .font(InkFont.item(16)).foregroundStyle(BarInk.brown)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("bar.turn")
                        Button { sharing = true } label: {
                            Label(CoastOrder.tr(flipped ? "分享酒卡" : "分享明信片"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(CoastButton())
                        .accessibilityIdentifier("bar.export")
                        .sheet(isPresented: $sharing) {
                            ActivitySheet(items: [flipped ? back : face]) { sharing = false }
                        }
                    }
                    .frame(maxWidth: wide ? 220 : 345)
                }
                .padding(.horizontal, 19).padding(.vertical, 13)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if failed {
                Text(CoastOrder.tr("保存失败，请重试。")).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(BarInk.chalk.ignoresSafeArea())
        .task(id: letter.id) {
            guard face == nil else { return }
            let title = letter.needs.map(\.name).joined(separator: " · ")
            let snapshot = await AtelierGlass.snapshot(CoastMotion.still(cup, catalog: catalog, bloom: 2.65))
            guard !Task.isCancelled else { return }
            face = CoastGreeting(letter: letter, cup: cup, catalog: catalog, print: snapshot).postcardImage()
            back = CoastCard(cup: cup, catalog: catalog, title: title,
                             guest: letter.guest, print: snapshot).postcardImage()
            failed = face == nil || back == nil
        }
    }

    private var spokenRecipe: String {
        var parts = [cup.glass.name, cup.ice.name]
        if let mint = cup.mint {
            parts.append(CoastOrder.tr("薄荷叶") + " " + Serving.text(for: .init(Double(mint.leaves), .leaf)))
        }
        if let sugar = cup.sugar, let item = CoastPalette.Item.solid(sugar.key) {
            parts.append(item.label(catalog) + " " + Serving.text(for: sugar.amount))
        }
        for row in cup.measures {
            let amount = CoastCup.dose(row.id, ml: row.ml, in: catalog)
            parts.append((catalog[row.id]?.name ?? "") + " " + Serving.text(for: amount, spoken: true))
        }
        if let technique = cup.technique { parts.append(technique.name) }
        parts += cup.garnishes.map(\.name)
        return parts.joined(separator: L10n.listSeparator)
    }

    private func turn() {
        withAnimation(reduced ? nil : .easeInOut(duration: 0.59)) { flipped.toggle() }
        InkFeedback.added()
    }
}

private struct CoastGreeting: View {
    let letter: CoastLetter
    let cup: CoastCup
    let catalog: Catalog
    let print: UIImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Menulet").font(InkFont.numeral(30))
                Spacer()
                Text(verbatim: "Nº 0\(letter.guest + 1)  /  06").font(InkFont.english(17))
                    .foregroundStyle(BarInk.brown)
            }
            .padding(.horizontal, 9).frame(height: 47)
            CoastArt("reply\(letter.guest)").scaledToFill()
                .frame(width: 330, height: 220).clipped()
                .overlay(Rectangle().strokeBorder(BarInk.brass.opacity(0.43), lineWidth: 0.7))
            HStack(spacing: 8) {
                if let print {
                    Image(uiImage: print).resizable().scaledToFit()
                        .scaleEffect(cup.crown == nil ? 1.42 : 1.14)
                        .offset(y: cup.crown == nil ? -18 : -6)
                        .frame(width: 112, height: 165)
                        .mask {
                            LinearGradient(stops: [
                                .init(color: .clear, location: 0), .init(color: .white, location: 0.14),
                                .init(color: .white, location: 0.86), .init(color: .clear, location: 1)
                            ], startPoint: .leading, endPoint: .trailing)
                        }
                } else if let recipe = cup.recipe(id: "personal_card", name: "Menulet", catalog: catalog) {
                    DrinkIllustration(recipe).frame(width: 112, height: 165)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(CoastOrder.tr(letter.note))
                        .font(InkFont.body(19)).lineSpacing(5)
                        .minimumScaleFactor(0.72).lineLimit(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("— " + CoastOrder.tr(CoastOrder.guests[letter.guest]))
                        .font(InkFont.headline(17)).foregroundStyle(BarInk.red)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.trailing, 12)
            .frame(height: 186)
            Rectangle().fill(BarInk.brass.opacity(0.6)).frame(height: 0.7)
            HStack {
                Text(CoastOrder.tr("海岸酒馆")).font(InkFont.item(16))
                Spacer()
                cancellation
            }
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 15).padding(.vertical, 8)
        .frame(width: 360, height: 550).foregroundStyle(BarInk.dark)
        .background { PaperBackground() }
        .overlay(Rectangle().inset(by: 6).stroke(BarInk.brass.opacity(0.73), lineWidth: 0.8))
    }

    private var cancellation: some View {
        CoastArt("seal\(letter.guest)").scaledToFit().frame(width: 58, height: 58)
            .rotationEffect(.degrees(12))
            .overlay(alignment: .leading) {
                Canvas { ctx, _ in
                    for y in [4.0, 10, 16, 22] {
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: y))
                        for i in 0..<3 {
                            let x = CGFloat(i * 23)
                            p.addCurve(to: CGPoint(x: x + 23, y: y), control1: CGPoint(x: x + 7, y: y - 6),
                                       control2: CGPoint(x: x + 16, y: y + 6))
                        }
                        ctx.stroke(p, with: .color(BarInk.brown.opacity(0.57)), lineWidth: 1)
                    }
                }
                .frame(width: 70, height: 26).offset(x: -56, y: 1)
                .environment(\.layoutDirection, .leftToRight)
            }
            .environment(\.layoutDirection, .leftToRight)
    }
}
