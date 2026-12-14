import Foundation
import SwiftData
import OutboxKit

/// Someone Steve wants to keep up with. Kit enums are stored as raw strings so a renamed case
/// never breaks the store; every stored property has a default so new fields migrate lightly.
@Model
final class Person {
    var id: UUID = UUID()
    var name: String = ""
    /// A phone number or an Apple ID email: whatever Messages should send to.
    var phone: String = ""
    /// Set when the person came from Contacts. Only used to spot the same contact twice.
    var contactIdentifier: String?
    var cadenceRaw: String = Cadence.monthly.rawValue
    var closenessRaw: String = Closeness.good.rawValue
    var birthdayMonth: Int?
    var birthdayDay: Int?
    var lastReachedAt: Date?
    var snoozedUntil: Date?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \FollowUp.person) var followUps: [FollowUp]? = []
    @Relationship(deleteRule: .cascade, inverse: \ContactLog.person) var logs: [ContactLog]? = []
    @Relationship(inverse: \Draft.people) var drafts: [Draft]? = []

    init(name: String, phone: String = "", contactIdentifier: String? = nil,
         cadence: Cadence = .monthly, closeness: Closeness = .good, birthday: MonthDay? = nil) {
        self.id = UUID()
        self.name = name
        self.phone = phone
        self.contactIdentifier = contactIdentifier
        self.cadenceRaw = cadence.rawValue
        self.closenessRaw = closeness.rawValue
        self.birthdayMonth = birthday?.month
        self.birthdayDay = birthday?.day
        self.createdAt = Date()
    }

    var cadence: Cadence {
        get { Cadence(rawValue: cadenceRaw) ?? .monthly }
        set { cadenceRaw = newValue.rawValue }
    }

    var closeness: Closeness {
        get { Closeness(rawValue: closenessRaw) ?? .good }
        set { closenessRaw = newValue.rawValue }
    }

    var birthday: MonthDay? {
        get {
            guard let m = birthdayMonth, let d = birthdayDay else { return nil }
            return MonthDay(month: m, day: d)
        }
        set {
            birthdayMonth = newValue?.month
            birthdayDay = newValue?.day
        }
    }

    var firstName: String { TextBits.firstName(name) }

    func isSnoozed(at now: Date) -> Bool { (snoozedUntil ?? .distantPast) > now }

    var openFollowUps: [FollowUp] {
        (followUps ?? []).filter { !$0.done }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    /// Drafts addressed to this person that haven't gone out.
    var unsentDrafts: [Draft] {
        (drafts ?? []).filter { $0.status != .sent }
    }

    /// The ranking's view of this person.
    var info: PersonInfo {
        PersonInfo(id: id, name: name, cadence: cadence, closeness: closeness, birthday: birthday,
                   lastReachedAt: lastReachedAt, createdAt: createdAt, snoozedUntil: snoozedUntil,
                   followUps: (followUps ?? []).map {
                       FollowUpInfo(text: $0.text, dueDate: $0.dueDate, isGoodNews: $0.isGoodNews, done: $0.done)
                   },
                   drafts: unsentDrafts.map {
                       DraftInfo(status: $0.status, readySince: $0.readySince, scheduledAt: $0.scheduledAt)
                   })
    }
}

/// Something to ask about or celebrate, optionally on a day.
@Model
final class FollowUp {
    var id: UUID = UUID()
    var person: Person?
    var text: String = ""
    var dueDate: Date?
    var isGoodNews: Bool = false
    var done: Bool = false
    var createdAt: Date = Date()

    /// Set `person` after inserting (see `AppModel.addFollowUp`).
    init(text: String, dueDate: Date? = nil, isGoodNews: Bool = false) {
        self.id = UUID()
        self.text = text
        self.dueDate = dueDate
        self.isGoodNews = isGoodNews
        self.createdAt = Date()
    }
}

/// A text, from a half-thought to sent.
@Model
final class Draft {
    var id: UUID = UUID()
    var people: [Person]? = []
    var body: String = ""
    var typeRaw: String = MessageType.checkIn.rawValue
    var statusRaw: String = DraftStatus.draft.rawValue
    var scheduledAt: Date?
    var readySince: Date?
    var sentAt: Date?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    /// Set `people` after inserting (see `AppModel.insertDraft`).
    init(body: String = "", type: MessageType = .checkIn) {
        self.id = UUID()
        self.body = body
        self.typeRaw = type.rawValue
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var type: MessageType {
        get { MessageType(rawValue: typeRaw) ?? .checkIn }
        set { typeRaw = newValue.rawValue }
    }

    var status: DraftStatus {
        get { DraftStatus(rawValue: statusRaw) ?? .draft }
        set { statusRaw = newValue.rawValue }
    }

    var recipients: [Person] {
        (people ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// "Maya", "Maya and Jordan", or "No one yet".
    var toLine: String {
        let names = recipients.map(\.firstName)
        return names.isEmpty ? "No one yet" : TextBits.names(names)
    }

    var preview: String {
        let line = TextBits.firstLine(body)
        return line.isEmpty ? "Empty draft" : line
    }

    func isMissed(at now: Date) -> Bool {
        status == .scheduled && (scheduledAt ?? .distantFuture) <= now
    }

    /// No words yet: thrown away when Write closes.
    var isEmpty: Bool {
        body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// A record that Steve was in touch with someone.
@Model
final class ContactLog {
    var id: UUID = UUID()
    var person: Person?
    var date: Date = Date()
    var kindRaw: String = LogKind.sentViaApp.rawValue
    var draftID: UUID?
    /// The first line of the text sent, so history reads well even if the draft is gone.
    var note: String = ""

    /// Set `person` after inserting (see `AppModel.log`).
    init(date: Date = Date(), kind: LogKind, draftID: UUID? = nil, note: String = "") {
        self.id = UUID()
        self.date = date
        self.kindRaw = kind.rawValue
        self.draftID = draftID
        self.note = note
    }

    var kind: LogKind {
        get { LogKind(rawValue: kindRaw) ?? .sentViaApp }
        set { kindRaw = newValue.rawValue }
    }
}

enum OutboxSchema {
    static let models: [any PersistentModel.Type] = [Person.self, FollowUp.self, Draft.self, ContactLog.self]
}
