import Catalog
import Foundation
import ImageIO
import Ink
import Screens
import SwiftUI

enum JournalSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("journal") { Phone(height: 2780) { JournalPreview(entries: JournalSample.entries) } },
            GallerySheet("journal-september") {
                Phone(height: 1080) { JournalPreview(entries: JournalSample.entries, month: JournalSample.at(9, 1, 12, 0)) }
            },
            // Weeks start on Sunday in every other sheet, as in the US; most of Europe starts them on Monday.
            GallerySheet("journal-week-monday") {
                Phone(height: 1080) { JournalPreview(entries: JournalSample.entries, month: JournalSample.at(9, 1, 12, 0), firstWeekday: 2) }
            },
            GallerySheet("journal-month-empty") {
                Phone(height: 1240) { JournalPreview(entries: JournalSample.entries.filter { JournalSample.month($0.date) != 10 }) }
            },
            GallerySheet("journal-empty") { Phone { JournalPreview(entries: []) } },
            GallerySheet("log-sheet") { Phone(height: 1250) { LogSheetPreview(.edit) } },
            GallerySheet("log-sheet-new") { Phone(height: 1000) { LogSheetPreview(.new) } },
            GallerySheet("log-sheet-freeform") { Phone(height: 1150) { LogSheetPreview(.freeform) } },
            GallerySheet("log-sheet-picked") { Phone(height: 960) { LogSheetPreview(.picked) } },
            GallerySheet("log-entry") { Phone(height: 930) { LogEntryPreview(entry: JournalSample.entries[1]) } },
            GallerySheet("log-entry-plain") { Phone(height: 874) { LogEntryPreview(entry: JournalSample.entries[2]) } },
            GallerySheet("log-entry-landscape") { Phone(height: 960) { LogEntryPreview(entry: JournalSample.landscape) } },
        ]
            + GallerySheet.bilingual("folio") { Phone { FolioPreview(favorites: ["negroni", "mojito", "clover_club", "gimlet"]) } }
            + GallerySheet.bilingual("folio-empty") { Phone { FolioPreview(favorites: []) } }
    }
}

struct FolioPreview: View {
    let favorites: [String]

    var body: some View {
        PersonalFolio(catalog: Sample.catalog, favorites: favorites.compactMap(Sample.catalog.recipe), creations: [], revisions: [:],
                      entries: favorites.isEmpty ? [] : JournalSample.entries, open: { _ in }, browse: {}, write: {}, log: {},
                      read: { _ in }, settings: {})
    }
}

struct JournalPreview: View {
    let entries: [LogEntry]
    /// Fixed rather than the Mac's region, so every render starts the week on the same day.
    let firstWeekday: Int
    @State var month: Date

    init(entries: [LogEntry], month: Date = Sample.date, firstWeekday: Int = 1) {
        self.entries = entries
        self.firstWeekday = firstWeekday
        _month = State(initialValue: month)
    }

    var body: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = firstWeekday
        return JournalScreen(model: .init(entries: entries, catalog: Sample.catalog, today: Sample.date),
                             month: $month, actions: .init(open: { _ in }, newEntry: {}))
            .environment(\.calendar, calendar)
    }
}

struct LogSheetPreview: View {
    enum Kind {
        /// Re-opening a catalog drink that already has a note and a photo.
        case edit
        /// Started from the journal: no drink yet, recent ones offered.
        case new
        /// Editing a drink the user named, with a long name and a landscape photo.
        case freeform
        /// The first entry ever: no recent drinks, one picked from the menu.
        case picked
    }

    let kind: Kind
    @State private var name: String
    @State private var draft: LogDraft

    init(_ kind: Kind) {
        self.kind = kind
        switch kind {
        case .edit:
            _name = State(initialValue: "")
            _draft = State(initialValue: LogDraft(
                rating: 4, note: "这次用冷萃代替胶囊咖啡，泡沫没那么厚，但咖啡味干净多了。下次加一小勺香草糖浆试试。",
                tags: ["刚刚好", "下次还调"], date: JournalSample.at(10, 10, 21, 40), photo: JournalSample.photo(.espresso)))
        case .new, .picked:
            _name = State(initialValue: "")
            _draft = State(initialValue: LogDraft(date: Sample.date))
        case .freeform:
            _name = State(initialValue: JournalSample.longName)
            _draft = State(initialValue: LogDraft(rating: 5, note: "外婆泡的青梅酒，兑苏打水加冰，意外地好喝。", tags: ["适合分享"],
                                                  date: JournalSample.at(9, 2, 22, 0), photo: JournalSample.photo(.counter)))
        }
    }

    var body: some View {
        let recent = ["gin_tonic", "espresso_martini", "negroni", "jasmine_breeze", "mojito"].compactMap(Sample.catalog.recipe)
        let model: LogSheet.Model = switch kind {
        case .edit: .init(recipe: Sample.catalog.recipe("espresso_martini"), isEditing: true, today: Sample.date)
        case .new: .init(recent: recent, today: Sample.date)
        case .freeform: .init(isEditing: true, today: Sample.date)
        case .picked: .init(recipe: Sample.catalog.recipe("negroni"), today: Sample.date)
        }
        let browse: (() -> Void)? = kind == .new || kind == .picked ? {} : nil
        LogSheet(model: model, name: $name, draft: $draft,
                 actions: .init(save: {}, cancel: {}, takePhoto: {}, choosePhoto: {}, removePhoto: {}, choose: { _ in }, browse: browse))
    }
}

struct LogEntryPreview: View {
    let entry: LogEntry

    var body: some View {
        VStack(spacing: 0) {
            NavigationBarSketch()
            LogEntryScreen(model: .init(entry: entry, recipe: entry.recipeID.flatMap(Sample.catalog.recipe)),
                           actions: .init(share: {}, edit: {}, delete: {}, openRecipe: {}))
        }
    }
}

/// ImageRenderer does not draw navigation bars; this is a sketch of the system bar the page is pushed under, not the bar itself.
private struct NavigationBarSketch: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 22) {
            Image(systemName: "chevron.left")
            Spacer()
            Image(systemName: "square.and.arrow.up")
            Image(systemName: "pencil")
        }
        .font(.system(size: 17, weight: .regular))
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 20)
        .frame(height: 44)
    }
}

// MARK: - Sample journal

@MainActor
enum JournalSample {
    /// A fixed local time, so every render shows the same dates and times.
    static func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)) ?? Sample.date
    }

    private static func entry(_ n: Int, _ recipeID: String?, _ date: Date, title: String? = nil, rating: Int, note: String,
                              tags: [String] = [], photo: PhotoScene? = nil) -> LogEntry {
        LogEntry(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!,
                 recipeID: recipeID, title: title ?? recipeID.flatMap(Sample.catalog.recipe)?.name ?? "",
                 date: date, rating: rating, note: note, tags: tags, photo: photo.map(Self.photo))
    }

    static func month(_ date: Date) -> Int { Calendar.current.component(.month, from: date) }

    static let longName = "外婆泡了三年的青梅酒兑苏打水加冰再挤半个青柠"

    /// A drink the user named, with a landscape photo and every tag circled.
    static let landscape = entry(14, nil, at(9, 2, 22, 0), title: longName, rating: 5,
                                 note: "外婆泡的青梅酒，兑苏打水加冰，意外地好喝。吧台的灯打在杯子上，拍下来像在小酒馆。",
                                 tags: ["刚刚好", "再甜一点", "下次还调", "适合分享", "淡了", "酒味重了"], photo: .counter)

    /// Newest first, roughly six weeks of a home bar.
    static let entries: [LogEntry] = [
        entry(1, "gin_tonic", at(10, 10, 20, 15), rating: 4,
              note: "周六傍晚的第一杯。汤力水换成了芬味树，气泡细很多，柠檬皮在杯口擦了一圈。", tags: ["刚刚好"]),
        entry(2, "espresso_martini", at(10, 9, 22, 40), rating: 5,
              note: "胶囊咖啡放凉了再摇，泡沫厚得能立住三颗咖啡豆。小林说比楼下酒吧的还好喝。",
              tags: ["适合分享", "下次还调"], photo: .espresso),
        entry(3, "negroni", at(10, 9, 21, 30), rating: 4,
              note: "甜味美思快见底了，比例改成 30 / 25 / 30，苦味更利落。", tags: ["刚刚好"]),
        entry(4, "jasmine_breeze", at(10, 6, 21, 10), rating: 3,
              note: "便利店的茉莉花茶太甜，下次换无糖的，柠檬多挤半个。", tags: ["再酸一点"]),
        entry(5, "cuba_libre", at(10, 3, 22, 5), rating: 3,
              note: "可乐倒多了，喝起来就是可乐。", tags: ["淡了"]),
        entry(6, "mojito", at(10, 3, 19, 45), rating: 5,
              note: "国庆在阳台调了一大壶。薄荷是菜场买的，捣得太狠有点涩，轻轻压三下就够。", tags: ["适合分享"]),
        entry(7, "margarita", at(10, 1, 20, 30), rating: 4,
              note: "第一次做盐边，只沾了半圈，喝的时候可以自己选。", tags: ["下次还调"]),
        entry(8, "white_russian", at(9, 27, 23, 10), rating: 5,
              note: "睡前一小杯，奶油打到半发，像在喝冰的提拉米苏。", tags: ["刚刚好"]),
        entry(9, "negroni", at(9, 20, 21, 0), rating: 3,
              note: "冰块太小，化得快，第二口就淡了。得买个大冰格。", tags: ["淡了"]),
        entry(10, "daiquiri", at(9, 13, 20, 40), rating: 4,
              note: "糖浆 15 ml 刚好，摇到雪克杯外面结了一层霜。", tags: ["刚刚好", "下次还调"]),
        entry(11, "tequila_sunrise", at(9, 6, 21, 20), rating: 4,
              note: "红石榴糖浆顺着吧勺慢慢倒，分层成功了！", tags: ["适合分享"], photo: .sunrise),
        entry(12, nil, at(9, 2, 22, 0), title: "青梅酒兑苏打", rating: 4,
              note: "外婆泡的青梅酒，兑苏打水加冰，意外地好喝。"),
        entry(13, "negroni", at(8, 29, 21, 15), rating: 4,
              note: "第一次在家调尼格罗尼，三样各一份，没想到这么简单。"),
    ]

    // MARK: Sample photos

    enum PhotoScene {
        case espresso, sunrise
        /// Shot sideways along the bar top.
        case counter

        var size: CGSize { self == .counter ? CGSize(width: 400, height: 300) : CGSize(width: 300, height: 400) }
    }

    private static var photoCache: [PhotoScene: Data] = [:]

    /// A soft, warm "phone photo" of the drink, rendered once and encoded as JPEG like a real picture would be.
    static func photo(_ scene: PhotoScene) -> Data {
        if let cached = photoCache[scene] { return cached }
        let renderer = ImageRenderer(content: PhotoSceneView(scene: scene))
        renderer.scale = 2
        let data = NSMutableData()
        if let image = renderer.cgImage, let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            CGImageDestinationFinalize(destination)
        }
        photoCache[scene] = data as Data
        return data as Data
    }
}

/// Stand-in for a user's photo: a drink on a bar top under warm light, slightly out of focus.
private struct PhotoSceneView: View {
    let scene: JournalSample.PhotoScene

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#3A2418"), Color(hex: "#160D09")], startPoint: .top, endPoint: .bottom)
            bokeh
            LinearGradient(colors: [Color(hex: "#5A3622"), Color(hex: "#24150D")], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
                .frame(maxHeight: .infinity, alignment: .bottom)
            Group {
                Ellipse().fill(.black.opacity(0.45)).frame(width: 130, height: 18).blur(radius: 6).position(x: 150, y: 318)
                switch scene {
                case .espresso: coupe
                case .sunrise, .counter: highball
                }
            }
            // The portrait scene, moved to sit right of centre in the wider frame.
            .offset(scene == .counter ? CGSize(width: 70, height: -100) : .zero)
            Image(decorative: PaperGrain.dark, scale: 2).resizable(resizingMode: .tile).blendMode(.screen).opacity(0.18)
        }
        .frame(width: scene.size.width, height: scene.size.height)
        .blur(radius: 0.5)
        .clipped()
    }

    private var bokeh: some View {
        Canvas { context, size in
            var random = InkRandom(seed: scene == .espresso ? 3 : scene == .sunrise ? 8 : 5)
            for _ in 0..<26 {
                let r = random.value(6...22)
                let p = CGPoint(x: random.value(0...size.width), y: random.value(10...220))
                context.opacity = Double(random.value(0.12...0.45))
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                             with: .color(Color(hex: random.value(0...1) > 0.3 ? "#F4B860" : "#F8E2B0")))
            }
        }
        .blur(radius: 7)
    }

    private var coupe: some View {
        let bowl = Path { p in
            p.move(to: CGPoint(x: 62, y: 168))
            p.addCurve(to: CGPoint(x: 150, y: 236), control1: CGPoint(x: 66, y: 214), control2: CGPoint(x: 110, y: 236))
            p.addCurve(to: CGPoint(x: 238, y: 168), control1: CGPoint(x: 190, y: 236), control2: CGPoint(x: 234, y: 214))
            p.closeSubpath()
        }
        return ZStack {
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.08)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 6, height: 80).position(x: 150, y: 274)
            Ellipse().fill(.white.opacity(0.1)).overlay { Ellipse().stroke(.white.opacity(0.35), lineWidth: 1.2) }
                .frame(width: 98, height: 16).position(x: 150, y: 314)
            bowl.fill(LinearGradient(colors: [Color(hex: "#4A2A18"), Color(hex: "#1B0E08")], startPoint: .top, endPoint: .bottom))
            Ellipse().fill(LinearGradient(colors: [Color(hex: "#E2C49A"), Color(hex: "#B98B5C")], startPoint: .top, endPoint: .bottom))
                .frame(width: 172, height: 24).position(x: 150, y: 170)
            ForEach(0..<3) { i in
                Ellipse().fill(Color(hex: "#2B150B")).frame(width: 13, height: 8)
                    .rotationEffect(.degrees(Double(i) * 50 - 30))
                    .position(x: 136 + CGFloat(i) * 12, y: 168 + CGFloat(i % 2) * 3)
            }
            Ellipse().stroke(.white.opacity(0.55), lineWidth: 1.4).frame(width: 178, height: 26).position(x: 150, y: 168)
            Path { p in
                p.move(to: CGPoint(x: 80, y: 182))
                p.addQuadCurve(to: CGPoint(x: 116, y: 222), control: CGPoint(x: 86, y: 212))
            }
            .stroke(.white.opacity(0.45), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .blur(radius: 1)
        }
    }

    private var highball: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [Color(hex: "#F6A23A"), Color(hex: "#F08A2C"), Color(hex: "#C4202E")], startPoint: .top, endPoint: .bottom))
                .frame(width: 96, height: 170).position(x: 150, y: 232)
            ForEach(0..<4) { i in
                RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.18))
                    .overlay { RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.35), lineWidth: 1) }
                    .frame(width: 34, height: 30)
                    .rotationEffect(.degrees(Double(i) * 17 - 20))
                    .position(x: 130 + CGFloat(i % 2) * 38, y: 170 + CGFloat(i) * 28)
            }
            RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.4), lineWidth: 1.6)
                .frame(width: 104, height: 196).position(x: 150, y: 222)
            Circle().fill(Color(hex: "#F7B23B")).overlay { Circle().stroke(Color(hex: "#FBE3A1"), lineWidth: 3).padding(3) }
                .frame(width: 46, height: 46).position(x: 196, y: 128)
            Rectangle().fill(.white.opacity(0.35)).frame(width: 4, height: 150).blur(radius: 1).position(x: 112, y: 228)
        }
    }
}
