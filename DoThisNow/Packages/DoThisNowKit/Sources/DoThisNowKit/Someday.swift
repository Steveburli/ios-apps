import Foundation

// The Someday list (app only, not in the web app).
//
// Things you'd like to do one day: a movie, a book, a place, dinner with
// friends. Each idea needs only a title; a category (your own life areas,
// such as Social and Leisure) and "with who" are optional. Someday ideas are
// never tasks: they don't show on Tasks' tiers or the Day on their own. They
// reach "Tell me what to do" only from the categories you check there, and
// real tasks with a deadline always come first. A category can have a daily
// time limit; once today's time in it reaches the limit, it isn't suggested
// again until tomorrow. Once a month a check-in asks which ideas you'd still
// be happy to do.

/// One of your life areas, such as Social or Leisure.
public struct SomedayCategory: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    /// The most minutes a day this category is suggested for; 0 means no limit.
    public var dailyLimit: Int

    public init(id: String = newID(), name: String, dailyLimit: Int = 0) {
        self.id = id
        self.name = name
        self.dailyLimit = dailyLimit
    }

    private enum CodingKeys: String, CodingKey { case id, name, dailyLimit }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? newID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        dailyLimit = try c.decodeIfPresent(Int.self, forKey: .dailyLimit) ?? 0
    }
}

/// Something you'd like to do someday.
public struct SomedayItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// nil until you pick one ("Not sorted yet").
    public var categoryID: String?
    /// Optional: who you'd like to do it with.
    public var withWho: String
    /// About how long it takes; 0 means the default hour.
    public var minutes: Int
    public var notes: String
    public var created: Date
    public var done: Bool
    public var doneAt: Date?
    /// "Not now" on the "Do this." card.
    public var snoozeUntil: Date?

    public init(id: String = newID(), title: String, categoryID: String? = nil, withWho: String = "",
                minutes: Int = 0, notes: String = "", created: Date = Date()) {
        self.id = id
        self.title = title
        self.categoryID = categoryID
        self.withWho = withWho
        self.minutes = minutes
        self.notes = notes
        self.created = created
        self.done = false
    }

    /// How long a suggestion of it lasts when no time is set.
    public static let defaultMinutes = 60

    public var length: Int { minutes > 0 ? minutes : Self.defaultMinutes }

    private enum CodingKeys: String, CodingKey {
        case id, title, categoryID, withWho, minutes, notes, created, done, doneAt, snoozeUntil
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? newID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        categoryID = try c.decodeIfPresent(String.self, forKey: .categoryID)
        withWho = try c.decodeIfPresent(String.self, forKey: .withWho) ?? ""
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 0
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        doneAt = try c.decodeIfPresent(Date.self, forKey: .doneAt)
        snoozeUntil = try c.decodeIfPresent(Date.self, forKey: .snoozeUntil)
    }
}

/// The whole Someday list and its settings.
public struct SomedayList: Codable, Equatable, Sendable {
    public var categories: [SomedayCategory] = SomedayList.starterCategories
    public var items: [SomedayItem] = []
    /// Categories checked on "Tell me what to do". Empty keeps Someday out.
    /// `SomedayList.unsortedID` stands for ideas with no category.
    public var include: [String] = []
    /// Minutes spent on Someday ideas by day key, then category id.
    public var used: [String: [String: Int]] = [:]
    /// The last monthly check-in.
    public var lastCheckIn: CalendarDay?

    public init() {}

    /// Stands for "Not sorted yet" (no category) in `include` and `used`.
    public static let unsortedID = "unsorted"
    /// Days between check-ins.
    public static let checkInDays = 30

    public static let starterCategories = [
        SomedayCategory(id: "social", name: "Social"),
        SomedayCategory(id: "leisure", name: "Leisure", dailyLimit: 90),
        SomedayCategory(id: "outings", name: "Places to go"),
    ]

    private enum CodingKeys: String, CodingKey { case categories, items, include, used, lastCheckIn }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        categories = try c.decodeIfPresent([SomedayCategory].self, forKey: .categories) ?? Self.starterCategories
        items = try c.decodeIfPresent([SomedayItem].self, forKey: .items) ?? []
        include = try c.decodeIfPresent([String].self, forKey: .include) ?? []
        used = try c.decodeIfPresent([String: [String: Int]].self, forKey: .used) ?? [:]
        lastCheckIn = try c.decodeIfPresent(CalendarDay.self, forKey: .lastCheckIn)
    }

    public var openItems: [SomedayItem] { items.filter { !$0.done } }

    public func item(_ id: String) -> SomedayItem? { items.first { $0.id == id } }

    public func category(_ id: String?) -> SomedayCategory? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    /// The category an item counts under: its own if it still exists, else unsorted.
    public func groupID(of item: SomedayItem) -> String {
        category(item.categoryID)?.id ?? Self.unsortedID
    }

    public func name(ofGroup id: String) -> String {
        category(id)?.name ?? "Not sorted yet"
    }

    /// Open ideas by category, in category order, with "Not sorted yet" last.
    /// Empty categories are kept, so you can see and add to each one.
    public func grouped() -> [(id: String, name: String, items: [SomedayItem])] {
        let open = openItems
        var out = categories.map { cat in
            (id: cat.id, name: cat.name, items: open.filter { groupID(of: $0) == cat.id })
        }
        let unsorted = open.filter { groupID(of: $0) == Self.unsortedID }
        if !unsorted.isEmpty { out.append((id: Self.unsortedID, name: name(ofGroup: Self.unsortedID), items: unsorted)) }
        return out
    }

    /// Minutes used today in a category.
    public func usedMinutes(_ groupID: String, on day: CalendarDay) -> Int {
        used[day.key]?[groupID] ?? 0
    }

    /// Minutes left today in a category, or nil when it has no limit.
    public func minutesLeft(_ groupID: String, on day: CalendarDay) -> Int? {
        guard let limit = category(groupID)?.dailyLimit, limit > 0 else { return nil }
        return max(0, limit - usedMinutes(groupID, on: day))
    }

    /// Whether the monthly check-in is due: 30 days after the last one, or
    /// for the first one, once the oldest open idea is 30 days old.
    public func checkInDue(today: CalendarDay, calendar: Calendar) -> Bool {
        let open = openItems
        guard !open.isEmpty else { return false }
        if let last = lastCheckIn {
            return last.days(until: today, calendar: calendar) >= Self.checkInDays
        }
        guard let oldest = open.map(\.created).min() else { return false }
        return CalendarDay(oldest, calendar: calendar).days(until: today, calendar: calendar) >= Self.checkInDays
    }
}

// MARK: Changes

extension PlannerState {
    /// Adds an idea. Only the title is needed.
    @discardableResult
    public mutating func addSomeday(_ title: String, categoryID: String? = nil, withWho: String = "",
                                    minutes: Int = 0, at now: Date) -> SomedayItem? {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let item = SomedayItem(title: clean, categoryID: categoryID,
                               withWho: withWho.trimmingCharacters(in: .whitespacesAndNewlines),
                               minutes: max(0, minutes), created: now)
        someday.items.append(item)
        return item
    }

    public mutating func updateSomeday(_ id: String, _ change: (inout SomedayItem) -> Void) {
        guard let index = someday.items.firstIndex(where: { $0.id == id }) else { return }
        change(&someday.items[index])
    }

    /// Takes an idea off the list for good.
    public mutating func deleteSomeday(_ id: String) {
        someday.items.removeAll { $0.id == id }
    }

    /// Counts time spent on an idea against its category's daily limit, and
    /// crosses it off when `finished`.
    public mutating func logSomeday(_ id: String, minutes: Int, finished: Bool, at now: Date, calendar: Calendar) {
        guard let item = someday.item(id) else { return }
        let group = someday.groupID(of: item)
        let key = CalendarDay(now, calendar: calendar).key
        someday.used[key, default: [:]][group, default: 0] += max(0, minutes)
        if finished {
            updateSomeday(id) { i in
                i.done = true
                i.doneAt = now
            }
        }
    }

    /// Puts a done or let-go idea back on the list.
    public mutating func restoreSomeday(_ id: String) {
        updateSomeday(id) { i in
            i.done = false
            i.doneAt = nil
        }
    }

    public mutating func addSomedayCategory(_ name: String, dailyLimit: Int = 0) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        someday.categories.append(SomedayCategory(name: clean, dailyLimit: max(0, dailyLimit)))
    }

    /// Removes a category. Its ideas stay, as "Not sorted yet".
    public mutating func removeSomedayCategory(_ id: String) {
        someday.categories.removeAll { $0.id == id }
        someday.include.removeAll { $0 == id }
        for index in someday.items.indices where someday.items[index].categoryID == id {
            someday.items[index].categoryID = nil
        }
    }

    public mutating func toggleSomedayInclude(_ groupID: String) {
        if someday.include.contains(groupID) {
            someday.include.removeAll { $0 == groupID }
        } else {
            someday.include.append(groupID)
        }
    }

    /// Keeps a week of usage; the limits are per day.
    mutating func pruneSomeday(today: CalendarDay, calendar: Calendar) {
        let cutoff = today.adding(days: -7, calendar: calendar)
        someday.used = someday.used.filter { key, _ in
            guard let day = CalendarDay(key: key) else { return false }
            return day >= cutoff
        }
        let doneCutoff = today.adding(days: -90, calendar: calendar).startDate(calendar: calendar)
        someday.items.removeAll { $0.done && ($0.doneAt ?? $0.created) < doneCutoff }
    }
}

// MARK: Suggesting

extension Engine {
    /// Ref ids for Someday sessions and blocks start with this.
    public static let somedayPrefix = "someday-"

    public static func somedayID(from refID: String) -> String? {
        refID.hasPrefix(somedayPrefix) ? String(refID.dropFirst(somedayPrefix.count)) : nil
    }

    /// Someday ideas that can be suggested now: only from checked categories,
    /// not snoozed or skipped, and with time left today under the category's
    /// limit (at least 10 minutes). Oldest ideas first. Each lasts as long as
    /// the idea, cut to the time you have and the time left in its category.
    public func somedayPicks(available: Int, skip: Set<String> = []) -> [Candidate] {
        let list = state.someday
        let include = Set(list.include)
        guard !include.isEmpty else { return [] }
        var out: [Candidate] = []
        for item in list.openItems.stableSorted(by: { $0.created < $1.created }) {
            let pickID = Self.somedayPrefix + item.id
            if skip.contains(pickID) { continue }
            if let until = item.snoozeUntil, until > now { continue }
            let group = list.groupID(of: item)
            guard include.contains(group) else { continue }
            let left = list.minutesLeft(group, on: today)
            var minutes = min(item.length, max(available, 10))
            if let left { minutes = min(minutes, left) }
            guard minutes >= 10 else { continue }
            var reasons = ["From your Someday list · \(list.name(ofGroup: group))"]
            if !item.withWho.isEmpty { reasons.append("With \(item.withWho)") }
            if let left { reasons.append("\(TimeText.duration(left)) of \(list.name(ofGroup: group)) left today") }
            out.append(Candidate(kind: .task, id: pickID, tasks: [], title: item.title, minutes: minutes,
                                 score: 0, reasons: reasons, finish: minutes >= item.length))
        }
        return out
    }

    /// "Tell me what to do" with Someday ideas mixed in. Real tasks with a
    /// deadline always come first, then up to three Someday ideas from the
    /// checked categories, then the rest of your tasks. With no category
    /// checked this is `recommend` unchanged.
    public func recommendWithSomeday(_ context: NowContext, available: Int, skip: Set<String> = []) -> [Candidate] {
        let real = recommend(context, available: available, skip: skip)
        let ideas = Array(somedayPicks(available: available, skip: skip).prefix(3))
        guard !ideas.isEmpty else { return real }
        let urgent = real.filter { pick in pick.tasks.contains { $0.deadline != nil } }
        let rest = real.filter { pick in !pick.tasks.contains { $0.deadline != nil } }
        return urgent + ideas + rest
    }
}
