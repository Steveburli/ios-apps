import AppIntents
import DoThisNowKit
import Foundation

/// Where Shortcuts, Siri and the Share button leave tasks for the Inbox.
/// The intent can run while the app is closed, so it writes a small file
/// that the app picks up the next time it's active.
enum InboxDropbox {
    struct Drop: Codable {
        var title: String
        var notes: String
        var minutes: Int?
        var at: Date
        /// A quick capture: goes to "Needs details", not the Inbox.
        var raw: Bool?
        /// A whole note to import: opens the import preview.
        var note: Bool?
    }

    /// Posted when a task arrives while the app is running.
    static let arrived = Notification.Name("InboxDropbox.arrived")

    private static let lock = NSLock()

    private static var url: URL {
        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        return folder.appendingPathComponent("inbox-drops.json")
    }

    static func add(_ drop: Drop) {
        lock.lock()
        defer { lock.unlock() }
        var drops = read()
        drops.append(drop)
        if let data = try? JSONEncoder().encode(drops) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Everything waiting, removed from the dropbox.
    static func take() -> [Drop] {
        lock.lock()
        defer { lock.unlock() }
        let drops = read()
        if !drops.isEmpty { try? FileManager.default.removeItem(at: url) }
        return drops
    }

    private static func read() -> [Drop] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Drop].self, from: data)) ?? []
    }
}

/// "Add to Do This Now Inbox", for Shortcuts, Siri, and a Share-button shortcut.
struct AddToInboxIntent: AppIntent {
    static var title: LocalizedStringResource = "Add to Do This Now Inbox"
    static var description = IntentDescription("Adds a task to the Inbox on Do This Now’s Day tab, ready to drag onto your day. The first line is the task; anything after it becomes notes.")

    @Parameter(title: "Task", requestValueDialog: "What should I add?")
    var task: String

    @Parameter(title: "Minutes", description: "How long it will take. Leave it empty and Do This Now estimates.")
    var minutes: Int?

    @Parameter(title: "Notes")
    var notes: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$task) to the Inbox") {
            \.$minutes
            \.$notes
        }
    }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let lines = task.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = lines.first else {
            throw $task.needsValueError("What should I add?")
        }
        let title = String(first.prefix(200))
        let extra = lines.dropFirst().joined(separator: "\n")
        let allNotes = [extra, notes ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
        InboxDropbox.add(InboxDropbox.Drop(title: title, notes: allNotes, minutes: minutes.flatMap { $0 > 0 ? $0 : nil }, at: Date()))
        await MainActor.run {
            NotificationCenter.default.post(name: InboxDropbox.arrived, object: nil)
        }
        return .result(dialog: "Added “\(title)” to your Inbox.")
    }
}

/// "Add to Do This Now": a raw task in a few seconds. No list, no
/// priority, no questions. It waits in "Needs details" until you confirm it.
struct QuickCaptureIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick add to Do This Now"
    static var description = IntentDescription("Saves what you say as a raw task. Do This Now guesses the time and priority later, when you finish it from the Needs details card.")

    @Parameter(title: "Task", requestValueDialog: "What do you need to do?")
    var task: String

    static var parameterSummary: some ParameterSummary {
        Summary("Quick add \(\.$task)")
    }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let words = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else {
            throw $task.needsValueError("What do you need to do?")
        }
        InboxDropbox.add(InboxDropbox.Drop(title: String(words.prefix(300)), notes: "", minutes: nil, at: Date(), raw: true))
        await MainActor.run {
            NotificationCenter.default.post(name: InboxDropbox.arrived, object: nil)
        }
        return .result(dialog: "Got it.")
    }
}

/// "Import a note into Do This Now", for a Share-button shortcut from Apple
/// Notes: opens the app on the import preview with the note's text.
struct ImportNoteIntent: AppIntent {
    static var title: LocalizedStringResource = "Import a note into Do This Now"
    static var description = IntentDescription("Opens Do This Now with the note's text, split into one task per line, so you can check it before saving. Pasting the same note again later updates it.")
    static var openAppWhenRun = true

    @Parameter(title: "Note text")
    var text: String

    init() {}

    func perform() async throws -> some IntentResult {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else {
            throw $text.needsValueError("What’s in the note?")
        }
        InboxDropbox.add(InboxDropbox.Drop(title: "Note", notes: body, minutes: nil, at: Date(), note: true))
        await MainActor.run {
            NotificationCenter.default.post(name: InboxDropbox.arrived, object: nil)
        }
        return .result()
    }
}

enum CompanyChoice: String, AppEnum {
    case me, boys, family

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Who’s with you"
    static var caseDisplayRepresentations: [CompanyChoice: DisplayRepresentation] = [
        .me: "Just me", .boys: "Solo with the boys", .family: "Whole family",
    ]
}

enum WeatherChoice: String, AppEnum {
    case clear, raining

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Weather"
    static var caseDisplayRepresentations: [WeatherChoice: DisplayRepresentation] = [
        .clear: "Clear", .raining: "Raining",
    ]
}

/// "What should I do now in Do This Now?": asks a few things out loud and
/// gives one answer. It changes nothing in the app.
struct WhatNowIntent: AppIntent {
    static var title: LocalizedStringResource = "What should I do now?"
    static var description = IntentDescription("Picks one thing from your tasks, outings and Someday ideas for the time you have.")

    @Parameter(title: "Minutes free", requestValueDialog: "How many minutes do you have?")
    var minutes: Int

    @Parameter(title: "Who’s with you", requestValueDialog: "Who’s with you?")
    var who: CompanyChoice

    @Parameter(title: "Weather", requestValueDialog: "Is it clear or raining?")
    var weather: WeatherChoice

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        model.finishLoading()
        model.refreshNow()
        var context = model.state.context
        context.timeMinutes = max(10, minutes)
        context.company = Company(rawValue: who.rawValue)
        context.raining = weather == .raining
        let picks = model.engine.recommendWithExtras(context, available: max(10, minutes))
        guard let pick = picks.first else {
            return .result(dialog: "Nothing on your list fits that. Try more time.")
        }
        let why = pick.reasons.first ?? ""
        return .result(dialog: "Do this: \(pick.title), about \(TimeText.duration(pick.minutes)). \(why)")
    }
}

struct DoThisNowShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WhatNowIntent(),
                    phrases: ["What should I do now in \(.applicationName)", "Ask \(.applicationName) what to do"],
                    shortTitle: "What now?",
                    systemImageName: "bolt.fill")
        AppShortcut(intent: QuickCaptureIntent(),
                    phrases: ["Add to \(.applicationName)", "Quick add to \(.applicationName)"],
                    shortTitle: "Quick add",
                    systemImageName: "bolt.badge.clock")
        AppShortcut(intent: AddToInboxIntent(),
                    phrases: ["Add a task to \(.applicationName)", "Add to my \(.applicationName) Inbox"],
                    shortTitle: "Add to Inbox",
                    systemImageName: "tray.and.arrow.down")
        AppShortcut(intent: ImportNoteIntent(),
                    phrases: ["Import a note into \(.applicationName)"],
                    shortTitle: "Import a note",
                    systemImageName: "note.text")
    }
}
