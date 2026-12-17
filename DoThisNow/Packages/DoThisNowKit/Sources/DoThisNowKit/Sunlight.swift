import Foundation

/// The daily sunlight check-in (app only). A day counts once you log any
/// time outside: the "Outside" Track timer, or a quick "I was outside" tick.
public struct SunlightLog: Codable, Equatable, Sendable {
    /// The ready-made "Outside" activity on the Track tab, once it's made.
    public var activityID: String?
    /// Minutes ticked by hand ("I was outside"), by day key.
    public var manual: [String: Int] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey { case activityID, manual }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        activityID = try c.decodeIfPresent(String.self, forKey: .activityID)
        manual = try c.decodeIfPresent([String: Int].self, forKey: .manual) ?? [:]
    }
}

/// One day on the sunlight card's 7-day row.
public struct SunDay: Equatable, Sendable {
    public let day: CalendarDay
    public let minutes: Int

    public var counts: Bool { minutes > 0 }
}

extension PlannerState {
    public static let outsideName = "Outside"

    /// The Outside activity, if it's still on the Track tab.
    public var outsideActivity: Activity? {
        if let id = sunlight.activityID, let found = activity(id) { return found }
        return activity(matching: Self.outsideName)
    }

    /// Makes the Outside activity the first time, so it's on the Track tab
    /// and can be a Home Screen start button. If you deleted it, it stays
    /// gone until you start the Outside timer from the sunlight card.
    @discardableResult
    public mutating func ensureOutsideActivity(force: Bool = false) -> String {
        if let existing = outsideActivity {
            sunlight.activityID = existing.id
            return existing.id
        }
        if sunlight.activityID != nil && !force { return sunlight.activityID ?? "" }
        let made = Activity(name: Self.outsideName, symbol: "sun.max")
        activities.append(made)
        sunlight.activityID = made.id
        return made.id
    }

    /// Minutes outside on a day: Outside timings that started that day, the
    /// Outside timer if it's running now, and minutes ticked by hand.
    public func outsideMinutes(on day: CalendarDay, now: Date, calendar: Calendar) -> Int {
        var seconds = 0.0
        if let id = outsideActivity?.id {
            for timing in timings where timing.activityID == id && CalendarDay(timing.start, calendar: calendar) == day {
                seconds += timing.seconds
            }
            if let run = running, run.activityID == id, CalendarDay(run.startedAt, calendar: calendar) == day {
                seconds += max(0, now.timeIntervalSince(run.startedAt))
            }
        }
        let timed = Int((seconds / 60).rounded())
        return timed + (sunlight.manual[day.key] ?? 0)
    }

    /// Whether the Outside timer is running.
    public var outsideRunning: Bool {
        guard let run = running, let id = outsideActivity?.id else { return false }
        return run.activityID == id
    }

    /// The last 7 days, oldest first, ending today.
    public func sunWeek(today: CalendarDay, now: Date, calendar: Calendar) -> [SunDay] {
        (0..<7).reversed().map { back in
            let day = today.adding(days: -back, calendar: calendar)
            return SunDay(day: day, minutes: outsideMinutes(on: day, now: now, calendar: calendar))
        }
    }

    /// Days in a row you got outside, counting back from today. Today only
    /// breaks the streak once it's over, so a streak still shows in the morning.
    public func sunStreak(today: CalendarDay, now: Date, calendar: Calendar) -> Int {
        var count = 0
        var day = today
        if outsideMinutes(on: day, now: now, calendar: calendar) == 0 {
            day = day.adding(days: -1, calendar: calendar)
        }
        while count < 366, outsideMinutes(on: day, now: now, calendar: calendar) > 0 {
            count += 1
            day = day.adding(days: -1, calendar: calendar)
        }
        return count
    }

    /// "I was outside": minutes you forgot to time.
    public mutating func logOutside(minutes: Int, on day: CalendarDay) {
        guard minutes > 0 else { return }
        sunlight.manual[day.key, default: 0] += minutes
    }

    /// Takes back the last hand-ticked minutes for a day.
    public mutating func clearManualOutside(on day: CalendarDay) {
        sunlight.manual[day.key] = nil
    }

    /// Hand-ticked minutes are kept for 60 days.
    mutating func pruneSunlight(today: CalendarDay, calendar: Calendar) {
        let cutoff = today.adding(days: -60, calendar: calendar)
        sunlight.manual = sunlight.manual.filter { key, _ in
            guard let day = CalendarDay(key: key) else { return false }
            return day >= cutoff
        }
    }

    /// When the "Been outside yet?" reminder should fire for a day, or nil
    /// when it shouldn't (check-in off, reminder off, already outside, or past).
    public func sunReminder(on day: CalendarDay, now: Date, calendar: Calendar) -> Date? {
        guard settings.sunCheckIn, settings.sunRemind else { return nil }
        guard outsideMinutes(on: day, now: now, calendar: calendar) == 0 else { return nil }
        let at = day.date(atMinute: Double(settings.sunRemindAt), calendar: calendar)
        return at > now ? at : nil
    }
}
