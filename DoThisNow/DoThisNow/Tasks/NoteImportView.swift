import SwiftUI
import UIKit
import DoThisNowKit

/// "Import from a note": paste (or share) a note, check the preview, save.
/// Each line or bullet becomes its own task. Pasting the same note again
/// updates it: new lines are added and lines that are gone can be finished.
struct NoteImportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let sourceID: String?
    @State private var text: String
    @State private var label: String = ""
    @State private var skipped: Set<Int> = []
    @State private var edits: [Int: String] = [:]
    @State private var finish: Set<String> = []
    @State private var loaded = false
    @State private var pickedSource: String?

    init(sourceID: String?, initialText: String) {
        self.sourceID = sourceID
        _text = State(initialValue: initialText)
        _pickedSource = State(initialValue: sourceID)
    }

    private var lines: [NoteLine] {
        NoteParser.lines(text)
    }

    private var plan: NoteImportPlan {
        model.state.planNoteImport(lines, into: pickedSource)
    }

    var body: some View {
        let plan = self.plan
        NavigationStack {
            Form {
                Section {
                    TextField("Paste the note here", text: $text, axis: .vertical)
                        .lineLimit(4...12)
                    Button("Paste from the clipboard", systemImage: "doc.on.clipboard") {
                        if let copied = UIPasteboard.general.string { text = copied }
                    }
                } header: {
                    Text("The note")
                } footer: {
                    Text("Copy the note in Apple Notes (select all, then Copy) and paste it here. Each line or bullet becomes its own task.")
                }

                if !model.state.noteSources.isEmpty {
                    Section {
                        Picker("Is this a note you pasted before?", selection: $pickedSource) {
                            Text("No, a new note").tag(String?.none)
                            ForEach(model.state.noteSources) { source in
                                Text(source.label.isEmpty ? "Untitled note" : source.label).tag(Optional(source.id))
                            }
                        }
                    } footer: {
                        Text("Pick the same note to update it instead of adding duplicates.")
                    }
                }

                Section {
                    TextField("Label, like From my wife", text: $label)
                        .textInputAutocapitalization(.words)
                } footer: {
                    Text("Shown on these tasks, the same way as a labeled Reminders list.")
                }

                if !plan.new.isEmpty {
                    Section("New (\(plan.new.count - plan.new.filter { skipped.contains($0.id) }.count))") {
                        ForEach(plan.new) { line in
                            lineRow(line)
                        }
                    }
                }
                if !plan.kept.isEmpty {
                    Section {
                        ForEach(plan.kept) { line in
                            Text(line.text)
                                .foregroundStyle(Theme.ink2)
                        }
                    } header: {
                        Text("Already here (\(plan.kept.count))")
                    } footer: {
                        Text("These keep their task. A changed wording updates the title.")
                    }
                }
                if !plan.gone.isEmpty {
                    Section {
                        ForEach(plan.gone) { task in
                            Toggle(isOn: Binding(
                                get: { finish.contains(task.id) },
                                set: { on in if on { finish.insert(task.id) } else { finish.remove(task.id) } }
                            )) {
                                Text(task.title)
                            }
                        }
                    } header: {
                        Text("Gone from the note (\(plan.gone.count))")
                    } footer: {
                        Text("Switch on the ones to mark finished. The rest stay as tasks.")
                    }
                }
                if lines.isEmpty && !text.isEmpty {
                    Section { Text("No lines found in that text.").foregroundStyle(Theme.ink3) }
                }
                if let id = pickedSource, sourceID != nil {
                    Section {
                        Button("Stop tracking this note", role: .destructive) {
                            model.forgetNote(id)
                            dismiss()
                        }
                    }
                }
            }
            .tint(Theme.accent)
            .navigationTitle("Import from a note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        model.pendingNoteText = nil
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") { save(plan) }
                        .fontWeight(.bold)
                        .disabled(chosen(plan).isEmpty && finish.isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                label = model.state.noteSource(pickedSource)?.label ?? ""
                skipped = Set(lines.filter(\.looksLikeHeading).map(\.id))
            }
            .onChange(of: pickedSource) { _, id in
                label = model.state.noteSource(id)?.label ?? label
                finish = []
            }
            .onChange(of: text) { _, _ in
                skipped = Set(lines.filter(\.looksLikeHeading).map(\.id))
                edits = [:]
            }
        }
    }

    private func lineRow(_ line: NoteLine) -> some View {
        HStack(spacing: 10) {
            Button {
                if skipped.contains(line.id) { skipped.remove(line.id) } else { skipped.insert(line.id) }
            } label: {
                Image(systemName: skipped.contains(line.id) ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(skipped.contains(line.id) ? Theme.ink3 : Theme.accent)
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(skipped.contains(line.id) ? "Skipped" : "Will import")
            TextField("Task", text: Binding(
                get: { edits[line.id] ?? line.text },
                set: { edits[line.id] = $0 }
            ))
            .padding(.leading, CGFloat(min(line.depth, 3)) * 14)
            .foregroundStyle(skipped.contains(line.id) ? Theme.ink3 : Theme.ink)
        }
    }

    /// The lines to import: kept ones, plus new ones you didn't skip, with your fixes.
    private func chosen(_ plan: NoteImportPlan) -> [NoteLine] {
        let new = plan.new.filter { !skipped.contains($0.id) }.map { line -> NoteLine in
            guard let edit = edits[line.id]?.trimmingCharacters(in: .whitespacesAndNewlines), !edit.isEmpty else { return line }
            return NoteLine(id: line.id, text: edit, depth: line.depth, looksLikeHeading: false)
        }
        return plan.kept + new
    }

    private func save(_ plan: NoteImportPlan) {
        model.importNote(chosen(plan), into: pickedSource, label: label, finish: Array(finish))
    }
}
