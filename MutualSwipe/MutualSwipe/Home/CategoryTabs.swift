import SwiftUI
import MutualKit

/// A scrolling row of tabs over "Your decks": All, Meals, Movies, Household,
/// Day outings, Travel and Purchases. Long-press a tab to hide it.
struct CategoryTabs: View {
    @Environment(Session.self) private var session

    var body: some View {
        let shown = DeckCategory.allCases.filter { $0 == .all || !session.hiddenCategories.contains($0) }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(shown) { tab in
                    let selected = session.homeCategory == tab
                    Button {
                        session.homeCategory = tab
                    } label: {
                        Label(tab.label, systemImage: tab.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? Theme.bg : Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? Theme.ink : Theme.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(selected ? Theme.ink : Theme.line, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .contextMenu {
                        if tab != .all {
                            Button {
                                session.hiddenCategories.insert(tab)
                                if session.homeCategory == tab { session.homeCategory = .all }
                            } label: {
                                Label("Hide this tab", systemImage: "eye.slash")
                            }
                        }
                    }
                }
                if !session.hiddenCategories.isEmpty {
                    Button {
                        session.hiddenCategories = []
                    } label: {
                        Label("Show hidden tabs", systemImage: "eye")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -16)
        .accessibilityLabel("Deck tabs")
    }
}

/// A tab with no decks yet: a short line and the two ways to fill it.
struct EmptyCategory: View {
    @Environment(Session.self) private var session
    let category: DeckCategory

    var body: some View {
        let readyMade = Starter.decks.filter { category.contains($0.kind) }
        VStack(spacing: 10) {
            Image(systemName: category.symbol)
                .font(.title2)
                .foregroundStyle(Theme.accent)
            Text("No \(category.label.lowercased()) decks yet")
                .font(Theme.display(20, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(line)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.muted)
            Button("Make a \(category.label.lowercased()) deck") {
                session.newDeckKind = category.defaultKind
                session.sheet = .newDeck
            }
            .buttonStyle(.mutual())
            if let first = readyMade.first {
                Button("Start from “\(first.title)”") {
                    session.sheet = .starter(first.id)
                }
                .buttonStyle(.mutual(.quiet))
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
    }

    private var line: String {
        switch category {
        case .all: return "Make a deck for anything you’re deciding together."
        case .meals: return "Dinners to cook or places to eat. Swipe together, then ask “Which do you want tonight?”"
        case .movies: return "Movies and shows to watch together."
        case .household: return "Chores and projects around the house, and who does them."
        case .outings: return "Places to go for a morning, an afternoon or a whole day."
        case .travel: return "Trips and getaways to dream about and plan."
        case .purchases: return "Things to buy together. Put the price in each card’s quick facts."
        }
    }
}
