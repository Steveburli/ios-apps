import SwiftUI
import PauseAndAskKit

/// A note being written: a new one at a spot, or an old one being changed.
struct NoteDraft: Identifiable {
    let id = UUID()
    var episode: Episode
    var time: Double
    var existing: Moment?
    var text = ""
}

struct NoteSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let draft: NoteDraft

    @State private var text: String
    @FocusState private var typing: Bool

    init(draft: NoteDraft) {
        self.draft = draft
        _text = State(initialValue: draft.existing?.text ?? draft.text)
    }

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            TextField("What do you want to remember?", text: $text, axis: .vertical)
                .lineLimit(4...12)
                .focused($typing)
                .padding(14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                .padding(18)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Theme.paper)
                .navigationTitle("Note at \(Times.string(draft.time))")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).disabled(clean.isEmpty)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(!clean.isEmpty && clean != draft.existing?.text)
        .onAppear { typing = true }
    }

    private func save() {
        if let existing = draft.existing {
            model.updateMoment(existing.id) { $0.text = clean }
        } else {
            model.addMoment(.note, in: draft.episode, at: draft.time, text: clean)
        }
        dismiss()
    }
}
