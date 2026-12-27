import Catalog
import Engine
import Ink
import SwiftUI

struct CoastRequest: View {
    let game: CoastSession
    let small: Bool
    var showingSlip = false
    @State private var landed = false

    var body: some View {
        let success = game.served && game.ready
        HStack(spacing: small ? 4 : 9) {
            if let order = game.order {
                let size: CGFloat = small ? 47 : 68
                Button { game.present(.guests) } label: {
                    HStack(alignment: .center, spacing: 6) {
                        CoastArt((success ? "seal" : "guest") + String(order.guest))
                            .scaledToFit()
                            .frame(width: size, height: size)
                            .overlay { if success && !game.award.isEmpty { CoastStampFlash() } }
                            .shadow(color: BarInk.brown.opacity(0.2), radius: 3, y: 2)
                            .scaleEffect(success && !landed && !game.reduced ? 1.29 : 1)
                            .rotationEffect(.degrees(success && !landed && !game.reduced ? -22 : 0))
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(CoastOrder.tr(success ? order.name : CoastOrder.guests[order.guest]))
                                    .font(InkFont.headline(small ? 15 : 19))
                                    .foregroundStyle(BarInk.forest)
                                if let service = game.service, !game.served, !game.draft.blind {
                                    ForEach(order.steps.indices, id: \.self) { index in
                                        Circle().fill(index < service.completed ? BarInk.forest : BarInk.brass.opacity(0.35))
                                            .frame(width: 5.5, height: 5.5)
                                    }
                                    .accessibilityHidden(true)
                                    Text(CoastVolume.isolated("\(service.completed)/\(order.steps.count)"))
                                        .font(InkFont.caption(12))
                                        .foregroundStyle(BarInk.brown)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.forward").font(.caption2)
                            }
                            .lineLimit(1).minimumScaleFactor(0.75)
                            Text(success && showingSlip ? CoastVolume.isolated("\(order.steps.count)/\(order.steps.count)") + " · " + CoastOrder.tr("已完成") : response(order))
                                .foregroundStyle(BarInk.brown)
                                .lineLimit(small ? 2 : 3).minimumScaleFactor(0.8)
                                .font(InkFont.body(small ? 13 : 15.5))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, small ? 4 : 7)
                    .background {
                        LinearGradient(colors: [.clear, BarInk.chalk.opacity(0.95), BarInk.chalk.opacity(0.91), BarInk.chalk.opacity(0.2)],
                                       startPoint: .leading, endPoint: .trailing)
                        .clipShape(RoundedRectangle(cornerRadius: 26))
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("bar.guest")
                .accessibilityHint(CoastOrder.tr("换一位客人"))
            } else if let discovery = game.discovery, !game.served || discovery.addition == nil {
                CoastDiscoveryNote(game: game, discovery: discovery, small: small)
                    .id(discovery.addition?.id.rawValue ?? discovery.recipe.id)
            } else if game.served, let admirer = game.admirer ?? game.variation {
                CoastWalkIn(game: game, admirer: admirer, small: small)
            } else {
                Button {
                    if game.canRemix && !game.served { game.togglePractice() }
                    else { game.present(.guests) }
                } label: {
                    VStack(spacing: 4) {
                        Text(game.served || game.isTrial ? game.title : "Menulet")
                            .font(game.served || game.isTrial ? InkFont.display(29) : InkFont.english(35))
                        if !game.served && game.canRemix {
                            HStack(spacing: 8) {
                                if let practice = game.practice, let service = game.service {
                                    if practice.half { Text(CoastOrder.tr("半份试调")) }
                                    Text(CoastVolume.isolated("\(service.completed)/\(practice.steps.count)"))
                                        .font(InkFont.english(18))
                                }
                                Label(CoastOrder.tr(game.practice == nil ? "重调这杯" : "带入成杯"),
                                      systemImage: game.practice == nil ? "arrow.counterclockwise" : "wineglass.fill")
                            }
                                .font(InkFont.item(15)).foregroundStyle(BarInk.brown)
                                .padding(.vertical, 4).padding(.horizontal, 11)
                                .background(BarInk.chalk.opacity(0.8), in: Capsule())
                        } else if game.served, let practice = game.practice, game.ready,
                                  practice.target.sameRecipe(as: game.cup) {
                            HStack(spacing: 5) {
                                Image(systemName: "checkmark.seal.fill")
                                Text(CoastOrder.tr("已完成"))
                                Text(CoastVolume.isolated("\(practice.steps.count)/\(practice.steps.count)"))
                                if game.draft.byHand { Image(systemName: "hand.point.up.left.fill") }
                            }
                            .font(InkFont.headline(16)).foregroundStyle(BarInk.red)
                            .padding(.vertical, 4).padding(.horizontal, 12)
                            .background(BarInk.chalk.opacity(0.9), in: Capsule())
                            .accessibilityIdentifier("bar.practice.completed")
                        } else {
                            Text(CoastOrder.tr(game.served ? (game.practice == nil ? "你的创作" : "配方有改动") : "调出一杯自己的颜色。"))
                                .font(InkFont.body(15))
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(BarInk.forest)
                    .shadow(color: BarInk.ivory, radius: 2)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 20)
                    .background(EllipticalGradient(colors: [BarInk.ivory.opacity(0.83), .clear]))
                }
                .accessibilityIdentifier(game.canRemix && !game.served ? "bar.togglePractice" : "bar.freestyle")
            }
        }
        .frame(maxWidth: 450)
        .padding(.horizontal, small ? 8 : 17)
        .onChange(of: success) { _, newValue in
            if newValue {
                withAnimation(game.reduced ? nil : .spring(duration: 0.62, bounce: 0.25).delay(0.35)) { landed = true }
            } else { landed = false }
        }
    }

    private func response(_ order: CoastOrder) -> String {
        if game.served {
            if game.ready { return CoastOrder.tr(order.reply) }
            if game.draft.savedID != nil { return L10n.tr("已保存") + " · " + game.title }
            return game.service?.correction?.message ?? CoastOrder.tr("这一杯还有点不同。")
        }
        return CoastOrder.tr(order.wish)
    }
}

/// One small margin note. Picking it is optional, and never leaves the
/// work-in-progress glass behind to start an exercise.
private struct CoastDiscoveryNote: View {
    let game: CoastSession
    let discovery: CoastDiscovery
    let small: Bool
    @Environment(Router.self) private var router

    var body: some View {
        if game.served && game.usesPaper { title } else { clue }
    }

    /// The finished glass is the picture. Its name is all it needs above it.
    private var title: some View {
        let recipe = discovery.recipe
        return Button { router.visitRecipeFromBar(recipe.id) } label: {
            VStack(spacing: 1) {
                Text(verbatim: recipe.name).font(InkFont.display(29))
                if L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name) {
                    Text(verbatim: recipe.nameEn).font(InkFont.english(19)).foregroundStyle(BarInk.brown)
                } else if !discovery.sameRatio {
                    Text(CoastOrder.tr("同款用料")).font(InkFont.caption(13)).foregroundStyle(BarInk.brown)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(BarInk.forest)
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.tr("看配方"))
        .accessibilityIdentifier("bar.discovery")
    }

    private var clue: some View {
        HStack(spacing: 0) {
            match
            if !game.served, let move = discovery.finishing {
                finish(move)
            }
        }
    }

    private var match: some View {
        let addition = discovery.addition
        let recipe = discovery.recipe
        let paired = discovery.finishing != nil && !game.served
        let size: CGFloat = small ? 43 : paired ? 51 : 66
        return Button {
            if game.sheet == .formula { game.sheet = nil }
            if let addition { game.accept(addition) }
            else { router.visitRecipeFromBar(recipe.id) }
        } label: {
            HStack(spacing: paired ? 4 : 9) {
                Group {
                    if let addition {
                        CoastIngredientArt(item: .drink(addition.id), catalog: game.catalog)
                    } else {
                        FolioPlate(recipe.id)
                    }
                }
                .frame(width: size, height: size)
                VStack(alignment: .leading, spacing: 3) {
                    Label(CoastOrder.tr(addition != nil ? "再添一味" : discovery.sameRatio ? "同款配比" : "同款用料"),
                          systemImage: addition != nil ? "sparkle" : "book")
                        .font(InkFont.caption(13))
                        .foregroundStyle(BarInk.red)
                    if let addition {
                        HStack(spacing: 6) {
                            Text(verbatim: game.catalog[addition.id]?.name ?? addition.id.rawValue)
                            Text(CoastVolume.label(addition.ml)).font(InkFont.item(16))
                        }
                    } else {
                        Text(verbatim: recipe.name)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .foregroundStyle(BarInk.forest)
                .font(InkFont.headline(small ? 16 : paired ? 18 : 20))
                .lineLimit(1).minimumScaleFactor(0.7)
                .layoutPriority(1)
                Image(systemName: addition != nil ? "plus.circle" : "chevron.forward")
                    .font(.system(size: addition != nil ? 24 : 15))
                    .foregroundStyle(BarInk.forest)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, paired ? 5 : 18)
            .padding(.vertical, 4)
            .background {
                LinearGradient(colors: [.clear, BarInk.chalk.opacity(0.96), BarInk.chalk, BarInk.chalk.opacity(0.8), .clear],
                               startPoint: .leading, endPoint: .trailing)
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(addition != nil ? "bar.clue" : "bar.discovery")
        .accessibilityHint(addition != nil ? CoastOrder.tr("加一份") : L10n.tr("看配方"))
    }

    @ViewBuilder private func finish(_ move: CoastCup.Move) -> some View {
        switch move {
        case .glass(let vessel):
            touch(move, label: vessel.name) { CoastGlassPrint(glass: vessel, miniature: true) }
        case .ice(let ice):
            touch(move, label: ice.name) { CoastGlassPrint(glass: .rocks, ice: ice, miniature: true) }
        case .mix(let method):
            touch(move, label: method.name) {
                if method == .shake { CoastArt("tool-shaker").scaledToFit() }
                else { FolioPlate("obj1") }
            }
        case .garnish(let garnish):
            touch(move, label: garnish.name) {
                CoastIngredientArt(item: .garnish(garnish), catalog: game.catalog)
            }
        default: EmptyView()
        }
    }

    private func touch<Art: View>(_ move: CoastCup.Move, label: String, @ViewBuilder art: () -> Art) -> some View {
        Button {
            if game.sheet == .formula { game.sheet = nil }
            game.acceptFinishing(move)
        } label: {
            HStack(spacing: 4) {
                art().frame(width: small ? 30 : 39, height: small ? 34 : 43)
                Text(verbatim: label).font(InkFont.headline(small ? 13 : 15))
                    .lineLimit(2).minimumScaleFactor(0.74)
            }
            .foregroundStyle(BarInk.forest)
            .padding(.leading, 6).padding(.trailing, 12)
            .frame(minWidth: 66, maxWidth: small ? 96 : 107, minHeight: 44)
            .background(BarInk.chalk, in: Capsule())
            .overlay(Capsule().stroke(BarInk.brass, lineWidth: 0.8))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "sparkle").font(.footnote).foregroundStyle(BarInk.red).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier("bar.finish")
    }
}

struct CoastGauge: View {
    let game: CoastSession

    var body: some View {
        Button(action: perform) {
            VStack(spacing: 2) {
                if let animation = game.movie, case let .pour(id, desired) = animation.move {
                    TimelineView(.animation(minimumInterval: 1 / 24)) { _ in
                        let amount = animation.amount(at: max(0, CoastSession.now - animation.start))
                        HStack(spacing: 5) {
                            Text(game.catalog[id]?.name ?? "")
                            HStack(spacing: 5) {
                                Text("+" + CoastVolume.label(amount, id: id, live: true)).monospacedDigit()
                                if animation.phase == .holding {
                                    Text("/ " + CoastVolume.label(desired, id: id, live: true)).foregroundStyle(BarInk.brown)
                                }
                            }
                            .environment(\.layoutDirection, .leftToRight)
                        }
                        .font(InkFont.headline(18))
                        .accessibilityIdentifier("bar.pouring")
                        .frame(height: 26)
                        if animation.phase == .holding {
                            let fraction = amount / max(0.01, desired)
                            HStack(spacing: 8) {
                                CoastMeter(fraction: fraction)
                                    .frame(maxWidth: 181).frame(height: 13)
                                    .environment(\.layoutDirection, .leftToRight)
                                Label(CoastOrder.tr("松手收瓶"), systemImage: abs(fraction - 1) <= 0.12 ? "checkmark.seal.fill" : "hand.point.up.left")
                                    .font(InkFont.headline(13)).lineLimit(1)
                                    .foregroundStyle(fraction > 1.12 ? BarInk.red : BarInk.forest)
                                    .opacity(abs(fraction - 1) < 0.12 ? 1 : 0.69)
                            }
                        } else {
                            // A second tap can already be queued. Show the bounds
                            // of this pour, never the eventual total or strength.
                            Text(animation.before.glass.name + " · " + volume(animation.before.volume)
                                 + CoastVolume.arrow + volume(animation.after.volume))
                                .font(InkFont.item(14)).foregroundStyle(BarInk.brown)
                                .accessibilityIdentifier("bar.total")
                        }
                    }
                } else if game.movie?.phase == .shaking {
                    let success = game.shookByHand
                    Label(CoastOrder.tr(success ? "松手滤出" : "再摇回来"),
                          systemImage: success ? "checkmark.seal.fill" : "arrow.left.and.right")
                        .font(InkFont.headline(18))
                        .foregroundStyle(BarInk.forest)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.16), value: success)
                    total
                } else if game.served {
                    total
                    if let detail = servedDetail {
                        Text(detail)
                            .font(InkFont.caption(14)).foregroundStyle(BarInk.red)
                    }
                } else {
                    Text(mainLabel)
                        .font(InkFont.headline(game.notice == nil ? 18 : 15))
                        .foregroundStyle(game.notice == nil ? BarInk.dark : BarInk.red)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .accessibilityIdentifier("bar.hint")
                    Text(secondary)
                        .font(InkFont.body(13.5)).foregroundStyle(BarInk.brown)
                        .lineLimit(1).accessibilityIdentifier("bar.helper")
                }
            }
            .minimumScaleFactor(0.73)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(EllipticalGradient(colors: [BarInk.chalk.opacity(0.89), BarInk.chalk.opacity(0)]))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("bar.gauge")
    }

    func perform() {
        if game.offersService { game.serve() }
        else if game.draft.blind && !game.served { game.reveal() }
        else if !game.served, let remedy = game.recovery { game.receive(remedy.move) }
        else if !game.served && (game.service?.correction == .glass || game.offerLargerGlass) { game.present(.glass) }
        else if !game.served && game.service?.correction == .ice { game.receive(.ice(game.goalIce)) }
        else if !game.served && game.prefersMuddler { game.receive(.muddle) }
        else if !game.served && game.service?.correction == nil, let step = game.hint {
            if let item = CoastPalette.Item.solid(step.key) { game.tap(item) }
            else if step.key == "muddle" { game.receive(.muddle) }
            else if step.ml != nil { game.tap(.drink(IngredientID(step.key))) }
            else if step.key == "ice" { game.receive(.ice(game.goalIce)) }
            else if let garnish = Garnish(rawValue: step.key) { game.receive(.garnish(garnish)) }
            else { game.receive(.mix(step.key == "shake" ? .shake : .stir)) }
        } else { game.present(.formula) }
    }

    private func volume(_ ml: Double) -> String { CoastVolume.live(ml) }

    private var total: some View {
        let proof = CoastPigment(game.cup, catalog: game.catalog).strength
        return HStack(spacing: 5) {
            Text(game.cup.glass.name)
            Text("·")
            Text(volume(game.cup.volume))
            if game.cup.volume > 0 {
                Text("·")
                Text(verbatim: proof.reading).lineLimit(1).minimumScaleFactor(0.7)
            }
            Image(systemName: "chevron.up").font(.caption2)
        }
        .font(InkFont.item(game.served ? 18 : 14))
        .accessibilityIdentifier("bar.total")
    }

    var instruction: String {
        guard game.notice == nil, let step = game.hint else { return mainLabel }
        if step.ml != nil { return L10n.tr("倒入{0}", stepLabel(step)) }
        if let garnish = Garnish(rawValue: step.key) { return L10n.tr("用{0}装饰。", garnish.name) }
        if step.key == "ice" {
            return game.goalIce == .cubes ? L10n.tr("杯子装满冰块。") : CoastOrder.tr("加冰") + " · " + game.goalIce.name
        }
        if step.key == "stir" {
            return game.draft.template == "negroni" ? L10n.tr("用吧勺轻轻搅拌约 20 秒，让酒变冷变顺。") : CoastOrder.tr("沿杯壁轻轻搅匀。")
        }
        return mainLabel
    }

    var mainLabel: String {
        if let notice = game.notice { return notice }
        if let correctionLabel { return correctionLabel }
        if game.offersService { return CoastOrder.tr("可以出杯了") }
        if game.prefersMuddler { return L10n.tr("捣压") }
        if let matched = game.matched {
            if matched.met.count == 3, let shortfall = game.letterShortfall { return shortfall }
            return volume(game.cup.volume) + " · " + game.cup.glass.name
        }
        if game.service == nil {
            return game.cup.volume == 0 ? CoastOrder.tr("轻点原料，或拖到杯口") : CoastVolume.capacity(game.cup, live: true)
        }
        if game.draft.blind { return CoastOrder.tr("显示提示") }
        if let fix = game.service?.correction { return fix.message }
        if let step = game.hint { return stepLabel(step) }
        return CoastOrder.tr("出杯")
    }

    /// The guest has already said what changed. Name the ingredient on
    /// the receipt instead of repeating the guest's line under the glass.
    private var servedDetail: String? {
        guard let service = game.service, !service.ready, !game.draft.blind, game.draft.savedID == nil else { return nil }
        if let recovery = game.recovery {
            if case .measure(let id, _) = recovery.move {
                return recovery.name + " · " + volume(game.cup.amount(id))
            }
            return recovery.name
        }
        if let correctionLabel { return correctionLabel }
        if let issue = service.correction { return game.order == nil ? issue.message : nil }
        return service.next.map(stepLabel)
    }

    private var correctionLabel: String? {
        if let recovery = game.recovery { return CoastOrder.tr("先取出") + " · " + recovery.name }
        if game.service?.correction == .glass, let target = game.targetGlass {
            return CoastOrder.tr("换杯") + " · " + target.name
        }
        if game.service?.correction == .ice, let target = game.targetIce {
            return target == .none ? CoastOrder.tr("去冰") : CoastOrder.tr("加冰") + " · " + target.name
        }
        guard case let .reduce(id) = game.service?.correction, let aim = game.requested(id) else { return nil }
        return (game.catalog[id]?.name ?? "") + "  " + volume(game.cup.amount(id)) + CoastVolume.arrow + volume(aim)
    }

    private var secondary: String {
        if game.offersService { return "\(volume(game.cup.volume)) · " + CoastOrder.tr("出杯") }
        if game.draft.blind && !game.ready { return CoastOrder.tr("凭记忆调酒") }
        if game.recovery != nil { return CoastOrder.tr(game.service?.correction == .extra ? "轻点这里" : "轻点这里，稍后再加") }
        if game.offerLargerGlass { return CoastOrder.tr("换杯") + " · " + CoastOrder.tr("轻点这里") }
        if game.cup.remaining < 0.001 && game.service == nil { return CoastOrder.tr(game.ready ? "可以出杯了" : "杯中配方") }
        if let issue = game.service?.correction, issue == .glass || issue == .ice {
            return CoastOrder.tr("轻点这里")
        }
        if game.prefersMuddler {
            return CoastOrder.tr(game.cup.sugar == nil ? "沿杯身下滑，轻压薄荷" : "沿杯身下滑，轻压杯底")
        }
        if let step = game.hint,
           step.ml != nil || CoastPalette.Item.solid(step.key) != nil || Garnish(rawValue: step.key) != nil,
           !game.shelfPage(slots: game.traySize).visible.contains(where: { $0.id == step.key }) {
            return CoastOrder.tr("轻点这里") + " · " + CoastOrder.tr("加一份")
        }
        if CoastPalette.Item.solid(game.hint?.key) != nil { return CoastOrder.tr("轻点原料，或拖到杯口") }
        if let key = game.hint?.key, game.catalog[IngredientID(key)]?.kind == .bitters, game.cup.sugar != nil {
            return CoastOrder.tr("按住，让苦精滴在糖上")
        }
        if case .reduce = game.service?.correction { return CoastOrder.tr("轻点改量，或撤销上一步") }
        if game.letter != nil && !game.ready {
            if game.cup.volume > 0, game.matched?.met.count != 3, let shortfall = game.letterShortfall,
               game.notice != shortfall { return shortfall }
            return CoastOrder.tr("自己选料，满足三个心愿")
        }
        if game.service == nil && game.cup.volume == 0 { return game.cup.glass.name + " · " + volume(game.cup.capacity) }
        if game.service?.correction != nil { return CoastOrder.tr("试试撤销上一步") }
        if game.hint?.key == "stir" { return CoastOrder.tr("轻点搅拌，或沿杯口画圈") }
        if game.hint?.key == "shake" { return CoastOrder.tr("左右划动摇壶，或轻点摇和") }
        if !game.draft.blind && game.service?.nextIsFloat == true { return CoastOrder.tr("小心分层，别搅拌") }
        if let key = game.hint?.key, Garnish(rawValue: key)?.canPlaceByHand == true {
            return CoastOrder.tr("拖到杯口，试试左右摆放")
        }
        if !game.reduced, let key = game.hint?.key, key == "lime_juice" || key == "lemon_juice",
           game.cup.amount("pea_tea") > 0,
           game.cup.amount("lime_juice") + game.cup.amount("lemon_juice") < CoastPigment.violetThreshold(tea: game.cup.amount("pea_tea")) {
            return CoastOrder.tr("轻点倒一份，按住慢慢变紫")
        }
        if let key = game.hint?.key, key == "ice" || Garnish(rawValue: key) != nil {
            return CoastOrder.tr("轻点这里") + " · " + volume(game.cup.volume)
        }
        return CoastOrder.tr("轻点倒一份，按住慢慢倒")
    }

    private func stepLabel(_ step: CoastOrder.Step) -> String {
        if let ml = step.ml {
            let id = IngredientID(step.key)
            let amount = max(0, ml - game.cup.amount(id))
            return (game.catalog[id]?.name ?? step.key) + " · " + CoastVolume.label(amount, id: id)
        }
        if let item = CoastPalette.Item.solid(step.key) {
            guard let sugar = game.practice?.target.sugar, sugar.key == step.key else { return item.label(game.catalog) }
            return item.label(game.catalog) + " · " + Serving.text(for: sugar.amount)
        }
        if step.key == "muddle" { return L10n.tr("捣压") }
        if let decoration = Garnish(rawValue: step.key) { return decoration.name }
        if step.key == "ice" { return CoastOrder.tr("加冰") }
        return L10n.tr(step.key == "shake" ? "摇和" : "搅拌")
    }
}

private struct CoastMeter: View {
    let fraction: Double

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(BarInk.brown.opacity(0.14)).frame(height: 6)
                Capsule().fill(fraction > 1.15 ? BarInk.red : BarInk.forest)
                    .frame(width: min(1, fraction * 0.76) * g.size.width, height: 6)
                Capsule().fill(BarInk.gilt.opacity(0.72)).frame(width: 0.18 * g.size.width, height: 8)
                    .offset(x: 0.67 * g.size.width)
                Rectangle().fill(BarInk.brown).frame(width: 2, height: 12)
                    .offset(x: 0.76 * g.size.width)
                Circle().fill(BarInk.chalk)
                    .overlay(Circle().stroke(fraction > 1.12 ? BarInk.red : BarInk.forest, lineWidth: 2))
                    .frame(width: 9, height: 9)
                    .offset(x: min(1, fraction * 0.76) * g.size.width - 4.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A visitor spots a glass made without a brief. Keep the creator's title
/// and the countertop in place as the portrait becomes a little seal.
private struct CoastWalkIn: View {
    let game: CoastSession
    let admirer: CoastLetter
    let small: Bool
    @State private var arrived = false

    var body: some View {
        let answered = game.postcard != nil
        let twist = game.variation?.twist
        let size: CGFloat = small ? 43 : 57
        Button {
            if twist != nil { game.makeVariation() }
            else { game.offerTaste() }
        } label: {
            HStack(spacing: 10) {
                CoastArt((answered ? "seal" : "guest") + String(admirer.guest))
                    .scaledToFit().frame(width: size, height: size)
                    .offset(x: arrived ? 0 : -8)
                    .rotationEffect(.degrees(arrived ? 0 : -5))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: game.title)
                        .font(InkFont.headline(small ? 16 : 20))
                        .foregroundStyle(BarInk.forest)
                        .lineLimit(1)
                    Text(verbatim: CoastOrder.tr(twist?.line ?? (answered ? admirer.reply : admirer.request)))
                        .font(InkFont.body(small ? 14 : 16))
                        .foregroundStyle(BarInk.brown)
                        .lineLimit(small ? 2 : 3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: answered ? "envelope.open" : "chevron.forward")
                    .foregroundStyle(BarInk.red).font(.footnote)
            }
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(LinearGradient(colors: [.clear, BarInk.chalk.opacity(0.95), BarInk.chalk.opacity(0.9), .clear],
                                       startPoint: .leading, endPoint: .trailing))
            .contentShape(.rect)
        }
        .accessibilityIdentifier("bar.offer")
        .accessibilityHint(CoastOrder.tr(twist != nil ? "照这杯调" : answered ? "打开回信" : "请客"))
        .opacity(arrived || game.reduced ? 1 : 0)
        .onAppear {
            withAnimation(game.reduced ? nil : .easeOut(duration: 0.34).delay(0.4)) { arrived = true }
        }
    }
}
