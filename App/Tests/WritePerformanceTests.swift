import Catalog
import Foundation
import SwiftData
import Testing
import UIKit
@testable import Xiaojiudan

/// Main-thread cost of everyday writes at launch size: the bundled catalog grown by 120 drinks, the seeded home bar
/// and shopping list, and a year of photographed journal entries with recipe snapshots.
@MainActor
@Suite struct WritePerformanceTests {
    static let catalog: Catalog = {
        let base = Catalog.shared
        let extra = base.drinks.prefix(120).map { drink in
            var copy = drink
            copy.id = "extra_" + drink.id
            copy.cocktailID = copy.id
            return copy
        }
        return Catalog(ingredients: Array(base.ingredients.values), products: base.products, recipes: base.recipes + extra)
    }()

    /// A list-sized photo like the ones the journal keeps.
    static let thumbnail: Data? = {
        let size = CGSize(width: 360, height: 270)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            for _ in 0..<40 {
                UIColor(hue: .random(in: 0...1), saturation: 0.5, brightness: 0.8, alpha: 0.7).setFill()
                let side = CGFloat.random(in: 20...140)
                context.cgContext.fillEllipse(in: CGRect(x: .random(in: -40...size.width), y: .random(in: -40...size.height), width: side, height: side))
            }
        }
        return image.journalJPEG(maxDimension: 360)
    }()

    /// About three drinks a week for a year.
    static let journalSize = 150

    static func seededModel() throws -> AppModel {
        let container = Store.makeContainer(inMemory: true)
        let context = container.mainContext
        let drinks = catalog.drinks
        let encoder = JSONEncoder()
        for index in 0..<journalSize {
            let recipe = drinks[index * 7 % drinks.count]
            let log = StoredLog(recipeID: recipe.id, title: recipe.name, date: .now.addingTimeInterval(-Double(index) * 200_000))
            log.rating = 1 + index % 5
            log.thumbnail = thumbnail
            log.recipeSnapshot = try encoder.encode(RecipeSnapshot(recipe: recipe, servings: 1 + index % 3,
                                                                   ingredients: recipe.items.compactMap { catalog[$0.ingredient] }))
            context.insert(log)
        }
        for id in UITestSeed.cabinet { context.insert(StoredItem(ingredientID: id.rawValue)) }
        for (id, reason) in UITestSeed.shopping { context.insert(StoredShoppingItem(ingredientID: id.rawValue, reason: reason)) }
        try context.save()
        return AppModel(container: container, catalog: catalog, publishesWidgetSnapshot: false)
    }

    /// Median of three runs of `work`; `reset` puts things back after each run, unmeasured.
    static func measure(_ work: () -> Void, reset: () -> Void) -> Duration {
        let clock = ContinuousClock()
        return (0..<3).map { _ in
            defer { reset() }
            return clock.measure(work)
        }.sorted()[1]
    }

    static func milliseconds(_ duration: Duration) -> String { String(format: "%.1f ms", duration / .milliseconds(1)) }

    @Test func everydayWritesAtLaunchSize() async throws {
        let model = try Self.seededModel()
        let negroni = try #require(model.catalog.recipe("negroni"))
        var logged: UUID?
        let timings: KeyValuePairs<String, Duration> = [
            "reload on the main actor": Self.measure({ model.reload() }, reset: {}),
            "heart": Self.measure({ model.toggleFavorite("negroni") }, reset: { model.toggleFavorite("negroni") }),
            "add to list": Self.measure({ model.addToShoppingList("bourbon") }, reset: { model.removeFromShoppingList("bourbon") }),
            "bought one": Self.measure({ model.markBought(["sweet_vermouth"]) }, reset: {
                model.remove(["sweet_vermouth"]); model.addToShoppingList("sweet_vermouth")
            }),
            "into cabinet": Self.measure({ model.add(["bourbon"]) }, reset: { model.remove(["bourbon"]) }),
            "running low": Self.measure({ model.setRunningLow(["gin"], true) }, reset: { model.setRunningLow(["gin"], false) }),
            "log a drink": Self.measure({ logged = model.log(negroni, title: negroni.name, draft: .init(rating: 5)) },
                                        reset: { logged.map(model.deleteLog) }),
        ]
        // Off the main actor: the ranking a cabinet change starts, and the reload each save's echo starts.
        await model.ranking?.value
        let clock = ContinuousClock()
        let ranking = await clock.measure {
            model.add(["bourbon"])
            await model.ranking?.value
        }
        var echoes: [Duration] = []
        for _ in 0..<5 { echoes.append(await clock.measure { await model.reloadFromStore() }) }
        let echo = echoes.sorted()[2]
        print("writes at launch size:", timings.map { "\($0.key) \(Self.milliseconds($0.value))" }.joined(separator: ", "),
              "| into cabinet until ranked \(Self.milliseconds(ranking)), reload after a save \(Self.milliseconds(echo))")

        // What cannot change the menu or the cabinet stays far cheaper than reading everything again.
        let reload = try #require(timings.first { $0.key == "reload on the main actor" }).value
        for (write, duration) in timings where ["heart", "add to list", "running low", "log a drink"].contains(write) {
            #expect(duration * 3 < reload, "\(write) took \(Self.milliseconds(duration))")
        }
    }
}
