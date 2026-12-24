import SwiftUI
import DoThisNowKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = PlannerSettings()
    @State private var loaded = false
    @State private var confirmingErase = false
    /// The activities with start buttons on widgets; set when you change them here.
    @State private var widgetIDs: [String] = []
    @State private var widgetIDsChanged = false

    private let weekdays: [(index: Int, label: String)] = [
        (1, "Mon"), (2, "Tue"), (3, "Wed"), (4, "Thu"), (5, "Fri"), (6, "Sat"), (0, "Sun"),
    ]

    /// The Home picker's first choice: the place called Home, or a hint to add one.
    private var homeFallbackName: String {
        if model.state.placeTimers.places.contains(where: { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == "home" }) {
            return "The place called Home"
        }
        return "None yet (add Home under Track)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(model.state.inbox.reminders.on ? "Apple Reminders: connected" : "Connect Apple Reminders") {
                        model.sheet = .inboxSettings
                    }
                    Button("Import from a note") {
                        model.pendingNoteText = nil
                        model.sheet = .importNote(nil)
                    }
                } header: {
                    Text("Where tasks come from")
                }

                Section {
                    Toggle("Track", isOn: $draft.showTrack)
                    Toggle("Wake", isOn: $draft.showWake)
                } header: {
                    Text("Extra tabs")
                } footer: {
                    Text("Track has one-tap timers, break time and timers that start by place. Wake works out when to get up and rings your alarm. Switching a tab off only hides it: your timings stay, and an alarm you’ve set still rings.")
                }

                Section("Your day") {
                    MinuteOfDayPicker(title: "I wake up at", minutes: $draft.wake)
                    MinuteOfDayPicker(title: "Bedtime", minutes: $draft.bed)
                    MinuteOfDayPicker(title: "Dinner at", minutes: $draft.dinnerAt)
                    Picker("Usual dinner", selection: $draft.dinner) {
                        ForEach(DinnerMode.allCases, id: \.self) { mode in
                            Text(mode.minutes > 0 ? "\(mode.label) (\(mode.minutes) min)" : mode.label).tag(mode)
                        }
                    }
                }

                Section {
                    Toggle("Block out work hours", isOn: $draft.work.on)
                    if draft.work.on {
                        FlowLayout {
                            ForEach(weekdays, id: \.index) { day in
                                Chip(title: day.label, isOn: draft.work.days.contains(day.index)) { toggle(day.index) }
                            }
                        }
                        .padding(.vertical, 4)
                        MinuteOfDayPicker(title: "From", minutes: $draft.work.start)
                        MinuteOfDayPicker(title: "To", minutes: $draft.work.end)
                    }
                } header: {
                    Text("Work")
                } footer: {
                    Text("A rock: nothing moves it.")
                }

                Section {
                    NavigationLink {
                        WorkLifeSettingsView()
                    } label: {
                        LabeledContent("Work and personal", value: model.state.workLife.on ? "On" : "Off")
                    }
                } footer: {
                    Text("Work tasks show only during work hours.")
                }

                Section {
                    Toggle("Lock my work meetings", isOn: Binding(
                        get: { model.state.meetingSettings.on },
                        set: { on in Task { await model.setMeetingsOn(on) } }))
                    if model.state.meetingSettings.on {
                        if let problem = model.meetingsProblem {
                            Text(problem)
                                .font(.footnote)
                                .foregroundStyle(Theme.ink2)
                            Button("Check again") { Task { await model.checkCalendarAccess() } }
                        }
                        ForEach(model.meetingCalendars) { list in
                            Toggle(list.name, isOn: Binding(
                                get: { model.state.meetingSettings.locks(calendarID: list.id) },
                                set: { model.setCalendarLocked(list, $0) }))
                        }
                        Toggle("Tell me when a meeting ends", isOn: Binding(
                            get: { model.state.meetingSettings.gapNotices },
                            set: { model.setGapNotices($0) }))
                        if model.state.meetingSettings.gapNotices {
                            Stepper(value: Binding(get: { model.state.meetingSettings.minGap },
                                                   set: { model.setMinGap($0) }), in: 1...60) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Skip gaps shorter than")
                                    Text("\(model.state.meetingSettings.minGap) min")
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                            .accessibilityValue("\(model.state.meetingSettings.minGap) minutes")
                        }
                    }
                } header: {
                    Text("Work meetings")
                } footer: {
                    Text("Meetings from the calendars you switch on here keep their exact times and show a lock. You can still put tasks in work hours: anything dropped on a meeting moves to the next open gap. When a meeting ends and another is coming up, a notification says how long you have and offers a break, a walk or tasks that fit.")
                }

                Section {
                    MinuteStepper(title: "Suggest a coffee shop or library when computer work piles up past",
                                  minutes: $draft.cafeMinutes, range: 15...960, step: 15)
                }

                Section {
                    Toggle("Task heat colors", isOn: $draft.taskHeat)
                    if draft.taskHeat {
                        HStack(spacing: 8) {
                            Text("Cold").font(.caption).foregroundStyle(Theme.ink3)
                            LinearGradient(colors: stride(from: 0.0, through: 1.0, by: 0.25).map { Theme.heat(TaskHeat(value: $0)) },
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(height: 8)
                                .clipShape(Capsule())
                            Text("Hot").font(.caption).foregroundStyle(Theme.ink3)
                        }
                        .accessibilityHidden(true)
                    }
                } footer: {
                    Text("Blue is cold, red is hot, from priority and how close the deadline is. Each Not now warms a task up. Once a deadline passes, the task turns red and grows a little each day late, for up to 5 days. A later deadline is a fresh start.")
                }

                Section {
                    Stepper(value: $draft.workPerBreak, in: 1...30) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Minutes of focus for 1 minute of break")
                            Text("\(draft.workPerBreak) min")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .accessibilityValue("\(draft.workPerBreak) minutes")
                } header: {
                    Text("Break bank")
                } footer: {
                    Text("Focus time and timed sessions earn break time. Leftover break time is gone the next morning, but time you owe carries over.")
                }

                Section {
                    NavigationLink {
                        WidgetButtonsPicker(ids: $widgetIDs, changed: $widgetIDsChanged)
                    } label: {
                        LabeledContent("Start buttons", value: widgetSummary)
                    }
                } header: {
                    Text("Widgets and Lock Screen")
                } footer: {
                    Text("Pick what the Home Screen and Lock Screen widgets can start. Running timers also show on the Lock Screen and in the Dynamic Island, with a Stop button.")
                }

                Section {
                    Toggle("Daily sunlight check-in", isOn: $draft.sunCheckIn)
                    if draft.sunCheckIn {
                        Toggle("Remind me if I haven’t been out", isOn: $draft.sunRemind)
                        if draft.sunRemind {
                            MinuteOfDayPicker(title: "Remind me at", minutes: $draft.sunRemindAt)
                        }
                        Stepper("Daily goal: \(TimeText.duration(draft.sunGoal))", value: $draft.sunGoal, in: 10...180, step: 5)
                        Toggle("Morning sun alert", isOn: $draft.sunMorning)
                        if draft.sunMorning {
                            MinuteOfDayPicker(title: "If no daylight by", minutes: $draft.sunMorningBy)
                        }
                        Toggle("Alert me if I’m behind before dark", isOn: $draft.sunPace)
                        Toggle("Use my Apple Watch’s daylight", isOn: $draft.sunWatch)
                        if draft.sunWatch, let problem = SunHealth.shared.problem {
                            Text(problem)
                                .font(.footnote)
                                .foregroundStyle(Theme.ink3)
                        }
                        Picker("Home, for away guesses", selection: $draft.sunHomeID) {
                            Text(homeFallbackName).tag(String?.none)
                            ForEach(model.state.placeTimers.places) { place in
                                Text(place.name).tag(String?.some(place.id))
                            }
                        }
                    }
                } header: {
                    Text("Sunlight")
                } footer: {
                    Text("A card on Now lights up once you log any time outside: your Apple Watch’s Time in Daylight, the Outside timer (also on Track and the Home Screen start buttons) or “I was outside”. When the Watch is off and you leave home, the time away is offered as a guess and only counts after you say yes. Sunrise and sunset are worked out on the phone for home (or where you are). The morning alert fires once if you’ve had no daylight by the cut-off; the evening one tells you how many minutes you still need and how long until dark, counting only confirmed minutes. Home is one of your places under Track > Start and stop by place. General reading, not medical advice.")
                }

                Section {
                    Toggle("Plan tomorrow at bedtime", isOn: $draft.planTomorrowNudge)
                } footer: {
                    Text("A nudge half an hour before your bedtime that opens Plan tomorrow: swipe tasks, pick winners in a few matchups, and fit tomorrow’s puzzle.")
                }

                Section {
                    Toggle("Timer alerts", isOn: $draft.timerAlerts)
                    Picker("Heads-up chime", selection: $draft.headsUpChime) {
                        Text("Quiet").tag("quiet")
                        Text("Gentle").tag("gentle")
                        Text("Bright").tag("bright")
                    }
                    Button("Hear the chime") { Sounds.playBundled(TimerAlertCenter.chimeFile(draft.headsUpChime)) }
                } header: {
                    Text("Timers and heads-ups")
                } footer: {
                    Text("Timer alerts chime gently at 80% of the time, louder at 90% and 95%, and ring until you stop them at the end. A Track timer only alerts once you’ve timed it before. Add a heads-up from a task or an event.")
                }

                Section {
                    Toggle("Sounds", isOn: $draft.sound)
                } footer: {
                    Text("A chime when your timer runs out, and Sleep grumbling when you push bedtime. Sounds follow the silent switch.")
                }

                Section {
                    Text("Your tasks, timings and settings are saved on this device, and none of it goes to the person who made this app. There are no accounts, ads or tracking. If you plan a trip, it syncs through your own iCloud, and people you invite can see it. Place searches and travel times come from Apple Maps. Deleting the app erases what’s saved here, but not Reminders or trips in iCloud.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                    if model.state.hasExamples {
                        Button("Remove example tasks") { model.removeExamples() }
                    } else {
                        Button("Load example tasks") { model.loadExamples() }
                    }
                    Button("Erase everything", role: .destructive) { confirmingErase = true }
                }
            }
            .tint(Theme.accent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if widgetIDsChanged { model.setWidgetActivities(widgetIDs) }
                        model.saveSettings(draft)
                    }
                        .fontWeight(.bold)
                }
            }
            .confirmationDialog("Erase all tasks and events?", isPresented: $confirmingErase, titleVisibility: .visible) {
                Button("Erase everything", role: .destructive) { model.eraseEverything() }
            } message: {
                Text("This can’t be undone.")
            }
            .onAppear {
                model.refreshMeetings()
                if !loaded {
                    draft = model.state.settings
                    widgetIDs = model.widgetActivities.map(\.id)
                    loaded = true
                }
            }
        }
    }

    private var widgetSummary: String {
        if model.state.activities.isEmpty { return "Add activities on Track" }
        let names = model.state.activities.filter { widgetIDs.contains($0.id) }.map(\.name)
        return names.isEmpty ? "None" : names.joined(separator: ", ")
    }

    private func toggle(_ weekday: Int) {
        if let index = draft.work.days.firstIndex(of: weekday) {
            draft.work.days.remove(at: index)
        } else {
            draft.work.days.append(weekday)
        }
    }
}
