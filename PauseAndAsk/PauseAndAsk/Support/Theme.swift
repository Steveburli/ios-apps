import SwiftUI
import UIKit
import PauseAndAskKit

/// Pause & Ask's look: quiet paper and ink, so the three things you can do to a show stand out.
/// Each has one color everywhere: Interesting is highlighter yellow, Note is green, Ask is blue.
enum Theme {
    static let paper = Color(light: 0xF6F5F1, dark: 0x13151B)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1E212A)
    static let sunk = Color(light: 0xE9E7E0, dark: 0x2A2E39)
    static let ink = Color(light: 0x1A1D26, dark: 0xECEDEF)
    static let muted = Color(light: 0x5F6472, dark: 0xA3A8B5)
    static let line = Color(light: 0xDEDCD4, dark: 0x323744)

    static let ask = Color(light: 0x2F4BDB, dark: 0x93A5FF)
    static let askFill = Color(light: 0x2F4BDB, dark: 0x3D59EA)
    static let askSoft = Color(light: 0xE6EAFC, dark: 0x232B4D)
    static let interesting = Color(light: 0x8A5C00, dark: 0xF7CB66)
    static let interestingFill = Color(light: 0xF6BD3B, dark: 0xF6BD3B)
    static let interestingSoft = Color(light: 0xFDF0D0, dark: 0x3F3418)
    static let note = Color(light: 0x0B6F61, dark: 0x5AD1BF)
    static let noteFill = Color(light: 0x12907F, dark: 0x2FB3A0)
    static let noteSoft = Color(light: 0xD9F0EC, dark: 0x17383A)
}

extension Moment.Kind {
    var name: String {
        switch self {
        case .interesting: return "Interesting"
        case .note: return "Note"
        case .question: return "Question"
        }
    }

    var plural: String {
        switch self {
        case .interesting: return "Interesting"
        case .note: return "Notes"
        case .question: return "Questions"
        }
    }

    var symbol: String {
        switch self {
        case .interesting: return "star.fill"
        case .note: return "square.and.pencil"
        case .question: return "questionmark.bubble.fill"
        }
    }

    /// Readable on paper.
    var ink: Color {
        switch self {
        case .interesting: return Theme.interesting
        case .note: return Theme.note
        case .question: return Theme.ask
        }
    }

    /// For marks and dots.
    var fill: Color {
        switch self {
        case .interesting: return Theme.interestingFill
        case .note: return Theme.noteFill
        case .question: return Theme.ask
        }
    }

    var soft: Color {
        switch self {
        case .interesting: return Theme.interestingSoft
        case .note: return Theme.noteSoft
        case .question: return Theme.askSoft
        }
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// The colored square with a moment's symbol.
struct KindBadge: View {
    let kind: Moment.Kind

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(kind.ink)
            .frame(width: 34, height: 34)
            .background(kind.soft, in: RoundedRectangle(cornerRadius: 9))
            .accessibilityLabel(kind.name)
    }
}
