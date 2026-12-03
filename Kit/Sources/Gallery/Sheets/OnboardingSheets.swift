import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum OnboardingSheets {
    @MainActor static var all: [GallerySheet] {
        [
            // The app takes the age from the system region; sheets pass it, so the Mac's region never changes a render.
            GallerySheet("welcome") { Phone { WelcomeScreen(drinkingAge: 18, actions: .init(start: {})) } },
            GallerySheet("welcome-21") { Phone { WelcomeScreen(drinkingAge: 21, actions: .init(start: {})) } },
            // The US launch, and a script other than Chinese or Latin: the same brand signature keeps its place.
            GallerySheet("welcome-21-en", language: "en") { Phone { WelcomeScreen(drinkingAge: 21, actions: .init(start: {})) } },
            GallerySheet("welcome-ja", language: "ja") { Phone { WelcomeScreen(drinkingAge: 20, actions: .init(start: {})) } },
            // No number where the region is unknown or sets the age by state; in most languages the longest copy.
            GallerySheet("welcome-any-age") { Phone { WelcomeScreen(drinkingAge: nil, actions: .init(start: {})) } },
            // iPhone SE: 375 × 667, with the longest copy.
            GallerySheet("welcome-se") {
                Phone(height: 667) { WelcomeScreen(drinkingAge: nil, actions: .init(start: {})).padding(.horizontal, 13.5) }
            },
            GallerySheet("welcome-se-en", language: "en") {
                Phone(height: 667) { WelcomeScreen(drinkingAge: nil, actions: .init(start: {})).padding(.horizontal, 13.5) }
            },
            // Large-text sheets check structure (pinned button, smaller drawing, fewer columns). The renderer runs on
            // macOS, which does not scale custom fonts with Dynamic Type, so check text size on a device.
            GallerySheet("welcome-ax") { Phone { WelcomeScreen(drinkingAge: nil, actions: .init(start: {})).dynamicTypeSize(.accessibility3) } },
            GallerySheet("picker") { Phone { PickerPreview() } },
            GallerySheet("picker-empty") { Phone { PickerPreview(selection: []) } },
            // The first taps on a 375 pt phone: circled, but nothing to make yet. The bar must stay on one line.
            GallerySheet("picker-se") { Phone(height: 667) { PickerPreview(selection: ["soda_water", "orange_juice"]).padding(.horizontal, 13.5) } },
            GallerySheet("picker-search") { Phone { PickerPreview(query: "金") } },
            GallerySheet("picker-notfound") { Phone { PickerPreview(query: "桂花酿") } },
            GallerySheet("picker-long") { Phone { PickerPreview(model: OnboardingSample.longModel, selection: ["gin_x", "gin"]) } },
            // A cabinet holding things no shelf shows: a scanned bottle and a custom ingredient.
            GallerySheet("picker-extras") {
                Phone { PickerPreview(model: OnboardingSample.cabinetModel, selection: OnboardingSample.cabinet) }
            },
            GallerySheet("picker-ax") { Phone { PickerPreview().dynamicTypeSize(.accessibility3) } },
            GallerySheet("scan-review") { Phone { ScanReviewPreview(candidates: OnboardingSample.candidates) } },
            GallerySheet("scan-rejected") {
                Phone { ScanReviewPreview(candidates: OnboardingSample.candidates, removed: ["london_dry_gin", "sweet_vermouth", "triple_sec"]) }
            },
            GallerySheet("scan-owned") { Phone { ScanReviewPreview(candidates: OnboardingSample.owned) } },
            GallerySheet("scan-six") { Phone { ScanReviewPreview(candidates: OnboardingSample.sixBottles) } },
            GallerySheet("scan-all-removed") {
                Phone { ScanReviewPreview(candidates: OnboardingSample.sixBottles, removed: Set(OnboardingSample.sixBottles.map(\.id))) }
            },
            GallerySheet("scan-long") { Phone { ScanReviewPreview(candidates: OnboardingSample.longCandidates) } },
            GallerySheet("scan-scanning") { Phone { ScanReviewPreview(candidates: [], isScanning: true) } },
            GallerySheet("scan-empty") { Phone { ScanReviewPreview(candidates: []) } },
            GallerySheet("scan-photo-se") { Phone(height: 667) { ScanReviewPreview(candidates: [], isScanning: true, photo: OnboardingSample.photo) } },
            GallerySheet("custom-blank") { Phone { CustomIngredientPreview(name: "") } },
            GallerySheet("custom-ingredient") { Phone { CustomIngredientPreview(name: "桂花金酒") } },
            GallerySheet("custom-twin") { Phone { CustomIngredientPreview(name: "金酒") } },
            GallerySheet("custom-unlinked") { Phone { CustomIngredientPreview(name: "自制桂花蜜", kind: .syrup) } },
            // Two-character terms tie; the one at the end names the thing.
            GallerySheet("custom-syrup") { Phone { CustomIngredientPreview(name: "自制咖啡糖浆") } },
        ]
        // The photo in the viewfinder while it is read; the cloud's bottles, sure, unsure, of no known kind and already
        // at home; a service failure with retry; a completed reading with no bottles.
        + GallerySheet.bilingual("scan-photo") { Phone { ScanReviewPreview(candidates: [], isScanning: true, photo: OnboardingSample.photo) } }
        + GallerySheet.bilingual("scan-cloud") { Phone { ScanReviewPreview(candidates: OnboardingSample.cloud) } }
        + GallerySheet.bilingual("scan-failed") {
            Phone {
                ScanReviewPreview(candidates: [], note: L10n.tr("识别服务暂时不可用，请稍后重试。"), canRetry: true)
            }
        }
        + GallerySheet.bilingual("scan-empty-cloud") { Phone { ScanReviewPreview(candidates: [], canRetry: true) } }
        // A first cabinet: quick-start sets with what each would add; then one set circled, the others counting on from it.
        + GallerySheet.bilingual("picker-start") { Phone { PickerPreview(model: OnboardingSample.model(eastAsia: false, starting: true), selection: []) } }
        + GallerySheet.bilingual("picker-start-picked") {
            Phone {
                PickerPreview(model: OnboardingSample.model(eastAsia: false, starting: true),
                              selection: Set(PickerPreset.defaults(catalog: Sample.catalog, eastAsia: false)[0].items))
            }
        }
        + [GallerySheet("picker-start-asia") { Phone { PickerPreview(model: OnboardingSample.model(eastAsia: true, starting: true), selection: []) } }]
        // Bringing a cabinet over: what to do, reading the first screenshot, the review with a line not recognised,
        // nothing read; a list pasted into search.
        + GallerySheet.bilingual("import-start") { Phone { ImportReviewPreview(stage: .start) } }
        + GallerySheet.bilingual("import-reading") { Phone { ImportReviewPreview(stage: .reading, photo: OnboardingSample.screenshot) } }
        + GallerySheet.bilingual("import-review") { Phone(height: 1200) { ImportReviewPreview(stage: .done, candidates: OnboardingSample.imported,
                                                                                        unread: ["Agave Nectar", "Bittermens Xocolatl Mole"]) } }
        + GallerySheet.bilingual("import-empty") { Phone { ImportReviewPreview(stage: .done) } }
        + GallerySheet.bilingual("picker-list") {
            Phone { PickerPreview(model: OnboardingSample.model(eastAsia: false), query: "Tanqueray, Campari, limes, simple syrup") }
        }
        // Outside East Asia: an American home bar's shelves, fresh citrus, no baijiu or corner-store row.
        + GallerySheet.bilingual("picker-us") {
            Phone(height: 1500) { PickerPreview(model: OnboardingSample.model(eastAsia: false), selection: OnboardingSample.american) }
        }
    }
}

enum OnboardingSample {
    /// A first-timer's cabinet: a few spirits, the usual mixers.
    static let selection: Set<IngredientID> = ["gin", "white_rum", "campari", "lime_juice", "soda_water", "tonic_water", "cola",
                                               "simple_syrup", "mint", "jasmine_tea"]

    static func makeable(_ owned: Set<IngredientID>) -> Int {
        Matcher(catalog: Sample.catalog).matchAll(pantry: Pantry(owned: owned)).filter(\.canMake).count
    }

    // MARK: Cabinet beyond the shelves

    static let homemade = Ingredient(id: "custom_qingmei", name: "自泡青梅酒", nameEn: "", kind: .liqueur,
                                     vessel: .squatBottle, color: "#C5D86D")

    static let cabinet: Set<IngredientID> = selection.union(["london_dry_gin", homemade.id])

    static var cabinetModel: IngredientPickerScreen.Model {
        let catalog = Catalog(ingredients: Array(Sample.catalog.ingredients.values) + [homemade], products: [], recipes: [])
        return .init(title: "添加到酒柜",
                     groups: PickerGroup.defaultGroups(catalog: catalog, eastAsia: true), catalog: catalog, confirmTitle: "放进酒柜")
    }

    /// The picker as the app opens it, with one market's shelves. Make it while the sheet's language is set.
    static func model(eastAsia: Bool, starting: Bool = false) -> IngredientPickerScreen.Model {
        .init(title: L10n.tr("添加到酒柜"),
              groups: PickerGroup.defaultGroups(catalog: Sample.catalog, eastAsia: eastAsia), catalog: Sample.catalog,
              confirmTitle: L10n.tr("放进酒柜"), emptyConfirmTitle: starting ? nil : L10n.tr("清空酒柜"),
              presets: starting ? PickerPreset.defaults(catalog: Sample.catalog, eastAsia: eastAsia) : [])
    }

    /// A first American cabinet: a few bottles, fresh limes, the usual mixers.
    static let american: Set<IngredientID> = ["vodka", "bourbon", "tequila", "triple_sec", "lime", "simple_syrup", "soda_water", "ginger_beer"]

    static var candidates: [ScanCandidate] {
        let catalog = Sample.catalog
        return [
            ScanCandidate(ingredient: catalog["london_dry_gin"]!, brand: "孟买蓝宝石", evidence: "BOMBAY SAPPHIRE · LONDON DRY", alreadyOwned: false),
            ScanCandidate(ingredient: catalog["sweet_vermouth"]!, brand: "马天尼红威末", evidence: "MARTINI ROSSO", alreadyOwned: false),
            ScanCandidate(ingredient: catalog["triple_sec"]!, brand: "君度", evidence: "COINTREAU", alreadyOwned: false),
            ScanCandidate(ingredient: catalog["campari"]!, brand: "金巴利", evidence: "CAMPARI · MILANO", alreadyOwned: true),
        ]
    }

    /// Six compact results, including the long localized names returned by cloud recognition.
    static var sixBottles: [ScanCandidate] {
        let bottles: [(IngredientID, String)] = [
            ("irish_whiskey", "Jameson 尊美醇 爱尔兰威士忌"),
            ("white_rum", "Havana Club 哈瓦纳俱乐部 3年白朗姆"),
            ("blanco_tequila", "Olmeca 奥美加 银龙舌兰"),
            ("london_dry_gin", "Tanqueray 添加利 伦敦干金酒"),
            ("triple_sec", "Cointreau 君度 橙味利口酒"),
            ("campari", "Campari 金巴利")
        ]
        return bottles.map { id, brand in
            ScanCandidate(ingredient: Sample.catalog[id], brand: brand, evidence: "Original label text", alreadyOwned: false)
        }
    }

    /// Every bottle in the photo is already at home.
    static var owned: [ScanCandidate] {
        let catalog = Sample.catalog
        return [
            ScanCandidate(ingredient: catalog["campari"]!, brand: "金巴利", evidence: "CAMPARI · MILANO", alreadyOwned: true),
            ScanCandidate(ingredient: catalog["gin"]!, brand: "孟买蓝宝石", evidence: "BOMBAY SAPPHIRE", alreadyOwned: true),
        ]
    }

    /// What the cloud reads off one photo: a sure bottle, an unsure one, one of no kind the catalog knows, one at home.
    static var cloud: [ScanCandidate] {
        let catalog = Sample.catalog
        return [
            ScanCandidate(id: "cloud-0", ingredient: catalog["triple_sec"], brand: "Cointreau", evidence: "COINTREAU L'UNIQUE 40%",
                          alreadyOwned: false),
            ScanCandidate(id: "cloud-1", ingredient: catalog["sweet_vermouth"], brand: "Martini Rosso", evidence: "MARTINI · RIS…",
                          alreadyOwned: false, needsReview: true),
            ScanCandidate(id: "cloud-2", ingredient: nil, brand: "Bittermens Xocolatl Mole", evidence: "BITTERMENS XOCOLATL MOLE BITTERS",
                          alreadyOwned: false, needsReview: true),
            ScanCandidate(id: "cloud-3", ingredient: catalog["campari"], brand: "Campari", evidence: "CAMPARI · MILANO", alreadyOwned: true),
        ]
    }

    /// Another app's cabinet as read: a bottle by brand, one only as far as its kind, one at home, fruit, a vermouth.
    static var imported: [ScanCandidate] {
        let catalog = Sample.catalog
        return [
            ScanCandidate(id: "london_dry_gin|tanqueray_london_dry", ingredient: catalog["london_dry_gin"], brand: L10n.tr("添加利"),
                          evidence: "Tanqueray London Dry Gin", alreadyOwned: false),
            ScanCandidate(id: "vodka|", ingredient: catalog["vodka"], brand: nil, evidence: "Hometown Craft Vodka", alreadyOwned: false,
                          needsReview: true),
            ScanCandidate(id: "campari|campari", ingredient: catalog["campari"], brand: nil, evidence: "Campari", alreadyOwned: true),
            ScanCandidate(id: "sweet_vermouth|carpano_antica", ingredient: catalog["sweet_vermouth"], brand: L10n.tr("卡帕诺"),
                          evidence: "Carpano Antica Formula", alreadyOwned: false),
            ScanCandidate(id: "lime|", ingredient: catalog["lime"], brand: nil, evidence: "Limes", alreadyOwned: false),
        ]
    }

    /// A stand-in screenshot of a list app's cabinet.
    @MainActor static var screenshot: Image {
        let page = VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: "My Bar").font(.system(size: 26, weight: .bold))
            ForEach(["Tanqueray London Dry Gin", "Hometown Craft Vodka", "Campari", "Carpano Antica Formula", "Limes", "Agave Nectar"],
                    id: \.self) { line in
                Text(verbatim: line).font(.system(size: 15))
                Rectangle().fill(Color.gray.opacity(0.25)).frame(height: 1)
            }
        }
        .padding(18)
        .frame(width: 200, height: 360, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        return renderer.cgImage.map { Image(decorative: $0, scale: 2) } ?? Image(systemName: "photo")
    }

    /// A stand-in photo of two bottles on a dark counter, as a phone would take it.
    @MainActor static var photo: Image {
        let scene = ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.32, green: 0.25, blue: 0.2), Color(red: 0.12, green: 0.1, blue: 0.09)],
                           startPoint: .top, endPoint: .bottom)
            HStack(alignment: .bottom, spacing: -6) {
                BottleIllustration(vessel: .squatBottle, color: "#E8A33D", seed: 3).frame(width: 70, height: 116)
                BottleIllustration(vessel: .slimBottle, color: "#8E2A22", seed: 9).frame(width: 64, height: 140)
            }
            .padding(.bottom, 18)
        }
        .frame(width: 200, height: 230)
        .environment(\.inkTheme, .day)
        let renderer = ImageRenderer(content: scene)
        renderer.scale = 2
        return renderer.cgImage.map { Image(decorative: $0, scale: 2) } ?? Image(systemName: "photo")
    }

    // MARK: Long names

    /// A copy of a catalog ingredient under a long name, to see how labels cope.
    static func renamed(_ base: IngredientID, _ name: String) -> Ingredient {
        let b = Sample.catalog[base]!
        return Ingredient(id: IngredientID(base.rawValue + "_x"), name: name, nameEn: b.nameEn, kind: b.kind, vessel: b.vessel, color: b.color)
    }

    static let longNames = [renamed("gin", "接骨木花风味金酒"), renamed("campari", "意大利开胃苦味利口酒"), renamed("cola", "零度可口可乐"),
                            renamed("triple_sec", "君度橙酒Cointreau")]

    static var longModel: IngredientPickerScreen.Model {
        let catalog = Catalog(ingredients: Array(Sample.catalog.ingredients.values) + longNames, products: [], recipes: [])
        let shelf = PickerGroup(title: "基酒", english: "Spirits", items: longNames + ["gin", "vodka"].compactMap { catalog[$0] })
        return .init(title: "添加到酒柜", groups: [shelf], catalog: catalog,
                     confirmTitle: "放进酒柜")
    }

    static var longCandidates: [ScanCandidate] {
        [
            ScanCandidate(ingredient: longNames[0], brand: "亨利爵士限量版金酒", evidence: "HENDRICK'S · MIDSUMMER SOLSTICE · LIMITED RELEASE",
                          alreadyOwned: false),
            ScanCandidate(ingredient: Sample.catalog["sweet_vermouth"]!, brand: "马天尼红威末", evidence: "MARTINI ROSSO", alreadyOwned: false),
        ]
    }
}

struct PickerPreview: View {
    var model = OnboardingSample.model(eastAsia: true)
    var query = ""
    @State var selection = OnboardingSample.selection

    var body: some View {
        IngredientPickerScreen(
            model: model,
            selection: $selection,
            preview: OnboardingSample.makeable,
            actions: .init(done: {}, takePhoto: {}, choosePhoto: {}, custom: { _ in }, cancel: {},
                           reportMissing: { _ in }, importBar: {}, importList: { _ in }),
            initialQuery: query
        )
    }
}

struct ScanReviewPreview: View {
    let candidates: [ScanCandidate]
    var isScanning = false
    var photo: Image?
    var note: String?
    var canRetry = false
    var removed: Set<ScanCandidate.ID> = []

    var body: some View {
        ScanReviewScreen(
            model: .init(candidates: candidates, isScanning: isScanning, photo: photo, note: note, canRetry: canRetry),
            actions: .init(confirm: { _ in }, retake: {}, addManually: {}, cancel: {}),
            removed: removed
        )
    }
}

struct ImportReviewPreview: View {
    let stage: ImportReviewScreen.Stage
    var photo: Image?
    var candidates: [ScanCandidate] = []
    var unread: [String] = []

    var body: some View {
        ImportReviewScreen(model: .init(stage: stage, photo: photo, candidates: candidates, unread: unread),
                           actions: .init(chooseScreenshots: {}, paste: {}, confirm: { _ in }, pickIngredient: { _, _ in }, cancel: {}))
    }
}

struct CustomIngredientPreview: View {
    let catalog: Catalog
    let parentQuery: String
    @State private var draft: CustomIngredientDraft

    init(name: String, kind: IngredientKind = .spirit, catalog: Catalog = Sample.catalog, parentQuery: String = "") {
        var draft = CustomIngredientDraft(suggesting: name, catalog: catalog)
        if draft.parent == nil { draft.kind = kind }
        _draft = State(initialValue: draft)
        self.catalog = catalog
        self.parentQuery = parentQuery
    }

    var body: some View {
        CustomIngredientScreen(model: .init(catalog: catalog), draft: $draft,
                               actions: .init(save: {}, cancel: {}, useExisting: { _ in }), parentQuery: parentQuery)
    }
}
