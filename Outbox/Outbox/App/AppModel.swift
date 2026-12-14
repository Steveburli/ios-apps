import Foundation
import Observation
import SwiftData
import OutboxKit

enum AppTab: Hashable {
    case today, people, settings
}

/// Opens the Write sheet: an existing draft, or a new one for some people with a suggested type.
struct WriteRequest: Identifiable {
    let id = UUID()
    var draftID: UUID?
    var personIDs: [UUID] = []
    var type: MessageType?
    /// Screenshots only: open the Schedule sheet on top.
    var showSchedule = false
}

/// Owns the store and the actions behind the buttons. Views read lists with `@Query`.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let settings: AppSettings
    var tab: AppTab = .today
    var writing: WriteRequest?
    var peoplePath: [UUID] = []
    /// Opens People's "Add by hand" sheet (from the empty Today card).
    var showAddByHand = false
    /// A short message shown in an alert, such as "Couldn't send. Your draft is saved."
    var notice: String?

    var context: ModelContext { container.mainContext }
    var calendar: Calendar { Calendar.current }

    init(container: ModelContainer, settings: AppSettings) {
        self.container = container
        self.settings = settings
    }

    static func live() -> AppModel {
        let schema = Schema(OutboxSchema.models)
        let container: ModelContainer
        do {
            container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema))
        } catch {
            // A store that will not open should not stop the app: start empty in memory.
            container = try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        }
        return AppModel(container: container, settings: AppSettings())
    }

    func save() {
        try? context.save()
    }

    // MARK: Finding things

    func person(_ id: UUID) -> Person? {
        try? context.fetch(FetchDescriptor<Person>(predicate: #Predicate { $0.id == id })).first
    }

    func draft(_ id: UUID) -> Draft? {
        try? context.fetch(FetchDescriptor<Draft>(predicate: #Predicate { $0.id == id })).first
    }

    func ranking(for person: Person, now: Date = Date()) -> Ranking {
        Ranker.score(person.info, now: now, calendar: calendar)
    }

    // MARK: Today's buttons

    func snooze(_ person: Person, days: Int) {
        person.snoozedUntil = calendar.date(byAdding: .day, value: days, to: Date())
        save()
    }

    func endSnooze(_ person: Person) {
        person.snoozedUntil = nil
        save()
    }

    /// "We talked": logs it and resets the clock.
    func talked(_ person: Person) {
        let now = Date()
        log(person, date: now, kind: .talkedManual)
        person.lastReachedAt = now
        person.snoozedUntil = nil
        save()
    }

    /// "Write" on a card: the draft already waiting for just this person, or a new one.
    func write(to person: Person, type: MessageType?) {
        let waiting = person.unsentDrafts
            .filter { $0.recipients.count == 1 }
            .sorted { $0.updatedAt > $1.updatedAt }
            .first
        if let waiting {
            writing = WriteRequest(draftID: waiting.id)
        } else {
            writing = WriteRequest(personIDs: [person.id], type: type)
        }
    }

    func open(_ draft: Draft) {
        writing = WriteRequest(draftID: draft.id)
    }

    func newDraft() {
        writing = WriteRequest()
    }

    // MARK: Drafts

    func setReady(_ draft: Draft, _ ready: Bool) {
        if ready {
            if draft.status == .draft { draft.status = .ready }
            if draft.readySince == nil { draft.readySince = Date() }
        } else {
            if draft.status == .ready { draft.status = .draft }
            draft.readySince = nil
        }
        draft.updatedAt = Date()
        save()
    }

    func schedule(_ draft: Draft, at date: Date) {
        draft.status = .scheduled
        draft.scheduledAt = date
        draft.updatedAt = Date()
        save()
        Task {
            let allowed = await Notifier.requestPermission()
            Notifier.sync(draft)
            if !allowed {
                notice = "Notifications are off for Outbox, so there won't be a reminder. The draft stays at the top of Today when it's due."
            }
        }
    }

    func unschedule(_ draft: Draft) {
        draft.status = draft.readySince == nil ? .draft : .ready
        draft.scheduledAt = nil
        draft.updatedAt = Date()
        Notifier.remove(draft.id)
        save()
    }

    func delete(_ draft: Draft) {
        Notifier.remove(draft.id)
        context.delete(draft)
        save()
    }

    /// Opens Messages filled in. Nothing is sent unless Steve taps Send there.
    func send(_ draft: Draft, then done: (@MainActor (ComposeOutcome) -> Void)? = nil) {
        let recipients = draft.recipients.map(\.phone).filter { !$0.isEmpty }
        MessageComposer.present(recipients: recipients, body: draft.body) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .sent:
                self.markSent(draft)
            case .cancelled:
                break // The draft stays as it was.
            case .failed:
                self.notice = "The message didn't send. Your draft is saved."
            case .unavailable:
                self.notice = "This iPhone can't send texts right now. Your draft is saved."
            }
            done?(outcome)
        }
    }

    func markSent(_ draft: Draft) {
        let now = Date()
        draft.status = .sent
        draft.sentAt = now
        draft.updatedAt = now
        for person in draft.recipients {
            log(person, date: now, kind: .sentViaApp, draftID: draft.id, note: TextBits.firstLine(draft.body))
            person.lastReachedAt = now
            person.snoozedUntil = nil
        }
        Notifier.remove(draft.id)
        save()
    }

    /// A tapped reminder: straight into Messages for that draft.
    func composeFromNotification(_ draftID: UUID) {
        guard let draft = self.draft(draftID), draft.status != .sent else { return }
        tab = .today
        send(draft)
    }

    /// Puts every scheduled reminder back in step with the store (after a restore, for example).
    func resyncNotifications() {
        let drafts = (try? context.fetch(FetchDescriptor<Draft>())) ?? []
        for draft in drafts where draft.status == .scheduled {
            Notifier.sync(draft)
        }
    }

    // MARK: People

    @discardableResult
    func addPerson(name: String, phone: String, cadence: Cadence = .monthly, closeness: Closeness = .good,
                   birthday: MonthDay? = nil, contactIdentifier: String? = nil) -> Person {
        let person = Person(name: name, phone: phone, contactIdentifier: contactIdentifier,
                            cadence: cadence, closeness: closeness, birthday: birthday)
        context.insert(person)
        save()
        return person
    }

    /// Opens the contact picker and adds the person picked (or finds them if they're already here).
    func addFromContacts(then done: @escaping @MainActor (Person?) -> Void) {
        ContactPicker.present { [weak self] picked in
            guard let self, let picked else {
                done(nil)
                return
            }
            let all = (try? self.context.fetch(FetchDescriptor<Person>())) ?? []
            if let existing = all.first(where: { $0.contactIdentifier == picked.identifier && $0.phone == picked.handle }) {
                done(existing)
                return
            }
            let name = picked.name.isEmpty ? picked.handle : picked.name
            done(self.addPerson(name: name, phone: picked.handle, birthday: picked.birthday,
                                contactIdentifier: picked.identifier))
        }
    }

    func delete(_ person: Person) {
        for draft in person.drafts ?? [] where draft.recipients.count == 1 && draft.status == .scheduled {
            Notifier.remove(draft.id)
        }
        context.delete(person)
        save()
    }

    func addFollowUp(to person: Person, text: String, dueDate: Date?, isGoodNews: Bool) {
        let followUp = FollowUp(text: text, dueDate: dueDate, isGoodNews: isGoodNews)
        context.insert(followUp)
        followUp.person = person
        save()
    }

    // MARK: Inserting (relationships are set after insert, as SwiftData prefers)

    func log(_ person: Person, date: Date, kind: LogKind, draftID: UUID? = nil, note: String = "") {
        let entry = ContactLog(date: date, kind: kind, draftID: draftID, note: note)
        context.insert(entry)
        entry.person = person
    }

    func insertDraft(people: [Person], body: String, type: MessageType) -> Draft {
        let draft = Draft(body: body, type: type)
        context.insert(draft)
        draft.people = people
        return draft
    }

    // MARK: AI context

    /// What the AI may see for this draft: its type, the recipients' first names, their open follow-ups, the words.
    func aiContext(type: MessageType, recipients: [Person], body: String) -> DraftContext {
        DraftContext(type: type,
                     firstNames: recipients.map(\.firstName),
                     followUpNotes: recipients.flatMap { $0.openFollowUps.map(\.text) },
                     draft: body)
    }
}
