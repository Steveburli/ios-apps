import SwiftUI
import ArgumentKit

/// Changing a finished map's position or sources. It works on the map itself, so there's
/// nothing to click through and an unfinished new map is never touched.
struct EditMap: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let mapID: String
    let part: EditPart

    var map: Binding<ArgumentMap> { store.binding(for: mapID) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(part == .position ? "Where do you stand?" : "Which sources do you trust?")
                        .font(Theme.display(24))
                        .fixedSize(horizontal: false, vertical: true)
                    if part == .position {
                        PositionFields(map: map)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Topic").font(.subheadline.weight(.semibold))
                            TextField("Topic", text: map.topic, axis: .vertical)
                                .textFieldStyle(.roundedBorder)
                        }
                    } else {
                        Text(TrustPickers.help)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        TrustPickers(map: map)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 8) {
                Button("Done") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                Text("Changes save as you make them.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .padding(16)
            .background(Theme.surface)
        }
        .background(Theme.bg)
        .navigationTitle(part == .position ? "Position" : "Sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// How much you trust each kind of source. Also remembered for the next new map.
struct TrustPickers: View {
    @Environment(Store.self) private var store
    @Binding var map: ArgumentMap

    static let help = "Your answers decide how much each source holds up. A source you don't trust holds up nothing, even if it agrees with you."

    var body: some View {
        ForEach(SourceKind.allCases) { kind in
            VStack(alignment: .leading, spacing: 6) {
                Text(kind.label).font(.subheadline.weight(.semibold))
                Picker(kind.label, selection: Binding(
                    get: { map.trust(kind) },
                    set: { value in
                        map.trust[kind.rawValue] = value
                        store.trust[kind.rawValue] = value
                        store.save()
                    })) {
                    ForEach(Trust.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            .padding(.vertical, 4)
        }
    }
}

/// For or against, and the position in one sentence.
struct PositionFields: View {
    @Binding var map: ArgumentMap

    var body: some View {
        Picker("Stance", selection: $map.stance) {
            ForEach(Stance.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented)
        VStack(alignment: .leading, spacing: 6) {
            Text("Your position, in one sentence").font(.subheadline.weight(.semibold))
            TextField("Say it the way you'd say it to a friend", text: $map.thesis, axis: .vertical)
                .lineLimit(2...5)
                .textFieldStyle(.roundedBorder)
            Text("This is the roof of your tower. Everything else has to hold it up.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }
}
