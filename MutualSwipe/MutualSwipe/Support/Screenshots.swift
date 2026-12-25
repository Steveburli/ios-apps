import SwiftUI
import MutualKit

/// The cloud build launches the app with `-screenshots <screen>` to photograph
/// each screen with sample decks: home, swipe, results, overlap, card, import, spin,
/// round, roundresults, startround, starter, starterpreview, starterswipe,
/// questions, answer, allanswers, cardphotos, newname, opengroup, plan, plancard, planedit or journey. Nothing here
/// runs in normal use, and it never touches iCloud.
enum Screenshots {
    static let screen: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screenshots"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }()

    static var isActive: Bool {
        screen != nil
    }

    static let groupID = "group-sample"
    /// Who's swiping on the screenshot phone.
    static let meID = "sam"
    static let dateDeckID = "deck-dates"
    static let picnicCardID = "card-picnic"
    static let dinnerDeckID = "deck-dinners"
    static let roundID = "round-sample"
    /// A deck copied from the ready-made Indy date nights, so it looks like a real one.
    static let starterDeckID = "deck-indy"
    /// The trip deck, which has the ready-made Trip questions on the
    /// "questions", "answer" and "allanswers" screens.
    static let tripDeckID = "deck-trip"

    /// The Trip questions with fixed IDs, and sample answers to them.
    static var tripQuestions: [FormQuestion] {
        FormTemplate.trip.questions.enumerated().map { index, question in
            var copy = question
            copy.id = "q\(index)"
            return copy
        }
    }

    /// Alex's own answers (confirmed), and what Alex filled in for Sam.
    static func tripAnswers(now: Date) -> (alex: [String: String], forSam: [String: String]) {
        let day = { (offset: Double) in Forms.dayString(now.addingTimeInterval(offset * 86_400)) }
        let alex = ["q0": day(14), "q1": "Delta 1432, lands 4:10 pm", "q2": day(18), "q3": "Delta 877, 11:05 am",
                    "q4": "The Alexander downtown", "q5": "yes",
                    "q6": Forms.busyText([BusyTime(id: "busy-1", day: day(15), start: 9 * 60, end: 15 * 60, level: .home,
                                                   note: "Working from the hotel, free for lunch")]),
                    "q7": "A good mix", "q8": "Food and drinks", "q10": "Rooftop dinner\nCanal kayaks"]
        let forSam = ["q0": day(15), "q1": "Southwest, gets in around 6", "q4": "The Alexander downtown", "q5": "no",
                      "q7": "Lots of chill time"]
        return (alex, forSam)
    }
    /// The card in that deck that gets sample photos on the "cardphotos" screen.
    static let photoCardID = "indy-" + (starterCards.first?.id ?? "")
    static var starterCards: [StarterCard] { Array(Starter.dates.cards.filter { $0.plan == nil }.prefix(6)) }

    /// A plain colored picture standing in for a photo someone took.
    @MainActor
    static func standInPhoto(_ index: Int) -> UIImage {
        let size = CGSize(width: 750, height: 500)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(Theme.cardColor("photo-\(index)")).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.withAlphaComponent(0.25).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 90 + index * 90, y: 110, width: 280, height: 280))
        }
    }

    /// Planned nights (itinerary cards) for the "plan", "plancard" and "planedit" screens.
    static let planDeckID = "deck-plans"
    static let planCardID = "plan-p-fountainsquare"

    /// Made-up spots near downtown Indy so the screenshot map shows pins
    /// without a network. Sample data only.
    static func locate(_ plan: Itinerary) -> Itinerary {
        var plan = plan
        for index in plan.stops.indices {
            plan.stops[index].latitude = 39.7497 + Double(index) * 0.0021
            plan.stops[index].longitude = -86.1415 - Double(index % 2) * 0.0035 + Double(index) * 0.0012
        }
        return plan
    }

    /// Round votes for the "round" and "roundresults" screens.
    static let alexRound: [(String, Vote)] = [("card-curry", .like), ("card-fajitas", .nope), ("card-salmon", .love), ("card-pizza", .never)]
    static let samRound: [(String, Vote)] = [("card-curry", .love), ("card-fajitas", .like), ("card-salmon", .like), ("card-pizza", .like)]

    /// What the "import" screenshot shows on the preview: an AI's answer, pasted in.
    static let importSample = """
    Here are some date night ideas:
    Rooftop dinner | $$$ · evening · downtown | A table with a view of the skyline. |
    Escape room | $$ · 1 hour | Solve your way out together before the clock runs out. |
    Farmers market breakfast | $ · Saturday morning | Pastries, coffee and flowers for the table. |
    Glow-in-the-dark mini golf | $ · 1 hour | Silly, competitive and indoors. |
    Live jazz bar | $$ · late | Small room, good drinks, no phones. |
    Sunrise hike | Free · early | Pack coffee and watch the sun come up. |
    """

    struct SampleCard {
        let id: String
        let title: String
        let subtitle: String
        let details: String
        let tags: [String]
        let alex: Vote?
        let sam: Vote?
    }

    struct SampleDeck {
        let id: String
        let title: String
        let kind: DeckKind
        let blurb: String
        /// Seconds before now it was made; newest shows first.
        let age: TimeInterval
        let cards: [SampleCard]
    }

    static let decks: [SampleDeck] = [
        SampleDeck(id: dateDeckID, title: "Date nights", kind: .dates, blurb: "Ideas for the next few Fridays", age: -3_600, cards: [
            SampleCard(id: picnicCardID, title: "Sunset picnic", subtitle: "$ · 2 hours · the park",
                       details: "Takeout, a blanket and the best view in town. Bring the speaker.",
                       tags: ["outdoors", "cheap"], alex: .love, sam: .love),
            SampleCard(id: "card-stars", title: "Stargazing drive", subtitle: "Free · late · out of town",
                       details: "Drive past the city lights, park somewhere dark, and find the planets.",
                       tags: ["outdoors"], alex: .like, sam: .love),
            SampleCard(id: "card-cooking", title: "Cooking class for two", subtitle: "$$ · 3 hours · downtown",
                       details: "Make fresh pasta together, then eat everything you made.",
                       tags: ["food", "learn"], alex: .love, sam: .nope),
            SampleCard(id: "card-comedy", title: "Comedy club", subtitle: "$$ · evening · downtown",
                       details: "Open mic night. Sit in the back row if you don't want to be picked on.",
                       tags: ["night out"], alex: .nope, sam: .like),
            SampleCard(id: "card-pottery", title: "Pottery night", subtitle: "$$ · 2 hours",
                       details: "Make a mug each and trade them when they come out of the kiln.",
                       tags: ["hands-on"], alex: .never, sam: nil),
            SampleCard(id: "card-games", title: "Board game café", subtitle: "$ · 2–3 hours",
                       details: "Hundreds of games, good coffee, and a staff member to teach you the rules.",
                       tags: ["cozy", "cheap"], alex: .like, sam: nil),
            SampleCard(id: "card-brunch", title: "Bike to brunch", subtitle: "$ · morning · 6 miles",
                       details: "Ride the river trail to the diner with the giant pancakes.",
                       tags: ["active", "morning"], alex: .like, sam: nil),
            SampleCard(id: "card-fort", title: "Living-room movie fort", subtitle: "Free · at home",
                       details: "Every pillow in the house, string lights and a double feature.",
                       tags: ["cozy", "at home"], alex: .love, sam: nil),
        ]),
        SampleDeck(id: "deck-dinners", title: "Dinners this week", kind: .recipes, blurb: "Under 45 minutes, please", age: -86_400, cards: [
            SampleCard(id: "card-curry", title: "Thai green curry", subtitle: "Thai · 35 min", details: "", tags: ["spicy"], alex: .love, sam: .like),
            SampleCard(id: "card-fajitas", title: "Sheet-pan fajitas", subtitle: "Tex-Mex · 30 min", details: "", tags: ["easy"], alex: .like, sam: .like),
            SampleCard(id: "card-risotto", title: "Mushroom risotto", subtitle: "Italian · 45 min", details: "", tags: [], alex: .nope, sam: .love),
            SampleCard(id: "card-salmon", title: "Lemon garlic salmon", subtitle: "30 min", details: "", tags: ["healthy"], alex: .like, sam: .like),
            SampleCard(id: "card-pizza", title: "Homemade pizza night", subtitle: "Italian · 40 min", details: "", tags: ["fun"], alex: .love, sam: .love),
        ]),
        SampleDeck(id: "deck-trip", title: "Long weekend away", kind: .travel, blurb: "Within a 3-hour drive", age: -3 * 86_400, cards: [
            SampleCard(id: "card-cabin", title: "Lake cabin", subtitle: "2 hours · summer", details: "", tags: ["quiet"], alex: .like, sam: nil),
            SampleCard(id: "card-crawl", title: "City food crawl", subtitle: "1 hour · any time", details: "", tags: ["food"], alex: .love, sam: nil),
            SampleCard(id: "card-springs", title: "Hike and hot springs", subtitle: "3 hours · fall", details: "", tags: ["active"], alex: .like, sam: nil),
        ]),
    ]
}
