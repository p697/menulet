import Catalog
import CoreGraphics
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct RecipeBoardTests {
    /// Every recipe at the heights the share card gives a board: just its comfortable height above the steps, or all
    /// the room when the steps make way. Nothing leaves the board, no label runs into another thing, and an amount
    /// may only graze a corner of what is near it.
    @Test(arguments: ["zh-Hans", "en"])
    func everyRecipeIsSetOutClearly(_ language: String) {
        InkFonts.register()
        L10n.$override.withValue(language) {
            for recipe in Catalog.shared.recipes {
                let board = RecipeBoard(recipe, catalog: .shared)
                for height in [board.comfortableHeight, 340] {
                    let size = CGSize(width: 332, height: height)
                    let plan = RecipeBoard.Plan(size: size, drink: board.drink, left: board.left, right: board.right)
                    let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -1)
                    for side in [plan.placed.prefix(board.left.count), plan.placed.suffix(board.right.count)] {
                        let ends = side.map(\.arrow.end.y)
                        #expect(zip(ends, ends.dropFirst()).allSatisfy { $0.1 > $0.0 }, "\(recipe.id) at \(Int(height)): crossed arrowheads")
                    }
                    for placed in plan.placed {
                        let name = "\(recipe.id) at \(Int(height)): \(placed.item.label)"
                        #expect(bounds.contains(placed.drawn) && bounds.contains(placed.label), "\(name)")
                        #expect(placed.amount.map(bounds.contains) ?? placed.item.amount.isEmpty, "\(name)")
                        #expect(placed.covered <= 0.04, "\(name) amount covers \(placed.covered)")
                        for other in plan.placed where other.id != placed.id {
                            let hit = placed.label.intersection(other.drawn).union(placed.label.intersection(other.label))
                            #expect(hit.isNull || hit.width * hit.height <= 2, "\(name) runs into \(other.item.label)")
                        }
                    }
                }
            }
        }
    }

    @Test func everyThingGoesOnTheBoardOnceTheBaseLargestAndTheSidesEven() throws {
        let catalog = Catalog.shared
        for recipe in catalog.recipes {
            let board = RecipeBoard(recipe, catalog: catalog)
            let items = board.left + board.right
            let ice = recipe.workingIce != nil
            #expect(items.count == recipe.items.filter { catalog[$0.ingredient] != nil }.count + (ice ? 1 : 0), "\(recipe.id)")
            #expect(abs(board.left.count - board.right.count) <= 1, "\(recipe.id)")
            #expect(items.filter { $0.emphasis == .prominent }.count <= 1, "\(recipe.id)")
            if ice { #expect(board.right.last?.id == "ice", "\(recipe.id)") }
        }
        let margarita = RecipeBoard(try #require(catalog.recipe("margarita")), catalog: catalog)
        #expect(margarita.left.last?.label == catalog["tequila"]?.name && margarita.left.last?.emphasis == .prominent)
    }

    @Test func longNamesBreakEvenlyAndShortOnesStayWhole() {
        InkFonts.register()
        L10n.$override.withValue("en") {
            let face = InkFont.nameFace, size = RecipeBoard.Lettering.labelSize
            #expect(RecipeBoard.Lettering.lines(of: "Worcestershire Sauce", face: face, size: size, width: 86) == "Worcestershire\nSauce")
            #expect(RecipeBoard.Lettering.lines(of: "Gin", face: face, size: size, width: 86) == "Gin")
        }
        L10n.$override.withValue("zh-Hans") {
            let face = InkFont.nameFace, size = RecipeBoard.Lettering.labelSize
            #expect(RecipeBoard.Lettering.lines(of: "圣哲曼接骨木花利口酒", face: face, size: size, width: 86) == "圣哲曼接骨\n木花利口酒")
            #expect(RecipeBoard.Lettering.lines(of: "金酒", face: face, size: size, width: 86) == "金酒")
        }
    }

    /// The board sets fresh things close by what `drawn` says they cover, so it must hold every drawing and its shadow.
    @Test func produceBoundsHoldEachDrawing() throws {
        for kind in ProduceIllustration.Kind.allCases {
            let started = ContinuousClock.now
            let image = try Proof.image(ProduceIllustration(kind).frame(width: 100, height: 100).environment(\.inkTheme, .night)
                .environment(\.isStaticRender, true), scale: 2)
            let width = image.width, height = image.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let context = try #require(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            var inked = CGRect.null
            for y in 0..<height {
                for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 24 {
                    inked = inked.union(CGRect(x: CGFloat(x) / 2, y: CGFloat(y) / 2, width: 0.5, height: 0.5))
                }
            }
            if inked.isNull { BlankPlateProbe.report(kind, image, took: started.duration(to: .now)) }
            #expect(!inked.isNull, "\(kind): nothing was drawn")
            #expect(kind.drawn.insetBy(dx: -1.5, dy: -1.5).contains(inked), "\(kind): drawn \(kind.drawn), inked \(inked)")
        }
    }
}
