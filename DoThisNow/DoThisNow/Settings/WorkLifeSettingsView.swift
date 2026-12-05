import SwiftUI
import DoThisNowKit

/// Settings > Work and personal: work hours, and which Reminders lists are Work.
/// Changes save right away.
struct WorkLifeSettingsView: View {
    @Environment(AppModel.self) private var model

    private let weekdays: [(index: Int, label: String)] = [
        (1, "Mon"), (2, "Tue"), (3, "Wed"), (4, "Thu"), (5, "Fri"), (6, "Sat"), (0, "Sun"),
    ]

    var body: some View {
        Form {
            Section {
                Toggle("Separate work and personal", isOn: Binding(
                    get: { model.state.workLife.on },
                    set: { on in model.setWorkLife { $0.on = on } }))
            } footer: {
                Text("Every task is Work or Personal. During work hours you see both, with a quick filter on Now and Tasks. Outside work hours, work tasks are put away everywhere: Now, Tell me what to do, Tasks, the Inbox and the Day.")
            }

            if model.state.workLife.on {
                Section {
                    FlowLayout {
                        ForEach(weekdays, id: \.index) { day in
                            Chip(title: day.label, isOn: model.state.workLife.window.days.contains(day.index)) {
                                toggle(day.index)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    MinuteOfDayPicker(title: "From", minutes: Binding(
                        get: { model.state.workLife.window.start },
                        set: { value in model.setWorkLife { $0.window.start = value } }))
                    MinuteOfDayPicker(title: "To", minutes: Binding(
                        get: { model.state.workLife.window.end },
                        set: { value in model.setWorkLife { $0.window.end = value } }))
                    Toggle("Today is a day off", isOn: Binding(
                        get: { model.state.dayConfig(model.today).noWork },
                        set: { model.setDayOff($0) }))
                } header: {
                    Text("Work hours")
                } footer: {
                    Text("Work ends at the To time exactly. On a day off, work tasks stay away all day and the Day leaves out your work block.")
                }

                Section {
                    MultiDatePicker("Days off", selection: daysOffBinding, in: model.today.startDate(calendar: model.calendar)...)
                    if !model.daysOff.isEmpty {
                        Text(model.daysOff.map { dayLabel($0) }.joined(separator: ", "))
                            .font(.footnote)
                            .foregroundStyle(Theme.ink2)
                        Button("Clear all days off", role: .destructive) { model.setDaysOff([]) }
                    }
                } header: {
                    Text("Days off")
                } footer: {
                    Text("Tap the dates you're off work, like holidays or vacation. On those days work tasks stay away and the Day leaves out your work block.")
                }

                Section {
                    if !model.state.inbox.reminders.on {
                        Text("Connect Apple Reminders to mark whole lists as Work.")
                            .font(.footnote)
                            .foregroundStyle(Theme.ink2)
                    } else if model.reminderLists.isEmpty {
                        Text("No lists found in Reminders yet.")
                            .font(.footnote)
                            .foregroundStyle(Theme.ink2)
                    }
                    ForEach(model.reminderLists) { list in
                        Toggle(list.name, isOn: Binding(
                            get: { model.state.workLife.workLists.contains(list.id) },
                            set: { model.setWorkList(list.id, $0) }))
                    }
                } header: {
                    Text("Work lists in Reminders")
                } footer: {
                    Text("Reminders in these lists are Work; everything else is Personal. You can change a single task under Edit.")
                }
            }
        }
        .tint(Theme.accent)
        .navigationTitle("Work and personal")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refreshSources() }
    }

    /// The picker works in `DateComponents`; the model keeps `CalendarDay`s.
    private var daysOffBinding: Binding<Set<DateComponents>> {
        Binding(
            get: {
                Set(model.daysOff.map { day in
                    DateComponents(calendar: model.calendar, year: day.year, month: day.month, day: day.day)
                })
            },
            set: { picked in
                model.setDaysOff(Set(picked.compactMap { parts in
                    guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
                    return CalendarDay(year: year, month: month, day: day)
                }))
            })
    }

    private func dayLabel(_ day: CalendarDay) -> String {
        day.startDate(calendar: model.calendar).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func toggle(_ weekday: Int) {
        model.setWorkLife { settings in
            if let index = settings.window.days.firstIndex(of: weekday) {
                settings.window.days.remove(at: index)
            } else {
                settings.window.days.append(weekday)
            }
        }
    }
}
