import SwiftUI
import Combine
import OMMKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(CardioStore.self) private var store
    @Environment(QuickTimerStore.self) private var timers
    @State private var confirmingReset = false
    @State private var confirmingNew = false
    /// Ticks each minute so the pacing card comes and goes with the clock.
    @State private var now = Date()

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(spacing: 14) {
                header
                if model.showsWelcome {
                    WelcomeCard()
                }
                if let unfinished = model.currentUnfinished {
                    ResumeCard(workout: unfinished)
                } else if !model.recommendedGroups.isEmpty {
                    JumpInCard()
                }
                QuickTimerCard()
                // The grid and Start come first; everything optional sits below.
                Card(padding: 6) {
                    MuscleGrid()
                }
                setupCard
                StatsCard(program: model.program)
                // Home cards show only when they have something real (App HQ, 2026-12-14).
                if showsPacing {
                    PacingCard()
                }
                if model.quickLogOn && !model.presets.isEmpty {
                    QuickLogCard()
                }
                if model.goingUpOn, let line = goingUpLine {
                    CardioHomeCard(line: line)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .resetProgramAlert(isPresented: $confirmingReset)
        .alert("Start a new workout?", isPresented: $confirmingNew) {
            Button("Start New", role: .destructive) { model.startWorkout() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The workout you didn't finish will be discarded. To pick it up instead, tap Cancel, then Resume at the top.")
        }
        .sheet(item: $model.presetSheet) { sheet in
            PresetEditorView(sheet: sheet)
                .environment(model)
        }
        .sheet(isPresented: $model.showingSettings) {
            SettingsView()
                .environment(model)
                .environment(timers)
        }
        .sheet(isPresented: $model.showingTimers) {
            TimersView()
                .environment(timers)
                .environment(store)
        }
        .sheet(isPresented: $model.showingPacingSettings) {
            PacingSettingsView()
                .environment(model)
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now = $0 }
    }

    /// Workday pacing is on and there's a workout to fit in during work hours right now.
    private var showsPacing: Bool {
        guard model.pacing.enabled else { return false }
        let clock = Screenshots.isActive ? PacingCard.screenshotNow : now
        return model.pacingStatus(now: clock).showsCard
    }

    /// This week's wins, or nil when there are none yet.
    private var goingUpLine: String? {
        GoingUp.line(lifts: model.liftWins, cardio: store.wins(), now: now)
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("OMM")
                .font(.system(size: 48, weight: .heavy))
                .tracking(6)
                .shadow(color: .black.opacity(0.18), radius: 7, y: 3)
            Text("Old Man Maintenance")
                .font(.headline.weight(.medium))
                .opacity(0.92)
        }
        .foregroundStyle(Color.white)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            Button {
                model.showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
    }

    private var setupCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Workout Duration:")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.text)
                    .padding(.bottom, 10)
                minuteSlider(value: durationBinding, range: WorkoutPlan.durationRange,
                             step: WorkoutPlan.durationStep, label: "Workout duration")
                    .padding(.bottom, 14)

                Divider().overlay(Theme.border)
                Toggle(isOn: stretchBinding) {
                    optionLabel("Stretch afterwards", detail: stretchDetail)
                }
                .tint(Theme.primary)
                .padding(.vertical, 12)
                .padding(.bottom, 6)

                if model.program.isComplete {
                    // Every group is crossed out, so the only way on is a new program.
                    Button("Start the Program Over") { confirmingReset = true }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button("Start Workout") {
                        if model.currentUnfinished == nil { model.startWorkout() } else { confirmingNew = true }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canStart)
                }
            }
        }
    }

    private func minuteSlider(value: Binding<Double>, range: ClosedRange<Int>, step: Int, label: String) -> some View {
        HStack(spacing: 14) {
            Slider(value: value, in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step))
                .tint(Theme.primary)
                .accessibilityLabel(label)
                .accessibilityValue("\(Int(value.wrappedValue)) minutes")
            Text("\(Int(value.wrappedValue)) min")
                .font(.headline.weight(.heavy).monospacedDigit())
                .foregroundStyle(Theme.primary)
                .frame(minWidth: 62, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    private func optionLabel(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.text)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var stretchDetail: String {
        // One pick per section, and sections never share a body area, so no repeats.
        let areas = model.selection.orderedKeys.compactMap { Catalog.group($0)?.area }
        guard !areas.isEmpty else { return "Adds a few minutes for the areas you worked" }
        let minutes = Stretches.minutes(for: Stretches.routine(areas: areas))
        return "Adds about \(minutes.counted("minute")) after your workout"
    }

    private var durationBinding: Binding<Double> {
        Binding(get: { Double(model.durationMinutes) },
                set: { model.durationMinutes = Int($0.rounded()) })
    }


    private var stretchBinding: Binding<Bool> {
        Binding(get: { model.stretchAfter }, set: { model.stretchAfter = $0 })
    }
}

struct StatsCard: View {
    let program: ProgramState

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                row("Started:", started)
                Divider().overlay(Theme.border)
                row("Estimated completion:", estimate)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.primary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private var started: String {
        program.startDate?.formatted(date: .numeric, time: .omitted) ?? "Not started"
    }

    private var estimate: String {
        if program.isComplete { return "Complete!" }
        guard let days = program.estimatedDaysRemaining else { return "-" }
        return days.counted("day")
    }
}
