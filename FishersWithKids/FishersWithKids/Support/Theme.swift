import FWKKit
import SwiftUI
import UIKit

/// Sunny paper and pond teal, light and dark.
enum Theme {
    static let bg = Color(light: 0xFBF8F1, dark: 0x0E1416)
    static let surface = Color(light: 0xFFFFFF, dark: 0x182124)
    static let sunk = Color(light: 0xF0EBDD, dark: 0x242F33)
    static let ink = Color(light: 0x14252A, dark: 0xEEF5F4)
    static let muted = Color(light: 0x55696E, dark: 0x9FB2B5)
    static let line = Color(light: 0xE4DCC9, dark: 0x2F3D41)
    static let accent = Color(light: 0x0B6E75, dark: 0x5CD0D4)
    static let accentInk = Color(light: 0xFFFFFF, dark: 0x06282B)
    static let accentSoft = Color(light: 0xDCF1F0, dark: 0x123A3D)
    static let sun = Color(light: 0xB96A00, dark: 0xFFC24B)
}

extension Vote {
    var color: Color {
        switch self {
        case .love: return Color(light: 0xB97A00, dark: 0xFFC23D)
        case .like: return Color(light: 0x0E8C52, dark: 0x3DD68C)
        case .nope: return Color(light: 0x5F6680, dark: 0xA6ACC2)
        case .never: return Color(light: 0xCC2A1E, dark: 0xFF6F61)
        }
    }

    var symbol: String {
        switch self {
        case .love: return "star.fill"
        case .like: return "heart.fill"
        case .nope: return "xmark"
        case .never: return "nosign"
        }
    }
}

extension PlaceCategory {
    var symbol: String {
        let symbols = [
            "eat-where-they-can-play": "fork.knife", "get-a-treat": "birthday.cake.fill",
            "brewery-winery": "wineglass.fill", "farmers-market": "carrot.fill",
            "playgrounds": "figure.play", "splash-pads": "drop.fill", "indoor-playgrounds": "house.fill",
            "swim": "figure.pool.swim", "jump-and-climb": "figure.climbing", "arcade-fun-center": "gamecontroller.fill",
            "mini-golf-go-karts": "figure.golf", "skate": "figure.skating", "sledding": "snowflake",
            "nature-walk": "leaf.fill", "ride-bikes": "bicycle", "fishing": "fish.fill", "camp": "tent.fill",
            "farm-orchard-animals": "pawprint.fill", "library": "books.vertical.fill",
            "museum-history": "building.columns.fill", "kids-book-toy-store": "teddybear.fill",
            "watch-a-game": "sportscourt.fill", "classes": "graduationcap.fill", "kids-show": "theatermasks.fill",
            "make-something": "paintpalette.fill", "worship": "hands.and.sparkles.fill",
            "volunteer-together": "heart.circle.fill", "drop-off-childcare": "figure.and.child.holdinghands",
            "daycare-preschool": "abc", "kids-haircut": "scissors",
        ]
        return symbols[id] ?? "mappin.circle.fill"
    }

    /// The placeholder color behind a place with no photo, one per group. White text reads on all.
    var tint: Color {
        let colors: [UInt32] = [0xB23A1E, 0x1565C0, 0x2F7D32, 0x8A4B10, 0x455A64, 0x6A3FB5, 0xAD1457, 0x0B6E75, 0x5D4E8C]
        let group = PlaceCategory.groups.firstIndex { $0.categories.contains(self) } ?? 0
        let hex = colors[group % colors.count]
        return Color(light: hex, dark: hex)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

struct BigButtonStyle: ButtonStyle {
    var primary = false
    var selected = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .font(.title3.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(primary ? Theme.accentInk : Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(primary ? Theme.accent : selected ? Theme.accentSoft : Theme.surface, in: shape)
            .overlay(shape.strokeBorder(selected ? Theme.accent : Theme.line, lineWidth: selected ? 2 : 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(shape)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.line))
    }
}

/// Lays out words and chips left to right, wrapping onto new rows.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0 && x + size.width > width {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, bounds.width)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
