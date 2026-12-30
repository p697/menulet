import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 铜版. A plate from an old herbal: light and dark are only thinner and thicker lines, coloured by hand afterwards.

enum EngravingSheet: PictureSheet {
    static let ground = RGB(hex: "#EFE2C4"), night = false
    nonisolated private static let ink = RGB(hex: "#2A1C12"), face = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("HoeflerText-Regular"))

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let size = face.size(fitting: credit.title, width: 392, most: 52 * credit.scale, least: 28 * credit.scale)
        let tall = face.extent(of: credit.title, size: size, width: 392).height, line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: 15, width: 392).height
        return PictureHeading(height: 18 + tall + line, usual: 98, view: AnyView(
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: 15)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24).padding(.top, 18)
        ))
    }

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        var rows = MenuPigments.Rows(top: shape.head * 1080 + 24, bottom: (shape.height - shape.tail) * 1080 - 30, caption: 0)
        let line = 46.0
        rows.caption = (rows.wraps(drinks, type: line) ? 2.3 : 1.2) * line + 26
        let places = rows.stand(drinks, cups, mirrored: shape.mirrored)
        let easel = PigmentEasel(width: shape.width, tall: shape.height)
        for place in places {
            easel.map { PigmentEasel.put(cups[place.drink].image, in: place.picture(cups[place.drink]), on: $0.page) }
        }
        return MenuPrint(sheet: easel?.finish(), marks: places.map {
            MenuPigments.mark($0.drink, x: $0.x, y: $0.foot + 10 + (rows.caption - 26) / 2, width: $0.cell - 16, height: rows.caption - 26, type: line, color: ink)
        }, plates: places.map { $0.plate(cups[$0.drink]) })
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { scene.name($0, face) }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#EFE2C4")
        pen.glass(39, 36, 2.1, "#D8402C", line: "#2A1C12")
    }
}
