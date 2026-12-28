import SwiftUI

/// "How OMM works", shown on the home screen until it's closed or the first
/// workout starts.
struct WelcomeCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("How OMM works")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                line("figure.strengthtraining.traditional",
                     "Do one upper-body, one lower-body and one core exercise back to back, then rest. That's a superset. Do three.")
                line("clock.fill", "OMM picks what to train next and sets your rests to fit the time you have.")
                line("checkmark.square.fill",
                     "Groups cross off as you go: upper body after 1 workout, lower body after 2, core after 4.")
                Text("Check with your doctor before starting a new exercise program, and stop if something hurts.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Got It") { model.closeWelcome() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.primary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
