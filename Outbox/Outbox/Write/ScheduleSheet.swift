import SwiftUI
import SwiftData
import OutboxKit

/// Pick when to be reminded to send: quick picks (moved out of quiet hours) or any date and time.
struct ScheduleSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let current: Date?
    let onPick: (Date) -> Void

    @State private var custom = Date()

    var body: some View {
        let calendar = Calendar.current
        let now = Date()
        let quiet = model.settings.quietHours
        let picks = Scheduler.quickPicks(now: now, times: model.settings.reminderTimes, quiet: quiet, calendar: calendar)
        let customIsQuiet = quiet.contains(custom, calendar: calendar)

        NavigationStack {
            Form {
                Section {
                    ForEach(picks, id: \.date) { pick in
                        Button {
                            choose(pick.date)
                        } label: {
                            HStack {
                                Text(pick.title)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if pick.movedForQuietHours {
                                    Text("after quiet hours")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Remind me")
                } footer: {
                    Text("At that time you'll get a reminder. Tap it and Messages opens with your text ready. You still tap Send.")
                }

                Section("Pick a time") {
                    DatePicker("When", selection: $custom, in: now..., displayedComponents: [.date, .hourAndMinute])
                    if customIsQuiet {
                        Text("That's during quiet hours (\(quiet.label)).")
                            .font(.footnote)
                            .foregroundStyle(Theme.missed)
                        Button("Move to \(Phrases.when(quiet.adjust(custom, calendar: calendar), now: now, calendar: calendar))") {
                            choose(quiet.adjust(custom, calendar: calendar))
                        }
                        Button("Keep \(Phrases.time(custom, calendar: calendar)) anyway") {
                            choose(custom)
                        }
                    } else {
                        Button("Schedule for \(Phrases.when(custom, now: now, calendar: calendar))") {
                            choose(custom)
                        }
                        .disabled(custom <= now)
                    }
                }
            }
            .navigationTitle("Schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            let base = current.flatMap { $0 > now ? $0 : nil }
                ?? Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now
            custom = base
        }
    }

    private func choose(_ date: Date) {
        dismiss()
        onPick(date)
    }
}

/// Choose who a text is to, or add someone new.
struct RecipientPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Person.name) private var people: [Person]
    @Binding var selected: [Person]
    @State private var addingByHand = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        model.addFromContacts { person in
                            if let person, !selected.contains(person) { selected.append(person) }
                        }
                    } label: {
                        Label("Add from Contacts", systemImage: "person.crop.circle.badge.plus")
                    }
                    Button {
                        addingByHand = true
                    } label: {
                        Label("Add by hand", systemImage: "square.and.pencil")
                    }
                }
                if !people.isEmpty {
                    Section("People") {
                        ForEach(people) { person in
                            Button {
                                if let index = selected.firstIndex(of: person) {
                                    selected.remove(at: index)
                                } else {
                                    selected.append(person)
                                }
                            } label: {
                                HStack {
                                    Initials(name: person.name, size: 30)
                                    Text(person.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if selected.contains(person) {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Theme.accent)
                                            .fontWeight(.semibold)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("To")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $addingByHand) {
                PersonFormSheet { person in
                    if !selected.contains(person) { selected.append(person) }
                }
            }
        }
    }
}
