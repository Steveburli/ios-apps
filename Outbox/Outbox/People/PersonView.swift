import SwiftUI
import SwiftData
import OutboxKit

/// One person: how often and how close, birthday, follow-ups, and history.
struct PersonView: View {
    @Environment(AppModel.self) private var model
    @Bindable var person: Person
    @State private var addingFollowUp = false
    @State private var confirmDelete = false

    var body: some View {
        let now = Date()
        let ranking = model.ranking(for: person, now: now)

        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Initials(name: person.name, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name).font(.title3.weight(.semibold))
                            Text(lastText(now: now))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if ranking.score > 0 {
                        Text(ranking.reasonText)
                            .font(.subheadline.weight(.medium))
                        Text(ranking.hint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                HStack(spacing: 8) {
                    Button {
                        model.write(to: person, type: ranking.score > 0 ? ranking.suggestedType : nil)
                    } label: {
                        Text("Write").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        model.talked(person)
                    } label: {
                        Text("We talked").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    if person.isSnoozed(at: now) {
                        Button {
                            model.endSnooze(person)
                        } label: {
                            Text("Unsnooze").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Menu {
                            Button("1 day") { model.snooze(person, days: 1) }
                            Button("1 week") { model.snooze(person, days: 7) }
                        } label: {
                            Text("Snooze").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .font(.subheadline.weight(.semibold))
                if let until = person.snoozedUntil, person.isSnoozed(at: now) {
                    Text("Snoozed until \(Phrases.comingDay(until, now: now, calendar: .current))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Details") {
                TextField("Name", text: $person.name)
                TextField("Phone or Apple ID email", text: $person.phone)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("How often", selection: Binding(get: { person.cadence }, set: { person.cadence = $0 })) {
                    ForEach(Cadence.allCases) { Text($0.label).tag($0) }
                }
                Picker("How close", selection: Binding(get: { person.closeness }, set: { person.closeness = $0 })) {
                    ForEach(Closeness.allCases) { Text($0.label).tag($0) }
                }
                BirthdayField(birthday: Binding(get: { person.birthday }, set: { person.birthday = $0 }))
            }

            Section {
                let followUps = (person.followUps ?? []).sorted(by: followUpOrder)
                ForEach(followUps) { followUp in
                    FollowUpRow(followUp: followUp, now: now)
                }
                .onDelete { offsets in
                    for index in offsets { model.context.delete(followUps[index]) }
                    model.save()
                }
                Button {
                    addingFollowUp = true
                } label: {
                    Label("Add a follow-up", systemImage: "plus")
                }
            } header: {
                Text("Follow-ups")
            } footer: {
                Text("Things to ask about or celebrate, like \"the interview Thursday\". A dated one moves them up on Today.")
            }

            Section("History") {
                let logs = (person.logs ?? []).sorted { $0.date > $1.date }
                if logs.isEmpty {
                    Text("Nothing yet")
                        .foregroundStyle(.secondary)
                }
                ForEach(logs.prefix(30)) { log in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Label(log.kind.label, systemImage: log.kind == .sentViaApp ? "paperplane" : "person.2")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(log.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !log.note.isEmpty {
                            Text(log.note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
            }

            Section {
                Button("Remove \(person.firstName)", role: .destructive) {
                    confirmDelete = true
                }
            }
        }
        .navigationTitle(person.firstName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $addingFollowUp) {
            FollowUpSheet(person: person)
        }
        .confirmationDialog("Remove \(person.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                let doomed = person
                model.peoplePath = []
                // Let the page close before its person goes away.
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    model.delete(doomed)
                }
            }
        } message: {
            Text("Their follow-ups and history go too. Drafts stay.")
        }
        .onDisappear { model.save() }
    }

    private func lastText(now: Date) -> String {
        guard let last = person.lastReachedAt else { return "No contact logged yet" }
        return "Last in touch \(last.agoText(now: now))"
    }

    private func followUpOrder(_ a: FollowUp, _ b: FollowUp) -> Bool {
        if a.done != b.done { return !a.done }
        return (a.dueDate ?? .distantFuture) < (b.dueDate ?? .distantFuture)
    }
}

struct FollowUpRow: View {
    @Bindable var followUp: FollowUp
    let now: Date

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                followUp.done.toggle()
            } label: {
                Image(systemName: followUp.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(followUp.done ? AnyShapeStyle(Theme.ready) : AnyShapeStyle(.secondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(followUp.done ? "Done" : "Mark done")
            VStack(alignment: .leading, spacing: 2) {
                Text(followUp.text)
                    .strikethrough(followUp.done)
                    .foregroundStyle(followUp.done ? .secondary : .primary)
                HStack(spacing: 8) {
                    if let due = followUp.dueDate {
                        Label(Phrases.daysBetween(due, and: now, calendar: .current) > 0
                                ? Phrases.shortDate(due, calendar: .current)
                                : TextBits.sentence(Phrases.comingDay(due, now: now, calendar: .current)),
                              systemImage: "calendar")
                    }
                    if followUp.isGoodNews {
                        Label("Good news", systemImage: "party.popper")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}

struct FollowUpSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let person: Person

    @State private var text = ""
    @State private var hasDate = true
    @State private var due = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var goodNews = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ask how the interview went", text: $text, axis: .vertical)
                } footer: {
                    Text("Only you see this. It's used to suggest what to write to \(person.firstName).")
                }
                Section {
                    Toggle("On a day", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Day", selection: $due, displayedComponents: .date)
                    }
                    Toggle("It's good news", isOn: $goodNews)
                }
            }
            .navigationTitle("Follow-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        model.addFollowUp(to: person, text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                          dueDate: hasDate ? due : nil, isGoodNews: goodNews)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A birthday without a year: an on/off switch, then month and day.
struct BirthdayField: View {
    @Binding var birthday: MonthDay?
    private let months = ["January", "February", "March", "April", "May", "June", "July",
                          "August", "September", "October", "November", "December"]

    var body: some View {
        Toggle("Birthday", isOn: Binding(get: { birthday != nil },
                                         set: { birthday = $0 ? (birthday ?? MonthDay(month: 1, day: 1)) : nil }))
        if let current = birthday {
            Picker("Month", selection: Binding(get: { current.month },
                                               set: { birthday = MonthDay(month: $0, day: min(current.day, Self.days(in: $0))) })) {
                ForEach(1...12, id: \.self) { Text(months[$0 - 1]).tag($0) }
            }
            Picker("Day", selection: Binding(get: { current.day }, set: { birthday = MonthDay(month: current.month, day: $0) })) {
                ForEach(1...Self.days(in: current.month), id: \.self) { Text("\($0)").tag($0) }
            }
        }
    }

    static func days(in month: Int) -> Int {
        switch month {
        case 2: return 29
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }
}
