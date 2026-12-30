import Catalog
import Ink
import SwiftUI

// MARK: - Choices

/// What the user did to a review's rows: ticks flipped from their default, brands corrected, categories picked.
struct ReviewChoices {
    var flipped: Set<ScanCandidate.ID> = []
    /// Removal order allows undo without losing edited brands or confirmed categories.
    var removed: [ScanCandidate.ID] = []
    var brands: [ScanCandidate.ID: String] = [:]
    var picked: [ScanCandidate.ID: Ingredient] = [:]

    func ingredient(of candidate: ScanCandidate) -> Ingredient? { picked[candidate.id] ?? candidate.ingredient }

    /// The brand as shown and edited: the one read, unless it only repeats the name (金巴利 is both).
    func brand(of candidate: ScanCandidate) -> String {
        brands[candidate.id] ?? candidate.brand.flatMap { $0 == ingredient(of: candidate)?.name ? nil : $0 } ?? ""
    }

    /// Ticked unless the user flipped it: new bottles of a known kind, unsure ones only with `ticksUnsure` or once the
    /// user picked their kind.
    func isTicked(_ candidate: ScanCandidate, ticksUnsure: Bool) -> Bool {
        guard !removed.contains(candidate.id), !candidate.alreadyOwned, ingredient(of: candidate) != nil else { return false }
        let byDefault = ticksUnsure || !candidate.needsReview || picked[candidate.id] != nil
        return byDefault != flipped.contains(candidate.id)
    }

    /// The ticked bottles, with their kind and brand as the user left them.
    func chosen(from candidates: [ScanCandidate], ticksUnsure: Bool) -> [ScanCandidate] {
        candidates.filter { isTicked($0, ticksUnsure: ticksUnsure) }.map { candidate in
            var chosen = candidate
            chosen.ingredient = ingredient(of: candidate)
            let brand = brand(of: candidate).trimmingCharacters(in: .whitespacesAndNewlines)
            chosen.brand = brand.isEmpty ? nil : brand
            return chosen
        }
    }

    func visible(from candidates: [ScanCandidate]) -> [ScanCandidate] {
        candidates.filter { !removed.contains($0.id) }
    }

    mutating func remove(_ id: ScanCandidate.ID) {
        guard !removed.contains(id) else { return }
        removed.append(id)
    }

    mutating func undoRemoval() { _ = removed.popLast() }

    mutating func toggle(_ id: ScanCandidate.ID) { flipped.formSymmetricDifference([id]) }

    /// Picking what a bottle is also ticks it.
    mutating func pick(_ ingredient: Ingredient, for id: ScanCandidate.ID) {
        picked[id] = ingredient
        flipped.remove(id)
    }
}

// MARK: - Rows

/// One bottle found: drawing, name, its brand to correct in place, and the text it was read from.
/// New finds toggle between kept and crossed out; one without a kind asks for it; ones already in the cabinet are only shown.
struct ScanCandidateRow: View {
    let candidate: ScanCandidate
    @Binding var choices: ReviewChoices
    let ticksUnsure: Bool
    /// The label or list line it was read from, as the page words it.
    let evidence: String
    /// Said at the row's end while the reading is unsure.
    let unsureNote: String
    let pickIngredient: () -> Void
    @Environment(\.inkTheme) private var theme

    private enum Mark { case kept, crossedOut, unsure, owned }

    private var ingredient: Ingredient? { choices.ingredient(of: candidate) }
    private var isTicked: Bool { choices.isTicked(candidate, ticksUnsure: ticksUnsure) }

    private var mark: Mark {
        if candidate.alreadyOwned { return .owned }
        if isTicked { return .kept }
        // Unsure and never touched: waiting for a look, not crossed out.
        if ingredient == nil || candidate.needsReview && !ticksUnsure && !choices.flipped.contains(candidate.id) { return .unsure }
        return .crossedOut
    }

    var body: some View {
        if candidate.alreadyOwned {
            row
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityText)
        } else {
            row
                .background {
                    // The whole row toggles; the brand field on it takes its own taps.
                    Button(action: tap) { Color.clear.contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityText)
                        .accessibilityValue(ingredient == nil ? L10n.tr("选品类") : isTicked ? L10n.tr("放进酒架") : L10n.tr("已划掉"))
                        .accessibilityAddTraits(ingredient == nil ? [] : .isToggle)
                }
        }
    }

    private func tap() {
        if ingredient == nil { pickIngredient() } else { choices.toggle(candidate.id) }
    }

    private var row: some View {
        HStack(alignment: .center, spacing: 14) {
            Group {
                if let ingredient {
                    BottleIllustration(ingredient)
                } else {
                    BottleIllustration(vessel: .roundBottle, color: "#E4DCCB", seed: InkRandom.hash(candidate.id))
                }
            }
            .frame(width: 40, height: 66)
            .opacity(mark == .crossedOut ? 0.4 : mark == .owned ? 0.7 : 1)
            .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                // What the row's button already says; only the brand field speaks for itself.
                name.allowsHitTesting(false).accessibilityHidden(true)
                if hasBrand, !candidate.alreadyOwned, mark != .crossedOut {
                    BrandField(text: Binding(get: { choices.brand(of: candidate) }, set: { choices.brands[candidate.id] = $0 }))
                } else if let brand = shownBrand {
                    Text(brand).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(1).allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // Label text as printed, often in capitals: room for a second line.
                Text(evidence)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .opacity(mark == .crossedOut ? 0.6 : 1)
            Spacer(minLength: 4)
            trailing.allowsHitTesting(false).accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
    }

    /// Fresh fruit and herbs come without one.
    private var hasBrand: Bool { ingredient.map { ![.fruit, .herb].contains($0.kind) } ?? false }

    /// The brand as text, where it is not for editing: already at home, or crossed out.
    private var shownBrand: String? {
        let brand = choices.brand(of: candidate)
        return brand.isEmpty || !hasBrand ? nil : brand
    }

    private var name: some View {
        Text(ingredient?.name ?? candidate.brand ?? candidate.evidence)
            .font(InkFont.item(18))
            .foregroundStyle(candidate.alreadyOwned ? theme.inkSoft : theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .overlay { strike }
    }

    @ViewBuilder private var trailing: some View {
        if ingredient == nil {
            Text(L10n.tr("选品类"))
                .font(InkFont.item(15))
                .foregroundStyle(theme.ink)
                .background(alignment: .bottom) { HandUnderline(color: theme.ink.opacity(0.5), seed: 41).offset(y: 5) }
        } else {
            switch mark {
            case .owned:
                HStack(spacing: 4) {
                    HandCheck(color: theme.inkSoft).frame(width: 13, height: 13)
                    Text(L10n.tr("已在酒架"))
                }
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
            case .unsure:
                HStack(spacing: 4) {
                    HandRing(color: theme.inkFaint).frame(width: 14, height: 14)
                    Text(unsureNote)
                }
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
            case .kept where candidate.needsReview && ticksUnsure:
                Text(unsureNote).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            default:
                EmptyView()
            }
        }
    }

    /// A quick pen stroke through the name when the user rejects it.
    private var strike: some View {
        InkLine(pen: Pen(width: 1.6, wobble: 0.5, wavelength: 40, taper: 5, overshoot: 2, pressure: 0.3),
                seed: InkRandom.hash(candidate.id), color: theme.ink, progress: mark == .crossedOut ? 1 : 0) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX - 3, y: rect.midY + 2))
            path.addLine(to: CGPoint(x: rect.maxX + 3, y: rect.midY - 1))
            return path
        }
        .animation(.easeOut(duration: 0.25), value: mark == .crossedOut)
    }

    private var accessibilityText: String {
        var parts = [ingredient?.name ?? candidate.brand ?? candidate.evidence]
        if let brand = shownBrand { parts.append(brand) }
        parts.append(evidence)
        if candidate.alreadyOwned { parts.append(L10n.tr("已在酒架")) } else if candidate.needsReview { parts.append(unsureNote) }
        return parts.joined(separator: L10n.clauseSeparator)
    }
}

/// A bottle's brand written on a faint line, to correct in place. Empty is fine.
struct BrandField: View {
    @Binding var text: String
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        Group {
            if isStatic {
                Text(text.isEmpty ? L10n.tr("品牌（可不填）") : text)
                    .foregroundStyle(text.isEmpty ? theme.inkSoft.opacity(0.8) : theme.inkSoft)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(text: $text, prompt: Text(L10n.tr("品牌（可不填）")).foregroundStyle(theme.inkSoft.opacity(0.8))) {
                    Text(L10n.tr("品牌"))
                }
                .textFieldStyle(.plain)
                .foregroundStyle(theme.inkSoft)
                .tint(theme.accent)
                .autocorrectionDisabled()
                .submitLabel(.done)
            }
        }
        .font(InkFont.body(15))
        .frame(maxWidth: 240, minHeight: 30, alignment: .leading)
        .background(alignment: .bottom) { HandUnderline(color: theme.inkFaint, seed: 77).offset(y: 2) }
    }
}

/// One line on how a photo or a list was read, written in the margin under the title.
struct ScanNote: View {
    let text: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Text(verbatim: text)
            .font(InkFont.item(15))
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                InkLine(pen: Pen(width: 1.4, wobble: 0.4, taper: 3, overshoot: 0, pressure: 0.2), seed: 64, color: theme.inkSoft) { rect in
                    var path = Path()
                    path.move(to: CGPoint(x: rect.midX, y: rect.minY + 2))
                    path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 2))
                    return path
                }
                .frame(width: 4)
            }
    }
}

// MARK: - Viewfinder

/// Four hand-drawn corner brackets, like a camera viewfinder, around its content.
struct ScanViewfinder<Content: View>: View {
    var size = CGSize(width: 150, height: 170)
    @ViewBuilder let content: Content
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ZStack {
            InkLine(pen: Pen(width: 2, wobble: 0.4, taper: 4, overshoot: 0.8, pressure: 0.25), seed: 91, color: theme.ink.opacity(0.8)) { rect in
                let arm = min(rect.width, rect.height) * 0.2
                var path = Path()
                for (corner, dx, dy) in [(CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0), (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
                                         (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0), (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0)] {
                    path.move(to: CGPoint(x: corner.x, y: corner.y + dy * arm))
                    path.addQuadCurve(to: CGPoint(x: corner.x + dx * arm, y: corner.y), control: corner)
                }
                return path
            }
            content
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// The photo and reading status sit together in the available space, scrolling only on short screens.
struct ScanReviewScanning: View {
    let title: String
    var photo: Image?
    var note: String?
    @State private var started = Date()
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        GeometryReader { available in
            InkScroll {
                VStack(spacing: 0) {
                    ScanViewfinder(size: CGSize(width: 248, height: 288)) {
                        if let photo {
                            photo
                                .resizable()
                                .scaledToFill()
                                .frame(width: 224, height: 264)
                                .overlay { sweepLine(theme.shine) }
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        } else {
                            BottleIllustration(vessel: .squareBottle, color: "#C7843A", seed: 5)
                                .frame(width: 100, height: 168)
                                .frame(width: 224, height: 264)
                                .overlay { sweepLine(theme.ink.opacity(0.7)) }
                        }
                    }
                    VStack(spacing: 10) {
                        Text(title)
                            .font(InkFont.display(30))
                            .foregroundStyle(theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        TimelineView(.periodic(from: started, by: 1)) { context in
                            Text(verbatim: context.date.timeIntervalSince(started) >= 8
                                 ? L10n.tr("有点慢，再等一下") : L10n.tr("正在识别，请稍等"))
                                .font(InkFont.body(16))
                                .foregroundStyle(theme.inkSoft)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .padding(.top, 32)
                    if let note { ScanNote(text: note).padding(.top, 18) }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
                .frame(minHeight: available.size.height)
            }
        }
    }

    /// Explicit line height and image-relative position keep the sweep inside the rounded photo.
    /// A timeline also works when the photo arrives after the placeholder has started animating.
    private func sweepLine(_ color: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || isStatic)) { context in
            GeometryReader { proxy in
                let elapsed = context.date.timeIntervalSince(started)
                let progress = reduceMotion || isStatic ? 0.5 : 0.5 - 0.42 * cos(elapsed * .pi / 2)
                Capsule()
                    .fill(color.opacity(0.9))
                    .frame(width: proxy.size.width - 16, height: 2)
                    .shadow(color: color.opacity(0.6), radius: 5)
                    .position(x: proxy.size.width / 2, y: proxy.size.height * progress)
            }
        }
        .accessibilityHidden(true)
    }
}
