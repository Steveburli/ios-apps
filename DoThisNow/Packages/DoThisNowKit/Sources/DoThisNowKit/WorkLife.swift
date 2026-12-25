import Foundation

// Work and personal tasks. App only (not in the web app).
//
// Every task is Work or Personal. A Reminders list can be marked as a work
// list, and a task can be set by hand. During work hours both kinds show,
// and a quick filter narrows to one. Outside work hours work tasks are gone
// everywhere: `Engine.init` scopes its state with `scoped(at:calendar:)`, so
// Now, Tell me what to do, Tasks, the Inbox, the Day, the week and anything
// built on an `Engine` later never sees them. Keep that the one place.

public enum TaskArea: String, Codable, CaseIterable, Sendable {
    case work, personal

    public var label: String {
        switch self {
        case .work: return "Work"
        case .personal: return "Personal"
        }
    }
}

/// The quick filter during work hours.
public enum AreaFilter: String, Codable, CaseIterable, Sendable {
    case both, work, personal

    public var label: String {
        switch self {
        case .both: return "Both"
        case .work: return "Work"
        case .personal: return "Personal"
        }
    }
}

/// When work tasks are allowed. Days are 0 = Sunday … 6 = Saturday, times
/// are minutes after midnight in the phone's time zone. The end is not
/// included: at exactly 5:00 PM work is over. An end at or before the start
/// runs past midnight into the next day.
public struct WorkWindow: Codable, Equatable, Sendable {
    public var days: [Int] = [1, 2, 3, 4, 5]
    public var start = 8 * 60
    public var end = 17 * 60

    public init(days: [Int] = [1, 2, 3, 4, 5], start: Int = 8 * 60, end: Int = 17 * 60) {
        self.days = days
        self.start = start
        self.end = end
    }

    private enum CodingKeys: String, CodingKey { case days, start, end }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent([Int].self, forKey: .days) ?? days
        start = try c.decodeIfPresent(Int.self, forKey: .start) ?? start
        end = try c.decodeIfPresent(Int.self, forKey: .end) ?? end
    }

    /// Whether `date` falls inside the window, read in `calendar`'s time zone.
    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        let weekday = calendar.component(.weekday, from: date) - 1
        let minute = calendar.minuteOfDay(date)
        let s = Double(start), e = Double(end)
        if s < e {
            return days.contains(weekday) && minute >= s && minute < e
        }
        // Overnight: the evening part on a work day, or the morning after one.
        let yesterday = (weekday + 6) % 7
        return (days.contains(weekday) && minute >= s) || (days.contains(yesterday) && minute < e)
    }
}

public struct WorkLifeSettings: Codable, Equatable, Sendable {
    /// Off: no split, every task always shows.
    public var on = true
    public var window = WorkWindow()
    /// Reminders lists whose tasks are Work, by list ID. Everything else is Personal.
    public var workLists: [String] = []
    /// The quick filter, used only during work hours.
    public var filter: AreaFilter = .both

    public init() {}

    private enum CodingKeys: String, CodingKey { case on, window, workLists, filter }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? on
        window = try c.decodeIfPresent(WorkWindow.self, forKey: .window) ?? window
        workLists = try c.decodeIfPresent([String].self, forKey: .workLists) ?? []
        filter = try c.decodeIfPresent(AreaFilter.self, forKey: .filter) ?? filter
    }
}

extension PlannerState {
    // MARK: What kind a task is

    /// Set by hand wins, then the Reminders list, then Personal.
    public func area(of task: TaskItem) -> TaskArea {
        if let area = task.area { return area }
        if let list = task.reminderListID { return area(ofList: list) }
        return .personal
    }

    public func area(ofList listID: String) -> TaskArea {
        workLife.workLists.contains(listID) ? .work : .personal
    }

    /// For a block, a queued task or an Inbox row. Inbox items are Personal.
    public func area(of ref: SourceRef) -> TaskArea {
        switch ref.source {
        case .app: return task(ref.id).map { area(of: $0) } ?? .personal
        case .reminders: return tasks.first { $0.reminderID == ref.id }.map { area(of: $0) } ?? .personal
        case .google, .inbox: return .personal
        }
    }

    public func area(of task: SourceTask) -> TaskArea {
        switch task.ref.source {
        case .app: return area(of: task.ref)
        case .reminders:
            if let known = tasks.first(where: { $0.reminderID == task.ref.id }) { return area(of: known) }
            return area(ofList: task.listID)
        case .google, .inbox: return .personal
        }
    }

    // MARK: When

    /// Inside work hours, on a day that isn't marked "No work" on the Day.
    public func isWorkTime(at date: Date, calendar: Calendar) -> Bool {
        guard workLife.window.contains(date, calendar: calendar) else { return false }
        return !dayConfig(CalendarDay(date, calendar: calendar)).noWork
    }

    // MARK: Days off

    /// The days you picked as off work, from `from` on, in order. Stored as
    /// each day's `noWork`, so the Day and the wake plan leave out work too.
    /// Past days are pruned with the rest of the day settings. No holidays
    /// are added on their own: you choose every one.
    public func daysOff(from: CalendarDay) -> [CalendarDay] {
        days.compactMap { key, config in
            guard config.noWork, let day = CalendarDay(key: key), day >= from else { return nil }
            return day
        }.sorted()
    }

    /// Makes exactly `picked` the days off from `from` on: those days are
    /// marked, any other day from `from` on is unmarked. Days before `from`
    /// are left alone.
    public mutating func setDaysOff(_ picked: Set<CalendarDay>, from: CalendarDay) {
        for day in daysOff(from: from) where !picked.contains(day) {
            updateDay(day) { $0.noWork = false }
        }
        for day in picked where day >= from && !dayConfig(day).noWork {
            updateDay(day) { $0.noWork = true }
        }
    }

    /// The kinds that show at `date`: both with the split off, only
    /// Personal outside work hours, and the quick filter's pick inside them.
    public func shownAreas(at date: Date, calendar: Calendar) -> Set<TaskArea> {
        guard workLife.on else { return [.work, .personal] }
        guard isWorkTime(at: date, calendar: calendar) else { return [.personal] }
        switch workLife.filter {
        case .both: return [.work, .personal]
        case .work: return [.work]
        case .personal: return [.personal]
        }
    }

    // MARK: The one filter

    /// A copy holding only what shows at `date`: tasks, Inbox items, blocks,
    /// day queues and suggestions of a hidden kind are taken out. Never save
    /// it; it's for reading. A running session is left alone.
    public func scoped(at date: Date, calendar: Calendar) -> PlannerState {
        let shown = shownAreas(at: date, calendar: calendar)
        if shown.count == TaskArea.allCases.count { return self }
        func keep(_ ref: SourceRef) -> Bool { shown.contains(area(of: ref)) }

        var copy = self
        copy.tasks = tasks.filter { shown.contains(area(of: $0)) }
        copy.inboxItems = shown.contains(.personal) ? inboxItems : []
        copy.blocks = blocks.filter { keep($0.ref) }
        for (key, config) in days where config.queue.contains(where: { !keep($0) }) {
            copy.days[key]?.queue = config.queue.filter(keep)
        }
        let kept = Set(copy.tasks.map(\.id))
        let hidden = Set(tasks.map(\.id)).subtracting(kept)
        // A reply to a shared plan shows even when its task is finished or gone.
        copy.suggestions = suggestions.filter { kept.contains($0.taskID) || ($0.isReply && !hidden.contains($0.taskID)) }
        // Someday ideas are personal.
        if !shown.contains(.personal) {
            copy.someday.include = []
            copy.someday.items = []
        }
        return copy
    }

    /// Whether a task may come up at `date` at all, ignoring the quick
    /// filter: false only for a work task outside work hours. For things
    /// that fire later, like a snoozed task's notification.
    public func allows(_ task: TaskItem, at date: Date, calendar: Calendar) -> Bool {
        !workLife.on || area(of: task) == .personal || isWorkTime(at: date, calendar: calendar)
    }

    /// Whether a task from outside the saved state shows at `date`.
    public func shows(_ task: SourceTask, at date: Date, calendar: Calendar) -> Bool {
        shownAreas(at: date, calendar: calendar).contains(area(of: task))
    }

    /// When the window next opens or closes after `date`, within a week, for
    /// "Personal only until 8:00 AM Monday".
    public func nextWorkChange(after date: Date, calendar: Calendar) -> Date? {
        let now = isWorkTime(at: date, calendar: calendar)
        let startOfMinute = calendar.dateInterval(of: .minute, for: date)?.start ?? date
        var probe = startOfMinute
        // Step by 5 minutes to the change, then back up minute by minute.
        for _ in 0..<(7 * 24 * 12) {
            probe = probe.addingTimeInterval(300)
            if isWorkTime(at: probe, calendar: calendar) != now {
                var exact = probe
                while true {
                    let earlier = exact.addingTimeInterval(-60)
                    guard earlier > date, isWorkTime(at: earlier, calendar: calendar) != now else { break }
                    exact = earlier
                }
                return exact
            }
        }
        return nil
    }
}
