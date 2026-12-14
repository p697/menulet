import Catalog
import Foundation
import Testing
@testable import Screens

struct HouseAlbumTests {
    private let catalog = Catalog.shared

    private func book(creations: [Recipe] = [], entries: [LogEntry] = [], practiced: [String] = [], replies: Set<String> = []) -> HouseAlbum {
        HouseAlbum(catalog: catalog, creations: creations, entries: entries, practiced: practiced, replies: replies)
    }

    @Test func firstVisitShowsAnInvitationWithoutInventingWorkOrReplies() throws {
        let volume = book(replies: ["unknown"])
        #expect(volume.firstChapter == .creations)
        for section in [HouseAlbum.Chapter.creations, .journal, .practiced] {
            #expect(volume.count(in: section) == 0)
            #expect(volume.page(in: section, at: 0) == nil)
        }
        let first = try #require(CoastLetter.all.first)
        #expect(first.id == "petals")
        #expect(volume.correspondence?.route == .invite(first))
        #expect(volume.count(in: .letters) == 6)
        for (index, letter) in CoastLetter.all.enumerated() {
            #expect(volume.page(in: .letters, at: index)?.route == .invite(letter))
        }
    }

    @Test func emptyBookmarksLeadToTheMatchingAction() throws {
        let classic = try #require(catalog.recipe("tequila_sunrise"))
        let empty = book()
        #expect(empty.starter(in: .creations) == .freestyle)
        #expect(empty.starter(in: .journal) == .newLog)
        #expect(empty.starter(in: .practiced) == .trial(classic))
        let missing = HouseAlbum(catalog: Catalog(ingredients: [], products: [], recipes: []),
                                 creations: [], entries: [], practiced: [], replies: [])
        #expect(missing.starter(in: .practiced) == .freestyle)
    }

    @Test func onlyAReceivedCardCanBeOpenedAsAReply() throws {
        let last = try #require(CoastLetter.all.last)
        let received = book(replies: [last.id])
        #expect(received.firstChapter == .letters)
        #expect(received.firstPage(in: .letters) == CoastLetter.all.count - 1)
        #expect(received.page(in: .letters, at: received.firstPage(in: .letters))?.route == .reply(last))
        let all = book(replies: Set(CoastLetter.all.map(\.id)))
        let first = try #require(CoastLetter.all.first)
        #expect(all.correspondence?.route == .reply(first))
        let second = try #require(CoastLetter.all.dropFirst().first)
        #expect(book(replies: [first.id]).correspondence?.route == .invite(second))
        for (index, letter) in CoastLetter.all.enumerated() {
            #expect(all.page(in: .letters, at: index)?.route == .reply(letter))
        }
    }

    @Test func newestCreationsLeadAndPrivateVersionsStayDistinct() throws {
        let base = try #require(catalog.recipe("negroni"))
        let mine = base.personalVersion(basedOn: "Summer")
        var newer = base.personalVersion(basedOn: "Autumn")
        newer.items[0] = RecipeItem("gin", Amount(22, .ml))
        let entry = LogEntry(recipeID: mine.id, title: "Evening", date: .now)
        let volume = book(creations: [newer, mine], entries: [entry], practiced: [base.id], replies: ["petals"])
        #expect(volume.firstChapter == .creations)
        #expect(volume.count(in: .creations) == 2)
        #expect(volume.page(in: .creations, at: 0)?.route == .recipe(newer))
        #expect(volume.page(in: .creations, at: 1)?.route == .recipe(mine))
        #expect(volume.page(in: .journal, at: 0)?.route == .log(entry.id))
        #expect(volume.page(in: .practiced, at: 0)?.route == .recipe(base))
    }

    @Test func handwrittenEntriesOpenTheLogEvenWhenItsOriginalRecipeIsGone() throws {
        let original = try #require(catalog.recipe("mojito"))
        let removed = original.personalVersion(basedOn: "Patio")
        let snapshot = RecipeSnapshot(recipe: removed, servings: 2)
        let recent = LogEntry(recipeID: removed.id, title: "Patio", date: .now, rating: 5, note: "Mint",
                              photo: Data([0x31, 0x32]), snapshot: snapshot)
        let old = LogEntry(recipeID: original.id, title: "Summer", date: .distantPast)
        let free = LogEntry(recipeID: nil, title: "Unknown", date: .distantPast)
        let volume = book(entries: [recent, old, free], practiced: [original.id], replies: ["petals"])
        #expect(volume.firstChapter == .journal)
        for (index, source) in [recent, old, free].enumerated() {
            let page = try #require(volume.page(in: .journal, at: index))
            #expect(page.route == .log(source.id))
            guard case .entry(let entry) = page else {
                Issue.record("Expected a journal entry")
                return
            }
            #expect(entry == source)
        }
        #expect(volume.count(in: .creations) == 0)
    }

    @Test func practicedEditionKeepsTheActualVersionAndCreatesNoJournalEntries() throws {
        let recipe = try #require(catalog.recipe("mai_tai_iba"))
        #expect(recipe.id != recipe.cocktailID)
        let volume = book(practiced: ["removed", recipe.id, "mojito"], replies: ["petals"])
        #expect(volume.firstChapter == .practiced)
        #expect(volume.count(in: .journal) == 0)
        #expect(volume.count(in: .practiced) == 2)
        #expect(volume.page(in: .practiced, at: 0)?.route == .recipe(recipe))
        #expect(volume.page(in: .practiced, at: -1) == nil)
        #expect(volume.page(in: .practiced, at: 2) == nil)
    }

    @Test func pastJournalPagesStayReachableWithoutARecentItemsCutoff() {
        let sample = LogEntry(recipeID: nil, title: "A", date: .now)
        let oldest = LogEntry(recipeID: nil, title: "B", date: .distantPast)
        let volume = book(entries: Array(repeating: sample, count: 4_096) + [oldest])
        #expect(volume.count(in: .journal) == 4_097)
        #expect(volume.page(in: .journal, at: 4_096)?.route == .log(oldest.id))
        #expect(volume.page(in: .journal, at: .max) == nil)
    }
}
