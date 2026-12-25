import SwiftUI
import Observation
import MutualKit

/// What's on screen and who's swiping on this phone. Nothing here syncs.
@Observable
@MainActor
final class Session {
    enum Sheet: Identifiable {
        case player(String)
        case groups
        case newDeck
        case card(String)
        /// Add many cards to a deck, or to a deck you pick when it's nil.
        case importCards(String?)
        case spin(String)
        case qr(String)
        /// Start a round on a deck.
        case startRound(String)
        /// Pick a ready-made deck, opened on one deck when given.
        case starter(String?)
        /// Write or change a deck's questions.
        case questions(String)
        /// Fill in one person's answers to a deck's questions: (deck, person).
        case answer(String, String)
        /// Everyone's answers to a deck's questions.
        case allAnswers(String)
        /// Put a deck's matches on a calendar in one go.
        case calendar(String)
        /// Build a new plan (itinerary card) in a deck, or edit one when a card is given.
        case plan(deck: String, card: String?)
        /// "Plan something new": the guided journey.
        case journey

        var id: String {
            switch self {
            case .player(let group): return "player-" + group
            case .groups: return "groups"
            case .newDeck: return "new-deck"
            case .card(let id): return "card-" + id
            case .importCards(let deck): return "import-" + (deck ?? "any")
            case .spin(let deck): return "spin-" + deck
            case .qr(let group): return "qr-" + group
            case .startRound(let deck): return "round-" + deck
            case .starter(let deck): return "starter-" + (deck ?? "all")
            case .questions(let deck): return "questions-" + deck
            case .answer(let deck, let player): return "answer-" + deck + "-" + player
            case .allAnswers(let deck): return "answers-" + deck
            case .calendar(let deck): return "calendar-" + deck
            case .plan(let deck, let card): return "plan-" + deck + "-" + (card ?? "new")
            case .journey: return "journey"
            }
        }
    }

    enum DeckTab: Hashable { case swipe, results, overlap, cards }

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let message: String
    }

    static let readOnlyMessage = "You can look around, but changes won’t save. Ask the person who invited you to let you make changes."

    var path: [String] = []
    var sheet: Sheet?
    var toast: Toast?
    /// The tab a deck opens on, for a deck just created.
    var openingTab: [String: DeckTab] = [:]
    var currentGroupID: String? {
        didSet { UserDefaults.standard.set(currentGroupID, forKey: Keys.group) }
    }
    /// Decks showing their vetting while a round is running. Rounds show by default.
    var vettingShown: Set<String> = []
    /// A deck the journey just made, until its "Your plan is ready" banner is closed.
    var journeyMade: JourneyMade?
    /// A group just joined from a link: its newest planned deck opens once it arrives.
    var openPlannedIn: String?
    /// The player picker opens by itself once per launch.
    var pickerShown = false
    /// Deck~person pairs whose questions already opened by themselves this launch.
    var formShown: Set<String> = []
    /// A file opened in Mutual from another app, waiting for the import sheet.
    var pendingImport: PendingImport?
    /// The home screen tab on show.
    var homeCategory: DeckCategory = .all
    /// The kind a new deck starts with, when it's made from a tab.
    var newDeckKind: DeckKind?
    /// Home screen tabs this phone hid.
    var hiddenCategories: Set<DeckCategory> = [] {
        didSet { UserDefaults.standard.set(hiddenCategories.map(\.rawValue), forKey: Keys.hiddenCategories) }
    }
    /// The admin is looking at the app the way players see it.
    var previewAsPlayer = false {
        didSet { UserDefaults.standard.set(previewAsPlayer, forKey: Keys.previewAsPlayer) }
    }
    /// Deck ID → when this phone last saw its "just decided" banner.
    private var seenDecided: [String: Double] = [:] {
        didSet { UserDefaults.standard.set(seenDecided, forKey: Keys.seenDecided) }
    }

    private var players: [String: String] {
        didSet { UserDefaults.standard.set(players, forKey: Keys.players) }
    }
    /// Names this phone added or confirmed. Picking any other name in a shared
    /// group asks first, because swipes count as that person's.
    private var knownPlayers: Set<String> = [] {
        didSet { UserDefaults.standard.set(Array(knownPlayers), forKey: Keys.knownPlayers) }
    }
    @ObservationIgnored private var undoStacks: [String: [String]] = [:]
    private(set) var undoRevision = 0

    private enum Keys {
        static let group = "mutual.group"
        static let players = "mutual.players"
        static let knownPlayers = "mutual.knownPlayers"
        static let seenDecided = "mutual.seenDecided"
        static let hiddenCategories = "mutual.hiddenCategories"
        static let previewAsPlayer = "mutual.previewAsPlayer"
    }

    init() {
        if Screenshots.isActive {
            currentGroupID = Screenshots.groupID
            players = [Screenshots.groupID: Screenshots.meID]
            pickerShown = true
            openScreenshotScreen()
            return
        }
        currentGroupID = UserDefaults.standard.string(forKey: Keys.group)
        players = UserDefaults.standard.dictionary(forKey: Keys.players) as? [String: String] ?? [:]
        knownPlayers = Set(UserDefaults.standard.stringArray(forKey: Keys.knownPlayers) ?? Array(players.values))
        seenDecided = UserDefaults.standard.dictionary(forKey: Keys.seenDecided) as? [String: Double] ?? [:]
        hiddenCategories = Set((UserDefaults.standard.stringArray(forKey: Keys.hiddenCategories) ?? []).compactMap(DeckCategory.init(rawValue:)))
        previewAsPlayer = UserDefaults.standard.bool(forKey: Keys.previewAsPlayer)
    }

    /// Players get the simple view: only the decks opened to them, straight
    /// into swiping. The person who made the group is its admin and keeps
    /// every tool, unless they turned on "Preview as a player".
    func isPlayer(in group: SwipeGroup?) -> Bool {
        guard let group else { return false }
        return !group.isOwned || previewAsPlayer
    }

    func isPlayer(groupID: String, store: CloudStore) -> Bool {
        isPlayer(in: store.groups[groupID])
    }

    /// Someone else marked a card decided since this phone last looked.
    func hasNewDecision(_ deck: Deck, myName: String?) -> Bool {
        guard let at = deck.decidedAt, !deck.decidedCards.isEmpty, deck.decidedBy != myName else { return false }
        return at.timeIntervalSince1970 > (seenDecided[deck.id] ?? 0)
    }

    func markDecisionSeen(_ deck: Deck) {
        seenDecided[deck.id] = Date().timeIntervalSince1970
    }

    /// Goes to the screen named by `-screenshots` (see `Screenshots`).
    private func openScreenshotScreen() {
        let deck = Screenshots.dateDeckID
        switch Screenshots.screen {
        case "swipe":
            path = [deck]
        case "results":
            openingTab[deck] = .results
            path = [deck]
        case "overlap":
            openingTab[deck] = .overlap
            path = [deck]
        case "card":
            path = [deck]
            sheet = .card(Screenshots.picnicCardID)
        case "import":
            openingTab[deck] = .cards
            path = [deck]
            pendingImport = PendingImport(text: Screenshots.importSample, name: "Sample", isCSV: false)
            sheet = .importCards(deck)
        case "spin":
            openingTab[deck] = .results
            path = [deck]
            sheet = .spin(deck)
        case "round":
            path = [Screenshots.dinnerDeckID]
        case "roundresults":
            openingTab[Screenshots.dinnerDeckID] = .results
            path = [Screenshots.dinnerDeckID]
        case "startround":
            path = [deck]
            sheet = .startRound(deck)
        case "playerhome":
            previewAsPlayer = true
        case "player":
            previewAsPlayer = true
            path = [Screenshots.dinnerDeckID]
        case "opengroup":
            // A deck nobody has swiped yet: no rounds, only "Open to the group".
            path = [Screenshots.starterDeckID]
            sheet = .startRound(Screenshots.starterDeckID)
        case "newname":
            // Someone who just joined the group and hasn't said who they are.
            players = [:]
            sheet = .player(Screenshots.groupID)
        case "emptytab":
            homeCategory = .purchases
        case "starter":
            sheet = .starter(nil)
        case "starterpreview":
            sheet = .starter("dinners")
        case "plan":
            path = [Screenshots.planDeckID]
        case "plancard":
            path = [Screenshots.planDeckID]
            sheet = .card(Screenshots.planCardID)
        case "planedit":
            openingTab[Screenshots.planDeckID] = .cards
            path = [Screenshots.planDeckID]
            sheet = .plan(deck: Screenshots.planDeckID, card: Screenshots.planCardID)
        case "starterswipe":
            path = [Screenshots.starterDeckID]
        case "questions":
            path = [Screenshots.tripDeckID]
            sheet = .questions(Screenshots.tripDeckID)
        case "answer":
            // Alex filled these in for Sam; Sam looks them over and confirms.
            path = [Screenshots.tripDeckID]
            sheet = .answer(Screenshots.tripDeckID, Screenshots.meID)
        case "allanswers":
            path = [Screenshots.tripDeckID]
            sheet = .allAnswers(Screenshots.tripDeckID)
        case "cardphotos":
            path = [Screenshots.starterDeckID]
            sheet = .card(Screenshots.photoCardID)
        case "journey":
            sheet = .journey
        default:
            break
        }
    }

    /// Whether a deck shows its round (true) or its vetting (false).
    func showsRound(_ deck: Deck) -> Bool {
        deck.activeRound != nil && !vettingShown.contains(deck.id)
    }

    /// The group on screen: the one picked, else the first.
    func group(in store: CloudStore) -> SwipeGroup? {
        if let id = currentGroupID, let group = store.groups[id] { return group }
        return store.sortedGroups.first
    }

    /// Who's swiping on this phone in a group, if they still exist.
    func me(in groupID: String, store: CloudStore) -> String? {
        guard let id = players[groupID], store.players[id] != nil else { return nil }
        return id
    }

    func setMe(_ playerID: String, in groupID: String) {
        players[groupID] = playerID
        knownPlayers.insert(playerID)
    }

    /// Whether this name is already used on this phone.
    func knows(_ playerID: String) -> Bool {
        knownPlayers.contains(playerID)
    }

    func show(_ message: String) {
        toast = Toast(message: message)
    }

    // MARK: Undo, per deck and person

    private func undoKey(_ deckID: String, _ playerID: String) -> String { deckID + "~" + playerID }

    func pushUndo(card cardID: String, deck deckID: String, player playerID: String) {
        undoStacks[undoKey(deckID, playerID), default: []].append(cardID)
        undoRevision += 1
    }

    func popUndo(deck deckID: String, player playerID: String) -> String? {
        let card = undoStacks[undoKey(deckID, playerID)]?.popLast()
        undoRevision += 1
        return card
    }

    func canUndo(deck deckID: String, player playerID: String) -> Bool {
        _ = undoRevision
        return !(undoStacks[undoKey(deckID, playerID)] ?? []).isEmpty
    }

    func clearUndo(deck deckID: String, player playerID: String) {
        undoStacks[undoKey(deckID, playerID)] = []
        undoRevision += 1
    }
}
