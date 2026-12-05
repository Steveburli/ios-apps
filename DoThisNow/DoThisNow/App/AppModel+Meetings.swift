import SwiftUI
import DoThisNowKit

/// Work meetings from a locked calendar (Alignops to start). They keep their
/// exact times on the Day, and tasks go around them.
extension AppModel {
    /// Reads the locked calendars again and brings the saved meetings in line.
    func refreshMeetings() {
        guard !Screenshots.isActive, state.meetingSettings.on else { return }
        let source = MeetingsSource.shared
        guard source.isAuthorized else {
            meetingCalendars = []
            if source.notAsked {
                Task { await checkCalendarAccess() }
                return
            }
            meetingsProblem = Self.noAccessText(source)
            return
        }
        meetingCalendars = source.calendars()
        guard let fresh = source.fetch(settings: state.meetingSettings, calendar: calendar) else {
            meetingsProblem = "Couldn’t read your calendar just now. I’ll try again next time you open the app."
            return
        }
        meetingsProblem = lockedCalendarNames.isEmpty
            ? "No work calendar picked yet. Switch on your work calendar below. A Google calendar shows up here "
                + "once its Google account is added on your iPhone: Settings > Apps > Calendar > Calendar Accounts > Add Account > Google, with Calendars on."
            : nil
        if state.syncMeetings(fresh) { commit() }
    }

    /// The names of the calendars whose meetings are locked right now.
    var lockedCalendarNames: [String] {
        meetingCalendars.filter { state.meetingSettings.locks(calendarID: $0.id, name: $0.name) }.map(\.name)
    }

    /// Turns locked meetings on (asking for calendar access the first time) or off.
    func setMeetingsOn(_ on: Bool) async {
        guard on else {
            state.meetingSettings.on = false
            state.meetings = []
            meetingsProblem = nil
            commit()
            return
        }
        state.meetingSettings.on = true
        commit()
        // For the "meeting's over" notifications, which are on by default.
        if state.meetingSettings.gapNotices { Notifier.requestPermission() }
        await checkCalendarAccess()
    }

    /// Asks for calendar access if iPhone hasn't asked yet, then reads the
    /// calendars again. Also behind "Check again" in Settings.
    func checkCalendarAccess() async {
        let source = MeetingsSource.shared
        if await source.requestAccess() {
            refreshMeetings()
        } else {
            meetingCalendars = []
            meetingsProblem = Self.noAccessText(source)
        }
    }

    private static func noAccessText(_ source: MeetingsSource) -> String {
        "Do This Now can’t read your calendars (iPhone says Calendars access is \(source.statusText)). "
            + "In the Settings app, go to Apps > Do This Now > Calendars and pick Full Access, then come back and tap Check again."
    }

    /// Locks or unlocks one calendar's meetings. The first pick replaces the
    /// "anything named Alignops" default with your own list.
    func setCalendarLocked(_ list: SourceList, _ locked: Bool) {
        var ids = state.meetingSettings.calendarIDs ?? lockedCalendars().map(\.id)
        ids.removeAll { $0 == list.id }
        if locked { ids.append(list.id) }
        state.meetingSettings.calendarIDs = ids
        commit()
        refreshMeetings()
    }

    private func lockedCalendars() -> [SourceList] {
        meetingCalendars.filter { state.meetingSettings.locks(calendarID: $0.id, name: $0.name) }
    }
}
