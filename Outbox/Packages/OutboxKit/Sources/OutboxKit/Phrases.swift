import Foundation

/// Plain-words pieces for reasons and labels. English only, like the rest of the app.
public enum Phrases {
    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "7 PM", "7:30 PM", "12 AM".
    public static func time(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return time(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    public static func time(hour: Int, minute: Int) -> String {
        let suffix = hour < 12 ? "AM" : "PM"
        let h = hour % 12 == 0 ? 12 : hour % 12
        return minute == 0 ? "\(h) \(suffix)" : String(format: "%d:%02d %@", h, minute, suffix)
    }

    /// "Sunday".
    public static func weekday(_ date: Date, calendar: Calendar) -> String {
        weekdays[calendar.component(.weekday, from: date) - 1]
    }

    /// "Nov 3".
    public static func shortDate(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.month, .day], from: date)
        return "\(months[(parts.month ?? 1) - 1]) \(parts.day ?? 1)"
    }

    /// Whole calendar days from `date` to `now` (positive when `date` is in the past).
    public static func daysBetween(_ date: Date, and now: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
    }

    /// A past day, close by: "today", "yesterday", "Tuesday" (within the last week), else "Nov 3".
    public static func pastDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        let days = daysBetween(date, and: now, calendar: calendar)
        switch days {
        case ...0: return "today"
        case 1: return "yesterday"
        case 2...6: return weekday(date, calendar: calendar)
        default: return shortDate(date, calendar: calendar)
        }
    }

    /// A coming day: "today", "tomorrow", "Thursday" (within the next week), else "Nov 3".
    public static func comingDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        let days = -daysBetween(date, and: now, calendar: calendar)
        switch days {
        case ...0: return "today"
        case 1: return "tomorrow"
        case 2...6: return weekday(date, calendar: calendar)
        default: return shortDate(date, calendar: calendar)
        }
    }

    /// "5 days", "3 weeks", "2 months", "over a year".
    public static func span(days: Int) -> String {
        switch days {
        case ..<2: return "a day"
        case ..<14: return "\(days) days"
        case ..<60: return "\(days / 7) weeks"
        case ..<365: return "\(days / 30) months"
        default: return "over a year"
        }
    }

    /// "Was due at 7 PM" today, "Was due yesterday at 7 PM", "Was due Tuesday at 7 PM".
    public static func wasDue(_ date: Date, now: Date, calendar: Calendar) -> String {
        let day = pastDay(date, now: now, calendar: calendar)
        let at = time(date, calendar: calendar)
        return day == "today" ? "Was due at \(at)" : "Was due \(day) at \(at)"
    }

    /// "Tonight at 7 PM", "Tomorrow at 9 AM", "Saturday at 10 AM", "Nov 3 at 9 AM".
    public static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        let day = comingDay(date, now: now, calendar: calendar)
        let at = time(date, calendar: calendar)
        if day == "today" {
            return calendar.component(.hour, from: date) >= 17 ? "Tonight at \(at)" : "Today at \(at)"
        }
        return "\(day.prefix(1).uppercased() + day.dropFirst()) at \(at)"
    }
}

public enum TextBits {
    /// The first non-empty line, trimmed and kept short for a notification.
    public static func firstLine(_ text: String, limit: Int = 80) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        guard line.count > limit else { return line }
        return String(line.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// "Sam" from "Sam Rivera".
    public static func firstName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    /// "Sam", "Sam and Jo", "Sam, Jo and Lee".
    public static func names(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    /// Capitalizes the first letter, leaving the rest alone.
    public static func sentence(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// Lowers the first letter unless it starts a name-like word ("I", or a word that's all capitals).
    public static func lowerFirst(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstWord = t.split(separator: " ").first.map(String.init) ?? ""
        if firstWord == "I" || firstWord.hasPrefix("I'") || (firstWord.count > 1 && firstWord == firstWord.uppercased()) {
            return t
        }
        return t.prefix(1).lowercased() + t.dropFirst()
    }

    /// Adds a period unless the text already ends with punctuation.
    public static func withPeriod(_ text: String) -> String {
        guard let last = text.last else { return text }
        return ".!?…".contains(last) ? text : text + "."
    }
}
