import SwiftUI
import OMMKit

/// Every one-tap timer: the running one, the ones still waiting for a title,
/// then the named ones.
struct TimersView: View {
    @Environment(QuickTimerStore.self) private var timers
    @Environment(CardioStore.self) private var cardio
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let running = timers.log.running {
                    Section("Running") {
                        row(running)
                        Button("Stop") { timers.stop() }
                            .bold()
                    }
                } else {
                    Section {
                        Button {
                            timers.start()
                        } label: {
                            Label("Start Timer", systemImage: "timer")
                        }
                    }
                }
                if !timers.log.untitled.isEmpty {
                    Section("Needs a title") {
                        ForEach(timers.log.untitled) { row($0) }
                    }
                }
                if !timers.log.titled.isEmpty {
                    Section("Named") {
                        ForEach(timers.log.titled) { row($0) }
                    }
                }
                Section {
                } footer: {
                    Text("Want a button on your Home Screen? Open Apple's Shortcuts app, find OMM under App Shortcuts, press and hold Start Timer and choose Add to Home Screen. You can also pick it for the Action button in the iPhone's Settings, or say \u{201C}Start a timer in OMM\u{201D} to Siri.")
                }
            }
            .navigationTitle("Timers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
            .navigationDestination(for: QuickTimer.self) { timer in
                TimerForm(timer: timer)
            }
        }
        .tint(Theme.primary)
    }

    private func row(_ timer: QuickTimer) -> some View {
        NavigationLink(value: timer) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(timer.isUntitled ? "No title yet" : timer.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(timer.isUntitled ? Theme.muted : Theme.text)
                    Text(detail(timer))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                }
                Spacer()
                TimelineView(.periodic(from: timer.start, by: timer.isRunning ? 1 : 3_600)) { context in
                    Text(Clock.string(timer.seconds(now: context.date)))
                        .font(.body.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.primary)
                }
            }
        }
    }

    private func detail(_ timer: QuickTimer) -> String {
        var parts = [timer.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())]
        if timer.cardioActivity != nil { parts.append("Cardio") }
        if !timer.details.isEmpty { parts.append(timer.details) }
        return parts.joined(separator: " · ")
    }
}

/// The form in its own sheet, opened from the running timer on the home screen.
struct TimerEditor: View {
    let timer: QuickTimer

    var body: some View {
        NavigationStack {
            TimerForm(timer: timer)
        }
        .tint(Theme.primary)
    }
}

/// A timer's title, details and cardio tag. Works while it runs or after.
struct TimerForm: View {
    @Environment(QuickTimerStore.self) private var timers
    @Environment(CardioStore.self) private var cardio
    @Environment(\.dismiss) private var dismiss
    let timer: QuickTimer

    @State private var title: String
    @State private var details: String
    @State private var activity: String?
    @State private var confirmingDelete = false
    @FocusState private var titleFocused: Bool

    init(timer: QuickTimer) {
        self.timer = timer
        _title = State(initialValue: timer.title)
        _details = State(initialValue: timer.details)
        _activity = State(initialValue: timer.cardioActivity)
    }

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $title)
                    .focused($titleFocused)
                TextField("Details (optional)", text: $details, axis: .vertical)
                    .lineLimit(3...8)
            }
            Section {
                Picker("Counts as cardio", selection: $activity) {
                    Text("No").tag(String?.none)
                    group("On your own", CardioActivity.outdoor)
                    group("Gym", CardioActivity.gym)
                    group("No equipment", CardioActivity.noEquipment)
                    group("More", CardioActivity.more)
                }
            } footer: {
                Text("Pick an activity and its minutes count toward This week on the Cardio tab once the timer stops.")
            }
            Section {
                LabeledContent("Started", value: timer.start.formatted(date: .abbreviated, time: .shortened))
                if let end = timer.end {
                    LabeledContent("Stopped", value: end.formatted(date: .abbreviated, time: .shortened))
                }
            }
            Section {
                Button("Delete Timer", role: .destructive) { confirmingDelete = true }
            }
        }
        .navigationTitle(timer.isRunning ? "Running timer" : "Timer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    timers.describe(id: timer.id, title: title, details: details, cardioActivity: activity)
                    dismiss()
                }
                .bold()
            }
        }
        .alert("Delete this timer?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                timers.remove(id: timer.id)
                cardio.removeEntry(id: timer.id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If it counted as cardio, its minutes come off This week too.")
        }
        .onAppear { if title.isEmpty && !Screenshots.isActive { titleFocused = true } }
    }

    private func group(_ name: String, _ list: [CardioActivity]) -> some View {
        Section(name) {
            ForEach(list) { item in
                Text(item.name).tag(Optional(item.name))
            }
        }
    }
}
