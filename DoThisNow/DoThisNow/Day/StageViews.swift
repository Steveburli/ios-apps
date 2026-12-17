import SwiftUI
import DoThisNowKit

// Background stages (sleeping, working, traveling) and routines on the Day.

extension StageKind {
    var tint: Color {
        switch self {
        case .sleep: return Theme.sleep
        case .work: return Theme.rock
        case .travel: return Theme.warn
        case .other: return Theme.ink3
        }
    }
}

/// The shading for a stage you added: behind everything, never in the way.
struct StageBand: View {
    let span: StageSpan
    let range: String

    var body: some View {
        span.kind.tint.opacity(0.14)
            .overlay(alignment: .topTrailing) {
                Label("\(span.title) · \(range)", systemImage: span.kind.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(span.kind.tint)
                    .padding(.horizontal, 6)
                    .padding(.top, 3)
            }
            .overlay(alignment: .leading) {
                Rectangle().fill(span.kind.tint.opacity(0.6)).frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(span.title), \(range)")
    }
}

/// A gentle warning above the timeline for each block that lands on a stage,
/// with a one-tap way to move it.
struct StageClashBanner: View {
    @Environment(AppModel.self) private var model
    let day: CalendarDay

    var body: some View {
        let clashes = model.stageClashes(on: day)
        if !clashes.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(clashes.prefix(3)) { clash in
                    VStack(alignment: .leading, spacing: 8) {
                        Label {
                            Text("**\(clash.title)**: \(model.clashMessage(clash, on: day))")
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                        } icon: {
                            Image(systemName: clash.stage.kind.symbol)
                                .foregroundStyle(clash.stage.kind.tint)
                        }
                        FlowLayout {
                            if let before = clash.before {
                                Button("Move it to \(model.formats.time(day, Double(before)))") { model.resolveClash(clash, to: before) }
                                    .buttonStyle(.dtn(.primary, size: .small))
                            }
                            if let after = clash.after {
                                Button("Move it to \(model.formats.time(day, Double(after)))") { model.resolveClash(clash, to: after) }
                                    .buttonStyle(.dtn(clash.before == nil ? .primary : .normal, size: .small))
                            }
                            Button("That’s fine") { model.acceptClash(clash) }
                                .buttonStyle(.dtn(.quiet, size: .small))
                        }
                    }
                }
                if clashes.count > 3 {
                    Text("And \(clashes.count - 3) more.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink3)
                }
            }
            .banner()
        }
    }
}

/// Stages and routines for a day: what's shading the timeline, and
/// routines you can put on it.
struct StagesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: CalendarDay

    var body: some View {
        let spans = model.state.stageSpans(on: day, calendar: model.calendar)
        NavigationStack {
            List {
                Section {
                    ForEach(spans) { span in
                        HStack(spacing: 10) {
                            Image(systemName: span.kind.symbol)
                                .foregroundStyle(span.kind.tint)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(span.title).font(.body.weight(.semibold))
                                Text(model.formats.range(day, Double(span.start), Double(span.end)) + (span.builtIn ? " · from Settings" : ""))
                                    .font(.footnote)
                                    .foregroundStyle(Theme.ink3)
                            }
                            Spacer()
                            if !span.builtIn {
                                Button("Edit") { model.sheet = .editStage(span.id, day) }
                                    .buttonStyle(.dtn(size: .small))
                            }
                        }
                    }
                    Button("Add a stage", systemImage: "plus") { model.sheet = .editStage(nil, day) }
                } header: {
                    Text("Stages on \(model.formats.weekdayName(day))")
                } footer: {
                    Text("A stage isn’t an event. It shades the day and never moves, but anything you place over it gets a gentle warning. Sleep and work come from Settings.")
                }

                Section {
                    ForEach(model.state.routines) { routine in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(routine.name.isEmpty ? "Routine" : routine.name).font(.body.weight(.semibold))
                                Spacer()
                                Text(TimeText.duration(routine.minutes))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(Theme.ink3)
                            }
                            Text(routine.steps.map { "\($0.title) \($0.minutes)m" }.joined(separator: " → "))
                                .font(.footnote)
                                .foregroundStyle(Theme.ink2)
                            HStack(spacing: 8) {
                                Button("Put on this day") { model.placeRoutine(routine.id, on: day) }
                                    .buttonStyle(.dtn(.primary, size: .small))
                                Button("Edit") { model.sheet = .editRoutine(routine.id) }
                                    .buttonStyle(.dtn(size: .small))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    Button("New routine", systemImage: "plus") { model.sheet = .editRoutine(nil) }
                    if !model.state.wake.routine.isEmpty && !model.state.routines.contains(where: { $0.name == "Morning routine" }) {
                        Button("Use my Wake tab morning routine", systemImage: "alarm") { model.routineFromWake() }
                    }
                } header: {
                    Text("Routines")
                } footer: {
                    Text("Steps in a set order that go on the day as one joined block. Drag any step and the whole routine moves; take a step out and it shrinks.")
                }
            }
            .navigationTitle("Stages and routines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct StageFormView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: CalendarDay
    private let isNew: Bool
    @State private var draft: Stage
    @State private var repeats: Bool

    private let weekdays: [(index: Int, label: String)] = [
        (1, "Mon"), (2, "Tue"), (3, "Wed"), (4, "Thu"), (5, "Fri"), (6, "Sat"), (0, "Sun"),
    ]

    init(stage: Stage?, day: CalendarDay) {
        self.day = day
        isNew = stage == nil
        let start = Stage(kind: .travel, day: day, start: 9 * 60, end: 10 * 60)
        _draft = State(initialValue: stage ?? start)
        _repeats = State(initialValue: stage.map { $0.day == nil } ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("What kind?") {
                    FlowLayout {
                        ForEach(StageKind.allCases, id: \.self) { kind in
                            Chip(title: kind.label, isOn: draft.kind == kind) { draft.kind = kind }
                        }
                    }
                    .padding(.vertical, 4)
                    TextField("Name (optional), like Drive to Mom’s", text: $draft.name)
                }
                Section("When?") {
                    MinuteOfDayPicker(title: "From", minutes: $draft.start)
                    MinuteOfDayPicker(title: "To", minutes: $draft.end)
                    Toggle("Every week", isOn: $repeats)
                    if repeats {
                        FlowLayout {
                            ForEach(weekdays, id: \.index) { item in
                                Chip(title: item.label, isOn: draft.weekdays.contains(item.index)) {
                                    if let at = draft.weekdays.firstIndex(of: item.index) {
                                        draft.weekdays.remove(at: at)
                                    } else {
                                        draft.weekdays.append(item.index)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                if !isNew {
                    Section {
                        Button("Delete this stage", role: .destructive) {
                            model.deleteStage(draft.id)
                            model.sheet = .stages(day)
                        }
                    }
                }
            }
            .tint(Theme.accent)
            .navigationTitle(isNew ? "New stage" : "Edit stage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.sheet = .stages(day) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .disabled(draft.end <= draft.start || (repeats && draft.weekdays.isEmpty))
                }
            }
            .onAppear {
                if draft.weekdays.isEmpty { draft.weekdays = [day.weekdayIndex(calendar: model.calendar)] }
            }
        }
    }

    private func save() {
        var stage = draft
        stage.day = repeats ? nil : (draft.day ?? day)
        if !repeats { stage.weekdays = [] }
        model.saveStage(stage)
    }
}

struct RoutineFormView: View {
    @Environment(AppModel.self) private var model
    private let isNew: Bool
    @State private var draft: Routine
    @State private var newStep = ""
    @State private var newMinutes = 10

    init(routine: Routine?) {
        isNew = routine == nil
        _draft = State(initialValue: routine ?? Routine(name: ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Morning routine", text: $draft.name)
                }
                Section {
                    ForEach($draft.steps) { $step in
                        HStack {
                            TextField("Step", text: $step.title)
                            Stepper("\(step.minutes)m", value: $step.minutes, in: 1...240, step: 5)
                                .fixedSize()
                        }
                    }
                    .onDelete { draft.steps.remove(atOffsets: $0) }
                    .onMove { draft.steps.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Add a step", text: $newStep)
                            .onSubmit(addStep)
                        Stepper("\(newMinutes)m", value: $newMinutes, in: 1...240, step: 5)
                            .fixedSize()
                        Button("Add", action: addStep)
                            .disabled(newStep.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("Steps, in order · \(TimeText.duration(draft.minutes))")
                } footer: {
                    Text("Swipe a step to delete it. Touch and hold to reorder.")
                }
                if !isNew {
                    Section {
                        Button("Delete this routine", role: .destructive) {
                            model.deleteRoutine(draft.id)
                            model.sheet = .stages(model.dayShown)
                        }
                    }
                }
            }
            .tint(Theme.accent)
            .navigationTitle(isNew ? "New routine" : "Edit routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.sheet = .stages(model.dayShown) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        addStep()
                        model.saveRoutine(draft)
                    }
                    .fontWeight(.bold)
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty
                              || (draft.steps.isEmpty && newStep.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
        }
    }

    private func addStep() {
        let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        draft.steps.append(ChainStep(title: title, minutes: newMinutes))
        newStep = ""
    }
}
