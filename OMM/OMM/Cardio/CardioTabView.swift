import SwiftUI
import Combine
import OMMKit

/// The Cardio tab (App HQ, 2026-12-17): cardio is its own thing, apart from the
/// lifting workouts. Today's pick from your rotation, this week's minutes
/// against your targets (Peter Attia's guidance to start), logging, and a
/// week-by-week triathlon plan. Nothing here touches the muscle grid.
struct CardioTabView: View {
    private enum Sheet: Identifiable {
        case goals
        case race
        var id: Self { self }
    }

    @Environment(AppModel.self) private var model
    @Environment(CardioStore.self) private var store
    @State private var sheet: Sheet?
    @State private var showingAllWeeks = Screenshots.screen == "cardiotab"
    @State private var showingRules = false
    @State private var now = Date()

    /// The activity the cardio screen starts with for a kind.
    static func activity(for kind: CardioKind) -> CardioActivity? {
        switch kind {
        case .run: return CardioActivity.named("Outdoor Run")
        case .bike: return CardioActivity.named("Outdoor Bike Ride")
        case .swim: return CardioActivity.named("Swimming")
        case .hiit: return CardioActivity.intervals
        case .sport: return CardioActivity.sport
        case .other: return nil
        }
    }

    var body: some View {
        @Bindable var store = store
        let done = store.thisWeek(now: now)
        ScrollView {
            VStack(spacing: 14) {
                header
                pickCard(done: done)
                weekCard(done: done)
                triCard
                noteCard
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $store.logRequest) { request in
            CardioLogSheet(request: request)
                .environment(store)
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .goals:
                CardioGoalsEditor()
                    .environment(store)
            case .race:
                TriRaceEditor()
                    .environment(store)
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now = $0 }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Cardio")
                .font(.system(size: 32, weight: .heavy))
            Text("Its own thing, apart from your lifting. It never changes the grid.")
                .font(.subheadline.weight(.medium))
                .opacity(0.9)
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.top, 8)
    }

    // MARK: Today's pick

    private func pickCard(done: [CardioKind: Int]) -> some View {
        let pick = CardioWeek.pick(goals: store.goals, done: done)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                if let pick {
                    Text("TODAY'S PICK")
                        .font(.caption.weight(.heavy))
                        .tracking(1)
                        .foregroundStyle(Theme.muted)
                    Label(pick.name, systemImage: pick.systemImage)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Theme.text)
                    Text(pickReason(pick, done: done))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Pick the kinds of cardio you rotate through, and OMM suggests one each day.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(pick.map { "Start \($0.name.lowercased())" } ?? "Start cardio") {
                    model.startCardio(suggested: pick)
                }
                .buttonStyle(PrimaryButtonStyle())
                if pick != .swim {
                    Button("Hands-free swim timer") { model.startCardio(suggested: .swim) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Button("Log cardio done on its own") {
                    store.logRequest = CardioStore.LogRequest(activity: pick.flatMap(Self.activity(for:)), minutes: 30)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func pickReason(_ kind: CardioKind, done: [CardioKind: Int]) -> String {
        let minutes = done[kind] ?? 0
        let target = store.goals.target(for: kind)
        let others = store.goals.rotation.count > 1 ? ", the furthest behind in your rotation" : ""
        if target > 0 {
            return "\(Self.duration(minutes)) of \(Self.duration(target)) this week\(others)."
        }
        return "\(Self.duration(minutes)) this week\(others)."
    }

    // MARK: This week

    private func weekCard(done: [CardioKind: Int]) -> some View {
        let kinds = CardioKind.allCases.filter { store.goals.target(for: $0) > 0 || (done[$0] ?? 0) > 0 }
        let total = done.values.reduce(0, +)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("This week")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Button("Edit goals") { sheet = .goals }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.primary)
                }
                if kinds.isEmpty {
                    Text("No targets yet. Tap Edit goals to add some.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                ForEach(kinds) { kind in
                    goalRow(kind, done: done[kind] ?? 0)
                }
                Divider().overlay(Theme.border)
                Text("In all: \(Self.duration(total)) of \(Self.duration(store.goals.totalTarget)). Weeks run Monday to Sunday.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func goalRow(_ kind: CardioKind, done: Int) -> some View {
        let target = store.goals.target(for: kind)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(kind.name, systemImage: kind.systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text(target > 0 ? "\(Self.duration(done)) of \(Self.duration(target))" : Self.duration(done))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(target > 0 && done >= target ? Theme.success : Theme.muted)
            }
            ProgressBar(fraction: target > 0 ? Double(done) / Double(target) : (done > 0 ? 1 : 0))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Triathlon

    @ViewBuilder
    private var triCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Triathlon planner")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Theme.text)
                if let race = store.race {
                    racePlan(race)
                } else {
                    Text("Training for a triathlon? Set the race date and distance, and OMM builds a week-by-week plan of swim, bike and run minutes.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Plan a race") { sheet = .race }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private func racePlan(_ race: TriRace) -> some View {
        let weeks = TriPlanner.weeks(for: race, from: now)
        VStack(alignment: .leading, spacing: 4) {
            Text("\(race.distance.name) · \(race.date.formatted(.dateTime.month(.wide).day().year()))")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.text)
            Text(weeks.isEmpty ? "This race has passed. Change it to plan the next one."
                 : weeks.count == 1 ? "Race week!" : "\(weeks.count - 1) weeks to go, then race week.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        if let current = weeks.first {
            weekDetail(current, title: "This week: week \(current.number) of \(weeks.count), \(current.phase.rawValue.lowercased())")
        }
        if weeks.count > 1 {
            DisclosureGroup(isExpanded: $showingAllWeeks) {
                VStack(spacing: 0) {
                    ForEach(weeks.dropFirst()) { week in
                        weekRow(week)
                        if week.number != weeks.last?.number {
                            Divider().overlay(Theme.border)
                        }
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("All \(weeks.count) weeks")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.primary)
            }
            .tint(Theme.primary)
        }
        DisclosureGroup(isExpanded: $showingRules) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(TriPlanner.rules, id: \.self) { rule in
                    Text("• " + rule)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 6)
        } label: {
            Text("How the plan is built")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.primary)
        }
        .tint(Theme.primary)
        Button("Change race") { sheet = .race }
            .buttonStyle(SecondaryButtonStyle())
    }

    private func weekDetail(_ week: TriWeek, title: String) -> some View {
        let done = store.minutes(inWeekStarting: week.start)
        return VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.heavy))
                .tracking(0.5)
                .foregroundStyle(Theme.muted)
            ForEach(SportTarget.list(for: week)) { item in
                let kind = item.kind, target = item.minutes
                let minutes = done[kind] ?? 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(kind.name, systemImage: kind.systemImage)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(minutes >= target ? "Done" : "\(Self.duration(target - minutes)) left")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(minutes >= target ? Theme.success : Theme.muted)
                    }
                    ProgressBar(fraction: target > 0 ? Double(minutes) / Double(target) : 1)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func weekRow(_ week: TriWeek) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Week \(week.number) · \(week.phase.rawValue)")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(week.phase == .race ? Theme.core : Theme.text)
                Text(week.start.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 6)
            Text("Swim \(week.swim) · Bike \(week.bike) · Run \(week.run) min")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    // MARK: Note

    private var noteCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("Where the targets come from")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.text)
                Text(CardioGoals.note)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("This is general guidance, not medical advice. Check with your doctor before a big jump in training.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "45 min", "1 h", "2 h 15 min".
    static func duration(_ minutes: Int) -> String {
        let minutes = max(0, minutes)
        guard minutes >= 60 else { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

/// One sport's minutes in a week of the triathlon plan.
private struct SportTarget: Identifiable {
    let kind: CardioKind
    let minutes: Int
    var id: CardioKind { kind }

    static func list(for week: TriWeek) -> [SportTarget] {
        [SportTarget(kind: .swim, minutes: week.swim), SportTarget(kind: .bike, minutes: week.bike),
         SportTarget(kind: .run, minutes: week.run)]
    }
}

/// Weekly targets and which kinds Today's pick rotates through.
struct CardioGoalsEditor: View {
    @Environment(CardioStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(CardioKind.allCases) { kind in
                        Stepper(value: targetBinding(kind), in: CardioGoals.minutesRange, step: CardioGoals.minutesStep) {
                            HStack {
                                Label(kind.name, systemImage: kind.systemImage)
                                Spacer()
                                Text(CardioTabView.duration(store.goals.target(for: kind)))
                                    .font(.body.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.primary)
                            }
                        }
                    }
                } header: {
                    Text("Minutes a week")
                } footer: {
                    Text(CardioGoals.note)
                }
                Section {
                    ForEach(CardioKind.allCases) { kind in
                        Toggle(isOn: rotationBinding(kind)) {
                            Label(kind.name, systemImage: kind.systemImage)
                        }
                        .tint(Theme.primary)
                    }
                } header: {
                    Text("Rotate through")
                } footer: {
                    Text("Today's pick is the one you're furthest behind on this week.")
                }
                Section {
                    Button("Go back to the starting targets") { store.goals = .attia }
                }
            }
            .navigationTitle("Cardio goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func targetBinding(_ kind: CardioKind) -> Binding<Int> {
        Binding(get: { store.goals.target(for: kind) },
                set: { store.goals.setTarget($0, for: kind) })
    }

    private func rotationBinding(_ kind: CardioKind) -> Binding<Bool> {
        Binding(get: { store.goals.rotation.contains(kind) },
                set: { on in
                    var rotation = store.goals.rotation.filter { $0 != kind }
                    if on {
                        rotation.append(kind)
                        rotation.sort { CardioKind.allCases.firstIndex(of: $0)! < CardioKind.allCases.firstIndex(of: $1)! }
                    }
                    store.goals.rotation = rotation
                })
    }
}

/// The race date and distance for the triathlon planner.
struct TriRaceEditor: View {
    @Environment(CardioStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date().addingTimeInterval(12 * 7 * 86_400)
    @State private var distance = TriDistance.sprint

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Race day", selection: $date, in: Date()..., displayedComponents: .date)
                    Picker("Distance", selection: $distance) {
                        ForEach(TriDistance.allCases) { item in
                            Text(item.name).tag(item)
                        }
                    }
                } footer: {
                    Text("\(distance.detail). A usual plan is \(distance.planWeeks) weeks.")
                }
                if store.race != nil {
                    Section {
                        Button("Remove this race", role: .destructive) {
                            store.race = nil
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Your race")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.race = TriRace(date: date, distance: distance)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let race = store.race {
                    date = max(race.date, Date())
                    distance = race.distance
                }
            }
        }
    }
}
