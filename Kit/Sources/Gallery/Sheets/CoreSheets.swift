import Catalog
import Engine
import Ink
import SwiftUI

/// Illustration and component sheets.
enum CoreSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("drinks") { DrinkSheet() },
            GallerySheet("garnish-focus") { GarnishCraftSheet(focus: true) },
            GallerySheet("garnish-catalog") { GarnishCraftSheet(focus: false) },
            GallerySheet("garnish-vessels") { GarnishVesselSheet() },
            GallerySheet("citrus-wedges") { CitrusWedgeSheet() },
            GallerySheet("glasses") { GlassSheet() },
            GallerySheet("hero") { HeroSheet() },
            GallerySheet("bottles") { BottleSheet() },
            GallerySheet("produce") { ProduceSheet() },
            GallerySheet("mixer-packaging") { MixerPackagingSheet() },
            GallerySheet("mixer-style") {
                MixerPackagingSheet(ids: ["gin", "vodka", "tonic_water", "cola", "orange_juice", "angostura_bitters"])
            },
            GallerySheet("components") { ComponentSheet() },
        ] + GallerySheet.bilingual("brand-status") { BrandStatusSheet() }
    }
}

/// Every fresh thing and table piece at card size, then the same set at list size.
struct ProduceSheet: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Rows(items: ProduceIllustration.Kind.allCases, columns: 6, spacing: 22) { kind in
                VStack(spacing: 4) {
                    ProduceIllustration(kind).frame(width: 140, height: 140)
                    Text(verbatim: kind.rawValue).font(InkFont.hand(16)).foregroundStyle(theme.inkSoft)
                }
            }
            HStack(spacing: 6) {
                ForEach(ProduceIllustration.Kind.allCases, id: \.self) { kind in
                    ProduceIllustration(kind).frame(width: 44, height: 44)
                }
            }
        }
        .padding(30)
        .background(PaperBackground())
    }
}

struct MixerPackagingSheet: View {
    var ids = ["cola", "soda_water", "ginger_ale", "coconut_milk", "orange_juice", "cranberry_juice",
               "milk", "lemon_tea", "honey", "coffee", "angostura_bitters", "tonic_water"]
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Rows(items: ids, columns: 6, spacing: 20) { id in
            if let ingredient = Sample.catalog[IngredientID(id)] {
                VStack(spacing: 8) {
                    BottleIllustration(ingredient).frame(width: 108, height: 180)
                    Text(ingredient.name).font(InkFont.caption(14)).foregroundStyle(theme.ink)
                    HStack(alignment: .bottom, spacing: 12) {
                        BottleIllustration(ingredient).frame(width: 60, height: 100)
                        BottleIllustration(vessel: ingredient.vessel, color: ingredient.color,
                                           seed: InkRandom.hash(ingredient.id.rawValue), uncapped: true)
                            .frame(width: 24, height: 40)
                    }
                }.frame(width: 122)
            }
        }
        .padding(28)
        .background(PaperBackground())
    }
}

struct CitrusWedgeSheet: View {
    var body: some View {
        HStack(alignment: .top, spacing: 26) {
            ForEach(["cuba_libre", "caipirinha", "kamikaze"], id: \.self) { id in
                if let recipe = Sample.catalog.recipe(id) {
                    VStack(spacing: 12) {
                        DrinkIllustration(recipe).frame(width: 250, height: 350)
                        Text(recipe.name).font(InkFont.body(18))
                        DrinkCloseUp(DrinkSpec(glass: recipe.glass, look: recipe.look, ice: .none,
                                             garnish: [.limeWedge], seed: 27), framing: .rim)
                            .frame(width: 76, height: 76).clipShape(.circle)
                    }
                }
            }
        }.padding(30).background(PaperBackground())
    }
}

/// The monochrome brand mark and wrapping status labels, at the sizes used in the app.
struct BrandStatusSheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack(spacing: 24) {
                ForEach([28, 44, 56], id: \.self) { size in
                    BrandMark().frame(width: CGFloat(size), height: CGFloat(size))
                }
            }
            InkStatus(L10n.tr("材料齐了"))
            InkStatus(L10n.tr("定稿"), mark: .bookmark)
            InkStatus(L10n.tr("准备好了"))
            InkStatus("Pronto para preparar").frame(width: 125, alignment: .leading)
        }
        .padding(30)
        .frame(width: 402, alignment: .leading)
        .background(PaperBackground())
    }
}

struct DrinkSheet: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Rows(items: Sample.catalog.recipes, columns: 6, spacing: 26) { recipe in
            VStack(spacing: 6) {
                DrinkIllustration(recipe).frame(width: 150, height: 210)
                Text(recipe.name).font(InkFont.item(18)).foregroundStyle(theme.ink)
                Text(recipe.nameEn).font(InkFont.english(16)).foregroundStyle(theme.inkSoft)
            }
            .frame(width: 170)
        }
        .padding(30)
        .frame(width: 1250)
        .background(PaperBackground())
    }
}

struct GlassSheet: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 20) {
            Rows(items: Array(Glassware.allCases.enumerated()), columns: 9, spacing: 20) { index, glass in
                let garnish = Garnish.allCases[index % Garnish.allCases.count]
                VStack(spacing: 4) {
                    DrinkIllustration(DrinkSpec(glass: glass, look: DrinkLook(colors: ["#E8A33D", "#F3CF6B"], opacity: 0.8, bubbles: index % 3 == 0, fill: 0.75),
                                                ice: [.none, .cubes, .bigCube, .crushed][index % 4], garnish: [garnish], seed: UInt64(index)))
                        .frame(width: 120, height: 168)
                    Text("\(glass.name) · \(garnish.rawValue)").font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
                }
                .frame(width: 130)
            }
            Rows(items: Array(Garnish.allCases.enumerated()), columns: 9, spacing: 20) { index, garnish in
                VStack(spacing: 4) {
                    DrinkIllustration(DrinkSpec(glass: [.rocks, .coupe, .highball][index % 3], look: DrinkLook(colors: ["#D9C9A0"], opacity: 0.5, fill: 0.7),
                                                ice: .none, garnish: [garnish], seed: UInt64(100 + index)))
                        .frame(width: 120, height: 168)
                    Text(garnish.rawValue).font(InkFont.hand(16)).foregroundStyle(theme.inkSoft)
                }
                .frame(width: 130)
            }
        }
        .padding(24)
        .frame(width: 1300)
        .background(PaperBackground())
    }
}

struct HeroSheet: View {
    var body: some View {
        HStack(spacing: 30) {
            ForEach(["espresso_martini", "white_russian", "negroni"], id: \.self) { id in
                if let recipe = Sample.catalog.recipe(id) {
                    DrinkIllustration(recipe).frame(width: 300, height: 420)
                }
            }
        }
        .padding(30)
        .background(PaperBackground())
    }
}

struct BottleSheet: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Rows(items: VesselShape.allCases, columns: 8, spacing: 24) { vessel in
            VStack(spacing: 6) {
                BottleIllustration(vessel: vessel, color: ["#C7843A", "#DCE8E4", "#C8102E", "#F2C14E", "#3B1E14"][vessel.hashValue & 3], seed: 3)
                    .frame(width: 72, height: 120)
                Text(vessel.rawValue).font(InkFont.hand(16)).foregroundStyle(theme.inkSoft)
            }
            .frame(width: 100)
        }
        .padding(30)
        .background(PaperBackground())
    }
}

struct ComponentSheet: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 18) {
                Button("跟着调") {}.buttonStyle(.ink)
                Button("记一杯") {}.buttonStyle(.inkSecondary)
                Button("稍后") {}.buttonStyle(.inkQuiet)
            }
            HStack(spacing: 4) {
                CircleChoice("清爽", selected: true) {}
                CircleChoice("酸甜", selected: false) {}
                CircleChoice("微苦", selected: true) {}
            }
            HStack(spacing: 24) {
                InkStatus(L10n.tr("材料齐了"))
                BrandMark().frame(width: 44, height: 44)
                InkStatus(L10n.tr("定稿"), mark: .bookmark)
                HandCheck().frame(width: 22, height: 22)
                HandRing(color: theme.accent).frame(width: 22, height: 22)
            }
            HandRule().frame(width: 300)
            Text("下划线强调").font(InkFont.headline()).foregroundStyle(theme.ink)
                .background(alignment: .bottom) { HandUnderline(color: theme.accent).offset(y: 6) }
            HStack {
                Text("尼格罗尼").font(InkFont.item())
                LeaderDots()
                Text("24%").font(InkFont.hand())
            }
            .foregroundStyle(theme.ink)
            .frame(width: 320)
            VStack(alignment: .leading, spacing: 8) {
                CountText("一共 {0} 杯", count: 25, numberColor: theme.accent).font(InkFont.display()).foregroundStyle(theme.ink)
                CountText("一共 {0} 杯", count: 1, numberColor: theme.ink)
                CountText("一共 {0} 杯 · 最常调 {1}", count: 8, "尼格罗尼", numberColor: theme.ink)
            }
            .font(InkFont.body(15))
            .foregroundStyle(theme.inkSoft)
            Text("草稿框").font(InkFont.body()).padding(24).background(HandFrame())
            ColorWash(hex: "#C2302B", seed: 4).frame(width: 140, height: 140)
        }
        .padding(30)
        .frame(width: 560, alignment: .leading)
        .background(PaperBackground())
    }
}

/// Keep the composer's large illustration and its small choice close-up in one review sheet.
struct GarnishCraftSheet: View {
    let focus: Bool
    @Environment(\.inkTheme) private var theme
    var body: some View {
        let samples: [Garnish] = focus ? [.saltRim, .umbrella, .passionFruit, .onion,
            .lemonWheel, .limeWedge, .olive, .grapes] : Garnish.allCases
        Rows(items: samples, columns: 4, spacing: 24) { garnish in
            let spec = DrinkSpec(glass: .rocks, look: DrinkLook(colors: ["#E9DCC1"], opacity: 0.12, fill: 0.82),
                                 ice: .bigCube, garnish: focus ? [.cherry, .grapefruitSlice, garnish] : [garnish], seed: 27)
            VStack(spacing: 4) {
                DrinkIllustration(spec).frame(width: 180, height: 252)
                DrinkCloseUp(DrinkSpec(glass: .rocks, look: spec.look, ice: .none, garnish: [garnish], seed: 27), framing: .rim)
                    .frame(width: 72, height: 72).clipShape(.circle)
                Text(garnish.name).font(InkFont.body(16)).foregroundStyle(theme.ink)
            }.frame(width: 200)
        }.padding(24).background(PaperBackground())
    }
}

struct GarnishVesselSheet: View {
    var body: some View {
        VStack(spacing: 18) {
            ForEach([Glassware.rocks, .martini, .coupe, .highball, .tiki, .shot], id: \.self) { glass in
                HStack(spacing: 12) {
                    ForEach([Garnish.saltRim, .umbrella, .passionFruit, .onion], id: \.self) { garnish in
                        VStack {
                            DrinkIllustration(DrinkSpec(glass: glass, look: DrinkLook(colors: ["#DFC98F"], opacity: 0.4, fill: 0.75), ice: .none, garnish: [garnish], seed: 21))
                                .frame(width: 170, height: 238)
                            Text(glass.name + " · " + garnish.name).font(InkFont.caption(13))
                        }.frame(width: 180)
                    }
                }
            }
        }.padding(24).background(PaperBackground())
    }
}
