import SwiftUI
import DoThisNowKit

/// Quick capture: one text box, save, gone. No lists, no priority, no questions.
struct QuickCaptureSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("What do you need to do?", text: $text, axis: .vertical)
                    .font(.title3)
                    .lineLimit(1...4)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .padding(14)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line))
                Text("Saved as it is. You add the time and priority later from Needs details. Tip: say “Add to Do This Now” to Siri.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink3)
                Spacer()
            }
            .padding(16)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Quick add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        model.captureRaw(text)
    }
}

/// "Finish these": one raw task at a time, with the app's guesses filled in.
struct FinishRawSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var currentID: String?
    @State private var title = ""
    @State private var minutes = 30
    @State private var tier = 3
    @State private var why: (minutes: String, tier: String) = ("", "")
    @State private var skipped: Set<String> = []

    private static let lengths = [5, 10, 15, 20, 30, 45, 60, 90, 120]

    private var queue: [RawTask] {
        model.state.rawTasks.sorted { $0.created < $1.created }.filter { !skipped.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let raw = queue.first {
                    form(raw)
                        .onAppear { load(raw) }
                        .onChange(of: raw.id) { _, _ in load(raw) }
                } else {
                    ContentUnavailableView("All caught up", systemImage: "checkmark.circle",
                                           description: Text(model.state.rawTasks.isEmpty ? "Nothing needs details." : "You skipped the rest for now."))
                }
            }
            .navigationTitle("Needs details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func form(_ raw: RawTask) -> some View {
        Form {
            Section {
                Text("“\(raw.text)”")
                    .font(.body.italic())
                    .foregroundStyle(Theme.ink2)
                TextField("Task", text: $title)
                    .font(.body.weight(.semibold))
            } header: {
                Text("You said · \(queue.count) left")
            }
            Section {
                FlowLayout {
                    ForEach(Self.lengths, id: \.self) { value in
                        Chip(title: TimeText.duration(value), isOn: minutes == value) { minutes = value }
                    }
                }
                .padding(.vertical, 4)
                if !Self.lengths.contains(minutes) {
                    MinuteStepper(title: "Time", minutes: $minutes)
                }
            } header: {
                Text("How long?")
            } footer: {
                Text("My guess: \(TimeText.duration(minutes == 0 ? 30 : minutes)), \(why.minutes).")
            }
            Section {
                FlowLayout {
                    ForEach([1, 2, 3, 4], id: \.self) { value in
                        Chip(title: Tier.name(value), isOn: tier == value) { tier = value }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Priority")
            } footer: {
                Text("My guess: \(why.tier).")
            }
            Section {
                Button("Confirm") { model.confirmRaw(raw.id, title: title, minutes: minutes, tier: tier) }
                    .fontWeight(.bold)
                Button("Skip for now") { skipped.insert(raw.id) }
                Button("Let go", role: .destructive) { model.letGoRaw(raw.id) }
            }
        }
        .tint(Theme.accent)
    }

    private func load(_ raw: RawTask) {
        guard currentID != raw.id else { return }
        currentID = raw.id
        let guess = model.state.guess(for: raw.text)
        title = raw.text.prefix(1).uppercased() + raw.text.dropFirst()
        minutes = max(5, guess.minutes)
        tier = guess.tier
        why = (guess.minutesWhy, guess.tierWhy)
    }
}
