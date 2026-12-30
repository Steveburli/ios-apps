import Foundation

/// The clock every place runs on. Hours are Indiana hours wherever the phone is.
public enum LocalTime {
    public static let zone = TimeZone(identifier: "America/Indiana/Indianapolis") ?? .current

    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    public static func text(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// "9 AM" or "9:15 AM".
    public static func clock(_ date: Date) -> String {
        calendar.component(.minute, from: date) == 0 ? text(date, "h a") : text(date, "h:mm a")
    }

    /// Minutes after midnight.
    public static func minute(_ date: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    public static func date(_ day: Day, minute: Int = 0) -> Date {
        let midnight = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? Date()
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: midnight) ?? midnight
    }
}

/// A date on the calendar, with no time.
public struct Day: Hashable, Sendable, Comparable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date) {
        let parts = LocalTime.calendar.dateComponents([.year, .month, .day], from: date)
        self.init(parts.year ?? 2000, parts.month ?? 1, parts.day ?? 1)
    }

    /// From "2026-12-30".
    public init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(parts[0], parts[1], parts[2])
    }

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private var noon: Date {
        Self.utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    public func adding(_ days: Int) -> Day {
        let date = Self.utc.date(byAdding: .day, value: days, to: noon) ?? noon
        let parts = Self.utc.dateComponents([.year, .month, .day], from: date)
        return Day(parts.year ?? year, parts.month ?? month, parts.day ?? day)
    }

    /// 0 is Sunday.
    public var weekday: Int { Self.utc.component(.weekday, from: noon) - 1 }

    var dayOfYear: Int { Self.utc.ordinality(of: .day, in: .year, for: noon) ?? 1 }

    /// "05-23"
    public var monthDay: String { String(format: "%02d-%02d", month, day) }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

/// `hours.json`: only places whose posted hours are clear. Ported from the
/// site's `js/island-open.js`.
public struct HoursBook: Decodable, Equatable, Sendable {
    public struct Entry: Decodable, Equatable, Sendable {
        var week: String
        var everyDay: Bool?
        var from: String?
        var until: String?
        var on: [String: String]?
        var spans: [[String]]?
        var firstFriday: String?
    }

    var parks: [String]
    var places: [String: Entry]

    public struct Block: Equatable, Sendable {
        public let from: Int
        public let to: Int
    }

    private static let dayNames = ["su", "mo", "tu", "we", "th", "fr", "sa"]

    /// The open blocks on a day, or nil when we can't say.
    public func blocks(slug: String, category: String, on day: Day) -> [Block]? {
        let entry = places[slug] ?? (parks.contains(slug) ? Entry(week: "mo-su sun", everyDay: true) : nil)
        guard let entry else { return nil }
        let date = day.description
        if let from = entry.from, date < from { return nil }
        if let until = entry.until, date > until { return nil }
        if let special = entry.on?[date] { return Self.blocks(special, day) }
        if entry.everyDay != true && Self.isHoliday(day, library: category == "Library") { return nil }
        var week = entry.week
        for span in entry.spans ?? [] where span.count == 3 && date >= span[0] && date <= span[1] {
            week = span[2]
        }
        if week == "closed" { return [] }
        if let first = entry.firstFriday, day.weekday == 5, day.day <= 7 { return Self.blocks(first, day) }
        return Self.blocks(Self.line(week, day.weekday), day)
    }

    /// The part of "mo-th 9:00-20:00; sa 9:00-14:00" for one weekday.
    private static func line(_ week: String, _ weekday: Int) -> String {
        var found = ""
        for part in week.split(separator: ";") {
            let words = part.split(separator: " ", maxSplits: 1).map(String.init)
            guard words.count == 2 else { continue }
            let days = words[0].split(separator: "-").map(String.init)
            guard let first = dayNames.firstIndex(of: days[0]) else { continue }
            let last = days.count > 1 ? dayNames.firstIndex(of: days[1]) ?? first : first
            let inside = first <= last ? weekday >= first && weekday <= last : weekday >= first || weekday <= last
            if inside { found = words[1].trimmingCharacters(in: .whitespaces) }
        }
        return found
    }

    private static func minutes(_ text: Substring) -> Int {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }

    private static func blocks(_ text: String, _ day: Day) -> [Block] {
        if text.isEmpty || text == "closed" { return [] }
        if text.hasPrefix("sun") {
            let sun = sun(day)
            let opens = text.dropFirst(4)
            return [Block(from: opens.isEmpty ? sun.rise : max(sun.rise, minutes(opens)), to: sun.set)]
        }
        return text.split(separator: ",").compactMap { block in
            let ends = block.split(separator: "-")
            return ends.count == 2 ? Block(from: minutes(ends[0]), to: minutes(ends[1])) : nil
        }
    }

    /// Sunrise and sunset over Fishers, in minutes, to within a few minutes.
    static func sun(_ day: Day) -> (rise: Int, set: Int) {
        let rad = Double.pi / 180
        let lat = 39.9568, lon = -86.0075
        let g = 2 * Double.pi / 365 * Double(day.dayOfYear - 1)
        var eq = 0.000075 + 0.001868 * cos(g)
        eq -= 0.032077 * sin(g)
        eq -= 0.014615 * cos(2 * g)
        eq -= 0.040849 * sin(2 * g)
        eq *= 229.18
        var dec = 0.006918 - 0.399912 * cos(g)
        dec += 0.070257 * sin(g)
        dec -= 0.006758 * cos(2 * g)
        dec += 0.000907 * sin(2 * g)
        let ha = acos(cos(90.833 * rad) / (cos(lat * rad) * cos(dec)) - tan(lat * rad) * tan(dec)) / rad
        // 17:00 UTC is 12 or 13 on Fishers clocks.
        let noonUTC = Date(timeIntervalSince1970: LocalTime.date(day, minute: 12 * 60).timeIntervalSince1970)
        let offset = Double(LocalTime.zone.secondsFromGMT(for: noonUTC)) / 3600
        let mid = 720 - 4 * lon - eq + offset * 60
        return (Int((mid - 4 * ha).rounded()), Int((mid + 4 * ha).rounded()))
    }

    /// Many places close or shorten their day without saying so on the hours page.
    static func isHoliday(_ day: Day, library: Bool) -> Bool {
        if ["01-01", "07-04", "12-24", "12-25", "12-31"].contains(day.monthDay) { return true }
        let weekday = day.weekday, week = (day.day + 6) / 7, m = day.month
        if weekday == 1 && ((m == 5 && day.day > 24) || (m == 9 && week == 1)) { return true }
        if m == 11 && weekday == 4 && week == 4 { return true }
        if library && weekday == 1 && week == 3 && (m == 1 || m == 2) { return true }
        // Easter.
        let y = day.year
        let a = y % 19, b = y / 100, c = y % 100
        let h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let k = (a + 11 * h + 22 * l) / 451
        let e = h + l - 7 * k + 114
        return m == e / 31 && day.day == e % 31 + 1
    }
}
