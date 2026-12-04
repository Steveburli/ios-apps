import SwiftUI
import DoThisNowKit

/// The quick Work / Personal filter on Now and Tasks. During work hours it
/// switches between both, work only and personal only; after work hours it
/// just says work tasks are away. Hidden until some task counts as Work.
struct AreaFilterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.hasWorkTasks {
            VStack(alignment: .leading, spacing: 6) {
                if model.isWorkTime {
                    Picker("Show", selection: Binding(get: { model.state.workLife.filter },
                                                      set: { model.setAreaFilter($0) })) {
                        ForEach(AreaFilter.allCases, id: \.self) { filter in
                            Text(filter.label).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                } else {
                    Label("After work hours: work tasks are put away", systemImage: "moon.zzz")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
                if let text = model.workChangeText {
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                }
            }
        }
    }
}
