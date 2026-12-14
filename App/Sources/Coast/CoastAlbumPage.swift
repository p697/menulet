import Catalog
import Engine
import Ink
import SwiftUI

/// Only achieved recipes are drawn. The next page is a suggestion, never a lock.
struct CoastAlbumPage: View {
    let game: CoastSession
    @State private var recommendation: Recipe?
    @State private var printed = false

    var body: some View {
        let book = game.book
        ScrollView {
            VStack(spacing: 15) {
                HStack(spacing: 12) {
                    Image(systemName: "laurel.leading")
                    Text(CoastVolume.isolated("\(book.marks.count) / \(CoastPassport.size)"))
                        .font(InkFont.english(38))
                    Image(systemName: "laurel.trailing")
                }
                .foregroundStyle(BarInk.forest)
                if let latest = book.marks.first, let recipe = Catalog.shared.recipe(latest.recipe) {
                    frontispiece(recipe, mark: latest)
                } else {
                    FolioPlate("post3").frame(height: 170)
                }
                Text(CoastOrder.tr("完整试调一次，留下一枚印章。"))
                    .font(InkFont.body(16)).foregroundStyle(BarInk.brown)
                    .multilineTextAlignment(.center)
                if let recipe = recommendation { invitation(recipe) }
                if book.marks.count > 1 {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 114, maximum: 156), spacing: 14)], spacing: 20) {
                        ForEach(book.marks.dropFirst()) { mark in
                            if let recipe = Catalog.shared.recipe(mark.recipe) {
                                Button { open(recipe) } label: {
                                    VStack(spacing: 5) {
                                        drawing(recipe)
                                            .aspectRatio(1, contentMode: .fit)
                                            .padding(6)
                                            .background(BarInk.ivory)
                                            .overlay {
                                                Rectangle().inset(by: 3).stroke(BarInk.brass, style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                                            }
                                            .overlay(alignment: .bottomTrailing) { postmark(mark) }
                                        Text(recipe.name).font(InkFont.item(17))
                                            .lineLimit(2).minimumScaleFactor(0.73)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("bar.print." + mark.id)
                                .accessibilityLabel(recipe.name)
                                .accessibilityValue(CoastOrder.tr(mark.byHand ? "手法" : "已试调"))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 17)
        }
        .background(BarInk.chalk.ignoresSafeArea())
        .onAppear {
            recommendation = game.nextPractice ?? book.suggestion(after: game.draft.template ?? book.marks.first?.recipe)
        }
    }

    private func frontispiece(_ recipe: Recipe, mark: CoastPassport.Mark) -> some View {
        Button { open(recipe) } label: {
            VStack(spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Menulet").font(InkFont.numeral(23))
                    Spacer()
                    Text(CoastOrder.tr(mark.byHand ? "手法" : "已试调"))
                        .font(InkFont.caption(14)).foregroundStyle(BarInk.red)
                }
                .padding(.horizontal, 15)
                .padding(.top, 12)
                Rectangle().fill(BarInk.brass.opacity(0.8)).frame(height: 0.6)
                drawing(recipe)
                    .frame(width: 202, height: 186)
                    .overlay(alignment: .bottomTrailing) {
                        postmark(mark)
                            .scaleEffect(printed || game.reduced ? 1.32 : 2.2)
                            .rotationEffect(.degrees(printed || game.reduced ? -5 : -31))
                            .opacity(printed || game.reduced ? 1 : 0)
                            .offset(x: 19, y: -6)
                    }
                Text(recipe.name).font(InkFont.headline(21)).lineLimit(2).minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
                if !recipe.nameEn.isEmpty && recipe.name != recipe.nameEn {
                    Text(recipe.nameEn).font(InkFont.english(18)).foregroundStyle(BarInk.brown)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.bottom, 19)
            .frame(maxWidth: 260)
            .background { PaperBackground() }
            .overlay(Rectangle().inset(by: 4).stroke(BarInk.brass.opacity(0.75), lineWidth: 0.7))
            .overlay(Rectangle().inset(by: 8).stroke(BarInk.brass.opacity(0.6), style: StrokeStyle(lineWidth: 0.6, dash: [2, 3])))
            .rotationEffect(.degrees(-2))
            .shadow(color: BarInk.brown.opacity(0.14), radius: 7, x: 1, y: 4)
        }
        .padding(.vertical, 6)
        .buttonStyle(.plain)
        .accessibilityIdentifier("bar.print." + mark.id)
        .accessibilityLabel(recipe.name)
        .accessibilityHint(CoastOrder.tr("重调这杯"))
        .accessibilityValue(CoastOrder.tr(mark.byHand ? "手法" : "已试调"))
        .onAppear {
            withAnimation(game.reduced ? nil : .spring(duration: 0.46, bounce: 0.24).delay(0.31)) {
                printed = true
            }
        }
    }

    private func invitation(_ recipe: Recipe) -> some View {
        Button { open(recipe) } label: {
            HStack(spacing: 10) {
                drawing(recipe).frame(width: 86, height: 89)
                VStack(alignment: .leading, spacing: 4) {
                    Text(CoastOrder.tr("下一杯")).foregroundStyle(BarInk.red).font(InkFont.caption(14))
                    Text(recipe.name).font(InkFont.headline(20))
                    Text([recipe.glass.name, recipe.method.name].joined(separator: " · "))
                        .font(InkFont.body(14)).foregroundStyle(BarInk.brown)
                }
                .lineLimit(2).minimumScaleFactor(0.78)
                Spacer(minLength: 0)
                Image(systemName: "arrow.forward")
            }
            .padding(10)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(BarInk.brass.opacity(0.66), lineWidth: 0.7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bar.passport.next")
    }

    @ViewBuilder private func drawing(_ recipe: Recipe) -> some View {
        if CoastArt.hasPortrait(recipe.id) { FolioPlate(recipe.id) }
        else { DrinkIllustration(recipe).accessibilityHidden(true) }
    }

    private func postmark(_ mark: CoastPassport.Mark) -> some View {
        Image(systemName: mark.byHand ? "hand.point.up.left.fill" : "checkmark")
            .font(.system(size: 15, weight: .medium))
            .frame(width: 33, height: 33)
            .background(BarInk.chalk.opacity(0.8), in: Circle())
            .overlay(Circle().inset(by: 3).stroke(lineWidth: 0.55))
            .overlay(Circle().stroke(lineWidth: 1.3))
            .foregroundStyle(BarInk.red.opacity(0.92))
            .rotationEffect(.degrees(-16))
            .padding(8)
    }

    private func open(_ recipe: Recipe) {
        game.practice(recipe)
        game.sheet = nil
    }
}
