import SwiftUI
import OMMKit

/// Settings (App HQ, 2026-12-08): the switches for Quick Log, Going up
/// (2026-12-14) and Workday pacing. All start off, and neither shows on the home screen until it's turned on
/// and filled out. Turning Quick Log off keeps the presets saved.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var presetSheet: AppModel.PresetSheet?
    @State private var showingPacing = false

    var body: some View {
        NavigationStack {
            Form {
                quickLogSection
                goingUpSection
                pacingSection
            }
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
            Text("Remind me to fit a workout in during my workday. OMM nudges you during work hours with how long you could rest between sets, and warns you before it's too late to finish by the end of work.")
        }
    }

    private var hoursText: String {
        let day = Date()
        let start = model.pacing.workStart.date(on: day) ?? day
        let end = model.pacing.workEnd.date(on: day) ?? day
        return "\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
    }
}
