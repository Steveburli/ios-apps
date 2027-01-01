import Foundation

/// A timer started with one tap and named later (App HQ, 2026-12-31). It only
/// stores when it started and stopped, so it stays right while the app is closed.
public struct QuickTimer: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var start: Date
    /// Nil while it's running.
    public var end: Date?
    public var title: String
    public var details: String
    /// A `CardioActivity` name when it's tagged as cardio. Its minutes then
    /// count toward This week on the Cardio tab once it stops.
    public var cardioActivity: String?

    public init(id: UUID = UUID(), start: Date, end: Date? = nil, title: String = "", details: String = "",
                cardioActivity: String? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.title = title
        self.details = details
        self.cardioActivity = cardioActivity
    }

    public var isRunning: Bool { end == nil }

    public var isUntitled: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func seconds(now: Date) -> Int {
        max(0, Int((end ?? now).timeIntervalSince(start)))
    }

    /// Whole minutes for the cardio log, at least 1.
    public func cardioMinutes(now: Date) -> Int {
        max(1, Int((Double(seconds(now: now)) / 60).rounded()))
    }

    /// The cardio log entry for a stopped timer tagged as cardio. It shares the
    /// timer's id, so changing or untagging the timer updates the same entry.
    public var cardioEntry: CardioEntry? {
        guard let end, let cardioActivity else { return nil }
        return CardioEntry(id: id, activity: cardioActivity, date: end, minutes: cardioMinutes(now: end))
    }
}

/// Every one-tap timer, newest first. Saved apart from the program
/// (`quickTimers.v1`), so Reset Program keeps them.
public struct QuickTimerLog: Codable, Equatable, Sendable {
    public private(set) var timers: [QuickTimer]

    public init(timers: [QuickTimer] = []) {
        self.timers = timers.sorted { $0.start > $1.start }
    }

    public var running: QuickTimer? { timers.first(where: \.isRunning) }

    /// Stopped timers that still need a title.
    public var untitled: [QuickTimer] { timers.filter { !$0.isRunning && $0.isUntitled } }

    /// Stopped timers that have one.
    public var titled: [QuickTimer] { timers.filter { !$0.isRunning && !$0.isUntitled } }

    /// Starts a timer. Only one runs at a time: false (and no change) if one already is.
    @discardableResult
    public mutating func start(at now: Date) -> Bool {
        guard running == nil else { return false }
        timers.insert(QuickTimer(start: now), at: 0)
        return true
    }

    /// Stops the running timer and returns it, or nil when none is running.
    @discardableResult
    public mutating func stop(at now: Date) -> QuickTimer? {
        guard let index = timers.firstIndex(where: \.isRunning) else { return nil }
        timers[index].end = max(now, timers[index].start)
        return timers[index]
    }

    /// Saves a title, details or cardio tag. The times are left alone, so an
    /// editor left open can't restart a timer that has stopped since.
    public mutating func describe(id: UUID, title: String, details: String, cardioActivity: String?) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        timers[index].details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        timers[index].cardioActivity = cardioActivity
    }

    public mutating func remove(id: UUID) {
        timers.removeAll { $0.id == id }
    }

    /// The evening reminder to name timers.
    public struct Reminder: Equatable, Sendable {
        public let date: Date
        public let count: Int
    }

    public static let reminderHour = 20
    public static let reminderMinute = 30

    /// One reminder at 8:30 PM on the day a timer was left without a title (the
    /// next evening if it started after that). Each timer is mentioned once, so
    /// an old one never keeps nagging. Nil when there's nothing ahead.
    public func reminder(now: Date, calendar: Calendar = .current) -> Reminder? {
        let evening = DateComponents(hour: Self.reminderHour, minute: Self.reminderMinute)
        let dates = timers.filter(\.isUntitled)
            .compactMap { calendar.nextDate(after: $0.start, matching: evening, matchingPolicy: .nextTime) }
            .filter { $0 > now }
        guard let next = dates.min() else { return nil }
        return Reminder(date: next, count: dates.filter { $0 == next }.count)
    }
}
