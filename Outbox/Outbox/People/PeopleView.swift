import SwiftUI
import SwiftData
import OutboxKit

/// Everyone, most due first.
struct PeopleView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Person.name) private var people: [Person]

    var body: some View {
        @Bindable var model = model
        let now = Date()
        let byID = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ranked = Ranker.all(people.map(\.info), now: now, calendar: .current)

        List {
            if people.isEmpty {
                Section {
                    Text("No one yet. Add the friends you want to keep up with, from Contacts or by hand.")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(ranked, id: \.personID) { ranking in
                if let person = byID[ranking.personID] {
                    NavigationLink(value: person.id) {
                        PersonRow(person: person, ranking: ranking, now: now)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("We talked") { model.talked(person) }
                            .tint(Theme.ready)
                    }
                }
            }
        }
        .navigationTitle("People")
        .navigationDestination(for: UUID.self) { id in
            if let person = byID[id] ?? model.person(id) {
                PersonView(person: person)
            } else {
                ContentUnavailableView("Not found", systemImage: "person.slash")
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        model.addFromContacts { person in
                            if let person { model.peoplePath = [person.id] }
                        }
                    } label: {
                        Label("From Contacts", systemImage: "person.crop.circle")
                    }
                    Button {
                        model.showAddByHand = true
                    } label: {
                        Label("By hand", systemImage: "square.and.pencil")
                    }
                } label: {
                    Label("Add person", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $model.showAddByHand) {
            PersonFormSheet { person in
                model.peoplePath = [person.id]
            }
        }
    }
}

struct PersonRow: View {
    let person: Person
    let ranking: Ranking
    let now: Date

    var body: some View {
        HStack(spacing: 12) {
            Initials(name: person.name, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .font(.body.weight(.medium))
                Group {
                    if let until = person.snoozedUntil, ranking.isSnoozed {
                        Text("Snoozed until \(Phrases.comingDay(until, now: now, calendar: .current))")
                    } else if ranking.score > 0 {
                        Text(ranking.reasonText)
                    } else if let last = person.lastReachedAt {
                        Text("In touch \(last.agoText(now: now))")
                    } else {
                        Text(person.cadence.label)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if ranking.score > 0, !ranking.isSnoozed {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 8, height: 8)
                    .accessibilityLabel("Due")
            }
        }
    }
}

/// Add someone by hand.
struct PersonFormSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var onAdd: (Person) -> Void

    @State private var name = ""
    @State private var phone = ""
    @State private var cadence: Cadence = .monthly
    @State private var closeness: Closeness = .good

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textContentType(.name)
                    TextField("Phone or Apple ID email", text: $phone)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    Text("Where Messages should send. Stays on this iPhone.")
                }
                Section {
                    Picker("How often", selection: $cadence) {
                        ForEach(Cadence.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("How close", selection: $closeness) {
                        ForEach(Closeness.allCases) { Text($0.label).tag($0) }
                    }
                }
            }
            .navigationTitle("Add by hand")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let person = model.addPerson(name: name.trimmingCharacters(in: .whitespaces),
                                                     phone: phone.trimmingCharacters(in: .whitespaces),
                                                     cadence: cadence, closeness: closeness)
                        dismiss()
                        onAdd(person)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
