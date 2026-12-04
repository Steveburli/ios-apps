import Foundation

/// Free time between two meetings on a locked calendar: from the end of one
/// to the start of the next. Overlapping meetings count as one stretch of
/// busy time, so a gap only opens when every meeting so far is over.
public struct MeetingGap: Identifiable, Codable, Hashable, Sendable {
    public var day: CalendarDay
    /// Minutes after midnight: when the meeting before it ends.
    public var start: Int
    /// Minutes after midnight: when the next meeting starts.
    public var end: Int
    /// The meeting that just ended (the one that ends last, when they overlap).
    public var after: String
    /// The meeting coming up.
    public var next: String

    public init(day: CalendarDay, start: Int, end: Int, after: String, next: String) {
        self.day = day
        self.start = start
        self.end = max(start, end)
        self.after = after
        self.next = next
    }

    public var id: String { "\(day.key)@\(start)" }

    public var minutes: Int { end - start }

    /// Minutes still free at `minute` (minutes after midnight on `day`).
    public func minutesLeft(at minute: Double) -> Int {
        max(0, end - max(start, Int(minute.rounded(.up))))
    }

    public func startDate(calendar: Calendar) -> Date {
        day.date(atMinute: Double(start), calendar: calendar)
    }

    public func endDate(calendar: Calendar) -> Date {
        day.date(atMinute: Double(end), calendar: calendar)
    }
}

extension PlannerState {
    /// The gaps between meetings on `day`, in time order. Gaps shorter than
    /// `minMinutes` (the setting, 5 minutes to start) are left out, and so
    /// is the time after the day's last meeting: there's no next meeting to
    /// count down to.
    public func meetingGaps(on day: CalendarDay, minMinutes: Int? = nil) -> [MeetingGap] {
        let shortest = max(1, minMinutes ?? meetingSettings.minGap)
        let sorted = meetings(on: day).stableSorted { ($0.start, $0.end) < ($1.start, $1.end) }
        guard var busyUntil = sorted.first?.end, var last = sorted.first?.title else { return [] }
        var gaps: [MeetingGap] = []
        for meeting in sorted.dropFirst() {
            if meeting.start > busyUntil {
                let gap = MeetingGap(day: day, start: busyUntil, end: meeting.start, after: last, next: meeting.title)
                if gap.minutes >= shortest { gaps.append(gap) }
            }
            if meeting.end >= busyUntil {
                busyUntil = meeting.end
                last = meeting.title
            }
        }
        return gaps
    }

    /// Gaps that open after `now`, today and the next `days - 1` days, soonest
    /// first, at most `limit`. These get a notification when the meeting ends.
    public func upcomingGaps(from now: Date, days: Int = 2, limit: Int = 12, calendar: Calendar) -> [MeetingGap] {
        guard meetingSettings.on, meetingSettings.gapNotices else { return [] }
        let today = CalendarDay(now, calendar: calendar)
        var out: [MeetingGap] = []
        for offset in 0..<max(1, days) {
            let day = today.adding(days: offset, calendar: calendar)
            out += meetingGaps(on: day).filter { $0.startDate(calendar: calendar) > now }
        }
        return Array(out.prefix(limit))
    }

    /// The gap `now` falls in, if any, so the app can offer it without a notification.
    public func currentGap(at now: Date, calendar: Calendar) -> MeetingGap? {
        let today = CalendarDay(now, calendar: calendar)
        let minute = calendar.minuteOfDay(now)
        return meetingGaps(on: today).first { Double($0.start) <= minute && minute < Double($0.end) }
    }
}

// MARK: What fits in a stretch of time

/// Something restful for a gap: a break, a walk or one of your break ideas.
/// These come first in "use this gap", ahead of any task.
public struct RestOption: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case breather, walk, idea
    }

    public let id: String
    public let kind: Kind
    public let title: String
    public let minutes: Int
    /// An SF Symbol name.
    public let symbol: String

    public init(id: String, kind: Kind, title: String, minutes: Int, symbol: String) {
        self.id = id
        self.kind = kind
        self.title = title
        self.minutes = max(1, minutes)
        self.symbol = symbol
    }
}

/// Everything that fits a stretch of free time: rest first, then tasks best first.
public struct GapOptions: Equatable, Sendable {
    public let minutes: Int
    public let rests: [RestOption]
    public let tasks: [Candidate]

    public var isEmpty: Bool { rests.isEmpty && tasks.isEmpty }
}

extension Engine {
    /// A plain break is this long at most; the rest of the gap stays free.
    public static let breatherMinutes = 10
    /// A walk is this long unless you've timed one on Track.
    public static let walkMinutes = 15

    /// Minutes a task needs to count as done in one go: what's left of a
    /// one-time task (your Track timings for it win over its estimate), or
    /// the smallest useful block of a weekly goal. Nil when a goal is met.
    public func minutesToFit(_ task: TaskItem) -> Int? {
        if task.kind == .recurring {
            let left = remaining(task)
            return left > 0 ? min(blockSize(task), left) : nil
        }
        let usual = state.estimate(title: task.title, source: estimate(task)).minutes
        return max(5, usual - task.spent)
    }

    /// Every task that fits in `available` minutes, best first by the same
    /// score as "Tell me what to do" (tier, deadlines, how long it's waited).
    /// One-time tasks fit only when they can be finished; weekly goals fit
    /// when at least one useful block does. Errands are left out (they need
    /// a trip). `context` (optional) also drops tasks that can't be done
    /// where you are, and `include` lets a caller narrow the pool, such as
    /// to work tasks only.
    ///
    /// Shared by "use this gap" and anything else that asks "what can I do
    /// with N minutes?".
    public func tasksThatFit(minutes available: Int, context: NowContext? = nil,
                             where include: (TaskItem) -> Bool = { _ in true }) -> [Candidate] {
        guard available > 0 else { return [] }
        let positions = tierPositions()
        var out: [Candidate] = []
        for task in state.activeTasks {
            if task.kind == .errand || !include(task) { continue }
            if let until = task.snoozeUntil, until > now { continue }
            if let context, !fits(task, context) { continue }
            guard let need = minutesToFit(task), need <= available else { continue }
            var (score, reasons) = scoreTask(task, context: context, ref: now, position: positions[task.id])
            let minutes: Int
            let finish: Bool
            if task.kind == .recurring {
                minutes = max(need, min(available, remaining(task), sessionCap(task)))
                finish = false
                reasons.append("A \(TimeText.duration(minutes)) block counts toward this week")
            } else {
                minutes = need
                finish = true
                score += 12
                reasons.append("About \(TimeText.duration(minutes)), so you can finish it")
            }
            out.append(Candidate(kind: .task, id: task.id, tasks: [task], title: task.title, minutes: minutes,
                                 score: score, reasons: reasons, finish: finish))
        }
        return out.stableSorted { $0.score > $1.score }
    }

    /// Restful things that fit `available` minutes: a short break, a walk,
    /// then your break ideas that fit (longest first). A walk idea of your
    /// own takes the place of the plain walk.
    public func restsThatFit(minutes available: Int) -> [RestOption] {
        guard available > 0 else { return [] }
        var out = [RestOption(id: "rest-breather", kind: .breather, title: "Take a break",
                              minutes: min(available, Self.breatherMinutes), symbol: "cup.and.saucer")]
        let ideas = state.breakFits(minutes: available)
        let ownWalk = ideas.first { $0.idea.symbol == "figure.walk" || $0.idea.name.lowercased().contains("walk") }
        if let ownWalk {
            out.append(RestOption(id: "rest-idea-" + ownWalk.idea.id, kind: .walk, title: ownWalk.idea.name,
                                  minutes: ownWalk.minutes, symbol: ownWalk.idea.symbol))
        } else {
            let usual = state.estimate(title: "Take a walk", source: Self.walkMinutes).minutes
            out.append(RestOption(id: "rest-walk", kind: .walk, title: "Take a walk",
                                  minutes: min(available, usual), symbol: "figure.walk"))
        }
        for fit in ideas where fit.idea.id != ownWalk?.idea.id {
            out.append(RestOption(id: "rest-idea-" + fit.idea.id, kind: .idea, title: fit.idea.name,
                                  minutes: fit.minutes, symbol: fit.idea.symbol))
        }
        return out
    }

    /// What to offer for a stretch of `available` minutes.
    public func gapOptions(minutes available: Int, context: NowContext? = nil,
                           where include: (TaskItem) -> Bool = { _ in true }) -> GapOptions {
        GapOptions(minutes: available, rests: restsThatFit(minutes: available),
                   tasks: tasksThatFit(minutes: available, context: context, where: include))
    }
}
