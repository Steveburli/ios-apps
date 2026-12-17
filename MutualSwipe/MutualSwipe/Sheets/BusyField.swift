import SwiftUI
import MutualKit

/// The answer to a "When you're busy" question: a list of busy times, each a
/// day, a time range, how busy, and a note. Saved as a small JSON list in the
/// answer (`Forms.busyText`), so everyone in the group sees the same times.
struct BusyField: View {
    let prompt: String
    @Binding var value: String
    let forMe: Bool

    /// The busy time being added or changed, if any.
    @State private var draft: BusyTime?
    /// Whether the draft is a new one (Add) or an existing one (Save).
    @State private var draftIsNew = false

    private var times: [BusyTime] { Forms.busyTimes(in: value) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let times = self.times
            if times.isEmpty && draft == nil {
                Text(oldText.isEmpty
                     ? (forMe ? "Add each day and time you’re busy, and how busy you are." : "Add each day and time they’re busy.")
                     : "Written before: \(oldText)")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(times) { time in
                if draft?.id == time.id {
                    editor
                } else {
                    row(time)
                }
            }
            if let draft, draftIsNew, !times.contains(where: { $0.id == draft.id }) {
                editor
            }
            if draft == nil {
                Button {
                    startNew(after: times.last)
                } label: {
                    Label(times.isEmpty ? "Add a busy time" : "Add another", systemImage: "plus")
                }
                .buttonStyle(.mutual(.quiet))
            }
        }
    }

    /// Text typed before this question became a busy-times question.
    private var oldText: String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return Forms.busyTimes(in: trimmed).isEmpty ? trimmed : ""
    }

    private func row(_ time: BusyTime) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock")
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
            Text(Forms.busyLine(time))
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                draft = time
                draftIsNew = false
            } label: {
                Image(systemName: "pencil").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Change \(Forms.busyLine(time))")
            Button(role: .destructive) {
                save(times.filter { $0.id != time.id })
            } label: {
                Image(systemName: "trash").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Remove \(Forms.busyLine(time))")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var editor: some View {
        if let draft {
            VStack(alignment: .leading, spacing: 10) {
                DatePicker("Day", selection: dayBinding(draft), displayedComponents: .date)
                DatePicker("From", selection: timeBinding(draft, start: true), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: timeBinding(draft, start: false), displayedComponents: .hourAndMinute)
                Text("How busy?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                FlowLayout {
                    ForEach(BusyLevel.allCases) { level in
                        let picked = draft.level == level
                        Button {
                            self.draft?.level = level
                        } label: {
                            Text(level.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(picked ? Theme.accentInk : Theme.ink)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(picked ? Theme.accent : Theme.sunk, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }
                TextField("Note, like “working from home, meetings on and off”",
                          text: Binding(get: { self.draft?.note ?? "" }, set: { self.draft?.note = $0 }), axis: .vertical)
                    .lineLimit(1...3)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
                    .accessibilityLabel("Note")
                HStack {
                    Button(draftIsNew ? "Add" : "Save") { commit() }
                        .buttonStyle(.mutual())
                    Button("Cancel") { self.draft = nil }
                        .buttonStyle(.mutual(.quiet))
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(12)
            .background(Theme.sunk.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: Changes

    /// A new busy time: the day after the last one (else today), 9 to 5, can't leave.
    private func startNew(after last: BusyTime?) {
        var day = Forms.dayString(Date())
        if let last, let lastDay = Forms.day(from: last.day),
           let next = Calendar.current.date(byAdding: .day, value: 1, to: lastDay) {
            day = Forms.dayString(next)
        }
        draft = BusyTime(day: day, start: 9 * 60, end: 17 * 60, level: .home)
        draftIsNew = true
    }

    private func commit() {
        guard let draft else { return }
        let cleaned = draft.cleaned()
        var list = times.filter { $0.id != cleaned.id }
        list.append(cleaned)
        save(list)
        self.draft = nil
    }

    private func save(_ list: [BusyTime]) {
        value = Forms.busyText(list)
    }

    // MARK: Bindings between saved numbers and the date pickers

    private func dayBinding(_ time: BusyTime) -> Binding<Date> {
        Binding(get: { Forms.day(from: self.draft?.day ?? time.day) ?? Date() },
                set: { self.draft?.day = Forms.dayString($0) })
    }

    private func timeBinding(_ time: BusyTime, start: Bool) -> Binding<Date> {
        Binding(get: {
            let minutes = start ? (self.draft?.start ?? time.start) : (self.draft?.end ?? time.end)
            let midnight = Calendar.current.startOfDay(for: Date())
            return midnight.addingTimeInterval(Double(min(minutes, 24 * 60 - 1)) * 60)
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            if start {
                self.draft?.start = minutes
                if let end = self.draft?.end, end <= minutes { self.draft?.end = min(minutes + 60, 24 * 60) }
            } else {
                self.draft?.end = minutes
            }
        })
    }
}
