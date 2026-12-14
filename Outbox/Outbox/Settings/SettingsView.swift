import SwiftUI
import OutboxKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var aiStatus = ""
    @State private var aiReady = false

    var body: some View {
        @Bindable var settings = model.settings

        Form {
            Section {
                TimeField("Start", time: $settings.quietStart)
                TimeField("End", time: $settings.quietEnd)
            } header: {
                Text("Quiet hours")
            } footer: {
                Text("\(settings.quietHours.label). Quick picks move to when quiet hours end, and a time you pick inside them asks first.")
            }

            Section {
                TimeField("Tonight", time: $settings.eveningTime)
                TimeField("Tomorrow morning", time: $settings.morningTime)
                TimeField("Saturday", time: $settings.weekendTime)
            } header: {
                Text("Quick-pick times")
            } footer: {
                Text("The times offered when you schedule a text.")
            }

            Section {
                Toggle("Writing help", isOn: $settings.aiEnabled)
                    .disabled(!aiReady)
                Text(aiStatus)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Apple Intelligence")
            } footer: {
                Text("Start me off, Shorter, Warmer, More casual and Is this OK to send? run on this iPhone, only when you tap them. They see only the draft in front of you, the first names it's to, and their follow-up notes.")
            }

            Section {
                Text("Outbox never sends a text by itself. Every message opens in Messages for you to send. Everything stays on this iPhone: no account, no server, no analytics.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Privacy")
            }
        }
        .navigationTitle("Settings")
        .onAppear {
            aiReady = DraftHelpers.current() != nil
            aiStatus = DraftHelpers.statusText
        }
    }
}

/// A time-of-day picker bound to a `TimeOfDay`.
struct TimeField: View {
    let title: String
    @Binding var time: TimeOfDay

    init(_ title: String, time: Binding<TimeOfDay>) {
        self.title = title
        self._time = time
    }

    var body: some View {
        DatePicker(title, selection: Binding(
            get: { time.on(Date(), calendar: .current) },
            set: { time = TimeOfDay.of($0, calendar: .current) }
        ), displayedComponents: .hourAndMinute)
    }
}
