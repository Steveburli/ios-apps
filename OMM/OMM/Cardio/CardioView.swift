import SwiftUI
import UIKit
import OMMKit

/// A cardio session, opened from the Cardio tab. Pick what you're doing (its
/// "Try a little more" goal shows), then either one steady countdown or an
/// interval timer like the Norwegian 4x4 with spoken prompts, or a swim planned
/// ahead that needs no buttons once it starts. Afterwards a
/// short card logs what you did. Cardio is its own thing: it never runs
/// inside a lifting workout (Steve, 2026-12-17).
struct CardioView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case steady = "Steady"
        case intervals = "Intervals"
        case swim = "Swim"
        var id: Self { self }
    }

    @Environment(AppModel.self) private var model
    @Environment(CardioStore.self) private var store
    let run: CardioRun

    @State private var mode: Mode = .steady
    @State private var activity: CardioActivity?
    @State private var planID: UUID = IntervalPlan.norwegian4x4.id
    /// Minutes done, once the timer has stopped (finished or ended early).
    @State private var doneMinutes: Int?
    @State private var newPlan: IntervalPlan?
    @State private var swimID: UUID = SwimPlan.steady30.id
    @State private var editingSwim: SwimPlan?
    /// Seconds to get in the water after pressing start.
    @State private var lead = SwimPlan.leadChoices[0]

    private var runner: IntervalRunner { run.intervals }

    private var plan: IntervalPlan {
        store.allPlans.first { $0.id == planID } ?? .norwegian4x4
    }

    private var swim: SwimPlan {
        store.allSwims.first { $0.id == swimID } ?? .steady30
    }

    private var isStarted: Bool {
        run.cardio.state != .idle || runner.startedAt != nil || doneMinutes != nil
    }

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if !isStarted {
                    Picker("Timer", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(4)
                    .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    switch mode {
                    case .steady: minutesCard
                    case .intervals: intervalList
                    case .swim: swimList
                    }
                }
                if mode == .swim {
                    SwimCallsCard(plan: runner.swim ?? swim)
                } else {
                    activityCard
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bar
        }
        .sensoryFeedback(.success, trigger: run.cardio.endedCount)
        .sensoryFeedback(.impact(weight: .heavy), trigger: runner.changeCount)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if activity == nil, let kind = run.suggested {
                activity = CardioTabView.activity(for: kind)
                if kind == .hiit { mode = .intervals }
                if kind == .swim { mode = .swim }
            }
            if Screenshots.screen == "swimming", runner.startedAt == nil {
                mode = .swim
                runner.start(.steady30, lead: 0, at: Date().addingTimeInterval(-500))
            }
            if Screenshots.screen == "intervals", runner.startedAt == nil {
                mode = .intervals
                activity = CardioActivity.named("Treadmill Walk or Jog")
                runner.start(.norwegian4x4, at: Date().addingTimeInterval(-150))
            }
        }
        .onChange(of: mode) { _, mode in
            if mode == .swim {
                activity = CardioActivity.named("Swimming")
            } else if activity == CardioActivity.named("Swimming"), run.suggested != .swim {
                activity = nil
            }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: runner.isDone) { _, done in
            if done && doneMinutes == nil { stopTimers() }
        }
        .onChange(of: run.cardio.state) { _, state in
            if state == .done && doneMinutes == nil { doneMinutes = run.minutes }
        }
        .sheet(item: $store.logRequest) { request in
            CardioLogSheet(request: request)
                .environment(store)
        }
        .sheet(item: $newPlan) { plan in
            IntervalEditor(plan: plan, isNew: !store.customPlans.contains { $0.id == plan.id }) { saved in
                planID = saved.id
            }
            .environment(store)
        }
    }

    private var swimList: some View {
        SwimPlanList(chosen: $swimID, lead: $lead) { editingSwim = $0 }
            .sheet(item: $editingSwim) { plan in
                SwimPlanEditor(plan: plan, isNew: !store.customSwims.contains { $0.id == plan.id }) { saved in
                    swimID = saved.id
                }
                .environment(store)
            }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("CARDIO")
                .font(.caption.weight(.heavy))
                .tracking(1)
                .opacity(0.85)
            Text(activity?.name ?? "Cardio")
                .font(.system(size: 28, weight: .heavy))
                .fixedSize(horizontal: false, vertical: true)
            Text(headerDetail)
                .font(.headline.weight(.medium))
                .opacity(0.92)
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Theme.deep, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.3)))
        .shadow(color: Theme.shadow.opacity(0.3), radius: 14, y: 10)
        .accessibilityElement(children: .combine)
    }

    private var headerDetail: String {
        switch mode {
        case .steady: return "\(run.minutes) minutes. Pick any one and keep a steady pace."
        case .intervals: return "\(plan.name): \(plan.totalMinutes) minutes with spoken prompts."
        case .swim:
            let swim = runner.swim ?? self.swim
            return "\(swim.name): \(swim.totalMinutes) minutes. Start it once, then just listen."
        }
    }

    private var minutesCard: some View {
        @Bindable var run = run
        return Card {
            Stepper(value: $run.minutes, in: Cardio.sessionRange, step: Cardio.minutesStep) {
                HStack {
                    Text("How long")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text("\(run.minutes) min")
                        .font(.headline.weight(.heavy).monospacedDigit())
                        .foregroundStyle(Theme.primary)
                }
            }
        }
    }

    // MARK: Interval timers

    private var intervalList: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(store.allPlans) { item in
                    if item.id != store.allPlans.first?.id {
                        Divider().overlay(Theme.border)
                    }
                    planRow(item)
                }
                Divider().overlay(Theme.border)
                Button {
                    newPlan = IntervalPlan.newCustom()
                } label: {
                    Label("New custom timer", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func planRow(_ item: IntervalPlan) -> some View {
        let chosen = item.id == planID
        return HStack(spacing: 10) {
            Button {
                planID = item.id
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: chosen ? "largecircle.fill.circle" : "circle")
                        .font(.title3)
                        .foregroundStyle(chosen ? Theme.primary : Theme.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.text)
                        Text(item.summary)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(chosen ? .isSelected : [])
            if item.id != IntervalPlan.norwegian4x4.id {
                Button {
                    newPlan = item
                } label: {
                    Image(systemName: "pencil.circle")
                        .font(.title3)
                        .foregroundStyle(Theme.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit \(item.name)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: Activity and goal

    private var activityCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("What are you doing?")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.text)
                activityGroup("No equipment", CardioActivity.noEquipment)
                activityGroup("Gym", CardioActivity.gym)
                activityGroup("Outside or in the pool", CardioActivity.outdoor)
                activityGroup("More", CardioActivity.more)
                if let activity, let goal = store.goal(for: activity) {
                    GoalChip(goal: goal, selected: true)
                        .accessibilityLabel("Try a little more: \(goal.text)")
                } else if activity != nil {
                    Text("Log it afterwards and OMM will suggest a little more next time.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func activityGroup(_ title: String, _ list: [CardioActivity]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.heavy))
                .tracking(1)
                .foregroundStyle(Theme.muted)
            FlowRow(spacing: 6) {
                ForEach(list) { item in
                    activityChip(item)
                }
            }
        }
    }

    private func activityChip(_ item: CardioActivity) -> some View {
        let selected = item == activity
        return Button {
            activity = selected ? nil : item
        } label: {
            Text(item.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(selected ? Color.white : Theme.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(selected ? Theme.primary : Theme.labelBackground, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Bottom bar

    private var bar: some View {
        let ticking = run.cardio.isRunning || runner.isRunning
        return TimelineView(.periodic(from: .now, by: ticking ? 0.25 : 60)) { context in
            BottomPanel {
                ProgressBar(fraction: fraction(now: context.date))
                if let label = segmentLabel(now: context.date) {
                    Text(label)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(segmentColor(now: context.date))
                        .padding(.top, 8)
                }
                Text(clock(now: context.date))
                    .font(.system(size: 46, weight: .heavy).monospacedDigit())
                    .foregroundStyle(doneMinutes != nil ? Theme.success : (ticking ? Theme.primary : Theme.text))
                    .padding(.top, 4)
                Text(info(now: context.date))
                    .font(.subheadline.weight(doneMinutes != nil ? .bold : .regular))
                    .foregroundStyle(doneMinutes != nil ? Theme.success : Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                buttons
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 10) {
            if doneMinutes != nil {
                Button("Log Cardio") { openLog() }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Skip Log") { model.finishCardio() }
                    .buttonStyle(SecondaryButtonStyle())
            } else if !isStarted {
                Button(startTitle) { start() }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Back") { model.finishCardio() }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                Button("Finish Early") { stopTimers() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var startTitle: String {
        switch mode {
        case .steady: return "Start Cardio"
        case .intervals: return "Start Intervals"
        case .swim: return "Start in \(lead) Seconds"
        }
    }

    private func start() {
        switch mode {
        case .steady: run.startSteady()
        case .intervals: runner.start(plan)
        case .swim: runner.start(swim, lead: lead)
        }
    }

    /// Stops whichever timer is running and remembers how long it went.
    private func stopTimers() {
        let now = Date()
        var minutes = 0
        if runner.startedAt != nil {
            minutes = Int((Double(runner.elapsed(now: now)) / 60).rounded())
            runner.stop()
        } else if run.cardio.state != .idle {
            let total = run.minutes * 60
            let left = run.cardio.secondsLeft(now: now) ?? 0
            minutes = Int((Double(total - left) / 60).rounded())
            run.cardio.cancel()
        }
        doneMinutes = minutes
    }

    private func openLog() {
        let fallback: CardioActivity? = mode == .intervals ? CardioActivity.intervals : nil
        let minutes = max(1, doneMinutes ?? run.minutes)
        store.logRequest = CardioStore.LogRequest(activity: activity ?? fallback, minutes: minutes) {
            model.finishCardio()
        }
    }

    private func fraction(now: Date) -> Double {
        if doneMinutes != nil { return 1 }
        if runner.startedAt != nil { return runner.fraction(now: now) }
        return run.cardio.fraction(now: now)
    }

    private func segmentLabel(now: Date) -> String? {
        if doneMinutes == nil, let swim = runner.swim {
            if runner.secondsUntilStart(now: now) > 0 { return "GET IN THE WATER" }
            return swim.position(at: runner.elapsed(now: now)).map { swim.parts[$0.index].line.uppercased() }
        }
        guard doneMinutes == nil, let plan = runner.plan, let segment = runner.segment(now: now) else { return nil }
        let name = plan.label(for: segment.kind).uppercased()
        return segment.round > 0 ? "ROUND \(segment.round) OF \(plan.rounds) · \(name)" : name
    }

    private func segmentColor(now: Date) -> Color {
        switch runner.segment(now: now)?.kind {
        case .hard: return Theme.core
        case .easy: return Theme.lower
        default: return Theme.deep
        }
    }

    private func clock(now: Date) -> String {
        if doneMinutes != nil { return "0:00" }
        if let swim = runner.swim {
            let wait = runner.secondsUntilStart(now: now)
            if wait > 0 { return Clock.string(wait) }
            let elapsed = runner.elapsed(now: now)
            return Clock.string((swim.position(at: elapsed)?.end ?? elapsed) - elapsed)
        }
        if runner.startedAt != nil { return Clock.string(runner.secondsLeftInSegment(now: now)) }
        switch run.cardio.state {
        case .idle:
            switch mode {
            case .steady: return Clock.string(run.minutes * 60)
            case .intervals: return Clock.string(plan.totalSeconds)
            case .swim: return Clock.string(swim.totalSeconds)
            }
        case .done: return "0:00"
        case .running: return Clock.string(run.cardio.secondsLeft(now: now) ?? 0)
        }
    }

    private func info(now: Date) -> String {
        if let minutes = doneMinutes {
            return minutes > 0 ? "Cardio done: \(minutes.counted("minute"))!" : "Cardio stopped"
        }
        if let swim = runner.swim {
            if runner.secondsUntilStart(now: now) > 0 { return "Put the phone down somewhere dry. You won't need it until the end." }
            return "\(Clock.string(max(0, swim.totalSeconds - runner.elapsed(now: now)))) left in all. The voice keeps going if the phone locks."
        }
        if let plan = runner.plan, runner.startedAt != nil {
            let left = max(0, plan.totalSeconds - runner.elapsed(now: now))
            return "\(Clock.string(left)) left in all. The voice keeps going if you lock the phone."
        }
        switch run.cardio.state {
        case .idle:
            switch mode {
            case .steady: return "Tap Start Cardio when you're moving"
            case .intervals: return "Put your AirPods in, then tap Start Intervals"
            case .swim: return "Turn the volume up, then press start and get in"
            }
        case .running: return "Keep going — you can still talk, but only just"
        case .done: return "Cardio done!"
        }
    }
}

/// Lays its children out left to right, wrapping onto new lines.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += lineHeight + spacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += lineHeight + spacing
                x = bounds.minX
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
