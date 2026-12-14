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

        mutating func validateLink(in catalog: Catalog) {
            if let savedID, catalog.recipe(savedID) == nil { self.savedID = nil }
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
        var own = Draft()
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
            trial.validateLink(in: catalog)
            if !own.cup.isValid(in: catalog) { own = Draft() }
            if !trial.cup.isValid(in: catalog) { trial = Draft() }
            if !letter.cup.isValid(in: catalog) { letterID = nil }
            // Only shipped slots may be restored. Reject stale ingredient IDs.
            waiting = waiting?.filter { Self.places.contains($0.key) && $0.value.cup.isValid(in: catalog) }
            earlierTrials = earlierTrials?.prefix(Self.trialLimit).filter {
                $0.template.flatMap(Catalog.shared.recipe) != nil && $0.cup.isValid(in: catalog)
            }
            if let keys = waiting?.keys {
                for key in keys { waiting?[key]?.validateLink(in: catalog) }
            }
            if let indices = earlierTrials?.indices {
                for i in indices { earlierTrials?[i].validateLink(in: catalog) }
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

        /// Keep only the four most recently touched built-in recipes besides the
        /// active trial. A mutable personal recipe is always read from its source.
        mutating func open(_ recipe: Recipe, exercise: CoastPractice?) {
            if place != .trial { beforeTrial = place }
            place = .trial
            var past = earlierTrials ?? []
            if let id = trial.template, trial.delivered != true, Catalog.shared.recipe(id) != nil,
               trial.cup.ingredientCount > 0 || trial.cup.hasIce || !trial.cup.garnishes.isEmpty {
                past.removeAll { $0.template == id }
                past.insert(trial, at: 0)
            }
            if let index = past.firstIndex(where: { $0.template == recipe.id }) {
                trial = past.remove(at: index)
                if trial.savedID == nil { trial.name = recipe.name }
            } else {
                trial = Draft(cup: exercise?.empty ?? CoastCup(), name: recipe.name, template: recipe.id)
            }
            earlierTrials = Array(past.prefix(Self.trialLimit))
        }
    }
}
