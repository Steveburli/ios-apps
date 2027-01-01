import SwiftUI
import OMMKit

/// Settings (App HQ, 2026-12-08): the switches for Quick Log, Going up
/// (2026-12-14) and Workday pacing, the evening reminder to name timers, then Reset Program at the bottom. The switches all start off, and neither shows on the home screen until it's turned on
/// and filled out. Turning Quick Log off keeps the presets saved.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(QuickTimerStore.self) private var timers
    @Environment(\.dismiss) private var dismiss
    @State private var presetSheet: AppModel.PresetSheet?
    @State private var showingPacing = false
    @State private var confirmingReset = false

    var body: some View {
        NavigationStack {
            Form {
                quickLogSection
                goingUpSection
                pacingSection
                timerSection
                resetSection
            }
            .resetProgramAlert(isPresented: $confirmingReset)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
        }
        .tint(Theme.primary)
        .sheet(item: $presetSheet, onDismiss: {
            // Quick Log only stays on once there's a preset to log.
            if model.presets.isEmpty { model.quickLogOn = false }
        }) { sheet in
            PresetEditorView(sheet: sheet)
                .environment(model)
        }
        .sheet(isPresented: $showingPacing) {
            PacingSettingsView()
                .environment(model)
        }
    }

    // MARK: Quick Log

    private var quickLogSection: some View {
        Section {
            Toggle("Quick Log", isOn: Binding(
                get: { model.quickLogOn },
                set: { on in
                    model.quickLogOn = on
                    // Turning it on with nothing saved goes straight to making the first preset.
                    if on && model.presets.isEmpty { presetSheet = .new }
                }))
            if model.quickLogOn {
                ForEach(model.presets) { preset in
                    Button {
                        presetSheet = .edit(preset)
                    } label: {
                        LabeledContent(preset.name.isEmpty ? "Untitled" : preset.name) {
                            Text(preset.totalSets.counted("set"))
                        }
                    }
                    .foregroundStyle(Theme.text)
                }
                Button {
                    presetSheet = .new
                } label: {
                    Label("New Preset", systemImage: "plus")
                }
            }
        } header: {
            Text("Quick Log")
        } footer: {
            Text(quickLogFooter)
        }
    }

    private var quickLogFooter: String {
        let saved = model.presets.count
        let kept = saved > 0 && !model.quickLogOn
            ? " Your \(saved.counted("preset")) stay saved while this is off."
            : " Your presets stay saved if you turn this off."
        return "One tap logs a set for every exercise in a routine you do the same way each time, like a circuit of gym machines." + kept
    }

    // MARK: Going up

    private var goingUpSection: some View {
        @Bindable var model = model
        return Section {
            Toggle("Going up", isOn: $model.goingUpOn)
        } header: {
            Text("Going up")
        } footer: {
            Text("Shows this week's wins on the home screen, like a heavier lift or a longer swim, once there is one. Your cardio log and lifting wins keep saving while this is off.")
        }
    }

    // MARK: Workday pacing

    private var pacingSection: some View {
        Section {
            Toggle("Workday pacing", isOn: Binding(
                get: { model.pacing.enabled },
                set: { on in
                    model.pacing.enabled = on
                    // Turning it on opens the work hours to fill in.
                    if on { showingPacing = true }
                }))
            if model.pacing.enabled {
                Button {
                    showingPacing = true
                } label: {
                    LabeledContent("Work hours and nudges") {
                        Text(hoursText)
                    }
                }
                .foregroundStyle(Theme.text)
            }
        } header: {
            Text("Workday pacing")
        } footer: {
            Text("Remind me to fit a workout in during my workday. OMM nudges you during work hours with how long you could rest between supersets, and warns you before it's too late to finish by the end of work.")
        }
    }

    // MARK: Timers

    private var timerSection: some View {
        @Bindable var timers = timers
        return Section {
            Toggle("Remind me to name timers", isOn: $timers.reminds)
        } header: {
            Text("Timers")
        } footer: {
            Text("If you started a timer without a title, OMM reminds you once, at 8:30 that evening.")
        }
    }

    // MARK: Reset

    private var resetSection: some View {
        Section {
            Button("Reset Program", role: .destructive) { confirmingReset = true }
        } footer: {
            Text("Starts the 28 groups over. Your presets, stretch routines, timers and cardio log stay.")
        }
    }

    private var hoursText: String {
        let day = Date()
        let start = model.pacing.workStart.date(on: day) ?? day
        let end = model.pacing.workEnd.date(on: day) ?? day
        return "\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
    }
}

extension View {
    /// The same warning wherever the program can be started over.
    func resetProgramAlert(isPresented: Binding<Bool>) -> some View {
        modifier(ResetProgramAlert(isPresented: isPresented))
    }
}

private struct ResetProgramAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.alert("Reset the entire program?", isPresented: $isPresented) {
            Button("Reset", role: .destructive) { model.resetProgram() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears all progress, saved weights and reps, the start date, and daily set history.")
        }
    }
}
