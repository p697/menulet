import Catalog
import Engine
import Foundation

extension CoastSession {
    struct Draft: Equatable, Codable {
        var cup = CoastCup()
        var byHand = false
        var blind = false
        var savedID: String?
        var name = ""
        var pendingTitle: String?
        var template: String?
        var improvised: Bool?
        var delivered: Bool?
        /// A personal recipe can change while this glass is on the shelf.
        /// Store the playable target only, never private notes or a whole recipe.
        var trialSource: CoastCup?

        /// nil is an ordinary unfinished lesson, false is a variation that
        /// must survive a table change, true is a recreation or saved copy.
        var protectsVariation: Bool {
            template != nil && delivered == false && savedID == nil && cup.ingredientCount > 0
        }

        mutating func validateLink(in catalog: Catalog) {
            if let savedID, catalog.recipe(savedID) == nil { self.savedID = nil }
        }

        mutating func validateTrial(in catalog: Catalog) -> Bool {
            guard let template, !template.isEmpty, cup.isValid(in: catalog) else { return false }
            guard let recipe = catalog.recipe(template) else {
                // The source might have been removed, or not synced yet. Its
                // ID still identifies the shelf slot, never a recipe to open.
                guard savedID == nil, cup.ingredientCount > 0,
                      trialSource?.sameRecipe(as: cup) != true else { return false }
                improvised = true
                delivered = false
                return true
            }
            // Earlier journals marked *every* served trial complete. Recover
            // those cups before the first open has a chance to discard them.
            if delivered == true, savedID == nil {
                let target = trialSource ?? CoastPractice(recipe, catalog: catalog)?.target
                if target?.sameRecipe(as: cup) != true { delivered = false }
            }
            validateLink(in: catalog)
            guard recipe.isPersonal else { return true }
            let current = CoastPractice(recipe, catalog: catalog)?.target
            if let previous = trialSource, previous != current {
                // A plain preview of the old version should not conceal an
                // updated recipe. A real edit stays intact and unguided.
                if previous.sameRecipe(as: cup) { return false }
                improvised = true
                if cup.ingredientCount > 0 && savedID == nil { delivered = false }
            } else {
                trialSource = current
            }
            return true
        }
    }

    enum Place: String, Codable { case guest, own, letter, trial }

    /// One unfinished glass per invitation. A blind attempt cannot inherit the
    /// ingredients or hand stamp of a guided one. No parked undo history.
    struct Journal: Codable {
        var place = Place.guest
        var beforeTrial: Place?
        var orderID: String?
        var letterID: String?
        var guest = Draft()
        // Only a new freestyle glass starts on the low, broad tumbler.
        // A decoded journal and the separate recipe composer keep their own vessel.
        var own = Draft(cup: CoastCup(glass: .rocks))
        var letter = Draft()
        var trial = Draft()
        var collection = CoastCollection()
        var fulfilled: Set<String> = []
        private var replies: [String: CoastCup]?
        private var waiting: [String: Draft]?
        private var earlierTrials: [Draft]?

        private static func key(_ id: String, blind: Bool) -> String {
            (blind ? "blind." : "guest.") + id
        }

        private static let places = Set(CoastOrder.all.flatMap {
            [key($0.id, blind: false), key($0.id, blind: true)]
        } + CoastLetter.all.map { "letter." + $0.id })
        static let trialLimit = 4
        static let byteLimit = 128 * 1_024

        static func read(from defaults: UserDefaults) -> Self {
            guard let data = defaults.data(forKey: CoastSession.saveKey), data.count <= byteLimit,
                  let decoded = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
            return decoded
        }

        /// Keep only the most recent successful interpretation of each
        /// invitation. A new attempt has its own draft and cannot erase a reply.
        mutating func answer(_ invitation: CoastLetter, with cup: CoastCup) -> Bool {
            if replies == nil { replies = [:] }
            replies?[invitation.id] = cup
            return fulfilled.insert(invitation.id).inserted
        }

        func reply(to invitation: CoastLetter) -> CoastCup? { replies?[invitation.id] }

        func validReplies(in catalog: Catalog) -> [String: CoastCup] {
            var result: [String: CoastCup] = [:]
            for request in CoastLetter.all where fulfilled.contains(request.id) {
                guard let cup = reply(to: request), cup.isValid(in: catalog),
                      CoastLetterMatch(request, cup: cup, catalog: catalog).ready else { continue }
                result[request.id] = cup
            }
            return result
        }

        mutating func validate(in catalog: Catalog) {
            fulfilled.formIntersection(CoastLetter.all.map(\.id))
            replies = validReplies(in: catalog)
            own.validateLink(in: catalog)
            guest.validateLink(in: catalog)
            letter.validateLink(in: catalog)
            if !own.cup.isValid(in: catalog) { own = Draft(cup: CoastCup(glass: .rocks)) }
            if !trial.validateTrial(in: catalog) {
                trial = Draft()
                if place == .trial { place = beforeTrial == .trial ? .own : beforeTrial ?? .own }
            }
            if !letter.cup.isValid(in: catalog) { letterID = nil }
            // Only shipped slots may be restored. Reject stale ingredient IDs.
            waiting = waiting?.filter { Self.places.contains($0.key) && $0.value.cup.isValid(in: catalog) }
            earlierTrials = earlierTrials?.prefix(Self.trialLimit).compactMap { old in
                var draft = old
                guard draft.validateTrial(in: catalog), draft.template != trial.template else { return nil }
                return draft
            }
            if let keys = waiting?.keys {
                for key in keys { waiting?[key]?.validateLink(in: catalog) }
            }
        }

        func inProgress(_ order: CoastOrder, blind: Bool) -> Bool {
            let saved = orderID == order.id && guest.blind == blind
                ? guest : waiting?[Self.key(order.id, blind: blind)]
            guard let saved else { return false }
            return saved.delivered != true && saved.cup != CoastCup(order: order)
        }

        func inProgress(_ invitation: CoastLetter) -> Bool {
            let saved = letterID == invitation.id ? letter : waiting?["letter." + invitation.id]
            guard let saved else { return false }
            return saved.delivered != true && saved.cup != CoastCup(glass: invitation.glass)
        }

        /// Return true only when switching glasses, so reopening the current
        /// table keeps its own undo history. Explicit replays always start fresh.
        mutating func seat(_ order: CoastOrder, blind: Bool, restart: Bool) -> Bool {
            place = .guest
            let key = Self.key(order.id, blind: blind)
            let same = orderID == order.id && guest.blind == blind
            if same && !restart && guest.delivered != true { return false }
            if !same, let old = CoastOrder.all.first(where: { $0.id == orderID }), inProgress(old, blind: guest.blind) {
                park(guest, at: Self.key(old.id, blind: guest.blind))
            }
            let previous = waiting?.removeValue(forKey: key)
            orderID = order.id
            let empty = Draft(cup: CoastCup(order: order), blind: blind)
            guest = restart ? empty : previous ?? empty
            return true
        }

        mutating func open(_ invitation: CoastLetter, restart: Bool) -> Bool {
            place = .letter
            if letterID == invitation.id && !restart && letter.delivered != true { return false }
            if letterID != invitation.id, let old = CoastLetter.all.first(where: { $0.id == letterID }), inProgress(old) {
                park(letter, at: "letter." + old.id)
            }
            let previous = waiting?.removeValue(forKey: "letter." + invitation.id)
            letterID = invitation.id
            let empty = Draft(cup: CoastCup(glass: invitation.glass))
            letter = restart ? empty : previous ?? empty
            return true
        }

        private mutating func park(_ draft: Draft, at key: String) {
            if waiting == nil { waiting = [:] }
            waiting?[key] = draft
        }

        var unfinishedTrials: [Draft] {
            var past = earlierTrials ?? []
            if let id = trial.template, trial.delivered != true, trial.savedID == nil,
               trial.cup.ingredientCount > 0 || trial.cup.hasIce || !trial.cup.garnishes.isEmpty {
                past.removeAll { $0.template == id }
                past.insert(trial, at: 0)
            }
            return past
        }

        mutating func recoverTrial(_ id: String) -> Bool {
            var past = unfinishedTrials
            guard let index = past.firstIndex(where: { $0.template == id && $0.protectsVariation }) else { return false }
            if place != .trial { beforeTrial = place }
            place = .trial
            trial = past.remove(at: index)
            earlierTrials = past
            return true
        }

        /// A new lesson can displace an unfinished tutorial but never a
        /// personal variation. At capacity return to a real, editable draft.
        mutating func open(_ recipe: Recipe, exercise: CoastPractice?) -> Bool {
            if place != .trial { beforeTrial = place }
            place = .trial
            var past = unfinishedTrials
            if let index = past.firstIndex(where: { $0.template == recipe.id }) {
                trial = past.remove(at: index)
                if trial.trialSource == nil || trial.trialSource == exercise?.target { trial.name = recipe.name }
            } else {
                if past.count > Self.trialLimit {
                    guard let index = past.lastIndex(where: { !$0.protectsVariation }) else { return false }
                    past.remove(at: index)
                }
                trial = Draft(cup: exercise?.empty ?? CoastCup(), name: recipe.name,
                              template: recipe.id, trialSource: recipe.isPersonal ? exercise?.target : nil)
            }
            earlierTrials = Array(past.prefix(Self.trialLimit))
            return true
        }
    }
}
