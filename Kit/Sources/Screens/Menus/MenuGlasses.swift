import Catalog
import Ink
import SwiftUI

/// What a printed page answers to besides its drinks.
struct MenuWords {
    let write: (PrintLine) -> Void
    let lift: (UUID) -> Void
    /// What is in hand, and where the page has the words being written.
    var hold: MenuHold?
    var seen: (CGRect?) -> Void = { _ in }

    /// The decoration in hand.
    var lifted: UUID? { if case .sticker(let id) = hold { id } else { nil } }
}

/// The glasses of one page, to be touched. Glass and name are one drink; it is read out once.
struct MenuGlasses: View {
    let menu: DrinkMenu
    let drinks: [DrinkMenu.Drink]
    let frames: MenuNameFrames.Value
    @Binding var choice: UUID?
    /// For whoever may change the menu. A friend's page has only the drinks.
    var words: MenuWords?
    /// Counts the touches that hit nothing. Each shows for a moment what can be touched.
    var asked = 0
    var id = "party.want."
    @State private var pressed: UUID?
    @State private var showing = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { page in
            let places = places(in: page), whole = CGRect(origin: .zero, size: page.size)
            ZStack(alignment: .topLeading) {
                if let words {
                    lines(words, in: page, whole: whole)
                    Color.clear.onChange(of: written(words.hold, in: page, places: places), initial: true) { words.seen($1) }
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                ForEach(places) { place in
                    if place.name != place.main {
                        button(place, place.name.insetBy(dx: min(-6, (place.name.width - 44) / 2), dy: min(-6, (place.name.height - 44) / 2)), in: whole)
                            .accessibilityHidden(true)
                    }
                }
                // Nearer glasses lie over those behind them, as they are painted.
                ForEach(places) { place in
                    button(place, place.main, in: whole)
                        .accessibilityLabel(menu.drinkName(place.drink)).accessibilityValue(place.drink.snapshot.recipe.tagline)
                        .accessibilityAddTraits(choice == place.id ? .isSelected : [])
                        .accessibilitySortPriority(-Double(place.order))
                        .accessibilityIdentifier(id + place.drink.snapshot.recipe.id)
                }
                ForEach(places) { place in
                    let chosen = choice == place.id
                    OrderCircle(seed: UInt64(place.order + 3), progress: pressed == place.id ? 0.42 : chosen || showing ? 1 : 0)
                        .frame(width: place.circle.width, height: place.circle.height)
                        .offset(x: place.circle.minX, y: place.circle.minY)
                        .opacity(showing && !chosen ? 0.55 : 1)
                        .animation(reduced ? nil : .easeOut(duration: 0.34), value: chosen)
                        .animation(reduced ? nil : .easeOut(duration: 0.16), value: pressed == place.id)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .task(id: asked) {
            guard asked > 0 else { return }
            withAnimation(reduced ? nil : .easeOut(duration: 0.5)) { showing = true }
            // Woken early by another touch, it goes on showing.
            guard (try? await Task.sleep(for: .seconds(1.3))) != nil else { return }
            withAnimation(.easeIn(duration: 0.3)) { showing = false }
        }
    }

    /// The title, the small lines and the decorations. They lie under the drinks: where both could be meant, it is the drink.
    @ViewBuilder private func lines(_ words: MenuWords, in page: GeometryProxy, whole: CGRect) -> some View {
        ForEach([PrintLine.title, .note], id: \.self) { line in
            if let own = frames.lines[line].map({ page[$0] }), own.height > 3, own.intersects(whole) {
                let area = own.insetBy(dx: min(0, (own.width - 44) / 2), dy: min(0, (own.height - 44) / 2)).intersection(whole)
                touch(area) { words.write(line) }
                    .accessibilityLabel(line == .title ? menu.displayTitle : L10n.tr("页脚留言（选填）"))
                    .accessibilityHint(L10n.tr("改名"))
                    .accessibilitySortPriority(line == .title ? 1 : -1000)
                    .accessibilityIdentifier(line == .title ? "menus.title" : "menus.note")
                PaintStroke(RGB(hex: "#AE4028"), seed: 57).frame(width: min(120, own.width * 0.5), height: 6)
                    .opacity(showing ? 0.8 : 0)
                    .position(x: own.midX, y: min(own.maxY + 2, whole.maxY - 5))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        ForEach(menu.designOptions.stickers ?? []) { sticker in
            if let own = frames.stickers[sticker.id].map({ page[$0] }) {
                touch(own.insetBy(dx: min(0, (own.width - 44) / 2), dy: min(0, (own.height - 44) / 2))) { words.lift(sticker.id) }
                    .accessibilityLabel(MenuStickerAsset(rawValue: sticker.asset)?.name ?? "")
                    .accessibilityAddTraits(words.lifted == sticker.id ? .isSelected : [])
                    .accessibilitySortPriority(-2000)
                    .accessibilityIdentifier("menus.sticker." + sticker.asset)
                OrderCircle(seed: 11, progress: words.lifted == sticker.id ? 1 : 0)
                    .frame(width: own.width + 12, height: own.height + 12).position(x: own.midX, y: own.midY)
                    .animation(reduced ? nil : .easeOut(duration: 0.34), value: words.lifted)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    /// Where the words being written stand, on the sheet the page lies on.
    private func written(_ hold: MenuHold?, in page: GeometryProxy, places: [Place]) -> CGRect? {
        let own: CGRect? = switch hold {
        case .words(let line): (frames.lines[line] ?? frames.lines[.title]).map { page[$0] }
        case .name(let id): places.first { $0.id == id }?.name
        default: nil
        }
        let sheet = page.frame(in: .named(MenuDesk.sheet))
        return own.map { $0.offsetBy(dx: sheet.minX, dy: sheet.minY) }
    }

    private struct Place: Identifiable {
        let drink: DrinkMenu.Drink, order: Int, main: CGRect, name: CGRect, circle: CGRect
        var id: UUID { drink.id }
    }

    private func places(in page: GeometryProxy) -> [Place] {
        drinks.enumerated().compactMap { order, drink -> Place? in
            let name = frames.names[drink.id].map { page[$0] }, spot = frames.spots[drink.id]
            guard let own = spot.map({ page[$0.frame] }) ?? name else { return nil }
            let written = (name ?? own).insetBy(dx: -13, dy: -9)
            // A name alone is all there is to touch, so it gets the paper around it too.
            let main = spot == nil ? own.insetBy(dx: min(-16, (own.width - 56) / 2), dy: min(-16, (own.height - 56) / 2)) : own
            return Place(drink: drink, order: order, main: main, name: spot == nil ? main : name ?? own,
                         circle: spot?.glass == true ? round(own, name) : written)
        }
        .sorted { $0.main.maxY < $1.main.maxY }
    }

    /// A name written right under or over its glass goes inside the loop, instead of being crossed out by it.
    private func round(_ glass: CGRect, _ name: CGRect?) -> CGRect {
        var all = glass
        if let name, glass.minX...glass.maxX ~= name.midX, max(name.minY - glass.maxY, glass.minY - name.maxY) < glass.height * 0.16 { all = glass.union(name) }
        return all.insetBy(dx: -all.width * (all == glass ? 0.1 : 0.15) - 5, dy: -all.height * 0.06 - 4)
    }

    /// What lies past the edge of a page that is scrolled inside its frame is not there to be touched.
    @ViewBuilder private func button(_ place: Place, _ area: CGRect, in whole: CGRect) -> some View {
        let area = area.intersection(whole)
        if !area.isNull, area.height > 8 {
            Button { choice = place.id } label: { Color.clear.frame(width: area.width, height: area.height).contentShape(.rect) }
                .buttonStyle(Pressing { pressed = $0 ? place.id : pressed == place.id ? nil : pressed })
                .padding(.leading, max(0, area.minX)).padding(.top, max(0, area.minY))
        }
    }

    private func touch(_ area: CGRect, action: @escaping () -> Void) -> some View {
        Button(action: action) { Color.clear.frame(width: max(1, area.width), height: max(1, area.height)).contentShape(.rect) }
            .buttonStyle(.plain)
            .padding(.leading, max(0, area.minX)).padding(.top, max(0, area.minY))
    }

    private struct Pressing: ButtonStyle {
        let tell: (Bool) -> Void
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.onChange(of: configuration.isPressed) { _, down in tell(down) }
        }
    }
}

/// A red pencil round what is wanted. Pale at its edges, so it is seen on any painting.
private struct OrderCircle: View {
    let seed: UInt64
    var progress: CGFloat

    var body: some View {
        ZStack {
            stroke(6.4, RGB(hex: "#FFFBF1").color.opacity(0.92))
            stroke(3, RGB(hex: "#AE4028").color)
        }
    }

    private func stroke(_ width: CGFloat, _ color: Color) -> some View {
        InkLine(pen: Pen(width: width, wobble: 0.9, wavelength: 90, taper: 12, overshoot: 0, pressure: 0.2), seed: seed, color: color, progress: progress) { rect in
            // Begun at the upper left, and a little past where it began.
            Path { path in
                for step in 0...64 {
                    let t = Double(step) / 64, angle = -2.3 + t * 6.75, reach = 0.97 + t * 0.055
                    // Fuller than an oval, so it goes round the corners of what stands inside.
                    let x = copysign(pow(abs(cos(angle)), 0.76), cos(angle)), y = copysign(pow(abs(sin(angle)), 0.76), sin(angle))
                    let point = CGPoint(x: rect.midX + x * rect.width / 2 * reach, y: rect.midY + y * rect.height / 2 * reach)
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
        }
    }
}
