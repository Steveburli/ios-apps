import SwiftUI
import DoThisNowKit

/// "Plan tomorrow", the bedtime planning game: swipe cards (right for
/// Tomorrow, left for Not tomorrow, up for Must do), a few head-to-head
/// matchups for close calls, then a puzzle where each task is a piece sized
/// to its length and tomorrow's gaps are the holes.
struct PlanTomorrowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Step { case swipe, matchups, puzzle, done }

    @State private var step: Step = .swipe
    @State private var deck: [TaskItem] = []
    @State private var index = 0
    @State private var chosen: [String] = []
    @State private var must: Set<String> = []
    @State private var drag: CGSize = .zero
    @State private var matchups: [Matchup] = []
    @State private var matchIndex = 0
    @State private var winner: String?
    @State private var gaps: [TimeSpan] = []
    /// Piece id → gap index, in the order they were dropped.
    @State private var placed: [(id: String, gap: Int)] = []
    @State private var selected: String?
    @State private var started = false

    private static let deckLimit = 20

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progress
                Group {
                    switch step {
                    case .swipe: swipeStep
                    case .matchups: matchupStep
                    case .puzzle: puzzleStep
                    case .done: doneStep
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Plan tomorrow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear(perform: start)
        }
    }

    // MARK: Progress

    private var progress: some View {
        let steps: [Step] = [.swipe, .matchups, .puzzle]
        let names = ["Swipe", "Matchups", "Puzzle"]
        return HStack(spacing: 8) {
            ForEach(steps.indices, id: \.self) { i in
                let isOn = order(steps[i]) <= order(step)
                Text(names[i])
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isOn ? Theme.accentInk : Theme.ink3)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(isOn ? Theme.accent : Theme.surface2, in: Capsule())
            }
        }
        .padding(.vertical, 10)
    }

    private func order(_ step: Step) -> Int {
        switch step {
        case .swipe: return 0
        case .matchups: return 1
        case .puzzle: return 2
        case .done: return 3
        }
    }

    private func start() {
        guard !started else { return }
        started = true
        deck = Array(model.tomorrowCandidates.prefix(Self.deckLimit))
        gaps = model.tomorrowGaps()
        if deck.isEmpty { step = .done }
    }

    // MARK: Swipe

    private var swipeStep: some View {
        VStack(spacing: 18) {
            Text("\(max(0, deck.count - index)) left · \(chosen.count) for tomorrow")
                .font(.subheadline)
                .foregroundStyle(Theme.ink2)
            ZStack {
                if index + 1 < deck.count {
                    card(deck[index + 1])
                        .scaleEffect(0.94)
                        .offset(y: 14)
                        .opacity(0.6)
                }
                if index < deck.count {
                    card(deck[index])
                        .offset(drag)
                        .rotationEffect(.degrees(Double(drag.width / 18)))
                        .overlay(alignment: .top) { swipeHint }
                        .gesture(
                            DragGesture()
                                .onChanged { drag = $0.translation }
                                .onEnded { value in
                                    if value.translation.height < -110 && abs(value.translation.width) < 120 {
                                        sort(.must)
                                    } else if value.translation.width > 110 {
                                        sort(.tomorrow)
                                    } else if value.translation.width < -110 {
                                        sort(.notTomorrow)
                                    } else {
                                        withAnimation(.spring(duration: 0.3)) { drag = .zero }
                                    }
                                }
                        )
                }
            }
            .frame(height: 300)
            .padding(.horizontal, 24)

            HStack(spacing: 12) {
                Button { sort(.notTomorrow) } label: { Label("Not tomorrow", systemImage: "arrow.left") }
                    .buttonStyle(.dtn())
                Button { sort(.must) } label: { Label("Must do", systemImage: "arrow.up") }
                    .buttonStyle(.dtn())
                Button { sort(.tomorrow) } label: { Label("Tomorrow", systemImage: "arrow.right") }
                    .buttonStyle(.dtn(.primary))
            }
            .disabled(index >= deck.count)
            Button("Done sorting") { finishSwiping() }
                .buttonStyle(.dtn(.quiet, size: .small))
            Spacer()
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var swipeHint: some View {
        if drag.height < -60 && abs(drag.width) < 120 {
            hintLabel("MUST DO", Theme.bad)
        } else if drag.width > 50 {
            hintLabel("TOMORROW", Theme.good)
        } else if drag.width < -50 {
            hintLabel("NOT TOMORROW", Theme.ink3)
        }
    }

    private func hintLabel(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 20, weight: .heavy, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 3))
            .padding(.top, 18)
    }

    private func card(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Tier.name(task.tier).uppercased())
                .font(.caption.weight(.heavy))
                .tracking(0.8)
                .foregroundStyle(Theme.ink3)
            Text(task.title)
                .font(Theme.display(28))
                .foregroundStyle(Theme.ink)
                .lineLimit(4)
                .minimumScaleFactor(0.7)
            Spacer()
            HStack {
                Label(TimeText.duration(model.estimateMinutes(task)), systemImage: "clock")
                if let deadline = task.deadline {
                    Label(model.formats.weekdayName(deadline), systemImage: "flag")
                }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.ink2)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Tomorrow") { sort(.tomorrow) }
        .accessibilityAction(named: "Must do") { sort(.must) }
        .accessibilityAction(named: "Not tomorrow") { sort(.notTomorrow) }
    }

    private enum Pile { case tomorrow, notTomorrow, must }

    private func sort(_ pile: Pile) {
        guard index < deck.count else { return }
        let task = deck[index]
        let fling: CGSize
        switch pile {
        case .tomorrow:
            chosen.append(task.id)
            fling = CGSize(width: 600, height: 0)
        case .must:
            chosen.append(task.id)
            must.insert(task.id)
            model.markMustDo(task.id)
            fling = CGSize(width: 0, height: -800)
        case .notTomorrow:
            fling = CGSize(width: -600, height: 0)
        }
        withAnimation(.easeIn(duration: 0.2)) { drag = fling }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            drag = .zero
            index += 1
            if index >= deck.count { finishSwiping() }
        }
    }

    private func finishSwiping() {
        let picked = chosen.compactMap { model.state.task($0) }.filter { !must.contains($0.id) }
        matchups = PlanTomorrow.matchups(picked)
        matchIndex = 0
        withAnimation { step = matchups.isEmpty ? .puzzle : .matchups }
    }

    // MARK: Matchups

    private var matchupStep: some View {
        VStack(spacing: 20) {
            if matchIndex < matchups.count {
                let match = matchups[matchIndex]
                Text("Round \(matchIndex + 1) of \(matchups.count)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                Text("Which matters more tomorrow?")
                    .font(Theme.display(26))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                VStack(spacing: 14) {
                    fighter(match.a)
                    Text("VS")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.accent)
                    fighter(match.b)
                }
                .padding(.horizontal, 24)
                Button("Skip this one") { nextMatch() }
                    .buttonStyle(.dtn(.quiet, size: .small))
            }
            Spacer()
        }
        .padding(.top, 12)
    }

    private func fighter(_ task: TaskItem) -> some View {
        let won = winner == task.id
        let lost = winner != nil && !won
        return Button {
            guard winner == nil else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0.5)) { winner = task.id }
            model.winMatchup(task.id)
            if model.state.settings.sound { Sounds.chime() }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(650))
                nextMatch()
            }
        } label: {
            VStack(spacing: 6) {
                Text(task.title)
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(won ? "Wins! Up to \(Tier.name(PlanTomorrow.promote(task.tier)))" : TimeText.duration(model.estimateMinutes(task)))
                    .font(.footnote)
            }
            .foregroundStyle(won ? Theme.accentInk : Theme.ink)
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(won ? Theme.good : Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
            .scaleEffect(won ? 1.06 : lost ? 0.92 : 1)
            .opacity(lost ? 0.45 : 1)
        }
        .buttonStyle(.plain)
    }

    private func nextMatch() {
        winner = nil
        if matchIndex + 1 < matchups.count {
            withAnimation { matchIndex += 1 }
        } else {
            withAnimation { step = .puzzle }
        }
    }

    // MARK: Puzzle

    /// Chosen tasks in play order: Must do first, then by tier.
    private var pieces: [TaskItem] {
        chosen.compactMap { model.state.task($0) }
            .sorted { (must.contains($0.id) ? 0 : 1, $0.tier) < (must.contains($1.id) ? 0 : 1, $1.tier) }
    }

    private var loose: [TaskItem] {
        let used = Set(placed.map(\.id))
        return pieces.filter { !used.contains($0.id) }
    }

    private func used(_ gap: Int) -> Int {
        placed.filter { $0.gap == gap }.reduce(0) { total, item in
            total + (model.state.task(item.id).map { model.estimateMinutes($0) } ?? 0)
        }
    }

    private var puzzleStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(gaps.isEmpty ? "Tomorrow has no free gaps." : "Drag each piece into a gap, or tap a piece and then a gap. Pieces are sized to how long they take.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                FlowLayout {
                    ForEach(loose) { task in
                        piece(task)
                    }
                }
                if !loose.isEmpty && !gaps.isEmpty {
                    Button("Fill it for me") { autoFill() }
                        .buttonStyle(.dtn(size: .small))
                }
                ForEach(Array(gaps.enumerated()), id: \.offset) { item in
                    hole(item.offset, item.element)
                }
                Button(loose.isEmpty ? "Puzzle done" : "That’s enough") {
                    model.savePuzzle(placements)
                    withAnimation(.spring(duration: 0.5)) { step = .done }
                    if loose.isEmpty && model.state.settings.sound { Sounds.chime() }
                }
                .buttonStyle(.dtn(.primary, size: .big, wide: true))
                .padding(.top, 6)
            }
            .padding(16)
        }
    }

    private func piece(_ task: TaskItem) -> some View {
        let minutes = model.estimateMinutes(task)
        let isSelected = selected == task.id
        return Text("\(task.title) · \(TimeText.duration(minutes))")
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(Theme.blockInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: min(260, 70 + CGFloat(minutes)))
            .background(must.contains(task.id) ? Theme.bad : Theme.block, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isSelected ? Theme.ink : .clear, lineWidth: 2.5))
            .onTapGesture { selected = isSelected ? nil : task.id }
            .draggable(task.id)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Tap, then tap a gap to put it there")
    }

    private func hole(_ gapIndex: Int, _ gap: TimeSpan) -> some View {
        let free = Int(gap.length) - used(gapIndex)
        let inside = placed.filter { $0.gap == gapIndex }.compactMap { model.state.task($0.id) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(model.formats.time(model.tomorrow, gap.start))–\(model.formats.time(model.tomorrow, gap.end))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(free > 0 ? "\(TimeText.duration(free)) free" : "Full")
                    .font(.footnote)
                    .foregroundStyle(free > 0 ? Theme.ink3 : Theme.good)
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(inside) { task in
                        let width = geo.size.width * CGFloat(model.estimateMinutes(task)) / CGFloat(max(1, gap.length))
                        Text(task.title)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(Theme.blockInk)
                            .frame(width: max(8, width - 2), height: 30)
                            .background(Theme.block, in: RoundedRectangle(cornerRadius: 6))
                            .onTapGesture { placed.removeAll { $0.id == task.id } }
                            .accessibilityHint("Tap to take it back out")
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            )
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            if let selected { drop(selected, into: gapIndex) }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first else { return false }
            return drop(id, into: gapIndex)
        }
    }

    @discardableResult
    private func drop(_ id: String, into gapIndex: Int) -> Bool {
        guard let task = model.state.task(id), gaps.indices.contains(gapIndex) else { return false }
        let minutes = model.estimateMinutes(task)
        placed.removeAll { $0.id == id }
        guard PlanTomorrow.snap(minutes: minutes, into: gaps[gapIndex], used: used(gapIndex)) != nil else {
            model.show("“\(task.title)” doesn’t fit there")
            return false
        }
        withAnimation(.spring(duration: 0.3)) { placed.append((id: id, gap: gapIndex)) }
        selected = nil
        return true
    }

    private func autoFill() {
        let free = gaps.enumerated().map { index, gap in
            TimeSpan(start: gap.start + Double(used(index)), end: gap.end)
        }
        let result = PlanTomorrow.autoFit(loose.map { (id: $0.id, minutes: model.estimateMinutes($0)) }, gaps: free)
        withAnimation(.spring(duration: 0.35)) {
            for placement in result.placed {
                if let gap = free.firstIndex(where: { Int($0.start) <= placement.start && Double(placement.start) < $0.end }) {
                    placed.append((id: placement.taskID, gap: gap))
                }
            }
        }
    }

    /// Where each piece lands: back to back from each gap's start, in drop order.
    private var placements: [PuzzlePlacement] {
        var result: [PuzzlePlacement] = []
        for gapIndex in gaps.indices {
            var cursor = Int(gaps[gapIndex].start)
            for item in placed where item.gap == gapIndex {
                guard let task = model.state.task(item.id) else { continue }
                let minutes = model.estimateMinutes(task)
                result.append(PuzzlePlacement(taskID: task.id, start: cursor, minutes: minutes))
                cursor += minutes
            }
        }
        return result
    }

    // MARK: Done

    @State private var handled: Set<String> = []

    private var doneStep: some View {
        let leftOver = loose.filter { !handled.contains($0.id) }
        return ScrollView {
            VStack(spacing: 18) {
                if deck.isEmpty {
                    Text("Nothing to sort tonight.")
                        .font(Theme.display(26))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 40)
                } else if leftOver.isEmpty {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(Theme.good)
                        .symbolEffect(.bounce, value: step)
                        .padding(.top, 30)
                    Text("Puzzle complete")
                        .font(Theme.display(32))
                        .foregroundStyle(Theme.ink)
                    Text("Tomorrow is planned. Sleep well.")
                        .foregroundStyle(Theme.ink2)
                } else {
                    Text("Didn’t fit")
                        .font(Theme.display(28))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 12)
                    ForEach(leftOver) { task in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(task.title).font(.body.weight(.semibold))
                            HStack(spacing: 8) {
                                Button("Tomorrow, no time yet") {
                                    model.queueForTomorrow(task.id)
                                    handled.insert(task.id)
                                }
                                .buttonStyle(.dtn(.primary, size: .small))
                                Button("Inbox") { handled.insert(task.id) }
                                    .buttonStyle(.dtn(size: .small))
                                Button("Let it go") {
                                    model.letGoTask(task.id)
                                    handled.insert(task.id)
                                }
                                .buttonStyle(.dtn(.quiet, size: .small))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(padding: 14)
                    }
                }
                Button("Close") { dismiss() }
                    .buttonStyle(.dtn(.primary, size: .big, wide: true))
            }
            .padding(16)
        }
    }
}
