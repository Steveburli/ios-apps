import SwiftUI
import DoThisNowKit

// The Someday list's screens: quick-add on Now, the category boxes on
// "Tell me what to do", the section on Tasks, the idea form, the
// categories sheet and the monthly check-in.

/// "+ Someday": drop an idea in with just a title.
struct SomedayQuickAddButton: View {
    @Environment(AppModel.self) private var model
    var compact = false

    var body: some View {
        Button {
            model.sheet = .newSomeday(nil)
        } label: {
            Label(compact ? "Someday" : "Add a Someday idea", systemImage: "plus")
        }
        .buttonStyle(.dtn(size: compact ? .small : .regular))
        .accessibilityLabel("Add a Someday idea")
        .accessibilityHint("Only a title is needed")
    }
}

/// The category boxes on "Tell me what to do". None checked keeps Someday out.
struct SomedayIncludeQuestion: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let list = model.visible.someday
        let groups = list.grouped().filter { !$0.items.isEmpty }
        VStack(alignment: .leading, spacing: 8) {
            Question(title: "Include Someday ideas from") {
                ForEach(groups, id: \.id) { group in
                    let on = list.include.contains(group.id)
                    Chip(title: (on ? "☑︎ " : "☐ ") + group.name, subtitle: subtitle(list, group.id), isOn: on) {
                        model.toggleSomedayInclude(group.id)
                    }
                    .accessibilityLabel(group.name)
                    .accessibilityValue(on ? "Checked" : "Not checked")
                }
            }
            Text(list.include.isEmpty
                 ? "None checked: only your tasks are suggested."
                 : "Tasks with a deadline still come first.")
                .font(.footnote)
                .foregroundStyle(Theme.ink3)
        }
    }

    private func subtitle(_ list: SomedayList, _ id: String) -> String? {
        guard let left = list.minutesLeft(id, on: model.today) else { return nil }
        return left == 0 ? "Used up today" : "\(TimeText.duration(left)) left today"
    }
}

// MARK: Tasks tab

/// The Someday section at the bottom of Tasks, grouped by category.
struct SomedaySection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let list = model.visible.someday
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Someday")
                        .font(Theme.display(30))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Categories") { model.sheet = .somedayCategories }
                        .buttonStyle(.dtn(.quiet, size: .small))
                    Button("+ Idea") { model.sheet = .newSomeday(nil) }
                        .buttonStyle(.dtn(.primary, size: .small))
                }
                Text("Things you’d like to do one day. Check a category on “Tell me what to do” and I’ll suggest these when your real tasks with deadlines are covered.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink2)
            }
            .plainRow(top: 24)
            .id("someday")

            if model.somedayCheckInDue {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Monthly check-in: would you still be happy to do these?")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Button("Go through my Someday list") { model.sheet = .somedayCheckIn }
                        .buttonStyle(.dtn(.primary, size: .small))
                }
                .banner()
                .plainRow()
            }

            ForEach(list.grouped(), id: \.id) { group in
                SomedayGroupHeader(id: group.id, name: group.name, count: group.items.count)
                    .plainRow(top: 12)
                if group.items.isEmpty {
                    Text("Nothing here yet")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink3)
                        .plainRow(top: 0)
                }
                ForEach(group.items) { item in
                    SomedayRow(item: item)
                        .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }

            let done = model.visible.someday.items.filter(\.done)
            if !done.isEmpty {
                DisclosureGroup("Someday ideas you did (\(done.count))") {
                    ForEach(done.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }.prefix(30)) { item in
                        HStack {
                            Text(item.title).lineLimit(1).foregroundStyle(Theme.ink2)
                            Spacer()
                            Button("Restore") { model.restoreSomeday(item.id) }
                                .buttonStyle(.dtn(size: .small))
                        }
                        .font(.subheadline)
                    }
                }
                .font(.body.weight(.bold))
                .foregroundStyle(Theme.ink2)
                .tint(Theme.ink2)
                .plainRow(top: 12)
            }
        }
    }
}

private struct SomedayGroupHeader: View {
    @Environment(AppModel.self) private var model
    let id: String
    let name: String
    let count: Int

    var body: some View {
        let list = model.visible.someday
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name.uppercased())
                .font(.footnote.weight(.heavy))
                .tracking(0.8)
                .foregroundStyle(Theme.ink2)
            Text("\(count)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.ink3)
            if let limit = list.category(id)?.dailyLimit, limit > 0 {
                Text("Up to \(TimeText.duration(limit)) a day")
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
            }
            Spacer()
            Button {
                model.sheet = .newSomeday(id == SomedayList.unsortedID ? nil : id)
            } label: {
                Image(systemName: "plus.circle")
                    .font(.body)
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add an idea to \(name)")
        }
    }
}

private struct SomedayRow: View {
    @Environment(AppModel.self) private var model
    let item: SomedayItem

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                FlowLayout(spacing: 6) {
                    if !item.withWho.isEmpty { Tag(text: "With \(item.withWho)") }
                    if item.minutes > 0 { Tag(text: TimeText.duration(item.minutes)) }
                }
            }
            Spacer(minLength: 6)
            Button("Put on my day") { model.putSomedayOnDay(item.id) }
                .buttonStyle(.dtn(size: .small))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
        .contentShape(Rectangle())
        .onTapGesture { model.sheet = .editSomeday(item.id) }
        .swipeActions(edge: .leading) {
            Button("Did it") { model.finishSomeday(item.id) }
                .tint(Theme.good)
        }
        .swipeActions(edge: .trailing) {
            Button("Let go", role: .destructive) { model.letGoSomeday(item.id) }
        }
        .contextMenu {
            Button("Put on my day", systemImage: "calendar.badge.plus") { model.putSomedayOnDay(item.id) }
            Button("Edit", systemImage: "pencil") { model.sheet = .editSomeday(item.id) }
            Button("Did it", systemImage: "checkmark") { model.finishSomeday(item.id) }
            Button("Let go", systemImage: "trash", role: .destructive) { model.letGoSomeday(item.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.sheet = .editSomeday(item.id) }
        .accessibilityAction(named: "Did it") { model.finishSomeday(item.id) }
        .accessibilityAction(named: "Let go") { model.letGoSomeday(item.id) }
    }
}

// MARK: The idea form

struct SomedayFormView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let isNew: Bool
    @State private var draft: SomedayItem
    @State private var confirmingLetGo = false
    @FocusState private var titleFocused: Bool

    init(item: SomedayItem?, categoryID: String?) {
        isNew = item == nil
        _draft = State(initialValue: item ?? SomedayItem(title: "", categoryID: categoryID))
    }

    private static let lengths = [0, 30, 60, 120, 180, 240]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. See the new Dune movie", text: $draft.title)
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit(save)
                } header: {
                    Text("What would you like to do someday?")
                } footer: {
                    Text("That’s all you need. The rest is optional.")
                }

                Section("Category") {
                    FlowLayout {
                        ForEach(model.state.someday.categories) { cat in
                            Chip(title: cat.name, isOn: draft.categoryID == cat.id) {
                                draft.categoryID = draft.categoryID == cat.id ? nil : cat.id
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("With who?") {
                    TextField("Optional, like Julia or the kids", text: $draft.withWho)
                        .textInputAutocapitalization(.words)
                }

                Section("About how long?") {
                    FlowLayout {
                        ForEach(Self.lengths, id: \.self) { minutes in
                            Chip(title: minutes == 0 ? "Not sure" : TimeText.duration(minutes), isOn: draft.minutes == minutes) {
                                draft.minutes = minutes
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !isNew {
                    Section("Notes") {
                        TextField("Optional", text: $draft.notes, axis: .vertical)
                            .lineLimit(2...6)
                    }
                    Section {
                        Button("Put on my day") { model.putSomedayOnDay(draft.id) }
                        Button("I did it") { model.finishSomeday(draft.id) }
                        Button("Let go", role: .destructive) { confirmingLetGo = true }
                    }
                }
            }
            .tint(Theme.accent)
            .navigationTitle(isNew ? "Someday idea" : "Edit idea")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Add" : "Save", action: save)
                        .fontWeight(.bold)
                        .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Let this idea go?", isPresented: $confirmingLetGo, titleVisibility: .visible) {
                Button("Let go", role: .destructive) { model.letGoSomeday(draft.id) }
            }
            .onAppear {
                if isNew { titleFocused = true }
            }
        }
    }

    private func save() {
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            titleFocused = true
            return
        }
        model.saveSomeday(draft)
    }
}

// MARK: Categories

struct SomedayCategoriesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [SomedayCategory] = []
    @State private var newName = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Your life areas. Give one a daily limit and it stops being suggested once you’ve spent that much time on it today.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                }
                ForEach($draft) { $cat in
                    Section {
                        TextField("Name", text: $cat.name)
                        Stepper(value: $cat.dailyLimit, in: 0...600, step: 15) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Daily limit")
                                Text(cat.dailyLimit == 0 ? "No limit" : "Up to \(TimeText.duration(cat.dailyLimit)) a day")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        Button("Remove \(cat.name.isEmpty ? "this category" : cat.name)", role: .destructive) {
                            let id = cat.id
                            draft.removeAll { $0.id == id }
                        }
                    } footer: {
                        let count = model.state.someday.openItems.filter { $0.categoryID == cat.id }.count
                        if count > 0 {
                            Text("\(count) idea\(count == 1 ? "" : "s"). Removing the category keeps them, as Not sorted yet.")
                        }
                    }
                }
                Section("Add a category") {
                    HStack {
                        TextField("e.g. Family, Learning, Outdoors", text: $newName)
                            .onSubmit(add)
                        Button("Add", action: add)
                            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .tint(Theme.accent)
            .navigationTitle("Someday categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { model.saveSomedayCategories(draft) }
                        .fontWeight(.bold)
                }
            }
            .onAppear {
                guard !loaded else { return }
                draft = model.state.someday.categories
                loaded = true
            }
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        draft.append(SomedayCategory(name: name))
        newName = ""
    }
}

// MARK: Monthly check-in

struct SomedayCheckInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kept: Set<String> = []

    var body: some View {
        let groups = model.state.someday.grouped().filter { !$0.items.isEmpty }
        NavigationStack {
            List {
                Section {
                    Text("Would you still be happy to do each of these? Keep it, put it on your day, or let it go.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                }
                ForEach(groups, id: \.id) { group in
                    Section(group.name) {
                        ForEach(group.items) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(item.title).font(.body.weight(.semibold))
                                    if kept.contains(item.id) {
                                        Spacer()
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Theme.good)
                                            .accessibilityLabel("Kept")
                                    }
                                }
                                if !item.withWho.isEmpty {
                                    Text("With \(item.withWho)")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.ink3)
                                }
                                HStack(spacing: 8) {
                                    Button("Keep") { kept.insert(item.id) }
                                        .buttonStyle(.dtn(kept.contains(item.id) ? .primary : .normal, size: .small))
                                    Button("Put on my day") { model.putSomedayOnDay(item.id) }
                                        .buttonStyle(.dtn(size: .small))
                                    Button("Let go") { model.letGoSomeday(item.id) }
                                        .buttonStyle(.dtn(.quiet, size: .small))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Monthly check-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Later") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { model.finishSomedayCheckIn() }
                        .fontWeight(.bold)
                }
            }
        }
    }
}
