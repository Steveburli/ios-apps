import SwiftUI

@main
struct FishersWithKidsApp: App {
    @State private var model = Screenshots.makeModel() ?? AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.accent)
                .task { await model.checkForNewData() }
                .task(id: model.origin?.label) { await model.checkWeather() }
        }
    }
}
