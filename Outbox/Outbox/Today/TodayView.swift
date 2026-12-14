import SwiftUI
import SwiftData
import OutboxKit

/// Home: who to reach out to and why, then missed, scheduled and saved drafts.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \Draft.updatedAt, order: .reverse) private var drafts: [Draft]

    var body: some View {
        // Re-rank every minute so "Was due" and missed drafts move on their own.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            content(now: context.date)
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.newDraft()
                } label: {
                    Label("New draft", systemImage: "plus")
                }
            }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let calendar = Calendar.current
        let byID = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let reachOut = Ranker.today(people.map(\.info), now: now, calendar: calendar)
        let unsent = drafts.filter { $0.status != .sent }
        let missed = unsent.filter { $0.isMissed(at: now) }
            .sorted { ($0.scheduledAt ?? now) < ($1.scheduledAt ?? now) }
        let scheduled = unsent.filter { $0.status == .scheduled && !$0.isMissed(at: now) }
            .sorted { ($0.scheduledAt ?? now) < ($1.scheduledAt ?? now) }
        let saved = unsent.filter { $0.status == .draft || $0.status == .ready }

        List {
            if !missed.isEmpty {
                Section {
                    ForEach(missed) { draft in
                        DraftRow(draft: draft, now: now, missed: true)
                    }
                } header: {
                    Text("Still to send")
                }
            }

            Section {
                if people.isEmpty {
                    EmptyPeopleCard()
                } else if reachOut.isEmpty {
                    Label("You're all caught up. Nice.", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(reachOut, id: \.personID) { ranking in
                        if let person = byID[ranking.personID] {
                            ReachOutCard(person: person, ranking: ranking)
                        }
                    }
                }
            } header: {
                Text("Reach out today")
            }

            if !scheduled.isEmpty {
                Section("Scheduled") {
                    ForEach(scheduled) { draft in
                        DraftRow(draft: draft, now: now, missed: false)
                    }
                }
            }

            Section("Drafts") {
                if saved.isEmpty {
                    Button {
                        model.newDraft()
                    } label: {
                        Label("Jot down a text while you think of it", systemImage: "square.and.pencil")
                    }
                } else {
                    ForEach(saved) { draft in
                        DraftRow(draft: draft, now: now, missed: false)
                    }
                    .onDelete { offsets in
                        for index in offsets { model.delete(saved[index]) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

/// Someone to reach out to, with the reason and the three buttons.
struct ReachOutCard: View {
    @Environment(AppModel.self) private var model
    let person: Person
    let ranking: Ranking

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Initials(name: person.name)
                VStack(alignment: .leading, spacing: 3) {
                    Text(person.name)
                        .font(.headline)
                    Text(ranking.reasonText)
                        .font(.subheadline)
                        .foregroundStyle(.primary.opacity(0.8))
                    Text(ranking.hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Button {
                    model.write(to: person, type: ranking.suggestedType)
                } label: {
                    Label("Write", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Menu {
                    Button("1 day") { model.snooze(person, days: 1) }
                    Button("1 week") { model.snooze(person, days: 7) }
                } label: {
                    Label("Snooze", systemImage: "moon.zzz")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    model.talked(person)
                } label: {
                    Label("We talked", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .labelStyle(.titleOnly)
            .font(.subheadline.weight(.semibold))
            .controlSize(.small)
        }
        .padding(.vertical, 6)
    }
}

/// A draft on Today: who it's to, its first line, and when it's due.
struct DraftRow: View {
    @Environment(AppModel.self) private var model
    let draft: Draft
    let now: Date
    let missed: Bool

    var body: some View {
        Button {
            model.open(draft)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(draft.toLine)
                            .font(.headline)
                            .foregroundStyle(draft.recipients.isEmpty ? .secondary : .primary)
                        if draft.status == .ready {
                            Pill(text: "Ready", color: Theme.ready)
                        }
                    }
                    Text(draft.preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let at = draft.scheduledAt, draft.status == .scheduled {
                        Label(missed ? Phrases.wasDue(at, now: now, calendar: .current)
                                     : Phrases.when(at, now: now, calendar: .current),
                              systemImage: missed ? "exclamationmark.circle" : "clock")
                            .font(.footnote.weight(missed ? .semibold : .regular))
                            .foregroundStyle(missed ? Theme.missed : Theme.accent)
                    }
                }
                Spacer(minLength: 0)
                if missed {
                    Button("Send") { model.send(draft) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(draft.recipients.isEmpty || draft.body.isEmpty)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Shown on a fresh install.
struct EmptyPeopleCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Who do you want to keep up with?")
                .font(.headline)
            Text("Add a few friends and how often you'd like to be in touch. Outbox will say who's due and why. You always send the text yourself.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                Button("Add from Contacts") {
                    model.addFromContacts { person in
                        if let person {
                            model.tab = .people
                            model.peoplePath = [person.id]
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                Button("Add by hand") {
                    model.tab = .people
                    model.showAddByHand = true
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 6)
    }
}
