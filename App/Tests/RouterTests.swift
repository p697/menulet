import Catalog
import Foundation
import Ink
import Testing
import UIKit
@testable import Xiaojiudan

/// The order things are presented in: a full-screen cover hands over to the next presentation only once it has gone.
@MainActor
@Suite struct RouterTests {
    @Test func anInvitationCanOnlyOpenWhenThePreviousVisitHasLeft() throws {
        let router = Router()
        let first = try #require(CoastLetter.all.first)
        router.openBar(entry: .letter(first))
        router.openBar(entry: .freestyle)
        #expect(router.barTarget?.entry == .letter(first))
        router.barTarget = nil
        router.openBar(entry: .freestyle)
        #expect(router.barTarget == nil)
        router.coverDismissed()
        router.openBar(entry: .freestyle)
        #expect(router.barTarget?.entry == .freestyle && router.tab == .menu)
    }

    @Test func inlineSelectionReplacesHistoryAndCloseReleasesDeferredLink() {
        let router = Router()
        router.selectDetail(.recipe("negroni"))
        router.openDetail(.recipe("mojito"))
        router.selectDetail(.recipe("margarita"))
        #expect(router.detailTarget?.route == .recipe("margarita"))
        #expect(router.detailPath.isEmpty)
        #expect(router.flowOwner == .detail)
        router.show(.cabinet)
        #expect(router.tab == .menu)
        router.closeInlineDetail()
        #expect(router.detailTarget == nil)
        #expect(router.flowOwner == .tabs)
        #expect(router.tab == .cabinet)
    }

    /// Folding or unfolding iPhone Duo changes how new details open, never how an open one is shown.
    @Test func detailKeepsItsPresentationWhenTheWindowResizes() {
        let router = Router()
        router.openDetail(.recipe("negroni"))
        #expect(router.detailTarget?.inline == false)
        router.detailsInline = true
        router.openDetail(.recipe("mojito"))
        #expect(router.detailTarget?.inline == false)
        #expect(router.detailPath == [.recipe("mojito")])
        router.showSettings()
        #expect(!router.isShowingSettings)
        router.detailTarget = nil
        router.detailDismissed()
        router.openDetail(.recipe("margarita"))
        #expect(router.detailTarget?.inline == true)
        router.detailsInline = false
        router.showSettings()
        #expect(router.isShowingSettings)
    }

    @Test func leavingATabClosesOnlyAnInlineDetail() {
        let router = Router()
        router.detailsInline = true
        router.openDetail(.recipe("negroni"))
        router.selectTab(.cabinet)
        #expect(router.detailTarget == nil)
        #expect(router.tab == .cabinet)
        router.detailsInline = false
        router.openDetail(.recipe("mojito"))
        router.selectTab(.journal)
        #expect(router.detailTarget?.route == .recipe("mojito"))
        #expect(router.tab == .journal)
    }

    @Test func inlineSelectionCannotDiscardAnActiveLog() {
        let router = Router()
        router.selectDetail(.recipe("negroni"))
        router.log(recipeID: "negroni")
        router.selectDetail(.recipe("mojito"))
        router.closeInlineDetail()
        #expect(router.detailTarget?.route == .recipe("negroni"))
        #expect(router.logTarget?.recipeID == "negroni")
        router.logTarget = nil
        router.logDismissed()
        router.closeInlineDetail()
        #expect(!router.isPresentingFlow)
    }

    @Test func tabletSettingsRetainsTheSelectedRecipe() {
        let router = Router()
        router.selectDetail(.recipe("margarita"))
        router.showSettings()
        #expect(router.isShowingSettings)
        router.closeInlineDetail()
        #expect(router.detailTarget?.route == .recipe("margarita"))
        router.isShowingSettings = false
        router.coverDismissed()
        #expect(router.flowOwner == .detail)
        #expect(!router.isPresentingChildFlow)
    }

    func makeRouter(camera: Bool) -> Router { Router() }

    @Test func newEntryOpensTheSheetWithoutRequiringAPhoto() {
        let router = Router()
        router.log(recipeID: "negroni")
        #expect(router.logTarget?.recipeID == "negroni")
    }

    @Test func followingHandsSnapshotToLogAfterDismissal() throws {
        let router = Router()
        let recipe = try #require(Catalog.shared.recipe("mojito"))
        let snapshot = RecipeSnapshot(recipe: recipe, servings: 2, brands: ["white_rum": "本次用酒"])
        router.follow(recipeID: recipe.id, servings: 2, snapshot: snapshot)
        router.finishFollowing(recipeID: recipe.id, snapshot: snapshot)
        #expect(router.logTarget == nil)
        router.coverDismissed()
        #expect(router.logTarget?.snapshot == snapshot)
    }

    @Test func aLinkWaitsUntilTheCoverHasGone() {
        let router = makeRouter(camera: true)
        router.follow(recipeID: "mojito", servings: 1)
        router.show(.cabinet)
        #expect(router.tab == .menu)

        // Closed, but still sliding away: the link keeps waiting.
        router.followTarget = nil
        #expect(router.tab == .menu)

        router.coverDismissed()
        #expect(router.tab == .cabinet)
    }

    @Test func tonightLinksPushOntoTheMenu() {
        let router = makeRouter(camera: false)
        router.show(.menu, at: .tonight)
        #expect(router.tab == .menu)
        #expect(router.paths[.menu] == [.tonight])
    }

    @Test func settingsPreserveTabAndNavigationPaths() {
        let router = Router()
        router.push(.tonight, in: .menu)
        router.tab = .journal
        let paths = router.paths

        router.showSettings()
        #expect(router.isShowingSettings)
        #expect(router.isPresentingFlow)
        #expect(router.paths == paths)
        #expect(router.tab == .journal)

        router.isShowingSettings = false
        #expect(router.isPresentingFlow) // Still animating away.
        router.coverDismissed()
        #expect(!router.isPresentingFlow)
        #expect(router.paths == paths)
        #expect(router.tab == .journal)

        router.showSettings()
        #expect(router.isShowingSettings) // Can reopen after dismissal.
    }

    @Test func aRecipeLinkWaitsUntilSettingsFinishesDismissing() {
        let router = Router()
        router.tab = .journal
        router.showSettings()
        router.open(recipeID: "negroni", in: .menu)
        #expect(router.tab == .journal)
        #expect(router.paths[.menu] == nil)

        router.isShowingSettings = false
        #expect(router.tab == .journal)
        router.coverDismissed()
        #expect(router.tab == .menu)
        #expect(router.detailTarget?.route == .recipe("negroni"))
        #expect(router.paths[.menu] == nil)
    }

    @Test func aFollowLinkWaitsUntilSettingsFinishesDismissing() {
        let router = Router()
        router.showSettings()
        router.followFromLink(recipeID: "mojito")
        #expect(router.followTarget == nil)
        router.isShowingSettings = false
        #expect(router.followTarget == nil)
        router.coverDismissed()
        #expect(router.followTarget?.recipeID == "mojito")
        #expect(router.isPresentingFlow)
    }

    @Test func settingsCannotOverlapAnotherFlowOrItsDismissal() {
        let router = Router()
        router.follow(recipeID: "mojito", servings: 1)
        router.showSettings()
        #expect(!router.isShowingSettings)
        router.followTarget = nil
        router.showSettings()
        #expect(!router.isShowingSettings)
        router.coverDismissed()
        router.showSettings()
        #expect(router.isShowingSettings)
    }

    @Test func detailsPreserveEveryTabPathAndReturnToTheirOrigin() {
        let router = Router()
        router.push(.tonight, in: .menu)
        router.push(.nextBottle, in: .cabinet)
        router.tab = .cabinet
        let paths = router.paths
        router.openDetail(.recipe("negroni"))
        let coverID = router.detailTarget?.id
        #expect(router.flowOwner == .detail)
        #expect(router.paths == paths)
        router.openDetail(.recipe("mojito"))
        #expect(router.detailTarget?.id == coverID)
        #expect(router.detailPath == [.recipe("mojito")])
        router.detailPath.removeLast() // Native back or interactive pop within the cover.
        #expect(router.detailTarget?.route == .recipe("negroni"))
        router.detailTarget = nil
        #expect(router.flowOwner == .detail) // Ownership lasts through dismissal.
        router.detailDismissed()
        #expect(router.flowOwner == .tabs)
        #expect(!router.isPresentingFlow)
        #expect(router.paths == paths)
        #expect(router.tab == .cabinet)
    }

    @Test func journalDetailAndItsRecipeShareOneCover() {
        let router = Router()
        router.tab = .journal
        let id = UUID()
        router.openDetail(.logEntry(id))
        router.openDetail(.recipe("negroni"))
        #expect(router.detailTarget?.route == .logEntry(id))
        #expect(router.detailPath == [.recipe("negroni")])
        #expect(router.paths[.journal] == nil)
        router.detailTarget = nil
        #expect(!router.detailPath.isEmpty)
        router.detailDismissed()
        router.openDetail(.logEntry(UUID()))
        #expect(router.detailPath.isEmpty)
    }

    @Test func detailFollowThenLogStaysOwnedByDetailAndDefersLinks() throws {
        let router = Router()
        router.openDetail(.recipe("mojito"))
        let recipe = try #require(Catalog.shared.recipe("mojito"))
        let snapshot = RecipeSnapshot(recipe: recipe, servings: 2, brands: [:])
        router.follow(recipeID: "mojito", servings: 2, snapshot: snapshot)
        router.open(recipeID: "negroni", in: .journal)
        router.finishFollowing(recipeID: "mojito", snapshot: snapshot)
        #expect(router.logTarget == nil)
        #expect(router.isPresentingChildFlow)
        router.coverDismissed()
        #expect(router.logTarget?.snapshot == snapshot)
        #expect(router.flowOwner == .detail)
        router.logTarget = nil
        #expect(router.isPresentingChildFlow)
        router.logDismissed()
        #expect(!router.isPresentingChildFlow)
        #expect(router.detailTarget?.route == .recipe("mojito"))
        router.detailTarget = nil
        #expect(router.tab == .menu)
        router.detailDismissed()
        #expect(router.tab == .journal)
        #expect(router.detailTarget?.route == .recipe("negroni"))
        #expect(router.detailPath.isEmpty)
    }

    @Test func detailDoesNotReopenOrAppendWhileClosingOrPresentingAChild() {
        let router = Router()
        router.openDetail(.recipe("negroni"))
        router.openDetail(.recipe("negroni"))
        #expect(router.detailPath.isEmpty)
        router.log(recipeID: "negroni")
        router.openDetail(.recipe("mojito"))
        #expect(router.detailPath.isEmpty)
        router.logTarget = nil
        router.logDismissed()
        router.detailTarget = nil
        router.openDetail(.recipe("mojito"))
        #expect(router.detailTarget == nil)
        router.detailDismissed()
        router.openDetail(.recipe("mojito"))
        #expect(router.detailTarget?.route == .recipe("mojito"))
    }

    @Test func aRecipeLinkWaitsForTheLogAndIngredientSheetDismissalAnimations() {
        let router = Router()
        router.log(recipeID: nil)
        router.open(recipeID: "negroni", in: .menu)
        router.logTarget = nil
        #expect(router.detailTarget == nil)
        router.logDismissed()
        #expect(router.detailTarget?.route == .recipe("negroni"))
        router.detailTarget = nil
        router.detailDismissed()
        router.isAddingIngredients = true
        router.open(recipeID: "mojito", in: .journal)
        router.isAddingIngredients = false
        #expect(router.detailTarget == nil)
        router.ingredientsDismissed()
        #expect(router.detailTarget?.route == .recipe("mojito"))
        #expect(router.tab == .journal)
    }

    @Test func zoomSourcesBelongToOneNavigationAndNeverLeakFromPickers() {
        let router = Router()
        let zoom = InkZoom { source, action in
            router.navigationSource = source
            defer { router.navigationSource = nil }
            action()
        }
        zoom.from("menu-row-one") { router.openDetail(.recipe("negroni")) }
        #expect(router.detailTarget?.route == .recipe("negroni", source: "menu-row-one"))
        #expect(router.navigationSource == nil)
        zoom.from("picker-row") { /* A reused row can select a log recipe without navigating. */ }
        router.openDetail(.recipe("mojito"))
        #expect(router.detailPath.last == .recipe("mojito"))
        zoom.from("follow-button") { router.follow(recipeID: "mojito", servings: 2) }
        #expect(router.followTarget?.source == "follow-button")
    }
}
