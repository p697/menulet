import Catalog
import SwiftUI

/// One uninterrupted, hand-drawn counter performance. The renderer uses the choreography's actual contact points.
public struct MixingScene: View {
    public static let aspectRatio = MixingStage.bounds.width / MixingStage.bounds.height
    let storyboard: MixingStoryboard
    let time: Double
    @Environment(\.inkTheme) private var theme

    public init(storyboard: MixingStoryboard, time: Double) {
        self.storyboard = storyboard
        self.time = time
    }

    public var body: some View {
        Canvas { context, size in
            let bounds = MixingStage.bounds
            let scale = min(size.width / bounds.width, size.height / bounds.height)
            context.translateBy(x: (size.width - bounds.width * scale) / 2 - bounds.minX * scale,
                                y: (size.height - bounds.height * scale) / 2 - bounds.minY * scale)
            context.scaleBy(x: scale, y: scale)
            MixingRenderer(storyboard: storyboard, time: time, theme: theme).draw(in: &context)
        } symbols: {
            ForEach(storyboard.ingredients.indices, id: \.self) { i in
                let ingredient = storyboard.ingredients[i]
                BottleIllustration(
                    vessel: ingredient.vessel, color: ingredient.color, seed: UInt64(i + 800), uncapped: true
                )
                .frame(width: 60, height: 100)
                .tag(i)
                ForEach([i + 1000, i + 2000], id: \.self) { symbolID in
                    Text(verbatim: ingredient.name)
                        .font(InkFont.caption(14))
                        .foregroundStyle(symbolID >= 2000 ? theme.accent : theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .lineLimit(2).minimumScaleFactor(0.75)
                        .frame(
                            width: 360 / CGFloat(min(5, storyboard.ingredients.count) + 1) - 8, height: 34,
                            alignment: .top
                        )
                        .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
                        .tag(symbolID)
                }
            }
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .clipped()
        .accessibilityHidden(true)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct MixingRenderer {
    typealias Pose = MixingMotion.Pose
    let storyboard: MixingStoryboard
    let time: Double
    let theme: InkTheme
    let frame: MixingStoryboard.Frame
    let motion: MixingMotion.Snapshot
    let emphasis: MixingEmphasis
    let geometry: GlassGeometry
    private let total: Double
    private let measureCapacity: Double
    private let layeredBatches: [(beat: Int, color: String)]
    private let bucketOcclusion: Path
    private var vessel: PreparationProgram.Vessel { storyboard.vessel(at: time) }
    private let transfer: MixingVesselTransfer?
    private let servingCrystals: [MixingServingIce.Crystal]

    init(storyboard: MixingStoryboard, time: Double, theme: InkTheme) {
        self.storyboard = storyboard
        self.time = time
        self.theme = theme
        servingCrystals = MixingServingIce.crystals(for: storyboard.drink)
        frame = storyboard.frame(at: time)
        emphasis = MixingEmphasis(board: storyboard, time: time)
        // A complete bar needs the finished glass to keep its own clear space on
        // the counter. Hold the serving pose; the final emphasis and caption
        // provide the reveal without moving the glass through parked utensils.
        let stageTime = storyboard.beats.firstIndex(where: { $0.action == .serve })
            .map { min(time, storyboard.start(of: $0)) } ?? time
        let stageFrame = storyboard.frame(at: stageTime)
        var snapshot = MixingMotion.sample(storyboard, at: stageTime)
        // Undo only the existing presentation dim, then apply a gentle, reversible focus.
        // Semantic visibility (e.g. an unused receiver) remains exactly as in production.
        for key in snapshot.poses.keys {
            let hero = ["shaker", "lid", "receiver"].contains(key)
            let oldFocus = hero ? 1 : 1 - snapshot.focus * MixingStage.backgroundFade
            let oldPresentation = ["glass", "sidecar", "straw"].contains(key) || key.hasPrefix("garnish.") ? 1 : 1 - stageFrame.presented * 0.8
            snapshot.poses[key]?.opacity /= max(0.001, oldFocus * oldPresentation)
            snapshot.poses[key]?.opacity *= emphasis.opacity(key)
        }
        motion = snapshot
        let bucket = motion.poses["ice.bucket"]!
        bucketOcclusion = MixingToolPainter.bucketFront.applying(
            CGAffineTransform(translationX: bucket.x, y: bucket.y)
                .rotated(by: bucket.rotation * .pi / 180).scaledBy(x: bucket.scale, y: bucket.scale))
        geometry = GlassGeometry.make(storyboard.drink.glass).preparation
        transfer = MixingVesselTransfer(storyboard: storyboard, time: time)
        // Separately blended batches keep their own palette while they are still in the jug.
        // The finished glass receives those batches in order; its first layer cannot recolor the next batch.
        if storyboard.drink.look.layered,
            storyboard.beats.filter({ $0.action == .blend }).count > 1
        {
            let transfers = storyboard.beats.indices.filter { storyboard.beats[$0].action == .dump }
            layeredBatches = zip(transfers, storyboard.drink.look.colors).map { (beat: $0, color: $1) }
        } else {
            layeredBatches = []
        }
        measureCapacity = MixingJigger.capacity(storyboard)
        total = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.serving })
    }

    private var serving: Double { frame.liquids.reduce(0) { $0 + $1.serving } }
    private var mixing: Double { frame.liquids.reduce(0) { $0 + $1.mixing } }
    private var measured: Double { frame.liquids.reduce(0) { $0 + $1.measure } }
    private var mixed: RGB {
        if let batch = layeredBatches.first(where: {
            time < storyboard.start(of: $0.beat) + storyboard.beats[$0.beat].duration
        }) ?? layeredBatches.last {
            return RGB(hex: batch.color)
        }
        var sum = 0.0
        var color = RGB(hex: "#EEF2EC")
        for (ingredient, liquid) in zip(storyboard.ingredients, frame.liquids) {
            let weight = liquid.mixing + liquid.serving
            guard weight > 0 else { continue }
            color = color.mix(RGB(hex: ingredient.color), weight / (sum + weight))
            sum += weight
        }
        return color.mix(RGB(hex: storyboard.drink.look.colors.first ?? "#EEF2EC"), blended)
    }
    private var blended: Double {
        guard
            let index = storyboard.beats.firstIndex(where: {
                $0.action == .shake || $0.action == .stir || $0.action == .blend || $0.action == .whisk
            })
        else { return frame.additions.min() ?? 0 }
        let beat = storyboard.beats[index]
        let progress = (time - storyboard.start(of: index)) / beat.duration
        return max(
            frame.additions.min() ?? 0,
            MixingStoryboard.ease(MixingStoryboard.unit(progress, from: 0.15, to: 0.78)))
    }
    private var measureColor: RGB {
        guard let i = frame.liquids.indices.first(where: { frame.liquids[$0].measure > 0 }) else {
            return mixed
        }
        return RGB(hex: storyboard.ingredients[i].color)
    }
    private func pose(_ key: String) -> Pose { motion.poses[key]! }
    private func transform(_ pose: Pose) -> CGAffineTransform {
        CGAffineTransform(translationX: pose.x, y: pose.y)
            .rotated(by: pose.rotation * .pi / 180).scaledBy(x: pose.scale, y: pose.scale)
    }
    private var glassTransform: CGAffineTransform {
        CGAffineTransform(translationX: -50, y: -134).concatenating(transform(pose("glass")))
    }
    private func layer(_ context: GraphicsContext, at pose: Pose) -> GraphicsContext {
        var result = context
        result.concatenate(transform(pose))
        result.opacity *= pose.opacity
        return result
    }
    private var glassSurface: CGPoint {
        let fill = min(max(storyboard.drink.look.fill, 0.2), 1) * max(0, serving / total)
        return CGPoint(
            x: 50, y: geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * fill
        ).applying(
            glassTransform)
    }
    private var vesselPainter: MixingVesselPainter { .init(vessel: vessel, theme: theme) }
    private var shakerPolygon: [CGPoint] { vesselPainter.polygon }
    private var shakerBody: Path { vesselPainter.interior }
    private var rolling: Double {
        storyboard.beats[frame.beat].action == .roll
            ? MixingStoryboard.rollingPortion(frame.progress) : 0
    }
    private var batter: Double {
        if vessel == .shaker,
            let egg = storyboard.ingredients.firstIndex(where: { $0.vessel == .egg && $0.isSolid }),
            let shake = storyboard.beats.firstIndex(where: { $0.action == .shake })
        {
            let progress = (time - storyboard.start(of: shake)) / storyboard.beats[shake].duration
            return 0.10 * frame.additions[egg]
                * MixingStoryboard.ease(MixingStoryboard.unit(progress, from: 0, to: 0.75))
                * (1 - frame.strained)
        }
        guard vessel == .bowl,
            let whisk = storyboard.beats.firstIndex(where: { $0.action == .whisk })
        else { return 0 }
        let progress = (time - storyboard.start(of: whisk)) / storyboard.beats[whisk].duration
        return 0.28 * MixingStoryboard.ease(MixingStoryboard.unit(progress, from: 0, to: 0.75))
            * (1 - frame.strained)
    }
    private var shakerFraction: Double {
        let base = batter + mixing * (1 - rolling) * (1 - (transfer?.poured ?? 0)) / max(210, total / 0.64)
        return MixingIceDisplacement.fraction(base: base, maximum: frame.mixingIce * 0.11 * min(mixing / 12, 1),
            polygon: shakerPolygon, vessel: pose("shaker"), ice: motion.ice)
    }
    func draw(in context: inout GraphicsContext) {
        var stage = context
        stage.opacity *= 0.9
        MixingStagePainter(theme: theme).draw(garnishDish: storyboard.drink.garnish.contains(where: MixingGarnishDish.holds), in: &stage)
        rackLabels(in: &context)
        ingredients(foreground: false, in: &context)
        if storyboard.beats.contains(where: { $0.action == .ice }) { iceBucket(in: &context) }
        garnishes(resting: true, in: &context)
        if storyboard.drink.garnish.contains(where: MixingGarnishDish.holds) {
            MixingStagePainter(theme: theme).dishFront(in: &stage)
        }
        var shadow = layer(context, at: pose("glass.shadow"))
        shadow.translateBy(x: -50, y: -134)
        var shadowSpec = storyboard.drink
        shadowSpec.pour = serving / total
        DrinkRenderer(spec: shadowSpec, theme: theme).drawShadow(in: &shadow, size: CGSize(width: 100, height: 140))
        workingTools(in: &context)
        processTools(in: &context)
        if storyboard.usesMixingVessel {
            var appliance = layer(context, at: pose("appliance"))
            appliance.opacity *= 1 - (transfer?.replacement ?? 0)
            vesselPainter.appliance(active: processing, in: &appliance)
            shaker(in: &context)
        }
        if let transfer {
            var receiver = layer(context, at: transfer.receiver)
            let painter = MixingVesselPainter(vessel: transfer.destination, theme: theme)
            receiver.fill(painter.body, with: .color(theme.shine.opacity(0.15)))
            freeLiquid(
                in: &receiver, clip: painter.interior, polygon: painter.polygon, angle: 0,
                fraction: min(0.82, mixing * transfer.poured / max(210, total / 0.64)), color: mixed)
            receiver.ink(painter.outline, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.ink, seed: 2480)
            painter.details(active: 0, time: time, in: &receiver)
            var motor = layer(context, at: pose("appliance"))
            motor.opacity *= transfer.replacement
            painter.appliance(active: 0, in: &motor)
        }
        cup(in: &context)
        if storyboard.hasSidecar { sidecar(in: &context) }
        receiver(in: &context)
        var submerged = context
        let current = storyboard.beats[frame.beat]
        submerged.clip(
            to: storyboard.target(for: current) == .mixing
                ? shakerBody.applying(transform(pose("shaker"))) : geometry.bowl.applying(glassTransform))
        submerged.opacity *= 0.27
        workingTools(in: &submerged)
        if storyboard.beats.contains(where: {
            if case .pour(_, _, true) = $0.action { return true }
            return false
        }) {
            jigger(in: &context)
        }
        if storyboard.beats.contains(where: { $0.action == .ice }) { scoop(in: &context) }
        if storyboard.shaken { lid(in: &context) }
        if vessel == .blender || storyboard.beats.contains(where: { $0.action == .decant(.blender) }) {
            let lid = layer(context, at: pose("blender.lid"))
            let shape = Path(roundedRect: CGRect(x: -39, y: -8, width: 78, height: 9), cornerRadius: 3)
            lid.fill(shape, with: .color(theme.paperShade))
            lid.ink(shape, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2465)
        }
        // Far ice first, near ice last. Its orbit changes projected depth continuously.
        for particle in motion.ice.filter({ $0.landed && $0.target != "glass" }).sorted(by: { $0.pose.scale < $1.pose.scale }) {
            ice(particle, in: &context)
        }
        for particle in motion.ice where !particle.landed { ice(particle, in: &context) }
        for particle in motion.solids { solid(particle, in: &context) }
        if geometry.opaqueBody != nil {
            var finish = layer(context, at: pose("glass"))
            finish.translateBy(x: -50, y: -134)
            finish.opacity *= max(frame.garnished, frame.presented)
            var spec = storyboard.drink; spec.garnish = []
            DrinkRenderer(spec: spec, theme: theme).draw(in: &finish, size: CGSize(width: 100, height: 140), castsShadow: false)
        }
        if storyboard.usesMixingVessel {
            var glassWall = layer(context, at: pose("shaker"))
            vesselPainter.reflections(in: &glassWall)
        }
        // The steel plate and spring sit in front of the retained ice and the glass reflections.
        if [.shaker, .mixingGlass, .pitcher].contains(vessel) { strainer(in: &context) }
        for drop in motion.drops where drop.pose.opacity > 0.001 {
            guard let index = drop.ingredient else { continue }
            let local = layer(context, at: drop.pose)
            let r = drop.size
            let shape = Path(
                ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: drop.landed ? r * 1.2 : r * 2.8))
            local.fill(
                shape,
                with: .color(
                    theme.illustrationPaper.mix(RGB(hex: storyboard.ingredients[index].color), 0.9).color))
            local.stroke(shape, with: .color(theme.inkSoft.opacity(0.35)), lineWidth: 0.35)
        }
        // An ingredient in the bartender's foreground must pass in front of parked utensils
        // as well as glassware; returning bottles can cross the back-bar strainer's silhouette.
        ingredients(foreground: true, in: &context)
        for stream in motion.streams { pour(stream, in: &context) }
        settlingRipples(in: &context)
        if let position = motion.poses["fineStrainer"] {
            var filter = layer(context, at: position)
            MixingProcessPainter(theme: theme).fineStrainer(in: &filter)
        }
        if let position = motion.poses["straw"] {
            let straw = layer(context, at: position)
            let height = geometry.liquidBottom - geometry.rim.center.y + 30
            let stem = Path(
                roundedRect: CGRect(x: -2, y: -height, width: 4, height: height), cornerRadius: 1.5)
            straw.fill(stem, with: .color(theme.illustrationPaper.color))
            straw.ink(stem, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2750)
        }
        garnishes(resting: false, in: &context)
    }

    private func rackLabels(in context: inout GraphicsContext) {
        for i in storyboard.ingredients.indices {
            let weight = emphasis.ingredient(i)
            let rack = pose("rack.\(i)")
            let x = rack.x
            // Preserve the shelf's edge fade for recipes with more than five items.
            let visibility = rack.opacity / emphasis.opacity("rack.\(i)")
            for (tag, alpha) in [(i + 1000, 0.86 * (1 - weight)), (i + 2000, weight)] {
                guard let name = context.resolveSymbol(id: tag) else { continue }
                var label = context
                label.opacity *= alpha * visibility
                label.draw(name, at: CGPoint(x: x, y: -1.5 * weight), anchor: .top)
            }
            if weight > 0.001 {
                var line = Path()
                line.move(to: CGPoint(x: x - 18, y: 35))
                line.addQuadCurve(to: CGPoint(x: x - 18 + 36 * weight, y: 35), control: CGPoint(x: x, y: 34.5))
                context.stroke(line, with: .color(theme.accent.opacity(0.9 * weight * visibility)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
        }
    }

    private func ingredients(foreground: Bool, in context: inout GraphicsContext) {
        for i in storyboard.ingredients.indices {
            let ingredient = storyboard.ingredients[i]
            let bottlePose = pose("bottle.\(i)")
            let rackPose = pose("rack.\(i)")
            let isForeground = !ingredient.isSolid && (abs(bottlePose.x - rackPose.x) + abs(bottlePose.y - rackPose.y) > 1)
            guard foreground == isForeground else { continue }
            if ingredient.isSolid && !storyboard.beats.contains(where: { $0.action == .add(i) }) {
                let rack = pose("rack.\(i)")
                var prepared = layer(context, at: Pose(rack.x, MixingStage.shelf - 8, opacity: rack.opacity))
                prepared.opacity *= 1 - frame.additions[i]
                MixingIngredientPainter(theme: theme).draw(ingredient, size: 13, in: &prepared)
            }
            if !ingredient.isSolid, let symbol = context.resolveSymbol(id: i) {
                let bottle = layer(context, at: pose("bottle.\(i)"))
                let outlet = MixingMotion.bottleOutlet(ingredient.vessel)
                bottle.draw(symbol, at: CGPoint(x: 30 - outlet.x, y: 50 - outlet.y))
            }

        }
    }

    private func cup(in context: inout GraphicsContext) {
        var cup = layer(context, at: pose("glass"))
        cup.translateBy(x: -50, y: -134)
        if geometry.opaqueBody != nil {
            var spec = storyboard.drink
            spec.pour = serving / total; spec.garnish = []; spec.ice = .none
            spec.look = DrinkLook(colors: [mixed.hex], opacity: storyboard.drink.look.opacity,
                                  foam: false, bubbles: false, fill: storyboard.drink.look.fill)
            DrinkRenderer(spec: spec, theme: theme).draw(in: &cup, size: CGSize(width: 100, height: 140), revealInterior: true, castsShadow: false)
        } else {
            var spec = storyboard.drink
            spec.pour = serving / total
            spec.garnish = []
            spec.ice = .none
            if spec.pour < 0.999 || blended < 1 {
                spec.look = DrinkLook(
                    colors: [mixed.hex], opacity: storyboard.drink.look.opacity,
                    foam: false, bubbles: storyboard.drink.look.bubbles, fill: storyboard.drink.look.fill)
            }
            let floatIndices = storyboard.beats.compactMap { beat -> Int? in
                if case .float(let i) = beat.action, storyboard.target(for: beat) == .serving { return i }
                return nil
            }
            if !floatIndices.isEmpty {
                let floated = Set(floatIndices)
                let base = frame.liquids.enumerated().filter { !floated.contains($0.offset) }.reduce(0) {
                    $0 + $1.element.serving
                }
                var colors: [String] = []
                var weights: [Double] = []
                if base > 0.001 {
                    colors.append(storyboard.drink.look.colors.first ?? mixed.hex)
                    weights.append(base)
                }
                for i in floatIndices where frame.liquids[i].serving > 0.001 {
                    colors.append(storyboard.ingredients[i].color)
                    weights.append(frame.liquids[i].serving)
                }
                if !colors.isEmpty {
                    spec.look = DrinkLook(
                        colors: colors, layered: true, opacity: storyboard.drink.look.opacity,
                        foam: storyboard.drink.look.foam, bubbles: storyboard.drink.look.bubbles,
                        fill: storyboard.drink.look.fill)
                    spec.layerWeights = weights
                }
            }
            if !layeredBatches.isEmpty {
                var colors: [String] = []
                var weights: [Double] = []
                for batch in layeredBatches {
                    let start = storyboard.start(of: batch.beat)
                    guard time >= start else { continue }
                    let before = storyboard.frame(at: start).liquids.reduce(0) { $0 + $1.serving }
                    let until = min(time, start + storyboard.beats[batch.beat].duration)
                    let after = storyboard.frame(at: until).liquids.reduce(0) { $0 + $1.serving }
                    if after - before > 0.001 {
                        colors.append(batch.color)
                        weights.append(after - before)
                    }
                }
                if !colors.isEmpty {
                    spec.look = DrinkLook(
                        colors: colors, layered: true, opacity: storyboard.drink.look.opacity,
                        foam: storyboard.drink.look.foam, bubbles: storyboard.drink.look.bubbles,
                        fill: storyboard.drink.look.fill)
                    spec.layerWeights = weights
                }
            }
            // Keep the same vessel material before, during and after filling. Only the liquid
            // gets a gravity-aware override when the glass tilts; its walls never switch painters.
            let tilted = abs(pose("glass").rotation) > 0.1
            let meltwater = MixingMeltwater.fraction(storyboard, at: time)
            DrinkRenderer(spec: spec, theme: theme).draw(
                in: &cup, size: CGSize(width: 100, height: 140), castsShadow: false,
                liquidOverride: tilted || meltwater > 0 ? { liquid in
                    guard serving > 0 || meltwater > 0 else { return }
                    let polygon = InkGeometry.polylines(of: geometry.bowl, spacing: 3).first?.points ?? []
                    guard polygon.count > 2 else { return }
                    freeLiquid(in: &liquid, clip: geometry.bowl, polygon: polygon, angle: pose("glass").rotation,
                               fraction: storyboard.drink.look.fill * serving / total + meltwater,
                               color: serving > 0 ? mixed : RGB(hex: MixingMeltwater.color))
                } : nil, iceOverride: { ice in servingIce(in: &ice) })
        }
        if motion.stir > 0, storyboard.target(for: storyboard.beats[frame.beat]) == .serving {
            var whirl = context
            whirl.clip(to: geometry.bowl.applying(glassTransform))
            let surface = glassSurface
            for i in 0..<2 {
                var arc = Path()
                arc.addArc(
                    center: .zero, radius: 15 + Double(i) * 6,
                    startAngle: .radians(MixingStirring(phase: frame.progress).angle + Double(i) * 2.7),
                    endAngle: .radians(MixingStirring(phase: frame.progress).angle + Double(i) * 2.7 + 2.4), clockwise: false)
                arc = arc.applying(CGAffineTransform(scaleX: 1, y: 0.22))
                    .applying(CGAffineTransform(translationX: surface.x, y: surface.y + Double(i) * 5))
                whirl.stroke(arc, with: .color(theme.shine.opacity(motion.stir * 0.7)), lineWidth: 1.1)
            }
        }
    }

    private func receiver(in context: inout GraphicsContext) {
        guard let position = motion.poses["receiver"], position.opacity > 0.001 else { return }
        var body = layer(context, at: position)
        body.fill(vesselPainter.body, with: .color(theme.shine.opacity(0.15)))
        if rolling > 0.001 {
            freeLiquid(
                in: &body, clip: shakerBody, polygon: shakerPolygon, angle: position.rotation,
                fraction: min(0.82, mixing * rolling / max(210, total / 0.64)), color: mixed)
        }
        body.ink(vesselPainter.outline, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.ink, seed: 2430)
        vesselPainter.details(active: 0, time: time, in: &body)
    }

    private func sidecar(in context: inout GraphicsContext) {
        var cup = layer(context, at: pose("sidecar"))
        cup.translateBy(x: -50, y: -134)
        let amount = frame.liquids.reduce(0) { $0 + $1.sidecar }
        let index = frame.liquids.firstIndex(where: { $0.sidecar > 0 }) ?? 0
        var spec = DrinkSpec(glass: .shot,
            look: DrinkLook(colors: [storyboard.ingredients[index].color], fill: 0.76),
            ice: .none, garnish: [], seed: 824)
        spec.pour = amount / max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.sidecar })
        var shadow = layer(context, at: MixingMotion.groundShadow(for: pose("sidecar")))
        shadow.translateBy(x: -50, y: -134)
        DrinkRenderer(spec: spec, theme: theme).drawShadow(in: &shadow, size: CGSize(width: 100, height: 140))
        DrinkRenderer(spec: spec, theme: theme).draw(in: &cup, size: CGSize(width: 100, height: 140), castsShadow: false)
    }

    private var processing: Double {
        let action = storyboard.beats[frame.beat].action
        if action == .blend {
            return MixingStoryboard.ease(MixingStoryboard.unit(frame.progress, from: 0.20, to: 0.28))
                * (1 - MixingStoryboard.ease(MixingStoryboard.unit(frame.progress, from: 0.72, to: 0.80)))
        }
        return [.heat, .whisk].contains(action) ? sin(frame.progress * .pi) : 0
    }

    private func shaker(in context: inout GraphicsContext) {
        let position = pose("shaker")
        var body = layer(context, at: position)
        body.fill(vesselPainter.body.offsetBy(dx: 1.3, dy: 1.0), with: .color(theme.shine.opacity(theme.isNight ? 0.06 : 0.28)))
        if mixing > 0.001 || batter > 0.001 {
            let closed = vessel == .shaker && frame.sealed >= 0.999
            let shake = MixingShake(phase: storyboard.beats[frame.beat].action == .shake ? frame.progress : -1)
            let polygon = closed ? MixingVesselGeometry(vessel: vessel).sealedPolygon : shakerPolygon
            // Conserve the same liquid area in the complete two-part chamber. Paint only the
            // visible lower glass; the metal tin legitimately hides what strikes the far end.
            let ratio = MixingLiquidSurface.area(shakerPolygon) / MixingLiquidSurface.area(polygon)
            let angle = position.rotation
            let fraction = closed ? MixingIceDisplacement.fraction(
                base: (batter + mixing / max(210, total / 0.64)) * ratio,
                maximum: frame.mixingIce * 0.11 * min(mixing / 12, 1) * ratio,
                polygon: polygon, vessel: position, ice: motion.ice,
                gravityAngle: angle, referenceAreaRatio: ratio) : shakerFraction
            if closed, shake.surfaceActivity > 0 {
                // A thin wet film stays on the glass while the bulk strikes the opaque tin.
                // Its opacity follows the same envelope and drains away before opening.
                var wetWall = body
                wetWall.clip(to: shakerBody)
                let tint = (mixing > 0.001 ? mixed : RGB(hex: "#F1E7C9")).color
                wetWall.fill(shakerBody, with: .color(tint.opacity(0.07 * shake.surfaceActivity)))
                wetWall.stroke(vesselPainter.outline, with: .color(tint.opacity(0.18 * shake.surfaceActivity)),
                               style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            }
            let color = mixing > 0.001 ? mixed : RGB(hex: "#F1E7C9")
            if closed, shake.surfaceActivity > 0 {
                shakenLiquid(in: &body, polygon: polygon, angle: angle,
                             fraction: fraction, color: color, shake: shake)
            } else {
                freeLiquid(in: &body, clip: shakerBody, polygon: polygon,
                           angle: angle, fraction: fraction, color: color)
            }
        }
        body.ink(vesselPainter.outline, pen: theme.artStyle == .watercolor ? .nib : .regular, color: theme.ink, seed: 811)
        vesselPainter.details(active: processing, time: time, in: &body)
    }

    private func jigger(in context: inout GraphicsContext) {
        guard pose("jigger").opacity > 0.001 else { return }
        var tool = layer(context, at: pose("jigger"))
        MixingToolPainter(theme: theme).jigger(
            amount: measured / measureCapacity, angle: pose("jigger").rotation, color: measureColor, in: &tool)
    }

    private func lid(in context: inout GraphicsContext) {
        guard pose("lid").opacity > 0.001 else { return }
        var tool = layer(context, at: pose("lid"))
        MixingToolPainter(theme: theme).tin(angle: pose("lid").rotation, in: &tool)
    }

    private func strainer(in context: inout GraphicsContext) {
        guard pose("strainer").opacity > 0.001 else { return }
        var tool = layer(context, at: pose("strainer"))
        let mouth = pose("shaker").point(CGPoint(x: 0, y: vesselPainter.mouthY - 1))
        let held = pose("strainer")
        let lift = min(1, hypot(held.x - mouth.x, held.y - mouth.y) / 75)
        let vesselShape = MixingVesselGeometry(vessel: vessel)
        MixingToolPainter(theme: theme).strainer(openness: lift, mouthRadius: vesselShape.halfWidth,
                                                mouthDepth: vesselShape.rim.ry, in: &tool)
        let seated = 1 - min(1, hypot(held.x - mouth.x, held.y - mouth.y) / 12)
        if seated > 0 {
            var front = layer(context, at: pose("shaker"))
            front.opacity *= held.opacity * seated
            vesselPainter.strainerSeat(in: &front)
        }
    }

    private func iceBucket(in context: inout GraphicsContext) {
        guard pose("ice.bucket").opacity > 0.001 else { return }
        var bucket = layer(context, at: pose("ice.bucket"))
        let painter = MixingToolPainter(theme: theme)
        painter.bucketInside(in: &bucket)
        painter.bucket(in: &bucket)
    }

    private func scoop(in context: inout GraphicsContext) {
        guard pose("scoop").opacity > 0.001 else { return }
        var behindRim = context
        if storyboard.scoopIsBehindBucket(at: time) {
            behindRim.clip(to: bucketOcclusion, options: .inverse)
        }
        var tool = layer(behindRim, at: pose("scoop"))
        MixingToolPainter(theme: theme).scoop(in: &tool)
    }

    private func processTools(in context: inout GraphicsContext) {
        let beat = storyboard.beats[frame.beat]
        let processor = MixingProcessPainter(theme: theme)
        if storyboard.beats.contains(where: { $0.action == .whisk }) {
            var tool = layer(context, at: pose("whisk"))
            processor.whisk(in: &tool)
        }
        if let position = motion.poses["rinseBowl"], position.opacity > 0.001 {
            let bowl = layer(context, at: position)
            var shape = Path()
            shape.move(to: CGPoint(x: -28, y: 0))
            shape.addQuadCurve(to: CGPoint(x: 28, y: 0), control: CGPoint(x: 0, y: 36))
            bowl.fill(shape, with: .color(theme.paperShade.opacity(0.4)))
            bowl.ink(shape, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2480)
            bowl.ink(
                Path(ellipseIn: CGRect(x: -28, y: -4, width: 56, height: 8)), pen: theme.artStyle == .watercolor ? .hairline : .fine,
                color: theme.inkSoft,
                seed: 2481)
        }
        if beat.action == .rim {
            let standing = MixingMotion.Pose(MixingStage.servingX(usesMixingVessel: storyboard.usesMixingVessel), MixingStage.standing)
            processor.rimDish(at: MixingStage.rimDish(below: standing), progress: frame.progress, in: &context)
        }
        if beat.action == .heat || storyboard.drink.ice == .hot {
            var glass = layer(context, at: pose("glass"))
            vesselPainter.steam(
                from: CGPoint(x: 0, y: geometry.rim.center.y - 134), amount: min(1, serving / 30),
                time: time,
                in: &glass)
        }
        if beat.action == .chill {
            let center = pose("glass").point(CGPoint(x: 0, y: geometry.rim.center.y - 110))
            processor.chill(
                at: center, progress: frame.progress, warm: storyboard.drink.ice == .hot, in: &context)
        }
        if beat.action == .rest {
            processor.clock(at: CGPoint(x: 178, y: 164), progress: frame.progress, in: &context)
        }
        if case .prep(let technique) = beat.action {
            processor.preparation(technique, progress: frame.progress, time: time, in: &context)
        }
    }

    private func workingTools(in context: inout GraphicsContext) {
        for (action, key) in [(MixingStoryboard.Action.stir, "spoon"), (.muddle, "muddler")] {
            guard
                storyboard.beats.contains(where: { beat in
                    if beat.action == action { return true }
                    if key == "spoon", case .float = beat.action { return true }
                    if key == "spoon", beat.technique == .alongSpoon { return true }
                    return false
                })
            else { continue }
            var tool = layer(context, at: pose(key))
            if key == "spoon" {
                MixingToolPainter(theme: theme).spoon(in: &tool)
            } else {
                MixingToolPainter(theme: theme).muddler(in: &tool)
            }
        }
    }

    private func servingIce(in context: inout GraphicsContext) {
        // Stable ordering at rest matches the finished illustration; stirring supplies depth.
        let particles = motion.ice.filter { $0.landed && $0.target == "glass" }.sorted {
            if abs($0.pose.scale - $1.pose.scale) > 0.000001 { return $0.pose.scale < $1.pose.scale }
            return $0.id < $1.id
        }
        for particle in particles { ice(particle, in: &context, insideGlass: true) }
    }

    private func ice(_ particle: MixingMotion.Particle, in context: inout GraphicsContext,
                     insideGlass: Bool = false) {
        var clipped = context
        guard particle.pose.opacity > 0.001 else { return }
        if !particle.landed, let event = particle.introducedAt,
            time < storyboard.start(of: event) + storyboard.beats[event].duration * MixingMotion.scoopClearsBucket
        {
            let bounds = CGRect(
                x: particle.pose.x - particle.size, y: particle.pose.y - particle.size,
                width: particle.size * 2, height: particle.size * 2)
            if bounds.intersects(bucketOcclusion.boundingRect) {
                clipped.clip(to: bucketOcclusion, options: .inverse)
            }
        }
        if particle.landed && particle.target != "air" {
            clipped.clip(
                to: particle.target == "shaker"
                    ? shakerBody.applying(transform(pose("shaker")))
                    : (insideGlass ? geometry.bowl : geometry.bowl.applying(glassTransform)))
        }
        if particle.target == "shaker", frame.sealed >= 0.999 {
            let tin = pose("lid")
            clipped.clip(to: MixingToolPainter.tinMask(angle: tin.rotation).applying(transform(tin)), options: .inverse)
        }
        var placement = particle.pose
        if insideGlass {
            let point = CGPoint(x: placement.x, y: placement.y).applying(glassTransform.inverted())
            let parent = pose("glass")
            placement = Pose(point.x, point.y, rotation: placement.rotation - parent.rotation,
                             scale: placement.scale / parent.scale,
                             opacity: placement.opacity / max(0.001, parent.opacity))
        }
        var cube = layer(clipped, at: placement)
        let servingCrystal = particle.id >= 100 && particle.id - 100 < servingCrystals.count
        let iceColor = servingCrystal ? mixed.mix(RGB(hex: storyboard.drink.look.colors.last ?? mixed.hex), blended) : mixed
        let materialColor = theme.artStyle == .watercolor ? iceColor
            : theme.illustrationPaper.mix(iceColor, 0.42 + 0.58 * storyboard.drink.look.opacity)
        let seed = servingCrystal ? (storyboard.drink.seed ^ (theme.artStyle == .watercolor ? 0x1CE5 : 0x1CE))
            &+ UInt64((particle.id - 100) * 31) : nil
        let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop)
            * min(max(storyboard.drink.look.fill, 0.2), 1) * min(1, serving / total)
        let underwater = insideGlass && serving > 0
            ? Path(CGRect(x: 0, y: surface, width: 100, height: 150)).applying(transform(placement).inverted()) : nil
        MixingIcePainter.draw(size: particle.size, id: servingCrystal ? particle.id - 100 : particle.id,
            sphere: storyboard.drink.ice == .sphere && particle.id >= 100, theme: theme,
            color: particle.landed ? materialColor : RGB(hex: "#EEF2EC"),
            crushed: servingCrystal ? storyboard.drink.ice == .crushed : nil,
            seed: seed, submergedClip: underwater,
            variant: servingCrystal ? servingCrystals[particle.id - 100].variant : nil, in: &cube)
    }

    private func solid(_ particle: MixingMotion.Particle, in context: inout GraphicsContext) {
        guard let index = particle.ingredient else { return }
        var clipped = context
        if particle.landed && particle.target != "air" {
            clipped.clip(
                to: particle.target == "shaker"
                    ? shakerBody.applying(transform(pose("shaker"))) : geometry.bowl.applying(glassTransform))
        }
        var local = layer(clipped, at: particle.pose)
        let ingredient = storyboard.ingredients[index]
        let dissolves = [
            "sugar", "brown_sugar", "vanilla_sugar", "salt", "instant_coffee", "butter", "egg",
            "egg_white",
            "marmalade", "orange_marmalade",
        ].contains(ingredient.identity)
        let introduced = particle.introducedAt ?? -1
        let destination =
            introduced >= 0 ? storyboard.target(for: storyboard.beats[introduced]) : .serving
        if let process = storyboard.beats.indices.first(where: {
            guard $0 > introduced, storyboard.start(of: $0) < time,
                storyboard.target(for: storyboard.beats[$0]) == destination
            else { return false }
            let action = storyboard.beats[$0].action
            return action == .blend
                || (dissolves && [.stir, .muddle, .shake, .heat, .whisk].contains(action))
        }) {
            local.opacity *=
                1
                - MixingStoryboard.ease(
                    MixingStoryboard.unit(
                        time - storyboard.start(of: process), from: 0, to: storyboard.beats[process].duration))
        }
        MixingIngredientPainter(theme: theme).draw(
            storyboard.ingredients[index], size: particle.size, in: &local)
    }

    private func garnishes(resting: Bool, in context: inout GraphicsContext) {
        for i in MixingGarnishGeometry.paintOrder(storyboard.drink.garnish) {
            let garnish = storyboard.drink.garnish[i]
            if garnish == .saltRim || garnish == .sugarRim {
                guard !resting, frame.rimmed > 0 else { continue }
                var local = layer(context, at: pose("glass"))
                local.translateBy(x: -50, y: -134)
                local.opacity *= frame.rimmed
                var painter = GarnishPainter(
                    context: local, theme: theme, rim: geometry.rim, surfaceY: geometry.rim.center.y,
                    toView: .identity,
                    scale: 1, random: InkRandom(seed: storyboard.drink.seed))
                painter.draw(garnish, geometry: geometry, occludeInVessel: false)
                continue
            }
            let beat = storyboard.beats.firstIndex { $0.action == .garnish }
            let phase = beat.map { (time - storyboard.start(of: $0)) / storyboard.beats[$0].duration } ?? -1
            let progress = MixingGarnishGeometry.progress(phase, index: i, count: storyboard.drink.garnish.count)
            // Each piece stays on the dish until its own pickup, including later pieces in a set.
            guard resting == (progress == 0) else { continue }
            if progress == 0 {
                let home = pose("garnish.\(i)")
                let destination = MixingGarnishGeometry.placement(garnish, index: i, garnishes: storyboard.drink.garnish, sides: storyboard.drink.look.garnishSides,
                    geometry: geometry, surface: geometry.rim.center.y)
                let footprint = MixingGarnishDish.footprint(garnish, geometry: geometry,
                    onLeft: destination.x < geometry.rim.center.x)
                let support = home.point(CGPoint(x: footprint.midX, y: footprint.maxY))
                let width = min(20, footprint.width * home.scale * 0.72)
                context.fill(Path(ellipseIn: CGRect(x: support.x - width / 2, y: support.y - 0.7, width: width, height: 1.4)),
                    with: .color(theme.ink.opacity(0.12 * home.opacity)))
            }
            var behindWall = context
            if !resting, MixingGarnishGeometry.isInserted(garnish), let wall = MixingGarnishGeometry.frontWall(geometry) {
                behindWall.clip(to: wall.applying(glassTransform), options: .inverse)
            }
            var local = layer(behindWall, at: pose("garnish.\(i)"))
            let liquidSurface = geometry.opaqueBody != nil ? geometry.rim.center.y :
                geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop)
                * storyboard.drink.look.fill
                * min(1, serving / total)
            // The plate's stems/fruit must not stretch as the serving glass fills elsewhere.
            let surface = geometry.rim.center.y + (liquidSurface - geometry.rim.center.y) * MixingGarnishDish.lift(progress)
            local.concatenate(MixingGarnishDish.presentation(garnish, progress: progress))
            let contact = MixingGarnishGeometry.contact(garnish, geometry: geometry, surface: surface)
            local.translateBy(x: -contact.x, y: -contact.y)
            let destination = MixingGarnishGeometry.placement(garnish, index: i, garnishes: storyboard.drink.garnish, sides: storyboard.drink.look.garnishSides,
                                                              geometry: geometry, surface: surface)
            var painter = GarnishPainter(
                context: local, theme: theme, rim: geometry.rim, surfaceY: surface, toView: .identity,
                scale: 1, random: InkRandom(seed: storyboard.drink.seed + UInt64(i)))
            // A small prep pick need not span the eventual glass while still on the dish.
            painter.pickHalfWidth = MixingGarnishDish.pickHalfWidth(geometry, progress: progress)
            painter.draw(garnish, geometry: geometry, onLeft: destination.x < geometry.rim.center.x, occludeInVessel: false)
        }
        guard !resting else { return }
        for (key, position) in motion.poses where key.hasPrefix("oil.") && position.opacity > 0.001 {
            let oil = layer(context, at: position)
            oil.fill(
                Path(ellipseIn: CGRect(x: -0.7, y: -1, width: 1.4, height: 2)),
                with: .color(theme.illustrationPaper.mix(RGB(hex: "#D9AB45"), 0.7).color))
        }
    }

    private func pour(_ stream: MixingMotion.Stream, in context: inout GraphicsContext) {
        let color = stream.target == "rinseBowl" && stream.ingredient == nil
            ? RGB(hex: MixingMeltwater.color)
            : stream.ingredient.map { RGB(hex: storyboard.ingredients[$0].color) } ?? mixed
        let ingredient = stream.ingredient.map { storyboard.ingredients[$0] }
        let viscosity = ingredient.map { $0.vessel == .syrupBottle ? 1.15 : 1.0 } ?? 1.0
        let (clip, surface) = liquidReceiver(stream.target, entry: stream.to)
        let jet = MixingLiquidJet(stream: stream, end: surface, viscosity: viscosity)
        if let clip {
            // One continuous curve through the rim. Two visibility layers avoid the old kink
            // where the outside stream and its underwater extension met at unrelated tangents.
            var outside = context
            outside.clip(to: clip, options: .inverse)
            jet.draw(theme: theme, color: color, in: &outside)
            var inside = context
            inside.clip(to: clip)
            inside.opacity *= stream.target == "jigger" ? 0.85 : 0.78
            jet.draw(theme: theme, color: color, in: &inside)
            jet.impact(theme: theme, color: color, in: &inside)
        } else {
            jet.draw(theme: theme, color: color, in: &context)
        }
    }

    private func liquidReceiver(_ key: String, entry: CGPoint) -> (Path?, CGPoint) {
        let clip: Path?
        let surface: CGPoint
        if key == "glass" {
            clip = geometry.bowl.applying(glassTransform)
            surface = CGPoint(x: entry.x, y: max(entry.y, glassSurface.y))
        } else if key == "shaker" {
            let target = pose("shaker")
            clip = shakerBody.applying(transform(target))
            surface = CGPoint(x: entry.x, y: max(entry.y, target.y + liquidLevel(
                polygon: shakerPolygon, angle: target.rotation, fraction: shakerFraction) * target.scale))
        } else if key == "jigger" {
            let target = pose("jigger")
            clip = MixingToolPainter.jiggerOpening.applying(transform(target))
            surface = target.point(CGPoint(x: 0, y: -24))
        } else if key == "sidecar" {
            let target = pose("sidecar")
            let g = GlassGeometry.make(.shot)
            let t = CGAffineTransform(translationX: -50, y: -134).concatenating(transform(target))
            clip = g.bowl.applying(t)
            let amount = frame.liquids.reduce(0) { $0 + $1.sidecar }
            let capacity = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.sidecar })
            surface = CGPoint(x: 50, y: g.liquidBottom - (g.liquidBottom - g.liquidTop) * 0.76 * amount / capacity).applying(t)
        } else if key == "receiver" || key == "decant.receiver" {
            let target = pose(key)
            let painter = MixingVesselPainter(vessel: key == "receiver" ? vessel : transfer?.destination ?? vessel, theme: theme)
            clip = painter.interior.applying(transform(target))
            let portion = key == "receiver" ? rolling : (transfer?.poured ?? 0)
            let fraction = min(0.82, mixing * portion / max(210, total / 0.64))
            surface = CGPoint(x: entry.x, y: target.y + liquidLevel(polygon: painter.polygon, angle: target.rotation, fraction: fraction) * target.scale)
        } else {
            clip = nil
            surface = entry
        }
        return (clip, surface)
    }

    private func settlingRipples(in context: inout GraphicsContext) {
        // A short deterministic ring-down crosses beat boundaries, so stopping a pour does
        // not freeze the receiver's surface. Seeking reconstructs exactly the same ripples.
        for index in storyboard.beats.indices.reversed() {
            let beat = storyboard.beats[index]
            let end: Double
            let key: String
            switch beat.action {
            case .pour(_, _, let measured):
                end = measured ? MixingStoryboard.measuredEmpty.upperBound : MixingStoryboard.directPour.upperBound
                let target = storyboard.target(for: beat)
                key = target == .mixing ? "shaker" : (target == .sidecar ? "sidecar" : "glass")
            case .float:
                end = MixingStoryboard.directPour.upperBound; key = "glass"
            case .strain, .dump:
                end = MixingStoryboard.strainPour.upperBound; key = "glass"
            default: continue
            }
            let age = time - storyboard.start(of: index) - beat.duration * end
            guard age > 0, age < 0.65 else { continue }
            guard !motion.streams.contains(where: { $0.target == key }) else { continue }
            let origin = pose(key)
            let entry = CGPoint(x: origin.x, y: origin.y - 180)
            let (clip, surface) = liquidReceiver(key, entry: entry)
            guard let clip else { continue }
            var water = context
            water.clip(to: clip)
            let fade = exp(-age * 5) * (1 - MixingStoryboard.ease(age / 0.65))
            for i in 0..<2 {
                let r = 7 + age * 25 + Double(i) * 5
                let ripple = Path(ellipseIn: CGRect(x: surface.x - r, y: surface.y - r * 0.16,
                                                   width: r * 2, height: r * 0.32))
                water.stroke(ripple, with: .color(theme.shine.opacity(fade * 0.48)), lineWidth: 0.75)
                water.stroke(ripple, with: .color(theme.inkSoft.opacity(fade * 0.14)), lineWidth: 0.35)
            }
            return
        }
    }

    private func shakenLiquid(in context: inout GraphicsContext, polygon: [CGPoint], angle: Double,
                              fraction: Double, color: RGB, shake: MixingShake) {
        let surface = MixingSloshSurface(polygon: polygon, angle: angle, fraction: fraction,
            travel: shake.liquidTravel, speed: shake.liquidSpeed, activity: shake.surfaceActivity)
        var liquid = context
        liquid.clip(to: shakerBody)
        // Blend only the surface treatment at entry/exit. Both geometries have the same volume.
        if shake.surfaceActivity < 1 {
            var calm = liquid
            calm.opacity *= 1 - shake.surfaceActivity
            freeLiquid(in: &calm, clip: shakerBody, polygon: polygon, angle: angle, fraction: fraction, color: color)
        }
        liquid.opacity *= shake.surfaceActivity
        let fill = Path { p in p.addLines(surface.fill); p.closeSubpath() }
        let crest = Path { $0.addLines(surface.points) }
        let strength = 0.42 + 0.58 * storyboard.drink.look.opacity
        let pigment = theme.isNight ? color.mix(RGB(r: 1, g: 1, b: 1), 0.1) : color
        let paint = theme.illustrationPaper.mix(pigment, strength)
        liquid.fill(fill, with: .color(paint.color))
        liquid.grain(in: fill, bounds: CGRect(x: -40, y: -160, width: 80, height: 215),
                     strength: 0.25, night: theme.isNight)
        liquid.clip(to: fill)
        liquid.stroke(crest, with: .color(paint.mix(RGB(hex: "#FFFDF8"), 0.3).color),
                      style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        liquid.stroke(crest, with: .color(theme.inkSoft.opacity(0.14)), lineWidth: 0.4)
    }

    private func freeLiquid(
        in context: inout GraphicsContext, clip: Path, polygon: [CGPoint], angle: Double,
        fraction: Double, color: RGB
    ) {
        var fluid = context
        fluid.clip(to: clip)
        let effectiveAngle = angle
        fluid.rotate(by: .degrees(-effectiveAngle))
        let surface = MixingLiquidSurface(polygon: polygon, angle: effectiveAngle, fraction: fraction)
        let ry = max(0.6, min(4.8, (surface.right - surface.left) * 0.075))
            * (0.3 + 0.7 * abs(cos(angle * .pi / 180)))
        let level = surface.level
        let ellipse = Ellipse(center: CGPoint(x: (surface.left + surface.right) / 2, y: level),
                              rx: (surface.right - surface.left) / 2, ry: ry)
        // A half-plane fills every point below the gravity level, even at a steep pour.
        // The ellipse covers its top edge, just as in DrinkRenderer; a trapezoid could leave
        // an unfilled wedge at the far corner of a tilted vessel.
        let fill = Path(CGRect(x: -170, y: level, width: 340, height: 360 - level))
        // Use the catalog opacity and the same paper/colour ratio as the finished drink.
        let strength = 0.42 + 0.58 * storyboard.drink.look.opacity
        let pigment = theme.isNight ? color.mix(RGB(r: 1, g: 1, b: 1), 0.1) : color
        let paint = theme.illustrationPaper.mix(pigment, strength)
        fluid.fill(fill, with: .color(paint.color))
        fluid.grain(in: fill, bounds: CGRect(x: -160, y: -160, width: 320, height: 350),
                    strength: 0.25, night: theme.isNight)
        var meniscus = Path()
        meniscus.move(to: CGPoint(x: surface.left, y: level))
        meniscus.addQuadCurve(to: CGPoint(x: surface.right, y: level),
                              control: CGPoint(x: ellipse.center.x, y: level - ry * 2))
        meniscus.addQuadCurve(to: CGPoint(x: surface.left, y: level),
                              control: CGPoint(x: ellipse.center.x, y: level + ry * 2))
        fluid.fill(meniscus, with: .color(paint.mix(RGB(hex: "#FFFDF8"), theme.isNight ? 0.12 : 0.22).color))
        fluid.ink(meniscus, pen: Pen(width: 0.6, wobble: 0.15), color: theme.inkSoft.opacity(0.32), seed: 810)
        if motion.stir > 0, storyboard.target(for: storyboard.beats[frame.beat]) == .mixing {
            let circulation = MixingStirring(phase: frame.progress)
            var wake = Path()
            wake.addArc(center: .zero, radius: max(1, ellipse.rx * 0.76),
                        startAngle: .radians(circulation.angle), endAngle: .radians(circulation.angle + .pi * 1.1),
                        clockwise: false)
            wake = wake.applying(CGAffineTransform(scaleX: 1, y: max(0.05, ry / max(ellipse.rx, 1))))
                .applying(CGAffineTransform(translationX: ellipse.center.x, y: ellipse.center.y))
            fluid.stroke(wake, with: .color(theme.shine.opacity(circulation.activity * 0.7)), lineWidth: 0.9)
        }
    }

    /// The free surface stays horizontal while the container rotates; retained area follows the volume ledger.
    private func liquidLevel(polygon: [CGPoint], angle: Double, fraction: Double) -> Double {
        MixingLiquidSurface(polygon: polygon, angle: angle, fraction: fraction).level
    }
}
