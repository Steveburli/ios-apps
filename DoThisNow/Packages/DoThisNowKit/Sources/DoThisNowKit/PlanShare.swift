import Foundation

/// "Share my plan" (app only): you pick what to share, text the link yourself,
/// and she types replies on a web page. Each reply comes back as a note on
/// its task and waits on the Suggestions card. Nothing is guessed from her words.
public enum ShareRange: String, Codable, CaseIterable, Sendable {
    case today, tomorrow, week, weekend

    public var label: String {
        switch self {
        case .today: return "Today"
        case .tomorrow: return "Tomorrow"
        case .week: return "This week"
        case .weekend: return "This weekend"
        }
    }

    /// The heading she sees.
    public var heading: String {
        switch self {
        case .today: return "My plan for today"
        case .tomorrow: return "My plan for tomorrow"
        case .week: return "My plan for this week"
        case .weekend: return "My plan for this weekend"
        }
    }

    /// The days it covers. The week runs through Sunday, and on a Sunday the
    /// weekend is just that day.
    public func days(from today: CalendarDay, calendar: Calendar) -> [CalendarDay] {
        // 0 = Sunday, so Monday has 6 days after it and Sunday none.
        let untilSunday = (7 - today.weekdayIndex(calendar: calendar)) % 7
        let offsets: [Int]
        switch self {
        case .today: offsets = [0]
        case .tomorrow: offsets = [1]
        case .week: offsets = Array(0...untilSunday)
        case .weekend: offsets = untilSunday == 0 ? [0] : [untilSunday - 1, untilSunday]
        }
        return offsets.map { today.adding(days: $0, calendar: calendar) }
    }
}

/// One line you can tick on the Share my plan screen.
public struct ShareRow: Identifiable, Equatable, Sendable {
    public let ref: SourceRef
    public let title: String
    /// nil for a task that isn't on one of the days.
    public let day: CalendarDay?
    /// Minutes after midnight, when it has a time.
    public let start: Int?
    public let minutes: Int?
    /// Ticked to begin with. Work tasks and routines never are.
    public let picked: Bool

    public var id: String {
        (day?.key ?? "any") + "|" + ref.key
    }
}

/// What the web page shows. Only titles, days and times ever leave the phone.
public struct PlanPage: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        public var name: String
        public var items: [Item]
    }

    public struct Item: Codable, Equatable, Sendable {
        public var id: String
        public var title: String
        /// "2:00 PM · 30m", or empty.
        public var when: String
    }

    public var v = 1
    public var heading: String
    public var message: String
    public var days: [Day]
}

/// A plan you shared, kept until its replies can't arrive any more.
public struct SharedPlan: Codable, Identifiable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var id: String
        public var ref: SourceRef
        public var title: String
    }

    /// How long after the page closes the website still hands over replies.
    public static let grace: TimeInterval = 14 * 86_400

    public var secret: String
    public var heading: String
    public var made: Date
    /// When the page stops opening: the end of the day after the last day.
    public var expires: Date
    public var items: [Item]
    /// Replies already taken in.
    public var seen: [String]

    public var id: String { PlanBox.id(for: secret) }

    public init(secret: String, heading: String, made: Date, expires: Date, items: [Item], seen: [String] = []) {
        self.secret = secret
        self.heading = heading
        self.made = made
        self.expires = expires
        self.items = items
        self.seen = seen
    }

    public func link(page: URL) -> URL {
        URL(string: page.absoluteString + "#" + secret) ?? page
    }

    public func isOpen(at now: Date) -> Bool { now < expires }
}

/// A reply as the website holds it: locked, with the time it arrived.
public struct SealedReply: Codable, Equatable, Sendable {
    public var id: String
    /// Seconds since 1970, by the website's clock.
    public var at: Double
    public var box: String

    public init(id: String, at: Double, box: String) {
        self.id = id
        self.at = at
        self.box = box
    }
}

/// What's inside a reply.
struct PlanReply: Codable {
    var item: String
    var text: String
}

/// Her words on a task, with who and when.
public struct TaskComment: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var from: String
    public var at: Date
    public var text: String
}

extension Engine {
    /// What you could share for `range`: what's on each day with a time, then
    /// what's waiting for a time or due that day, then every other open task,
    /// unticked, in case you want to add one.
    public func shareRows(_ range: ShareRange) -> [ShareRow] {
        var rows: [ShareRow] = []
        var used = Set<String>()
        for day in range.days(from: today, calendar: calendar) {
            var onDay = Set<String>()
            func add(_ ref: SourceRef, _ title: String, start: Int? = nil, minutes: Int? = nil) {
                guard !title.isEmpty, onDay.insert(ref.key).inserted else { return }
                used.insert(ref.key)
                rows.append(ShareRow(ref: ref, title: title, day: day, start: start, minutes: minutes, picked: startsPicked(ref)))
            }
            let blocks = state.blocks.filter { $0.day == day && !$0.done && !$0.ref.id.hasPrefix("rest-") }
            for block in blocks.stableSorted(by: { $0.start < $1.start }) {
                // A task's own title, in case it was renamed after it was placed.
                let title = block.ref.source == .app ? state.task(block.ref.id)?.title : nil
                add(block.ref, title ?? block.title, start: block.start, minutes: block.minutes)
            }
            for entry in queued(on: day) {
                add(entry.task.ref, entry.task.title)
            }
            for task in state.activeTasks where task.deadline == day {
                add(SourceRef(.app, task.id), task.title)
            }
        }
        for task in state.activeTasks.stableSorted(by: { $0.tier < $1.tier }) {
            let ref = SourceRef(.app, task.id)
            guard !used.contains(ref.key), !task.title.isEmpty else { continue }
            rows.append(ShareRow(ref: ref, title: task.title, day: nil, start: nil, minutes: nil, picked: false))
        }
        return rows
    }

    private func startsPicked(_ ref: SourceRef) -> Bool {
        state.area(of: ref) != .work && !ref.id.hasPrefix(Self.routinePrefix)
    }

    /// The page she sees and the phone's own record of it, from the ticked rows.
    public func sharePlan(_ range: ShareRange, rows: [ShareRow], message: String,
                          secret: String = PlanBox.newSecret()) -> (page: PlanPage, plan: SharedPlan) {
        var items: [SharedPlan.Item] = []
        func pageItem(_ row: ShareRow) -> PlanPage.Item {
            // Counted, not the task's real ID: nothing about the app leaks out.
            let id = "i\(items.count + 1)"
            items.append(SharedPlan.Item(id: id, ref: row.ref, title: row.title))
            var when = ""
            if let day = row.day, let start = row.start {
                when = formats.time(day, Double(start))
                if let minutes = row.minutes { when += " · " + TimeText.duration(minutes) }
            }
            return PlanPage.Item(id: id, title: row.title, when: when)
        }
        let days = range.days(from: today, calendar: calendar)
        var sections: [PlanPage.Day] = days.compactMap { day in
            let mine = rows.filter { $0.day == day }.map(pageItem)
            guard !mine.isEmpty else { return nil }
            return PlanPage.Day(name: "\(formats.weekdayName(day)), \(formats.monthDay(day.startDate(calendar: calendar)))", items: mine)
        }
        let others = rows.filter { $0.day == nil }.map(pageItem)
        if !others.isEmpty { sections.append(PlanPage.Day(name: sections.isEmpty ? "On my list" : "Also on my list", items: others)) }

        let page = PlanPage(heading: range.heading,
                            message: String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500)), days: sections)
        let expires = (days.last ?? today).adding(days: 2, calendar: calendar).startDate(calendar: calendar)
        return (page, SharedPlan(secret: secret, heading: range.heading, made: now, expires: expires, items: items))
    }
}

extension PlannerState {
    /// Who her replies are marked as.
    public static let replyLabel = "From my wife"
    static let replyLimit = 1000

    /// Takes in replies the website is holding. Each is added once, as a note
    /// on its task and a suggestion to answer. Returns the new ones.
    @discardableResult
    public mutating func takeReplies(_ replies: [SealedReply], for planID: String) -> [Suggestion] {
        guard let index = sharedPlans.firstIndex(where: { $0.id == planID }) else { return [] }
        var added: [Suggestion] = []
        for reply in replies.stableSorted(by: { $0.at < $1.at }) where !sharedPlans[index].seen.contains(reply.id) {
            sharedPlans[index].seen.append(reply.id)
            // One that won't open, or is about nothing on this plan, is skipped for good.
            guard let data = try? PlanBox.open(reply.box, .reply, secret: sharedPlans[index].secret),
                  let inside = try? JSONDecoder().decode(PlanReply.self, from: data),
                  let item = sharedPlans[index].items.first(where: { $0.id == inside.item }) else { continue }
            let text = String(inside.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.replyLimit))
            guard !text.isEmpty else { continue }
            let at = Date(timeIntervalSince1970: reply.at)
            let taskID = item.ref.id
            updateTask(taskID) {
                $0.comments.append(TaskComment(id: reply.id, from: Self.replyLabel, at: at, text: text))
            }
            let suggestion = Suggestion(taskID: taskID, kind: .note, at: at, from: Self.replyLabel, text: text,
                                        oldTier: task(taskID)?.tier ?? 3, replyID: reply.id, title: item.title)
            suggestions.append(suggestion)
            added.append(suggestion)
        }
        return added
    }

    /// Forgets plans whose replies can't arrive any more.
    mutating func pruneSharedPlans(now: Date) {
        sharedPlans.removeAll { now > $0.expires.addingTimeInterval(SharedPlan.grace) }
    }
}
