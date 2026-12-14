import SwiftUI
import OutboxKit

/// Outbox's look: the system's grouped lists with a warm terracotta accent. Light and dark.
enum Theme {
    static let accent = Color("AccentColor")
    static let card = Color(.secondarySystemGroupedBackground)
    static let background = Color(.systemGroupedBackground)
    static let missed = Color.orange
    static let ready = Color.green
}

/// A small rounded label, such as a message type or "Ready".
struct Pill: View {
    var text: String
    var symbol: String?
    var color: Color = Theme.accent

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(color)
        .background(color.opacity(0.14), in: Capsule())
    }
}

/// A circle with someone's initials.
struct Initials: View {
    var name: String
    var size: CGFloat = 40

    var body: some View {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        Text(letters.isEmpty ? "?" : letters.uppercased())
            .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.accent.opacity(0.14), in: Circle())
    }
}

extension MessageType {
    var pill: Pill { Pill(text: label, symbol: symbol) }
}

extension Date {
    /// "3 weeks ago", "today".
    func agoText(now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = Phrases.daysBetween(self, and: now, calendar: calendar)
        switch days {
        case ...0: return "today"
        case 1: return "yesterday"
        default: return "\(Phrases.span(days: days)) ago"
        }
    }
}
