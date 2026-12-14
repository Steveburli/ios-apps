import Foundation

/// A time of day as minutes after midnight.
public struct TimeOfDay: Hashable, Codable, Sendable {
    public var minutes: Int

    public init(hour: Int, minute: Int = 0) {
        minutes = hour * 60 + minute
    }

    public init(minutes: Int) {
        self.minutes = ((minutes % 1440) + 1440) % 1440
    }

    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }
    public var label: String { Phrases.time(hour: hour, minute: minute) }

    /// This time on `day`'s date.
    public func on(_ day: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    public static func of(_ date: Date, calendar: Calendar) -> TimeOfDay {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }
}

/// When not to send: by default 9 PM to 8 AM. The start is included, the end is not.
public struct QuietHours: Hashable, Codable, Sendable {
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(start: TimeOfDay = TimeOfDay(hour: 21), end: TimeOfDay = TimeOfDay(hour: 8)) {
        self.start = start
        self.end = end
    }

    public static let standard = QuietHours()

    public var isOff: Bool { start == end }

    public var label: String { "\(start.label) to \(end.label)" }

    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        guard !isOff else { return false }
        let m = TimeOfDay.of(date, calendar: calendar).minutes
        if start.minutes < end.minutes {
            return m >= start.minutes && m < end.minutes
        }
        return m >= start.minutes || m < end.minutes
    }

    /// The time moved out of quiet hours, to the moment they end. Times outside are kept.
    public func adjust(_ date: Date, calendar: Calendar) -> Date {
        guard contains(date, calendar: calendar) else { return date }
        let endToday = end.on(date, calendar: calendar)
        if endToday > date { return endToday }
        return calendar.date(byAdding: .day, value: 1, to: endToday) ?? endToday
    }
}

/// The times offered on the Schedule sheet. Settings can change them.
public struct ReminderTimes: Hashable, Codable, Sendable {
    public var evening: TimeOfDay
    public var morning: TimeOfDay
    public var weekend: TimeOfDay

    public init(evening: TimeOfDay = TimeOfDay(hour: 19), morning: TimeOfDay = TimeOfDay(hour: 9),
                weekend: TimeOfDay = TimeOfDay(hour: 10)) {
        self.evening = evening
        self.morning = morning
        self.weekend = weekend
    }

    public static let standard = ReminderTimes()
}

public struct QuickPick: Hashable, Sendable {
    public enum Kind: String, Sendable { case tonight, tomorrow, saturday }
    public var kind: Kind
    public var date: Date
    /// "Tonight 7 PM", "Tomorrow 9 AM", "Saturday 10 AM" (named from where the time lands).
    public var title: String
    /// Set when quiet hours moved the time.
    public var movedForQuietHours: Bool
}

public enum Scheduler {
    /// Tonight (if it's still ahead), tomorrow morning, and Saturday (this one, or next if it's
    /// already past). Each is moved out of quiet hours; picks that land on the same time are dropped.
    public static func quickPicks(now: Date, times: ReminderTimes = .standard, quiet: QuietHours = .standard,
                                  calendar: Calendar) -> [QuickPick] {
        var picks: [QuickPick] = []
        func add(_ kind: QuickPick.Kind, _ raw: Date) {
            let date = quiet.adjust(raw, calendar: calendar)
            guard date > now, !picks.contains(where: { $0.date == date }) else { return }
            picks.append(QuickPick(kind: kind, date: date, title: title(for: date, now: now, calendar: calendar),
                                   movedForQuietHours: date != raw))
        }
        let today = calendar.startOfDay(for: now)
        add(.tonight, times.evening.on(today, calendar: calendar))
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) {
            add(.tomorrow, times.morning.on(tomorrow, calendar: calendar))
        }
        // Saturday is weekday 7. Today if it's Saturday and the time is ahead, else the next one.
        let weekday = calendar.component(.weekday, from: today)
        var ahead = (7 - weekday + 7) % 7
        if ahead == 0, times.weekend.on(today, calendar: calendar) <= now { ahead = 7 }
        if let saturday = calendar.date(byAdding: .day, value: ahead, to: today) {
            add(.saturday, times.weekend.on(saturday, calendar: calendar))
        }
        return picks
    }

    /// "Tonight 7 PM", "Today 10 AM", "Tomorrow 9 AM", "Saturday 10 AM", named from the date itself.
    static func title(for date: Date, now: Date, calendar: Calendar) -> String {
        let day = Phrases.comingDay(date, now: now, calendar: calendar)
        let name: String
        switch day {
        case "today": name = calendar.component(.hour, from: date) >= 17 ? "Tonight" : "Today"
        case "tomorrow": name = "Tomorrow"
        default: name = day
        }
        return "\(name) \(Phrases.time(date, calendar: calendar))"
    }
}
