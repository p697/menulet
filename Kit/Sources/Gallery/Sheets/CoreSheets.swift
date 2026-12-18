import Catalog
import Engine
import Ink
import SwiftUI

/// Illustration and component sheets.
enum CoreSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("drinks") { DrinkSheet() },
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
            PortraitLight(hex: "#C2302B").frame(width: 140, height: 140)
        }
        .padding(30)
        .frame(width: 560, alignment: .leading)
        .background(PaperBackground())
    }
}
