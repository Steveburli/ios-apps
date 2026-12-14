import Foundation
import SwiftData
import OutboxKit

/// The cloud build launches the app with `-screenshots <screen>` to photograph each screen with
/// example friends: today, write, schedule, people, person or settings. Nothing here runs in
/// normal use, and nothing is saved (the store is in memory).
@MainActor
enum Screenshots {
    static let screen: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screenshots"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }()

    static var isActive: Bool { screen != nil }

    static func makeModel() -> AppModel {
        let schema = Schema(OutboxSchema.models)
        let container = try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        let model = AppModel(container: container, settings: AppSettings(persists: false))
        loadSamples(into: model)
        return model
    }

    /// Five made-up friends, each on Today for a different reason.
    static func loadSamples(into model: AppModel) {
        let context = model.context
        let calendar = Calendar.current
        let now = Date()
        func daysAgo(_ n: Int, hour: Int = 12) -> Date {
            let day = calendar.date(byAdding: .day, value: -n, to: now) ?? now
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        }
        let soon = calendar.date(byAdding: .day, value: 2, to: now) ?? now
        let soonParts = calendar.dateComponents([.month, .day], from: soon)

        let maya = Person(name: "Maya Chen", phone: "555-0101", cadence: .weekly, closeness: .inner)
        maya.lastReachedAt = daysAgo(19)
        maya.createdAt = daysAgo(200)

        let jordan = Person(name: "Jordan Ellis", phone: "555-0102", cadence: .monthly, closeness: .good,
                            birthday: MonthDay(month: soonParts.month ?? 1, day: soonParts.day ?? 1))
        jordan.lastReachedAt = daysAgo(12)
        jordan.createdAt = daysAgo(200)

        let priya = Person(name: "Priya Patel", phone: "555-0103", cadence: .biweekly, closeness: .inner)
        priya.lastReachedAt = daysAgo(6)
        priya.createdAt = daysAgo(200)

        let chris = Person(name: "Chris Morgan", phone: "555-0104", cadence: .quarterly, closeness: .warm)
        chris.lastReachedAt = daysAgo(50)
        chris.createdAt = daysAgo(300)

        let sam = Person(name: "Sam Rivera", phone: "555-0105", cadence: .monthly, closeness: .good)
        sam.lastReachedAt = daysAgo(20)
        sam.createdAt = daysAgo(300)

        let lee = Person(name: "Lee Okafor", phone: "555-0106", cadence: .monthly, closeness: .warm)
        lee.lastReachedAt = daysAgo(3)
        lee.createdAt = daysAgo(100)

        for person in [maya, jordan, priya, chris, sam, lee] { context.insert(person) }

        model.addFollowUp(to: priya, text: "Ask how the interview went",
                          dueDate: calendar.date(byAdding: .day, value: 1, to: now), isGoodNews: false)
        model.addFollowUp(to: maya, text: "Her sister's wedding in March", dueDate: nil, isGoodNews: false)
        model.log(maya, date: daysAgo(19), kind: .sentViaApp, note: "Saw this and thought of you")
        model.log(maya, date: daysAgo(40), kind: .talkedManual)

        let ready = model.insertDraft(people: [chris], body: "Hey! Long time. Want to grab lunch one of these weeks?", type: .makePlan)
        ready.status = .ready
        ready.readySince = daysAgo(4)
        ready.updatedAt = daysAgo(4)

        let missed = model.insertDraft(people: [sam], body: "Did you end up getting the new bike? Want to ride Saturday?", type: .followUp)
        missed.status = .scheduled
        missed.scheduledAt = daysAgo(0, hour: max(calendar.component(.hour, from: now) - 2, 0))

        let scheduled = model.insertDraft(people: [lee], body: "Happy almost-Friday. Still on for trivia next week?", type: .checkIn)
        scheduled.status = .scheduled
        scheduled.scheduledAt = Scheduler.quickPicks(now: now, calendar: calendar).last?.date

        let loose = model.insertDraft(people: [], body: "Tell Maya about the hiking trail by the lake", type: .thinkingOfYou)
        loose.updatedAt = daysAgo(1)

        try? context.save()
    }

    /// Opens the screen to photograph.
    static func prepare(_ model: AppModel) {
        guard let screen else { return }
        let people = (try? model.context.fetch(FetchDescriptor<Person>())) ?? []
        switch screen {
        case "write", "schedule":
            if let priya = people.first(where: { $0.name == "Priya Patel" }) {
                model.writing = WriteRequest(personIDs: [priya.id], type: .followUp, showSchedule: screen == "schedule")
            }
        case "people":
            model.tab = .people
        case "person":
            model.tab = .people
            if let maya = people.first(where: { $0.name == "Maya Chen" }) { model.peoplePath = [maya.id] }
        case "settings":
            model.tab = .settings
        default:
            break
        }
    }

    /// For the Write screens: some words, and (on "write") three example openers.
    static func writeSample(for request: WriteRequest) -> (text: String, openers: [String])? {
        guard let screen, screen == "write" || screen == "schedule" else { return nil }
        let text = "Hey! Thinking about you today. How did the interview go?"
        let openers = screen == "write" ? [
            "Hey! How did the interview go? I've been wondering all day.",
            "So?? Tell me everything about the interview.",
            "Thinking of you. Hope the interview went great!",
        ] : []
        return (text, openers)
    }
}

/// Canned answers so the screenshots can show the writing-help buttons on a Simulator without
/// Apple Intelligence. Only used with `-screenshots`.
struct SampleDraftHelper: DraftHelper {
    func openers(for context: DraftContext) async throws -> [String] {
        ["Hey! How did the interview go?", "So?? Tell me everything.", "Thinking of you. Hope it went great!"]
    }

    func rewrite(_ context: DraftContext, style: RewriteStyle) async throws -> String {
        context.draft
    }

    func check(_ context: DraftContext) async throws -> SendCheckResult {
        SendCheckResult(ok: true, suggestion: nil)
    }
}
