import Catalog
import Foundation
import Testing
@testable import Xiaojiudan

@MainActor
@Suite struct FeedbackTests {
    @Test func everyLetterCarriesWhatAReplyNeeds() {
        L10n.$override.withValue("zh-Hans") {
            let letter = Feedback.general()
            #expect(letter.body.contains(AppInfo.title))
            #expect(letter.body.contains("iOS "))
            #expect(letter.body.contains("language: zh-Hans"))
        }
    }

    @Test func aMissingSearchSaysWhatWasSearched() {
        L10n.$override.withValue("zh-Hans") {
            let letter = Feedback.missing("金酒青柠")
            #expect(letter.subject == "小酒单缺了：金酒青柠")
            #expect(letter.body.hasPrefix("我搜了「金酒青柠」，没找到。"))
        }
    }

    @Test func aRecipeProblemNamesTheRecipe() throws {
        let recipe = try #require(Catalog.shared.recipe("negroni"))
        L10n.$override.withValue("en") {
            let letter = Feedback.problem(with: recipe)
            #expect(letter.subject == "Recipe problem: Negroni")
            #expect(letter.body.contains("recipe: negroni · \(recipe.versionName) · Negroni"))
            #expect(letter.body.contains("language: en"))
        }
    }

    @Test func theMailAppGetsTheSameLetter() throws {
        let letter = Feedback.Letter(subject: "配方问题：金汤力 & 柠檬", body: "第一行\n第二行 100%")
        let url = try #require(letter.mailto)
        let parsed = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parsed.scheme == "mailto")
        #expect(parsed.path == Feedback.address)
        #expect(parsed.queryItems?.first { $0.name == "subject" }?.value == letter.subject)
        #expect(parsed.queryItems?.first { $0.name == "body" }?.value == letter.body)
    }
}
