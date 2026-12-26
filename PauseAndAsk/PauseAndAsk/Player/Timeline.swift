import SwiftUI
import PauseAndAskKit

/// The episode as a line, with a colored mark for each saved moment. Drag to move.
struct Timeline: View {
    let player: Player
    let moments: [Moment]

    /// Where the finger is, 0 to 1.
    @State private var dragged: Double?

    private var fraction: Double {
        if let dragged { return dragged }
        guard player.duration > 0 else { return 0 }
        return min(1, max(0, player.time / player.duration))
    }

    private var shownTime: Double {
        dragged.map { $0 * player.duration } ?? player.time
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { space in
                let width = space.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sunk).frame(height: 8)
                    Capsule().fill(Theme.ink).frame(width: max(8, width * fraction), height: 8)
                    if player.duration > 0 {
                        ForEach(moments) { moment in
                            Capsule()
                                .fill(moment.kind.fill)
                                .stroke(Theme.paper, lineWidth: 1.5)
                                .frame(width: 7, height: 22)
                                .offset(x: min(width - 7, max(0, width * moment.time / player.duration - 3.5)))
                        }
                    }
                    Circle()
                        .fill(Theme.ink)
                        .stroke(Theme.paper, lineWidth: 2)
                        .frame(width: 20, height: 20)
                        .offset(x: min(width - 20, max(0, width * fraction - 10)))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { dragged = min(1, max(0, $0.location.x / max(1, width))) }
                        .onEnded { _ in
                            if let dragged, player.duration > 0 { player.seek(to: dragged * player.duration) }
                            dragged = nil
                        }
                )
            }
            .frame(height: 36)

            HStack {
                Text(Times.string(shownTime))
                Spacer()
                if player.duration > 0 { Text("-" + Times.string(player.duration - shownTime)) }
            }
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Place in the episode")
        .accessibilityValue("\(Times.string(player.time)) of \(Times.string(player.duration))")
        .accessibilityAdjustableAction { direction in
            player.skip(direction == .increment ? Player.forwardStep : -Player.backStep)
        }
    }
}
