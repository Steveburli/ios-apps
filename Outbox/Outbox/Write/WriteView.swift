import SwiftUI
import SwiftData
import OutboxKit

/// Write a text: who it's to, the words, a type, optional AI help, then Send now, Schedule or Save.
/// Everything saves as you type; an empty draft is thrown away when the sheet closes.
struct WriteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let request: WriteRequest

    @State private var draft: Draft?
    @State private var text = ""
    @State private var recipients: [Person] = []
    @State private var type: MessageType = .checkIn
    @State private var loaded = false

    @State private var showPeople = false
    @State private var showSchedule = false
    @State private var confirmDelete = false

    // AI
    @State private var helper: DraftHelper?
    @State private var busy: AIAction?
    @State private var openers: [String] = []
    @State private var undoText: String?
    @State private var check: SendCheckResult?
    @State private var aiError: String?
    @FocusState private var editing: Bool

    enum AIAction: Equatable {
        case openers, rewrite(RewriteStyle), check
    }

    private var now: Date { Date() }

    var body: some View {
        NavigationStack {
            Form {
                toSection
                messageSection
                if let helper, model.settings.aiEnabled {
                    aiSection(helper)
                }
                statusSection
            }
            .navigationTitle(draft == nil ? "New text" : "Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) { actionBar }
            .sheet(isPresented: $showPeople) {
                RecipientPicker(selected: $recipients)
            }
            .sheet(isPresented: $showSchedule) {
                ScheduleSheet(current: draft?.scheduledAt) { date in
                    persist(force: true)
                    if let draft { model.schedule(draft, at: date) }
                    dismiss()
                }
            }
            .confirmationDialog("Delete this draft?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let draft { model.delete(draft) }
                    draft = nil
                    dismiss()
                }
            }
        }
        .onAppear(perform: load)
        .onDisappear(perform: close)
        .onChange(of: text) { _, _ in
            check = nil
            persist()
        }
        .onChange(of: recipients) { _, _ in persist() }
        .onChange(of: type) { _, _ in persist() }
    }

    // MARK: Sections

    private var toSection: some View {
        Section {
            if recipients.isEmpty {
                Button {
                    showPeople = true
                } label: {
                    Label("Choose who it's to", systemImage: "person.crop.circle.badge.plus")
                }
            } else {
                ForEach(recipients) { person in
                    HStack {
                        Initials(name: person.name, size: 30)
                        VStack(alignment: .leading) {
                            Text(person.name)
                            if person.phone.isEmpty {
                                Text("No number yet. Add one on their page.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.missed)
                            }
                        }
                        Spacer()
                        Button {
                            recipients.removeAll { $0.id == person.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(person.name)")
                    }
                }
                Button {
                    showPeople = true
                } label: {
                    Label("Add someone", systemImage: "plus")
                }
            }
        } header: {
            Text("To")
        }
    }

    private var messageSection: some View {
        Section {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Say what you'd say if they were here.")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .focused($editing)
                    .frame(minHeight: 140)
            }
            HStack {
                Menu {
                    Picker("Type", selection: $type) {
                        ForEach(MessageType.allCases) { kind in
                            Label(kind.label, systemImage: kind.symbol).tag(kind)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        type.pill
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if undoText != nil {
                    Button("Undo") {
                        if let undoText { text = undoText }
                        undoText = nil
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            if let hint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Message")
        }
    }

    private func aiSection(_ helper: DraftHelper) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    aiButton("Start me off", symbol: "sparkles", action: .openers, enabled: true)
                    ForEach(RewriteStyle.allCases, id: \.self) { style in
                        aiButton(style.label, symbol: nil, action: .rewrite(style), enabled: hasText)
                    }
                    aiButton("Is this OK to send?", symbol: "checkmark.bubble", action: .check, enabled: hasText)
                }
                .padding(.vertical, 2)
            }
            if !openers.isEmpty {
                ForEach(openers, id: \.self) { opener in
                    Button {
                        undoText = text
                        text = opener
                        openers = []
                    } label: {
                        HStack(alignment: .top) {
                            Text(opener)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.left")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
            if let check {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(check.ok ? "Looks good. Send it." : "Maybe one tweak")
                            .font(.subheadline.weight(.semibold))
                        if let suggestion = check.suggestion {
                            Text(suggestion)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: check.ok ? "checkmark.circle.fill" : "lightbulb")
                        .foregroundStyle(check.ok ? Theme.ready : Theme.missed)
                }
            }
            if let aiError {
                Text(aiError)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Help me write")
        } footer: {
            Text("Runs on this iPhone with Apple Intelligence, only when you tap. It never sends anything.")
        }
    }

    private func aiButton(_ title: String, symbol: String?, action: AIAction, enabled: Bool) -> some View {
        Button {
            run(action)
        } label: {
            HStack(spacing: 4) {
                if busy == action {
                    ProgressView().controlSize(.mini)
                } else if let symbol {
                    Image(systemName: symbol)
                }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
        }
        .buttonStyle(.bordered)
        .disabled(!enabled || busy != nil)
    }

    @ViewBuilder
    private var statusSection: some View {
        Section {
            Toggle(isOn: Binding(get: { draft?.readySince != nil },
                                 set: { ready in
                                     persist(force: true)
                                     if let draft { model.setReady(draft, ready) }
                                 })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ready to send")
                    if let since = draft?.readySince {
                        Text("Since \(Phrases.pastDay(since, now: now, calendar: .current))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(!hasText)
            if let draft, draft.status == .scheduled, let at = draft.scheduledAt {
                HStack {
                    Label(at > now ? Phrases.when(at, now: now, calendar: .current)
                                   : Phrases.wasDue(at, now: now, calendar: .current),
                          systemImage: "clock")
                        .foregroundStyle(at > now ? Theme.accent : Theme.missed)
                    Spacer()
                    Button("Change") { showSchedule = true }
                        .buttonStyle(.borderless)
                    Button("Unschedule") { model.unschedule(draft) }
                        .buttonStyle(.borderless)
                }
                .font(.subheadline)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close") { dismiss() }
        }
        if draft != nil {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete draft", systemImage: "trash")
                }
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { editing = false }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button {
                saveAndClose()
            } label: {
                Text("Save draft")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                showSchedule = true
            } label: {
                Label("Schedule", systemImage: "clock")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!hasText)

            Button {
                sendNow()
            } label: {
                Label("Send now", systemImage: "paperplane.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canSend)
        }
        .font(.subheadline.weight(.semibold))
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: State

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canSend: Bool {
        hasText && !recipients.isEmpty && recipients.allSatisfy { !$0.phone.isEmpty }
    }

    /// The rule-based hint for a text to one person.
    private var hint: String? {
        guard recipients.count == 1, let person = recipients.first else { return nil }
        let ranking = model.ranking(for: person)
        guard ranking.score > 0 else { return nil }
        if type == ranking.suggestedType { return ranking.hint }
        return ranking.reasonText
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        helper = Screenshots.isActive ? (SampleDraftHelper() as DraftHelper) : DraftHelpers.current()
        if let id = request.draftID, let existing = model.draft(id) {
            draft = existing
            text = existing.body
            recipients = existing.recipients
            type = existing.type
        } else {
            recipients = request.personIDs.compactMap { model.person($0) }
            if let suggested = request.type {
                type = suggested
            } else if let person = recipients.first {
                type = model.ranking(for: person).suggestedType
            }
        }
        if Screenshots.isActive {
            if let sample = Screenshots.writeSample(for: request) {
                text = sample.text
                openers = sample.openers
            }
            if request.showSchedule { showSchedule = true }
        } else if draft == nil {
            editing = true
        }
    }

    /// Saves what's on screen, creating the draft once there's something to keep.
    private func persist(force: Bool = false) {
        guard loaded else { return }
        if draft == nil {
            // A new draft is kept once it has words (or Steve schedules, sends or marks it ready).
            guard force || hasText else { return }
            draft = model.insertDraft(people: recipients, body: text, type: type)
        }
        guard let draft else { return }
        draft.body = text
        draft.people = recipients
        draft.type = type
        draft.updatedAt = Date()
        if draft.status == .scheduled { Notifier.sync(draft) }
    }

    private func close() {
        guard let draft else { return }
        if draft.isEmpty {
            model.delete(draft)
        } else {
            model.save()
        }
    }

    private func saveAndClose() {
        persist()
        model.save()
        dismiss()
    }

    private func sendNow() {
        persist(force: true)
        guard let draft else { return }
        model.save()
        model.send(draft) { outcome in
            if outcome == .sent { dismiss() }
        }
    }

    private func run(_ action: AIAction) {
        guard let helper else { return }
        let context = model.aiContext(type: type, recipients: recipients, body: text)
        busy = action
        aiError = nil
        Task {
            defer { busy = nil }
            do {
                switch action {
                case .openers:
                    check = nil
                    openers = try await helper.openers(for: context)
                case .rewrite(let style):
                    let rewritten = try await helper.rewrite(context, style: style)
                    guard !rewritten.isEmpty else { return }
                    undoText = text
                    text = rewritten
                case .check:
                    check = try await helper.check(context)
                }
            } catch {
                aiError = "Writing help couldn't answer that one. Your words are unchanged."
            }
        }
    }
}
