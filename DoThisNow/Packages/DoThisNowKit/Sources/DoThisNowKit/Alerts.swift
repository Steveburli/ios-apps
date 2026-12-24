import Foundation

// Gentle heads-ups and staged timer alerts (app only, not in the web app).
//
// A heads-up is one soft warning before a must-start time: "Get the boys up
// in 20 minutes". It chimes once and stops by itself, and the app shows a
// countdown until the time. Nothing happens at the time itself.
//
// Timer alerts warn as a timer runs out: gently at 80%, firmer at 90%, more
// at 95%, and a real alarm at 100% until you stop it.

/// One heads-up, on a task or an event.
public struct HeadsUp: Codable, Equatable, Identifiable, Sendable {
    public enum Ref: String, Codable, Sendable { case task, event }

    public var id: String
    public var ref: Ref
    public var refID: String
    /// Used for tasks; an event's own title, day and start win.
    public var title: String
    public var day: CalendarDay
    /// The must-start time, minutes after midnight.
    public var start: Int
    /// How many minutes of warning.
    public var warn: Int

    public init(id: String = newID(), ref: Ref, refID: String, title: String, day: CalendarDay, start: Int, warn: Int = 20) {
        self.id = id
        self.ref = ref
        self.refID = refID
        self.title = title
        self.day = day
        self.start = start
        self.warn = warn
    }

    public static let warnChoices = [5, 10, 15, 20, 30, 45, 60]
}

/// A heads-up with real times.
public struct HeadsUpWindow: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let day: CalendarDay
    public let warn: Int
    public let warnAt: Date
    public let deadline: Date

    /// True from the chime until the must-start time.
    public func isCounting(at now: Date) -> Bool {
        now >= warnAt && now < deadline
    }
}

extension PlannerState {
    public func headsUp(for ref: HeadsUp.Ref, _ refID: String) -> HeadsUp? {
        headsUps.first { $0.ref == ref && $0.refID == refID }
    }

    /// One heads-up per task or event; nil removes it.
    public mutating func setHeadsUp(_ headsUp: HeadsUp?, for ref: HeadsUp.Ref, _ refID: String) {
        headsUps.removeAll { $0.ref == ref && $0.refID == refID }
        if let headsUp { headsUps.append(headsUp) }
    }

    /// Every heads-up that still means something, soonest first. A finished or
    /// deleted task or event has none.
    public func headsUpWindows(calendar: Calendar) -> [HeadsUpWindow] {
        headsUps.compactMap { item -> HeadsUpWindow? in
            var title = item.title
            var day = item.day
            var start = item.start
            switch item.ref {
            case .task:
                guard let task = self.task(item.refID), task.isActive else { return nil }
                title = task.title
            case .event:
                guard let event = events.first(where: { $0.id == item.refID }) else { return nil }
                title = event.title
                day = event.day
                start = event.start
            }
            let deadline = day.date(atMinute: Double(start), calendar: calendar)
            return HeadsUpWindow(id: item.id, title: title, day: day, warn: item.warn,
                                 warnAt: deadline.addingTimeInterval(-Double(item.warn) * 60), deadline: deadline)
        }
        .sorted { $0.warnAt < $1.warnAt }
    }

    /// Drops heads-ups whose day has passed or whose task or event is gone.
    mutating func pruneHeadsUps(today: CalendarDay) {
        let taskIDs = Set(tasks.map(\.id))
        let events = self.events
        headsUps.removeAll { item in
            switch item.ref {
            case .task:
                return item.day < today || !taskIDs.contains(item.refID)
            case .event:
                guard let event = events.first(where: { $0.id == item.refID }) else { return true }
                return event.day < today
            }
        }
    }
}

/// How far along a timer is when it alerts.
public enum TimerStage: Int, CaseIterable, Sendable {
    case gentle, firm, strong, final

    public var fraction: Double {
        switch self {
        case .gentle: return 0.8
        case .firm: return 0.9
        case .strong: return 0.95
        case .final: return 1
        }
    }
}

public enum TimerAlerts {
    /// The shortest gap between two alerts, so short timers don't bunch up.
    public static let minGap: TimeInterval = 30

    /// The alerts for a timer of this many seconds, as seconds after it
    /// starts (not counting pauses). The last one always rings; earlier ones
    /// are skipped when they would crowd it or each other.
    public static func stages(total: TimeInterval) -> [(stage: TimerStage, at: TimeInterval)] {
        guard total > 0 else { return [] }
        var out: [(stage: TimerStage, at: TimeInterval)] = []
        var last = -TimeInterval.infinity
        for stage in TimerStage.allCases where stage != .final {
            let at = total * stage.fraction
            if total - at >= minGap, at - last >= minGap {
                out.append((stage, at))
                last = at
            }
        }
        out.append((.final, total))
        return out
    }
}
