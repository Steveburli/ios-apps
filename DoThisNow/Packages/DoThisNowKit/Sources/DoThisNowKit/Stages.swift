import Foundation

/// A background stage on the Day (app only): sleeping, working, traveling.
/// A stage isn't an event. It only shades the timeline and never gets
/// bumped or moved, but placing something over it brings up a warning.
public enum StageKind: String, Codable, CaseIterable, Sendable {
    case sleep, work, travel, other

    public var label: String {
        switch self {
        case .sleep: return "Sleeping"
        case .work: return "Working"
        case .travel: return "Traveling"
        case .other: return "Busy"
        }
    }

    public var symbol: String {
        switch self {
        case .sleep: return "moon.zzz"
        case .work: return "briefcase"
        case .travel: return "car"
        case .other: return "circle.dashed"
        }
    }
}

/// A stage you added: on one day, or on the same weekdays every week.
public struct Stage: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var kind: StageKind
    /// Empty uses the kind's label.
    public var name: String
    /// One day, or nil to repeat on `weekdays`.
    public var day: CalendarDay?
    /// 0 = Sunday … 6 = Saturday.
    public var weekdays: [Int]
    /// Minutes after midnight.
    public var start: Int
    public var end: Int

    public init(id: String = newID(), kind: StageKind, name: String = "", day: CalendarDay?, weekdays: [Int] = [],
                start: Int, end: Int) {
        self.id = id
        self.kind = kind
        self.name = name
        self.day = day
        self.weekdays = weekdays
        self.start = max(0, min(start, 1440))
        self.end = max(0, min(end, 1440))
    }

    public var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.label : trimmed
    }

    public func applies(to day: CalendarDay, calendar: Calendar) -> Bool {
        if let own = self.day { return own == day }
        return weekdays.contains(day.weekdayIndex(calendar: calendar))
    }

    private enum CodingKeys: String, CodingKey { case id, kind, name, day, weekdays, start, end }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  kind: try c.decodeIfPresent(StageKind.self, forKey: .kind) ?? .other,
                  name: try c.decodeIfPresent(String.self, forKey: .name) ?? "",
                  day: try c.decodeIfPresent(CalendarDay.self, forKey: .day),
                  weekdays: try c.decodeIfPresent([Int].self, forKey: .weekdays) ?? [],
                  start: try c.decodeIfPresent(Int.self, forKey: .start) ?? 0,
                  end: try c.decodeIfPresent(Int.self, forKey: .end) ?? 0)
    }
}

/// A stage as it lies on one day.
public struct StageSpan: Identifiable, Equatable, Sendable {
    /// A stage's id, or "sleep-night", "sleep-morning", "work" for the ones the app knows.
    public let id: String
    public let kind: StageKind
    public let title: String
    public let start: Int
    public let end: Int
    /// From your settings (sleep and work hours), not added by hand.
    public let builtIn: Bool
}

/// Something you placed that lands on a stage.
public struct StageClash: Identifiable, Equatable, Sendable {
    public let blockID: String
    public let title: String
    public let stage: StageSpan
    public let start: Int
    public let minutes: Int
    /// Where it could start to end right when the stage begins, if that's not before midnight.
    public let before: Int?
    /// Where it could start right after the stage ends, if it still fits in the day.
    public let after: Int?

    public var id: String { blockID + "|" + stage.id }
}

extension PlannerState {
    /// The stages on a day: sleep from your bedtime and wake-up time, work
    /// hours (unless it's a day off), and the ones you added, by start time.
    public func stageSpans(on day: CalendarDay, calendar: Calendar) -> [StageSpan] {
        var spans: [StageSpan] = []
        let wake = max(0, min(settings.wake, 1440))
        let bed = max(0, min(settings.bed, 1440))
        if wake > 0 {
            spans.append(StageSpan(id: "sleep-morning", kind: .sleep, title: "Sleeping", start: 0, end: wake, builtIn: true))
        }
        if bed < 1440 && bed > wake {
            spans.append(StageSpan(id: "sleep-night", kind: .sleep, title: "Sleeping", start: bed, end: 1440, builtIn: true))
        }
        let work = settings.work
        if work.on, work.end > work.start, work.days.contains(day.weekdayIndex(calendar: calendar)), !dayConfig(day).noWork {
            spans.append(StageSpan(id: "work", kind: .work, title: "Working", start: work.start, end: work.end, builtIn: true))
        }
        for stage in stages where stage.end > stage.start && stage.applies(to: day, calendar: calendar) {
            spans.append(StageSpan(id: stage.id, kind: stage.kind, title: stage.title, start: stage.start, end: stage.end,
                                   builtIn: false))
        }
        return spans.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    /// Open blocks on a day that land on a stage. Work tasks in work hours
    /// and clashes you said were fine are left out.
    public func stageClashes(on day: CalendarDay, calendar: Calendar) -> [StageClash] {
        let spans = stageSpans(on: day, calendar: calendar)
        guard !spans.isEmpty else { return [] }
        var clashes: [StageClash] = []
        for block in blocks.filter({ $0.day == day && !$0.done }).sorted(by: { $0.start < $1.start }) {
            for span in spans where block.start < span.end && block.end > span.start {
                if span.kind == .work, isWorkBlock(block) { continue }
                let clash = StageClash(blockID: block.id, title: block.title, stage: span, start: block.start,
                                       minutes: block.minutes,
                                       before: span.start - block.minutes >= 0 ? span.start - block.minutes : nil,
                                       after: span.end + block.minutes <= 1440 ? span.end : nil)
                if stageOK.contains(clash.id) { continue }
                clashes.append(clash)
                break
            }
        }
        return clashes
    }

    private func isWorkBlock(_ block: TimeBlock) -> Bool {
        guard block.ref.source == .app, let task = task(block.ref.id) else { return false }
        return task.area == .work
    }

    /// "That's fine": stop warning about this block on this stage.
    public mutating func acceptClash(_ id: String) {
        if !stageOK.contains(id) { stageOK.append(id) }
        let live = Set(blocks.map(\.id))
        stageOK = stageOK.filter { live.contains(String($0.split(separator: "|").first ?? "")) }
    }

    public mutating func saveStage(_ stage: Stage) {
        if let index = stages.firstIndex(where: { $0.id == stage.id }) {
            stages[index] = stage
        } else {
            stages.append(stage)
        }
    }

    public mutating func deleteStage(_ id: String) {
        stages.removeAll { $0.id == id }
    }
}
