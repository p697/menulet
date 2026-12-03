import Foundation
import Testing
@testable import Xiaojiudan

@Suite struct AppLinkTests {
    @Test func publicLinksPreserveTheExactVersion() throws {
        let url = try #require(AppLink.publicRecipe("sazerac_iba"))
        #expect(url.absoluteString == "https://menulet.app/r/sazerac_iba")
        #expect(AppLink.recipeID(in: url) == "sazerac_iba")
        #expect(AppLink.recipeID(in: URL(string: "https://menulet.app/r/negroni?utm_source=share#recipe")!) == "negroni")
        #expect(AppLink.recipeID(in: AppLink.recipe("negroni")) == "negroni")
    }

    @Test(arguments: [
        "http://menulet.app/r/negroni", "https://example.com/r/negroni",
        "https://menulet.app.evil.test/r/negroni", "https://menulet.app:444/r/negroni",
        "https://user@menulet.app/r/negroni", "https://menulet.app/privacy",
        "https://menulet.app/r/", "https://menulet.app/r/negroni/extra",
        "https://menulet.app/r/negroni/", "https://menulet.app/r/a%2Fb",
        "https://menulet.app//r/negroni", "https://menulet.app/r/%2E%2E"
    ])
    func rejectsOtherSitesAndMalformedPaths(_ raw: String) throws {
        #expect(AppLink.recipeID(in: try #require(URL(string: raw))) == nil)
    }

    @Test func doesNotBuildInvalidRecipePaths() {
        #expect(AppLink.publicRecipe("") == nil)
        #expect(AppLink.publicRecipe("../privacy") == nil)
        #expect(AppLink.publicRecipe("negroni?other") == nil)
    }

    @Test func screenshotStepsAreOneBasedAndBounded() throws {
        #expect(AppLink.followStep(in: try #require(URL(string: "xiaojiudan://follow/mojito?step=2"))) == 1)
        for suffix in ["", "?step=0", "?step=-1", "?step=101", "?step=abc"] {
            #expect(AppLink.followStep(in: try #require(URL(string: "xiaojiudan://follow/mojito" + suffix))) == nil)
        }
        #expect(AppLink.followStep(in: AppLink.recipe("mojito")) == nil)
    }
}
