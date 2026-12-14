import Foundation

/// How often Steve wants to reach out to someone.
public enum Cadence: String, CaseIterable, Codable, Sendable, Identifiable {
    case weekly, biweekly, monthly, quarterly, twiceYearly

    public var id: String { rawValue }

    /// The cadence in days, used for the overdue ratio.
    public var days: Double {
        switch self {
        case .weekly: return 7
        case .biweekly: return 14
        case .monthly: return 30
        case .quarterly: return 91
        case .twiceYearly: return 182
        }
    }

    public var label: String {
        switch self {
        case .weekly: return "Every week"
        case .biweekly: return "Every 2 weeks"
        case .monthly: return "Every month"
        case .quarterly: return "Every 3 months"
        case .twiceYearly: return "Twice a year"
        }
    }
}

/// How close a friend is. Closer friends rise faster when overdue.
public enum Closeness: String, CaseIterable, Codable, Sendable, Identifiable {
    case inner, good, warm

    public var id: String { rawValue }

    public var weight: Double {
        switch self {
        case .inner: return 1.5
        case .good: return 1.2
        case .warm: return 1.0
        }
    }

    public var label: String {
        switch self {
        case .inner: return "Inner circle"
        case .good: return "Good friend"
        case .warm: return "Keep warm"
        }
    }
}

/// The kind of message a draft is.
public enum MessageType: String, CaseIterable, Codable, Sendable, Identifiable {
    case checkIn, birthday, followUp, congrats, thinkingOfYou, makePlan

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .checkIn: return "Check in"
        case .birthday: return "Birthday"
        case .followUp: return "Follow-up"
        case .congrats: return "Congrats"
        case .thinkingOfYou: return "Thinking of you"
        case .makePlan: return "Make a plan"
        }
    }

    public var symbol: String {
        switch self {
        case .checkIn: return "hand.wave"
        case .birthday: return "gift"
        case .followUp: return "arrow.turn.down.right"
        case .congrats: return "party.popper"
        case .thinkingOfYou: return "heart"
        case .makePlan: return "calendar"
        }
    }
}

public enum DraftStatus: String, CaseIterable, Codable, Sendable {
    case draft, ready, scheduled, sent
}

public enum LogKind: String, CaseIterable, Codable, Sendable {
    case sentViaApp, talkedManual

    public var label: String {
        switch self {
        case .sentViaApp: return "Texted"
        case .talkedManual: return "Talked"
        }
    }
}

/// A birthday without a year.
public struct MonthDay: Hashable, Codable, Sendable {
    public var month: Int
    public var day: Int

    public init(month: Int, day: Int) {
        self.month = month
        self.day = day
    }

    /// Whole days from `now`'s day to the next birthday: 0 on the day itself.
    /// A February 29 birthday falls on February 28 in other years.
    public func daysUntil(from now: Date, calendar: Calendar) -> Int {
        let today = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: today)
        for y in [year, year + 1] {
            if let date = date(in: y, calendar: calendar), date >= today {
                return calendar.dateComponents([.day], from: today, to: date).day ?? 0
            }
        }
        return 365
    }

    /// The birthday's date in a given year (start of day).
    public func date(in year: Int, calendar: Calendar) -> Date? {
        var components = DateComponents(year: year, month: month, day: day)
        if month == 2, day == 29 {
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            if !isLeap { components.day = 28 }
        }
        return calendar.date(from: components)
    }

    public var label: String {
        let names = ["January", "February", "March", "April", "May", "June", "July",
                     "August", "September", "October", "November", "December"]
        guard (1...12).contains(month) else { return "" }
        return "\(names[month - 1]) \(day)"
    }
}
