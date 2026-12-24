import SwiftUI
import DoThisNowKit

// The heads-up countdown, its form section, and the Outings list.

/// The heads-up part of a task or event form.
struct HeadsUpDraft: Equatable {
    var on = false
    var date = Date()
    var time = Date()
    var warn = 20

    init() {}

    init(_ item: HeadsUp, calendar: Calendar) {
        on = true
        date = item.day.startDate(calendar: calendar)
        time = item.day.date(atMinute: Double(item.start), calendar: calendar)
        warn = item.warn
    }
}

struct HeadsUpSection: View {
    @Binding var draft: HeadsUpDraft
    /// Tasks have no time of their own, so you pick one; events use theirs.
    let pickTime: Bool

    var body: some View {
        Section {
            Toggle("Gentle heads-up before I must start", isOn: $draft.on)
            if draft.on {
                if pickTime {
                    DatePicker("Day", selection: $draft.date, displayedComponents: .date)
                    DatePicker("Must start by", selection: $draft.time, displayedComponents: .hourAndMinute)
                }
                Picker("Warn me", selection: $draft.warn) {
                    ForEach(HeadsUp.warnChoices, id: \.self) { minutes in
                        Text("\(TimeText.duration(minutes)) before").tag(minutes)
                    }
                }
            }
        } header: {
            Text("Heads-up")
        } footer: {
            Text("One soft chime, then a countdown. Nothing to snooze.")
        }
    }
}

/// The countdowns that are running, at the top of Now.
struct HeadsUpCards: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let counting = model.state.headsUpWindows(calendar: model.calendar).filter { $0.isCounting(at: context.date) }
            if !counting.isEmpty {
                VStack(spacing: 10) {
                    ForEach(counting) { window in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("HEADS-UP")
                                .font(.caption.weight(.heavy))
                                .tracking(1)
                                .foregroundStyle(Theme.accent)
                            Text(window.title)
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                            Text(timerInterval: context.date...window.deadline, countsDown: true)
                                .font(Theme.display(44).monospacedDigit())
                                .foregroundStyle(Theme.ink)
                            Button("Got it, hide this") { model.dismissHeadsUp(window.id) }
                                .buttonStyle(.dtn(size: .small))
                        }
                        .card()
                    }
                }
            }
        }
    }
}

/// The shown day's heads-ups, above the timeline.
struct HeadsUpDayList: View {
    @Environment(AppModel.self) private var model
    let day: CalendarDay

    var body: some View {
        let windows = model.state.headsUpWindows(calendar: model.calendar).filter { $0.day == day }
        if !windows.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(windows) { window in
                    Label("Heads-up \(window.warnAt.formatted(date: .omitted, time: .shortened)), start \(window.title) by \(window.deadline.formatted(date: .omitted, time: .shortened))",
                          systemImage: "bell")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                }
            }
        }
    }
}

/// Who's with you and the weather, for picking outings.
struct OutingQuestions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let context = model.state.context
        VStack(alignment: .leading, spacing: 10) {
            Text("Want an outing idea? Who’s with you?")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            FlowLayout {
                Chip(title: "No outings", isOn: context.company == nil) { model.setContext { $0.company = nil } }
                ForEach(Company.allCases, id: \.self) { who in
                    Chip(title: who.label, isOn: context.company == who) { model.setContext { $0.company = who } }
                }
            }
            if context.company != nil {
                FlowLayout {
                    Chip(title: "Clear weather", isOn: !context.raining) { model.setContext { $0.raining = false } }
                    Chip(title: "Raining", isOn: context.raining) { model.setContext { $0.raining = true } }
                }
            }
            Button(model.state.outings.isEmpty ? "Add outings" : "My outings (\(model.state.outings.count))") {
                model.sheet = .outings
            }
            .buttonStyle(.dtn(size: .small))
        }
    }
}

/// The list of outings, with a few-words add at the top.
struct OutingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var minutes = 60
    @State private var rain = false
    @State private var company: Set<Company> = []
    /// The outing being edited, or nil while adding.
    @State private var editing: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(editing == nil ? "New outing" : "Edit outing") {
                    TextField("e.g. Children’s museum", text: $title)
                        .submitLabel(.done)
                        .onSubmit(save)
                    MinuteStepper(title: "About how long", minutes: $minutes, range: 10...720)
                    Toggle("Good in rain", isOn: $rain)
                    FlowLayout {
                        ForEach(Company.allCases, id: \.self) { who in
                            Chip(title: who.label, isOn: company.contains(who)) {
                                if company.contains(who) { company.remove(who) } else { company.insert(who) }
                            }
                        }
                    }
                    Button(editing == nil ? "Add outing" : "Save changes", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Section {
                    ForEach(model.state.outings) { outing in
                        Button {
                            editing = outing.id
                            title = outing.title
                            minutes = outing.minutes
                            rain = outing.goodInRain
                            company = Set(outing.company)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(outing.title).foregroundStyle(Theme.ink)
                                Text(summary(outing)).font(.footnote).foregroundStyle(Theme.ink3)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for id in offsets.map({ model.state.outings[$0].id }) {
                            model.deleteOuting(id)
                        }
                        clear()
                    }
                } footer: {
                    Text("Tap one to change it, swipe to delete. With nobody picked, it works for anyone.")
                }
            }
            .tint(Theme.accent)
            .navigationTitle("Outings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }

    private func summary(_ outing: Outing) -> String {
        var bits = [TimeText.duration(outing.minutes)]
        if outing.goodInRain { bits.append("good in rain") }
        bits += outing.company.isEmpty ? ["anyone"] : outing.company.map { $0.label.lowercased() }
        return bits.joined(separator: " · ")
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var outing = editing.flatMap { id in model.state.outings.first { $0.id == id } } ?? Outing(title: name)
        outing.title = name
        outing.minutes = minutes
        outing.goodInRain = rain
        outing.company = Company.allCases.filter { company.contains($0) }
        model.save(outing)
        clear()
    }

    private func clear() {
        editing = nil
        title = ""
        minutes = 60
        rain = false
        company = []
    }
}
