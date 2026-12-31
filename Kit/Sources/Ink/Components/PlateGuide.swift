import CoreGraphics
import Foundation
import ImageIO

/// What was measured on the print of a drink, for a hand that draws it again: where the liquid is, which colours it has, and
/// whether foam stands over the rim like a cloud. Everything in shares of the whole picture.
public struct PlateGuide: Sendable {
    private let key: String
    /// The mouth of the glass.
    public let rim: CGRect
    /// The colours of the liquid alone, from its surface to its floor.
    public let colours: [RGB]
    public let isOpaque: Bool
    /// White foam higher than the glass, on white paper: nothing in the picture itself says where it ends.
    public var crowned: Bool { Self.crowns.contains(key) }
    /// The two of all prints with foam enough over their rim. Cream and crushed ice have shadows to go by.
    static let crowns: Set<String> = ["ramos_gin_fizz", "bourbon_lift"]

    public init?(_ key: String) {
        guard let rest = PaintRest.all[key], rest.rim.count > 3 else { return nil }
        self.key = key
        rim = CGRect(x: rest.rim[0] - rest.rim[2], y: rest.rim[1] - rest.rim[3], width: rest.rim[2] * 2, height: rest.rim[3] * 2)
        colours = rest.colours
        isOpaque = rest.isOpaque
    }

    /// The same picture with only the liquid covered: no glass, no foot, and nothing that lies on the rim.
    func liquid() -> CGImage? {
        guard let cut = PaintCut.all[key], let surface = cut.profile.first, let floor = cut.profile.last, surface.count > 3,
              let url = Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/pour"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil), let matte = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let page = PigmentEasel.canvas(matte.width, matte.height, scale: 1) else { return nil }
        PigmentEasel.put(matte, in: CGRect(x: 0, y: 0, width: matte.width, height: matte.height), on: page)
        guard var film = PigmentEasel.pixels(page) else { return nil }
        let unit = 100 / Double(film.width), arch = max(0.6, surface[1] * surface[3])
        for y in 0..<film.height {
            let row = (Double(y) + 0.5) * unit, half = cut.halfWidth(at: row) + 0.8, middle = cut.middle(at: row)
            for x in 0..<film.width {
                let i = (y * film.width + x) * 4, away = (Double(x) + 0.5) * unit - middle
                // The far half of the surface lies higher than the drink begins.
                let up = min(1, away * away / (surface[1] * surface[1])), top = surface[0] - arch * (1 - up).squareRoot()
                let wet = row > top && row < floor[0] + 0.8 && abs(away) < half && film.bytes[i] > 127 && film.bytes[i + 2] < 128
                for k in 0..<4 { film.bytes[i + k] = wet ? 255 : 0 }
            }
        }
        return PigmentEasel.image(film)
    }
}
