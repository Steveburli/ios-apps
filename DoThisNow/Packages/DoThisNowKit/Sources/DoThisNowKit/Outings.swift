import Foundation

// Outings (app only, not in the web app).
//
// Places and things to do for a certain mood or situation: good on a rainy
// day, fine solo with the boys, better with the whole family. Say who's with
// you on "What should I do now?" and Tell me what to do can pick one. Real
// tasks with a deadline still come first.

/// Who's with you right now.
public enum Company: String, Codable, CaseIterable, Sendable {
    case me, boys, family

    public var label: String {
        switch self {
        case .me: return "Just me"
        case .boys: return "Solo with the boys"
        case .family: return "Whole family"
        }
    }
}

public struct Outing: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// About how long it takes, getting there included.
    public var minutes: Int
    public var goodInRain: Bool
    /// Who it works for. Empty means anyone.
    public var company: [Company]
    public var notes: String
    public var created: Date
    public var lastDone: Date?
    public var snoozeUntil: Date?

    public init(id: String = newID(), title: String, minutes: Int = 60, goodInRain: Bool = false,
                company: [Company] = [], notes: String = "", created: Date = Date()) {
        self.id = id
        self.title = title
        self.minutes = minutes
        self.goodInRain = goodInRain
        self.company = company
        self.notes = notes
        self.created = created
    }

    public func fits(_ who: Company, raining: Bool) -> Bool {
        (company.isEmpty || company.contains(who)) && (!raining || goodInRain)
    }
}

extension PlannerState {
    public mutating func saveOuting(_ outing: Outing) {
        if let index = outings.firstIndex(where: { $0.id == outing.id }) {
            outings[index] = outing
        } else {
            outings.append(outing)
        }
    }

    public mutating func deleteOuting(_ id: String) {
        outings.removeAll { $0.id == id }
    }

    public mutating func updateOuting(_ id: String, _ change: (inout Outing) -> Void) {
        if let index = outings.firstIndex(where: { $0.id == id }) {
            change(&outings[index])
        }
    }
}

extension Engine {
    /// Ref ids for outing sessions start with this.
    public static let outingPrefix = "outing-"

    public static func outingID(from refID: String) -> String? {
        refID.hasPrefix(outingPrefix) ? String(refID.dropFirst(outingPrefix.count)) : nil
    }

    /// Outings that fit who's with you, the weather and your time. The ones
    /// you haven't done for longest come first. None until you say who's there.
    public func outingPicks(_ context: NowContext, available: Int, skip: Set<String> = []) -> [Candidate] {
        guard let who = context.company else { return [] }
        var out: [Candidate] = []
        let ordered = state.outings.stableSorted { a, b in
            (a.lastDone ?? .distantPast) < (b.lastDone ?? .distantPast)
        }
        for outing in ordered {
            let pickID = Self.outingPrefix + outing.id
            if skip.contains(pickID) || !outing.fits(who, raining: context.raining) { continue }
            if let until = outing.snoozeUntil, until > now { continue }
            if outing.minutes > available { continue }
            var reasons = ["From your Outings list",
                           who == .me ? "Good on your own" : "Works \(who == .boys ? "solo with the boys" : "with the whole family")"]
            if context.raining { reasons.append("Good when it’s raining") }
            reasons.append("About \(TimeText.duration(outing.minutes)), and you have \(TimeText.duration(available))")
            out.append(Candidate(kind: .task, id: pickID, tasks: [], title: outing.title, minutes: outing.minutes,
                                 score: 0, reasons: reasons, finish: true))
        }
        return out
    }

    /// "Tell me what to do" with outings and Someday ideas mixed in: tasks
    /// with a deadline, then up to three outings, then the rest.
    public func recommendWithExtras(_ context: NowContext, available: Int, skip: Set<String> = []) -> [Candidate] {
        let base = recommendWithSomeday(context, available: available, skip: skip)
        let trips = Array(outingPicks(context, available: available, skip: skip).prefix(3))
        guard !trips.isEmpty else { return base }
        let urgent = base.filter { pick in pick.tasks.contains { $0.deadline != nil } }
        let rest = base.filter { pick in !pick.tasks.contains { $0.deadline != nil } }
        return urgent + trips + rest
    }
}
