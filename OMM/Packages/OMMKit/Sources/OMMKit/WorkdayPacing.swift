import Foundation

/// Workday pacing settings: spread one workout's sets across the workday so it
/// is done before work ends. Saved under `pacing.v1`, apart from the program,
/// so Reset Program keeps it.
public struct PacingSettings: Codable, Equatable, Sendable {
    public static let minRestRange = 5...90
    public static let minRestStep = 5
    public static let everyChoices = [30, 45, 60, 90, 120]
    /// Monday to Friday, as `Calendar` weekdays (1 is Sunday).
    public static let weekdays: Set<Int> = [2, 3, 4, 5, 6]

    public var enabled: Bool
    /// The first nudge of the day.
    public var workStart: TimeOfDay
    /// The workout should be over by then.
    public var workEnd: TimeOfDay
    /// Never plan a rest shorter than this between supersets.
    public var minRestMinutes: Int
    /// Minutes between the "start now" nudges.
    public var everyMinutes: Int
    /// `Calendar` weekdays (1 is Sunday) that are workdays.
    public var workdays: Set<Int>
    /// Used in "Hey Steve, …". Empty leaves the name out.
    public var name: String

    public init(enabled: Bool = false,
                workStart: TimeOfDay = TimeOfDay(hour: 9, minute: 0),
                workEnd: TimeOfDay = TimeOfDay(hour: 17, minute: 0),
                minRestMinutes: Int = 20,
                everyMinutes: Int = 60,
                workdays: Set<Int> = PacingSettings.weekdays,
                name: String = "") {
        self.enabled = enabled
        self.workStart = workStart
        self.workEnd = workEnd
        self.minRestMinutes = minRestMinutes
        self.everyMinutes = everyMinutes
        self.workdays = workdays
        self.name = name
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, workStart, workEnd, minRestMinutes, everyMinutes, workdays, name
    }

    /// Fields added later fall back to their defaults.
    public init(from decoder: Decoder) throws {
        let defaults = PacingSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? defaults.enabled
        workStart = try c.decodeIfPresent(TimeOfDay.self, forKey: .workStart) ?? defaults.workStart
        workEnd = try c.decodeIfPresent(TimeOfDay.self, forKey: .workEnd) ?? defaults.workEnd
        minRestMinutes = try c.decodeIfPresent(Int.self, forKey: .minRestMinutes) ?? defaults.minRestMinutes
        everyMinutes = try c.decodeIfPresent(Int.self, forKey: .everyMinutes) ?? defaults.everyMinutes
        workdays = try c.decodeIfPresent(Set<Int>.self, forKey: .workdays) ?? defaults.workdays
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? defaults.name
    }

    public func isWorkday(_ date: Date, calendar: Calendar = .current) -> Bool {
        workdays.contains(calendar.component(.weekday, from: date))
    }
}

/// One planned pacing notification.
public struct PacingReminder: Equatable, Sendable {
    public enum Kind: String, Sendable {
        /// "If you start now, you can rest about X minutes…"
        case nudge
        /// "If you don't start by 2:11, you'll have to work out after work."
        case warning
        /// At the latest start time.
        case lastCall
    }

    public let kind: Kind
    public let date: Date
    public let title: String
    public let body: String
}

/// The math. A workout is `sets` sets of about `minutesPerSet` each, done as
/// three supersets with a rest between them (so two rests), then any cardio.
/// Starting now with `m` minutes until work ends, each rest is
///
///     (m − sets × minutesPerSet − cardio) ÷ rests
///
/// 9 sets at 9:00 with work ending at 5:00: (480 − 9) ÷ 2 ≈ 235 minutes.
/// At 1:00 it's (240 − 9) ÷ 2 ≈ 115. The latest start that still fits is
/// end − (sets × minutesPerSet + rests × minimum rest + cardio):
/// 9 sets with 20-minute rests need 49 minutes, so start by 4:11.
public enum WorkdayPacing {
    /// About how long one set takes, getting set up included.
    public static let minutesPerSet = 1
    /// The "start by" warning comes this long before the latest start.
    public static let warningLeadMinutes = 30
    /// Workdays planned ahead, today included, so nudges still come on days the app isn't opened.
    public static let workdaysAhead = 3

    /// Rests in a workout of `sets` sets: one between each pair of supersets.
    public static func rests(forSets sets: Int) -> Int {
        max(0, min(sets, WorkoutPlan.setsPerGroup) - 1)
    }

    /// Minutes the whole workout takes at a given rest.
    public static func minutesNeeded(sets: Int, restMinutes: Int, cardioMinutes: Int = 0) -> Int {
        guard sets > 0 else { return 0 }
        return sets * minutesPerSet + rests(forSets: sets) * restMinutes + cardioMinutes
    }

    /// Rest in seconds between supersets so `setsLeft` sets (with `restsLeft` rests
    /// between and before them) and the cardio end at `end`. Nil when there
    /// are no rests to spread. Never below zero.
    public static func restSeconds(from now: Date, until end: Date, setsLeft: Int, restsLeft: Int,
                                   cardioMinutes: Int = 0) -> Int? {
        guard restsLeft > 0 else { return nil }
        let free = end.timeIntervalSince(now) - Double((setsLeft * minutesPerSet + cardioMinutes) * 60)
        return max(0, Int(free / Double(restsLeft)))
    }

    /// Whole minutes of rest between supersets when starting a fresh workout now.
    public static func restMinutesIfStartingNow(_ now: Date, end: Date, sets: Int, cardioMinutes: Int = 0) -> Int? {
        restSeconds(from: now, until: end, setsLeft: sets, restsLeft: rests(forSets: sets), cardioMinutes: cardioMinutes)
            .map { $0 / 60 }
    }

    /// The last start time that still finishes by `end` with the minimum rest.
    /// Rounded down to the minute.
    public static func latestStart(end: Date, sets: Int, minRestMinutes: Int, cardioMinutes: Int = 0,
                                   calendar: Calendar = .current) -> Date {
        let needed = minutesNeeded(sets: sets, restMinutes: minRestMinutes, cardioMinutes: cardioMinutes)
        return end.addingTimeInterval(TimeInterval(-needed * 60))
    }

    // MARK: Today

    /// What the home card shows.
    public enum Status: Equatable, Sendable {
        case off
        /// Not a workday.
        case dayOff
        /// A workout was started or sets were logged today.
        case doneToday
        /// Nothing picked, or the program is finished.
        case nothingToDo
        /// Before the workday starts: the rest if started right at the start.
        case beforeWork(startsAt: Date, restMinutes: Int, latestStart: Date, end: Date)
        /// Starting now fits with at least the minimum rest.
        case open(restMinutes: Int, latestStart: Date, end: Date)
        /// Past the latest start but before the end of work: rests would be short.
        case tight(restMinutes: Int, end: Date)
        /// Work is over.
        case afterWork

        /// Whether the home card has something to act on: during work hours, with
        /// a workout still to start (App HQ, 2026-12-14). Days off, a workout
        /// already started, nothing picked, and before or after work hide it.
        public var showsCard: Bool {
            switch self {
            case .open, .tight: return true
            case .off, .dayOff, .doneToday, .nothingToDo, .beforeWork, .afterWork: return false
            }
        }
    }

    public static func status(settings: PacingSettings, sets: Int, cardioMinutes: Int = 0,
                              startedToday: Bool, now: Date, calendar: Calendar = .current) -> Status {
        guard settings.enabled else { return .off }
        guard settings.isWorkday(now, calendar: calendar) else { return .dayOff }
        if startedToday { return .doneToday }
        guard sets > 0 else { return .nothingToDo }
        guard let start = settings.workStart.date(on: now, calendar: calendar),
              let end = settings.workEnd.date(on: now, calendar: calendar), end > start else { return .off }
        if now >= end { return .afterWork }
        let latest = latestStart(end: end, sets: sets, minRestMinutes: settings.minRestMinutes,
                                 cardioMinutes: cardioMinutes, calendar: calendar)
        if now < start {
            let rest = restMinutesIfStartingNow(start, end: end, sets: sets, cardioMinutes: cardioMinutes) ?? 0
            return .beforeWork(startsAt: start, restMinutes: rest, latestStart: latest, end: end)
        }
        let rest = restMinutesIfStartingNow(now, end: end, sets: sets, cardioMinutes: cardioMinutes) ?? 0
        if now <= latest {
            return .open(restMinutes: rest, latestStart: latest, end: end)
        }
        return .tight(restMinutes: rest, end: end)
    }

    // MARK: Notifications

    /// Notifications from `now` on, for today (unless `skipToday`) and the next
    /// workdays, `workdaysAhead` workdays in all:
    /// - a nudge at the start of work and every `everyMinutes` after, saying how
    ///   long each rest would be if started then
    /// - a warning `warningLeadMinutes` before the latest start
    /// - a last call at the latest start
    /// Days where the workout can't fit with the minimum rest get nothing.
    public static func plan(settings: PacingSettings, sets: Int, cardioMinutes: Int = 0, skipToday: Bool,
                            now: Date, calendar: Calendar = .current) -> [PacingReminder] {
        guard settings.enabled, sets > 1 else { return [] }
        let today = calendar.startOfDay(for: now)
        var reminders: [PacingReminder] = []
        var workdaysSeen = 0
        for offset in 0..<14 {
            guard workdaysSeen < workdaysAhead,
                  let day = calendar.date(byAdding: .day, value: offset, to: today) else { break }
            guard settings.isWorkday(day, calendar: calendar) else { continue }
            workdaysSeen += 1
            if offset == 0 && skipToday { continue }
            reminders += plan(on: day, settings: settings, sets: sets, cardioMinutes: cardioMinutes,
                              now: now, calendar: calendar)
        }
        return reminders.sorted { $0.date < $1.date }
    }

    private static func plan(on day: Date, settings: PacingSettings, sets: Int, cardioMinutes: Int,
                             now: Date, calendar: Calendar) -> [PacingReminder] {
        guard let start = settings.workStart.date(on: day, calendar: calendar),
              let end = settings.workEnd.date(on: day, calendar: calendar), end > start else { return [] }
        let latest = latestStart(end: end, sets: sets, minRestMinutes: settings.minRestMinutes,
                                 cardioMinutes: cardioMinutes, calendar: calendar)
        guard latest >= start else { return [] }
        let warningAt = max(start, latest.addingTimeInterval(TimeInterval(-warningLeadMinutes * 60)))
        let latestText = clockText(latest, calendar: calendar)
        let endText = clockText(end, calendar: calendar)
        var reminders: [PacingReminder] = []

        // Nudges stop 10 minutes short of the warning so the two don't pile up.
        let step = TimeInterval(max(15, settings.everyMinutes) * 60)
        var time = start
        while time < warningAt.addingTimeInterval(-600) {
            if time > now, let rest = restMinutesIfStartingNow(time, end: end, sets: sets, cardioMinutes: cardioMinutes) {
                reminders.append(PacingReminder(
                    kind: .nudge, date: time, title: "Time to start your workout?",
                    body: "\(greeting(settings.name)), if you start your workout now, you can rest about \(durationText(rest)) between supersets."))
            }
            time = time.addingTimeInterval(step)
        }
        if warningAt > now {
            reminders.append(PacingReminder(
                kind: .warning, date: warningAt, title: "Start by \(latestText)",
                body: "If you don't start by \(latestText), you'll have to work out after work."))
        }
        if latest > warningAt, latest > now {
            reminders.append(PacingReminder(
                kind: .lastCall, date: latest, title: "Last call: start now",
                body: "Start now and rest \(durationText(settings.minRestMinutes)) between supersets to finish by \(endText)."))
        }
        return reminders
    }

    // MARK: Wording

    /// "Hey Steve" or "Hey".
    public static func greeting(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Hey" : "Hey \(trimmed)"
    }

    /// "58 minutes", "1 minute", "1 hour", "1 hour 8 minutes", "2 hours".
    public static func durationText(_ minutes: Int) -> String {
        func unit(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return unit(rest, "minute") }
        if rest == 0 { return unit(hours, "hour") }
        return "\(unit(hours, "hour")) \(unit(rest, "minute"))"
    }

    /// "58 min", "1 hr", "1 hr 55 min", for tight spots.
    public static func shortDurationText(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    /// "2:11", the way people say it (no AM or PM).
    public static func clockText(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = (parts.hour ?? 0) % 12 == 0 ? 12 : (parts.hour ?? 0) % 12
        return String(format: "%d:%02d", hour, parts.minute ?? 0)
    }
}
