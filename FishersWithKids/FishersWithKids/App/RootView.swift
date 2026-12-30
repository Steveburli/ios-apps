import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.stage {
            case .builder: BuilderView()
            case .deck, .second: DeckScreen()
            case .handoff: HandoffView()
            case .results: ResultsView()
            case .itinerary: ItineraryView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
    }
}
