import SwiftUI
import DoThisNowKit

/// "Use this gap": what fits between two meetings. Rest comes first (a
/// break, a walk, your break ideas), then every task that can be done in the
/// time, best first. Pick one, then start it now or put it on the Day.
struct GapSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let gap: MeetingGap
    @State private var picked: String?

    var body: some View {
        let left = model.minutesLeft(in: gap)
        let options = model.options(for: gap)
        let started = gap.day < model.today
            || (gap.day == model.today && model.calendar.minuteOfDay(Date()) >= Double(gap.start))
        NavigationStack {
            Group {
                if left <= 0 {
                    ContentUnavailableView("This gap is over", systemImage: "clock",
                                           description: Text("\(gap.next) has started."))
                } else {
                    List {
                        Section {
                            summary(left: left)
                        }
                        Section {
                            ForEach(options.rests) { rest in
                                row(id: rest.id, symbol: rest.symbol, title: rest.title,
                                    detail: nil, minutes: rest.minutes, tint: Theme.good)
                            }
                        } header: {
                            Text("Rest")
                        }
                        Section {
                            if options.tasks.isEmpty {
                                Text("No task fits in \(TimeText.duration(left)). Tasks fit when their estimate (or your Track times for them) is \(TimeText.duration(left)) or less.")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.ink3)
                            }
                            ForEach(options.tasks) { pick in
                                row(id: pick.id, symbol: pick.finish ? "checkmark.circle" : "repeat",
                                    title: pick.title, detail: pick.reasons.first, minutes: pick.minutes, tint: Theme.accent)
                            }
                        } header: {
                            Text(options.tasks.isEmpty ? "Tasks" : "Tasks that fit, best first")
                        }
                    }
                    .safeAreaInset(edge: .bottom) {
                        actions(options: options, started: started)
                    }
                }
            }
            .navigationTitle("Use this gap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func summary(left: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(TimeText.duration(left)) free")
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
            Text("Until \(gap.next) at \(model.formats.time(gap.day, Double(gap.end)))")
                .font(.subheadline)
                .foregroundStyle(Theme.ink2)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(id: String, symbol: String, title: String, detail: String?, minutes: Int, tint: Color) -> some View {
        Button {
            picked = picked == id ? nil : id
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    if let detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(Theme.ink3)
                    }
                }
                Spacer()
                Text(TimeText.duration(minutes))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink3)
                Image(systemName: picked == id ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(picked == id ? Theme.accent : Theme.line)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked == id ? .isSelected : [])
    }

    private func actions(options: GapOptions, started: Bool) -> some View {
        let rest = options.rests.first { $0.id == picked }
        let task = options.tasks.first { $0.id == picked }
        let ready = rest != nil || task != nil
        return HStack(spacing: 10) {
            if started {
                Button("Start now") {
                    if let rest { model.startRest(rest) } else if let task { model.startGapTask(task) }
                }
                .buttonStyle(.dtn(.primary))
                .disabled(!ready)
            }
            Button("Put on my Day") {
                if let rest { model.putRestOnDay(rest, gap: gap) } else if let task { model.putTaskOnDay(task, gap: gap) }
            }
            .buttonStyle(.dtn(started ? .normal : .primary))
            .disabled(!ready)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// On Now while you're between meetings: how long you have, and a way into "use this gap".
struct GapCard: View {
    @Environment(AppModel.self) private var model
    let gap: MeetingGap

    var body: some View {
        let left = model.minutesLeft(in: gap)
        VStack(alignment: .leading, spacing: 8) {
            Text("BETWEEN MEETINGS")
                .font(.caption.weight(.heavy))
                .tracking(1)
                .foregroundStyle(Theme.accent)
            Text("\(TimeText.duration(left)) until \(gap.next) at \(model.formats.time(gap.day, Double(gap.end)))")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Button("Use this gap") { model.openGap(gap) }
                .buttonStyle(.dtn(.primary, size: .small))
        }
        .card()
    }
}
