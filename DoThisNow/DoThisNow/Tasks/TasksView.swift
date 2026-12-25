import SwiftUI
import DoThisNowKit

/// Priorities: four tiers you drag tasks between.
struct TasksView: View {
    @Environment(AppModel.self) private var model
    @State private var editMode: EditMode = .inactive

    /// The tier headers and tasks as one list, so a task can be dragged
    /// across tiers. A task's tier is the header above it.
    private enum Row: Identifiable {
        case header(Int, count: Int)
        case task(TaskItem)

        var id: String {
            switch self {
            case .header(let tier, _): return "tier-\(tier)"
            case .task(let task): return task.id
            }
        }
    }

    // Read through `visible`, so after work hours work tasks are left out.
    private var rows: [Row] {
        let active = model.visible.activeTasks
        return Tier.all.flatMap { tier -> [Row] in
            let tasks = active.filter { $0.tier == tier }
            return [Row.header(tier, count: tasks.count)] + tasks.map { Row.task($0) }
        }
    }

    var body: some View {
        let engine = model.engine
        let active = model.visible.activeTasks
        let finished = model.visible.tasks.filter { !$0.isActive }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }

        ScrollViewReader { proxy in
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Priorities")
                            .font(Theme.display(36))
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Menu {
                            Button("Quick add", systemImage: "bolt.badge.clock") { model.sheet = .quickCapture }
                            Button("Import from a note", systemImage: "note.text") {
                                model.pendingNoteText = nil
                                model.sheet = .importNote(nil)
                            }
                            Button("Share my plan", systemImage: "square.and.arrow.up") { model.sheet = .sharePlan }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.title3)
                                .frame(width: 40, height: 40)
                        }
                        .accessibilityLabel("More")
                        Button("+ Add") { model.sheet = .newTask }
                            .buttonStyle(.dtn(.primary))
                    }
                    Text("Tap a task’s circle when it’s done. Drag to reorder (tap Reorder, or touch and hold a task). Higher levels win. Within a level, approaching deadlines and things you haven’t done in a while come up first.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                }
                .plainRow()

                // The cloud screenshots skip the cards so the task rows fit on screen.
                if model.state.hasExamples && !Screenshots.isActive {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("You’re looking at example tasks. Play with them, then clear them out when you’re ready to add your own.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                        Button("Remove examples") { model.removeExamples() }
                            .buttonStyle(.dtn(size: .small))
                    }
                    .banner()
                    .plainRow()
                }

                AreaFilterBar()
                    .plainRow()

                if !model.state.rawTasks.isEmpty && !Screenshots.isActive {
                    NeedsDetailsCard()
                        .plainRow()
                }
                if let note = model.state.noteDue(now: model.now), !Screenshots.isActive {
                    NoteNudgeCard(source: note)
                        .plainRow()
                }

                let suggestions = model.visible.pendingSuggestions
                if !suggestions.isEmpty && !Screenshots.isActive {
                    SuggestionsCard(suggestions: suggestions)
                        .plainRow()
                }

                ForEach(Screenshots.isActive ? [] : Array(engine.nudges().prefix(3))) { nudge in
                    NudgeCard(nudge: nudge)
                        .plainRow()
                }

                if active.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Nothing here yet. Add the things you want to get done, and I’ll figure out the order with you.")
                            .foregroundStyle(Theme.ink)
                        FlowLayout {
                            Button("Add a task") { model.sheet = .newTask }
                                .buttonStyle(.dtn(.primary))
                            if !model.state.hasExamples {
                                Button("Load example tasks") { model.loadExamples() }
                                    .buttonStyle(.dtn())
                            }
                        }
                    }
                    .card()
                    .plainRow()
                }
            }

            Section {
                ForEach(rows) { row in
                    switch row {
                    case .header(let tier, let count):
                        TierHeader(tier: tier, count: count)
                            .plainRow(top: 14)
                            .moveDisabled(true)
                    case .task(let task):
                        TaskRow(task: task)
                            .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }
                .onMove(perform: move)
            }

            SomedaySection()

            if !finished.isEmpty {
                Section {
                    DisclosureGroup("Done and let go (\(finished.count))") {
                        ForEach(finished.prefix(40)) { task in
                            HStack(spacing: 10) {
                                Text(task.title)
                                    .lineLimit(1)
                                    .foregroundStyle(Theme.ink2)
                                Spacer()
                                Text(task.archived ? "Let go" : "Done \(task.doneAt.map { model.formats.shortDate($0) } ?? "")")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.ink2)
                                Button("Restore") { model.restore(task.id) }
                                    .buttonStyle(.dtn(size: .small))
                            }
                            .font(.subheadline)
                        }
                    }
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.ink2)
                    .tint(Theme.ink2)
                    .plainRow()
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
        .task {
            // The cloud screenshot of the Someday list.
            if Screenshots.screen == "someday" {
                try? await Task.sleep(for: .seconds(1))
                proxy.scrollTo("someday", anchor: .top)
            }
        }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !active.isEmpty {
                    Button(editMode.isEditing ? "Done" : "Reorder") {
                        withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = rows
        reordered.move(fromOffsets: source, toOffset: destination)
        var tier = 1
        var order: [(id: String, tier: Int)] = []
        for row in reordered {
            switch row {
            case .header(let t, _): tier = t
            case .task(let task): order.append((task.id, tier))
            }
        }
        model.applyOrder(order)
    }
}

private struct TierHeader: View {
    let tier: Int
    let count: Int

    private var blurb: String? {
        switch tier {
        case 1: return "Always considered first"
        case 4: return "When nothing else fits"
        default: return nil
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Tier.name(tier).uppercased())
                .font(.footnote.weight(.heavy))
                .tracking(0.8)
                .foregroundStyle(Theme.ink2)
            Text("\(count)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.ink3)
            if let blurb {
                Text(blurb)
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
            }
            if count == 0 {
                Spacer()
                Text("Drag tasks here")
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TaskRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.editMode) private var editMode
    let task: TaskItem
    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 17

    var body: some View {
        let heat = model.heat(task)
        let scale = CGFloat(heat?.scale ?? 1)
        let anger = CGFloat(heat?.anger ?? 0)
        let angry = heat?.isAngry == true
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(alignment: .top, spacing: 0) {
            finishControl
            Button {
                model.sheet = .editTask(task.id)
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(task.title)
                        .font(.system(size: titleSize * scale, weight: angry ? .heavy : .semibold))
                        .foregroundStyle(angry ? Theme.bad : Theme.ink)
                        .multilineTextAlignment(.leading)
                    FlowLayout(spacing: 6) {
                        meta
                    }
                }
                .padding(.trailing, 14)
                .padding(.vertical, 11 * scale)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background {
            shape.fill(Theme.surface)
            if let heat, heat.isAngry {
                shape.fill(Theme.heat(heat).opacity(0.08 + 0.12 * anger))
            }
        }
        // The heat stripe down the left edge: blue is cold, red is hot.
        .overlay(alignment: .leading) {
            if let heat {
                Rectangle()
                    .fill(Theme.heat(heat))
                    .frame(width: 5 + 3 * anger)
                    .accessibilityHidden(true)
            }
        }
        .clipShape(shape)
        .overlay {
            if let heat, heat.isAngry {
                shape.strokeBorder(Theme.heat(heat), lineWidth: 1 + 1.5 * anger)
            } else {
                shape.strokeBorder(Theme.line)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: heat)
        .swipeActions(edge: .leading) {
            if task.kind != .recurring {
                Button("Done") { model.markTaskDone(task.id) }
                    .tint(Theme.good)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Let go") { model.letGo(task.id) }
                .tint(Theme.ink3)
        }
        .contextMenu {
            ForEach(Tier.all, id: \.self) { tier in
                if tier != task.tier {
                    Button("Move to \(Tier.name(tier))") { model.moveTask(task.id, toTier: tier) }
                }
            }
        }
    }

    /// A circle to tap when it's finished. Repeating tasks never finish, so
    /// they get a marker in the same spot and the titles still line up.
    @ViewBuilder
    private var finishControl: some View {
        if editMode?.wrappedValue.isEditing == true {
            Color.clear.frame(width: 14, height: 44)
        } else if task.kind == .recurring {
            Image(systemName: "repeat")
                .font(.subheadline)
                .foregroundStyle(Theme.ink3)
                .frame(width: 46, height: 44)
                .accessibilityHidden(true)
        } else {
            Button {
                withAnimation { model.markTaskDone(task.id) }
            } label: {
                Image(systemName: "circle")
                    .font(.title3)
                    .foregroundStyle(Theme.good)
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mark \(task.title) done")
        }
    }

    @ViewBuilder
    private var meta: some View {
        let engine = model.engine
        if task.kind == .recurring {
            let done = engine.weekMinutes(task.id)
            let goal = task.weekly > 0 ? task.weekly : 60
            HStack(spacing: 6) {
                Capsule()
                    .fill(Theme.surface2)
                    .frame(width: 72, height: 6)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Theme.good).frame(width: 72 * min(1, CGFloat(done) / CGFloat(goal)), height: 6)
                    }
                Text("\(TimeText.duration(done)) of \(TimeText.duration(goal)) this week")
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
            }
        }
        if task.kind == .errand {
            Tag(text: task.place.isEmpty ? "Errand" : "Errand · \(task.place)")
        }
        if let deadline = task.deadline {
            let days = model.today.days(until: deadline, calendar: model.calendar)
            Tag(text: engine.deadlineLabel(deadline) + (task.stakes >= 7 ? " · high stakes" : ""),
                tone: days < 0 ? .bad : days <= 2 ? .warn : .plain)
        }
        if task.kind != .errand {
            Text((task.places.isEmpty ? [.anywhere] : task.places).map(\.shortLabel).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Theme.ink3)
        }
        if task.kind != .recurring {
            Text(task.spent > 0 ? "\(TimeText.duration(engine.remaining(task))) left" : "~\(TimeText.duration(task.estimate))")
                .font(.caption)
                .foregroundStyle(Theme.ink3)
        }
        if let until = task.snoozeUntil, until > model.now {
            Tag(text: "Snoozed till " + model.formats.when(until, now: model.now).replacingOccurrences(of: "at ", with: "", options: .anchored))
        }
        if task.isExample {
            Tag(text: "Example", tone: .example)
        }
        if let label = model.state.listLabel(for: task) {
            Tag(text: label, tone: .hot)
        } else if task.reminderID != nil {
            Tag(text: "Reminders")
        }
        if let change = model.state.priorityChange(for: task.id) {
            Tag(text: change.changedBy, tone: .warn)
        }
        if !task.comments.isEmpty {
            Tag(text: task.comments.count == 1 ? "1 reply" : "\(task.comments.count) replies", tone: .hot)
        }
    }
}

extension View {
    /// A list row with no background, separator or extra inset.
    func plainRow(top: CGFloat = 6) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 16, bottom: 6, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
