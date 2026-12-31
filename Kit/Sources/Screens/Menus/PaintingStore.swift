import CoreGraphics
import Foundation
import ImageIO
import Ink
import UniformTypeIdentifiers

/// Finished paintings, kept between launches so a menu opens with its picture on it. They are only copies: the system may
/// clear them whenever it needs the room, and the next look paints them again.
struct PaintingStore: Sendable {
    let folder: URL
    /// In bytes. What was not looked at for longest goes first.
    var limit = 96_000_000

    /// On this device only. A page is painted by the app that is installed: another build may hold its brushes differently, so
    /// it starts a folder of its own and the old one goes.
    static let shared: PaintingStore? = {
        #if os(iOS)
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let home = caches.appending(path: "Paintings", directoryHint: .isDirectory), app = Bundle.main
        let made = (try? app.bundleURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        let build = "\(app.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0")-\(Int(made.timeIntervalSince1970))"
        for old in (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent != build {
            try? FileManager.default.removeItem(at: old)
        }
        return PaintingStore(folder: home.appending(path: build, directoryHint: .isDirectory))
        #else
        return nil
        #endif
    }()

    private struct Mark: Codable { let drink: Int, center: CGPoint, size: CGSize, type: Double, angle: Double, color: [Double] }
    private struct Saved: Codable { let image: Data, marks: [Mark], plates: [CGRect], horizon: Double, spare: Double }

    private func url(_ name: String) -> URL { folder.appending(path: name + ".painting") }

    func print(_ name: String) async -> MenuPrint? {
        await Task.detached(priority: .userInitiated) { read(name) }.value
    }

    func keep(_ print: MenuPrint, as name: String) {
        Task.detached(priority: .utility) { write(print, as: name) }
    }

    func read(_ name: String) -> MenuPrint? {
        let url = url(name)
        guard let data = try? Data(contentsOf: url), let saved = try? PropertyListDecoder().decode(Saved.self, from: data),
              let source = CGImageSourceCreateWithData(saved.image as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let easel = PigmentEasel(width: image.width, tall: Double(image.height) / Double(image.width)), easel.height == image.height else { return nil }
        easel.page.interpolationQuality = .none
        PigmentEasel.put(image, in: CGRect(x: 0, y: 0, width: PigmentEasel.across, height: easel.tall), on: easel.page)
        guard let sheet = easel.finish() else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: url.path)
        return MenuPrint(sheet: sheet, marks: saved.marks.map {
            .init(drink: $0.drink, center: $0.center, size: $0.size, type: $0.type, angle: $0.angle, color: RGB(r: $0.color[0], g: $0.color[1], b: $0.color[2]))
        }, plates: saved.plates, horizon: saved.horizon, spare: saved.spare)
    }

    func write(_ print: MenuPrint, as name: String) {
        let image = NSMutableData()
        guard let sheet = print.sheet, let file = CGImageDestinationCreateWithData(image, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, sheet.image, nil)
        guard CGImageDestinationFinalize(file) else { return }
        let saved = Saved(image: image as Data, marks: print.marks.map {
            Mark(drink: $0.drink, center: $0.center, size: $0.size, type: $0.type, angle: $0.angle, color: [$0.color.r, $0.color.g, $0.color.b])
        }, plates: print.plates, horizon: print.horizon, spare: print.spare)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(saved) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: url(name), options: .atomic)
        trim()
    }

    private func trim() {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []).compactMap { url in
            (try? url.resourceValues(forKeys: keys)).map { (url: url, seen: $0.contentModificationDate ?? .distantPast, size: $0.fileSize ?? 0) }
        }
        var total = files.reduce(0) { $0 + $1.size }
        for file in files.sorted(by: { $0.seen < $1.seen }) where total > limit {
            try? FileManager.default.removeItem(at: file.url)
            total -= file.size
        }
    }
}
