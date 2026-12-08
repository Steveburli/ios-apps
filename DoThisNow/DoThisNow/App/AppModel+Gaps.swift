import SwiftUI
import UserNotifications
import DoThisNowKit

/// "Use this gap": when a work meeting ends with another one coming up, a
/// notification says how long you have. Tapping it (or the card on Now)
/// opens a sheet of what fits: a break, a walk, your break ideas, then every
/// task that can be done in the time, best first. The pick can start now or
/// go on the Day.
extension AppModel {
    /// Blocks made from a rest pick (a break or a walk) carry this in their ref
    /// id. They aren't tasks, so nothing is ticked off anywhere when they're done.
    nonisolated static let restRefPrefix = "rest-"

    nonisolated static func isRest(_ ref: SourceRef) -> Bool {
        ref.source == .inbox && ref.id.hasPrefix(restRefPrefix)
    }

    /// The gap `now` falls in, for the card on Now.
    var currentGap: MeetingGap? {
        guard state.meetingSettings.on, let gap = state.currentGap(at: now, calendar: calendar),
              minutesLeft(in: gap) >= max(1, state.meetingSettings.minGap) else { return nil }
        return gap
    }

    /// Minutes still free in `gap`: all of it before it starts, none once it's over.
    func minutesLeft(in gap: MeetingGap) -> Int {
        let today = CalendarDay(Date(), calendar: calendar)
        if gap.day > today { return gap.minutes }
        if gap.day < today { return 0 }
        return gap.minutesLeft(at: calendar.minuteOfDay(Date()))
    }

    /// What fits in what's left of `gap`.
    func options(for gap: MeetingGap) -> GapOptions {
        engine.gapOptions(minutes: minutesLeft(in: gap))
    }

    func openGap(_ gap: MeetingGap) {
        tab = .now
        sheet = .useGap(gap)
    }

    /// A tap on a meeting-gap notification. If its gap can't be read back,
    /// the gap we're in now opens instead.
    func openGap(fromNotice gap: MeetingGap?) {
        if let gap, minutesLeft(in: gap) > 0 {
            openGap(gap)
            return
        }
        refreshNow()
        if let gap = currentGap {
            openGap(gap)
        } else {
            tab = .now
            show("That gap is over")
        }
    }

    // MARK: Picking

    func startRest(_ rest: RestOption) {
        sheet = nil
        startBreak(minutes: rest.minutes)
        tab = .now
        show("\(rest.title): \(TimeText.duration(rest.minutes)). I’ll tell you when it’s time")
    }

    func startGapTask(_ pick: Candidate) {
        startSession(tasks: pick.tasks, title: pick.title, minutes: pick.minutes)
    }

    func putRestOnDay(_ rest: RestOption, gap: MeetingGap) {
        let start = gapStart(gap, minutes: rest.minutes)
        let ref = SourceRef(.inbox, Self.restRefPrefix + rest.id + "-" + newID())
        placeGapBlock(TimeBlock(ref: ref, title: rest.title, day: gap.day, start: start,
                                minutes: min(rest.minutes, gap.end - start)))
    }

    func putTaskOnDay(_ pick: Candidate, gap: MeetingGap) {
        guard let task = pick.tasks.first else { return }
        let start = gapStart(gap, minutes: pick.minutes)
        placeGapBlock(TimeBlock(ref: SourceRef(.app, task.id), title: task.title, day: gap.day, start: start,
                                minutes: min(pick.minutes, gap.end - start)))
    }

    /// Where a pick starts in `gap`: at the start, or on the next five-minute
    /// mark once the gap has begun, early enough to end before the meeting.
    private func gapStart(_ gap: MeetingGap, minutes: Int) -> Int {
        var start = gap.start
        if gap.day == CalendarDay(Date(), calendar: calendar) {
            let nowMinute = calendar.minuteOfDay(Date())
            start = max(start, Int((nowMinute / 5).rounded(.up)) * 5)
        }
        return max(gap.start, min(start, gap.end - minutes))
    }

    private func placeGapBlock(_ block: TimeBlock) {
        state.blocks.append(block)
        state.blocks = reflowed(state.blocks, moving: block.id, to: block.start, day: block.day)
        sheet = nil
        dayShown = block.day
        dayPage = .timeline
        tab = .day
        scrollDayToNow = true
        commit()
        let start = state.block(block.id)?.start ?? block.start
        show("“\(block.title)” at \(formats.time(block.day, Double(start)))")
    }

    // MARK: Settings

    func setGapNotices(_ on: Bool) {
        state.meetingSettings.gapNotices = on
        if on { Notifier.requestPermission() }
        commit()
    }

    func setMinGap(_ minutes: Int) {
        state.meetingSettings.minGap = min(60, max(1, minutes))
        commit()
    }

    /// Example meetings for the `gap` screenshot: one just ended, the next in 25 minutes.
    func loadGapExample() {
        let minute = Int(calendar.minuteOfDay(now))
        state.meetingSettings.on = true
        state.meetings = [
            Meeting(id: "example-standup", title: "Team standup", day: today, start: max(0, minute - 35), end: max(1, minute - 5),
                    calendar: "Work"),
            Meeting(id: "example-review", title: "Design review", day: today, start: minute + 20, end: minute + 80,
                    calendar: "Work"),
        ]
    }
}

/// The notifications sent when a meeting ends with another coming up.
enum GapNotices {
    static let prefix = "meeting-gap-"
    static let category = "meeting-gap"
    static let dayKey = "gapDay"
    static let startKey = "gapStart"
    static let endKey = "gapEnd"
    static let afterKey = "gapAfter"
    static let nextKey = "gapNext"

    /// Schedules one notification at the end of each meeting that has a gap
    /// after it, today and tomorrow, replacing the ones from before.
    static func sync(_ state: PlannerState, now: Date, formats: Formats, center: UNUserNotificationCenter) {
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for gap in state.upcomingGaps(from: now, calendar: formats.calendar) {
                let fire = gap.startDate(calendar: formats.calendar)
                let interval = fire.timeIntervalSince(now)
                guard interval >= 1 else { continue }
                let content = UNMutableNotificationContent()
                let span = words(gap.minutes)
                content.title = "Free until \(formats.time(gap.day, Double(gap.end))): \(gap.next)"
                content.body = "You have \(span) until your next meeting. Tap to use this gap."
                content.sound = .default
                content.categoryIdentifier = category
                content.threadIdentifier = category
                content.userInfo = [dayKey: gap.day.key, startKey: gap.start, endKey: gap.end,
                                    afterKey: gap.after, nextKey: gap.next]
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                center.add(UNNotificationRequest(identifier: prefix + gap.id, content: content, trigger: trigger)) { _ in }
            }
        }
    }

    /// The gap a notification was sent for.
    static func gap(from info: [AnyHashable: Any]) -> MeetingGap? {
        guard let key = info[dayKey] as? String, let day = CalendarDay(key: key),
              let start = info[startKey] as? Int, let end = info[endKey] as? Int else { return nil }
        return MeetingGap(day: day, start: start, end: end,
                          after: info[afterKey] as? String ?? "", next: info[nextKey] as? String ?? "")
    }

    /// "1 minute", "25 minutes", "1 hour 10 minutes", for reading out loud.
    static func words(_ minutes: Int) -> String {
        func unit(_ n: Int, _ name: String) -> String { "\(n) \(name)\(n == 1 ? "" : "s")" }
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return unit(rest, "minute") }
        return rest == 0 ? unit(hours, "hour") : unit(hours, "hour") + " " + unit(rest, "minute")
    }
}
