import Catalog
import Ink
import SwiftUI

/// Presentation copy is separate from the recipe's instructions and physical score.
/// One ingredient keeps its label while it is measured, poured and returned.
struct MixingCaptions {
    struct Cue: Equatable {
        let start: Double
        let text: String
    }
    let cues: [Cue]

    init(_ board: MixingStoryboard) {
        var cues: [Cue] = []
        for (index, beat) in board.beats.enumerated() {
            let text: String
            if let i = beat.action.ingredient, board.ingredients.indices.contains(i) {
                let item = board.ingredients[i]
                var amount = item.measure
                let portion: Double
                if case .pour(_, let value, _) = beat.action { portion = value } else { portion = beat.quantity }
                if item.amount?.unit == .topUp {
                    // A top-up's guide volume is not a precise jigger measurement.
                    // Keep an initial splash and the final fill readable as such.
                    let isLast = !board.beats.dropFirst(index + 1).contains { $0.action.ingredient == i }
                    amount = L10n.tr(isLast ? "加满" : "少许")
                } else if portion != 1, let original = item.amount {
                    amount = Serving.text(for: Amount(original.value * portion, original.unit))
                } else if portion != 1, item.millilitres > 0 {
                    amount = Serving.volume(item.millilitres * portion)
                }
                if L10n.isChinese { amount = amount.replacingOccurrences(of: " ml", with: " " + L10n.tr("毫升")) }
                text = item.name + " " + amount
            } else {
                switch beat.action {
                case .prepare: text = ""
                case .serve: text = L10n.tr("完成")
                case .seal:
                    text = board.beats.dropFirst(index + 1).first(where: { $0.action == .shake })?.caption ?? Method.shake.name
                case .unseal:
                    text = board.beats.dropFirst(index + 1).prefix(while: { $0.action != .seal })
                        .contains(where: { $0.action == .strain }) ? L10n.tr("过滤") : L10n.tr("开盖")
                case .fitStrainer: text = L10n.tr("过滤")
                // Each beat describes only its current action. A recipe paragraph
                // can contain several earlier/later actions and belongs in the guide.
                case .prep(let technique): text = Self.preparation(technique)
                case .chill: text = Self.preparation(beat.technique == .warmGlass ? .warmGlass : .chillGlass)
                case .rim:
                    if board.drink.garnish.contains(.sugarRim) { text = L10n.tr("杯口蘸糖") }
                    else if board.drink.garnish.contains(.saltRim) { text = L10n.tr("杯口蘸盐") }
                    else { text = L10n.tr("装饰杯口") }
                default: text = beat.caption
                }
            }
            if cues.last?.text != text { cues.append(.init(start: board.start(of: index), text: text)) }
        }
        self.cues = cues
    }

    private static func preparation(_ technique: PreparationProgram.Technique) -> String {
        switch technique {
        case .coffeeFilter, .coffeeDrip: L10n.tr("萃取咖啡")
        case .coolAndStrain: L10n.tr("放凉后过滤")
        case .cutFruit: L10n.tr("切成小块")
        case .discardMeltwater: L10n.tr("倒掉化出的水")
        case .returnPulp: L10n.tr("倒回果渣")
        case .rinseTool: L10n.tr("冲洗器具")
        case .simmerSpices, .simmer: L10n.tr("小火慢煮")
        case .strainSolids: L10n.tr("滤掉残渣")
        case .swirlGlass: L10n.tr("转杯润壁")
        case .warmMilk: L10n.tr("温热牛奶")
        case .whipCream: L10n.tr("轻打奶油")
        case .whipEggWhite: L10n.tr("打发蛋清")
        case .cool: L10n.tr("放凉")
        case .refrigerate: L10n.tr("冷藏")
        case .soak, .steep: L10n.tr("浸泡")
        case .chillGlass: L10n.tr("冰镇杯子")
        case .warmGlass: L10n.tr("温杯")
        case .doubleStrain: L10n.tr("双重过滤")
        case .alongSpoon: L10n.tr("沿吧勺倒入")
        case .swizzle: L10n.tr("提拉搅拌")
        case .caramelize: L10n.tr("烤出焦糖")
        case .taste: L10n.tr("尝味调整")
        case .peel: L10n.tr("削取果皮")
        case .straw: L10n.tr("插入吸管")
        case .clapHerb: L10n.tr("轻拍香草")
        }
    }

    func cue(at time: Double) -> (current: Cue, previous: Cue, age: Double) {
        let index = cues.lastIndex { $0.start <= time } ?? 0
        return (cues[index], cues[max(0, index - 1)], max(0, time - cues[index].start))
    }
}

struct MixingCaption: View {
    let captions: MixingCaptions
    let time: Double
    let animate: Bool
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let cue = captions.cue(at: time)
        let different = animate && cue.current.text != cue.previous.text
        let leave = MixingStoryboard.ease(min(1, cue.age / 0.14))
        let delay = cue.previous.text.isEmpty ? 0.0 : 0.14
        let enter = different ? MixingStoryboard.ease(max(0, min(1, (cue.age - delay) / 0.30))) : 1
        ZStack {
            // Long ingredient names and accessibility sizes reserve stable height.
            ForEach(captions.cues.indices, id: \.self) { i in
                label(captions.cues[i].text).hidden().accessibilityHidden(true)
            }
            if different && leave < 1 {
                label(cue.previous.text).opacity(1 - leave).offset(y: -5 * leave).accessibilityHidden(true)
            }
            label(cue.current.text).opacity(enter).offset(y: 7 * (1 - enter))
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cue.current.text)
        .accessibilityIdentifier("mixing.caption")
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text).font(InkFont.body(20)).foregroundStyle(theme.ink)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}
