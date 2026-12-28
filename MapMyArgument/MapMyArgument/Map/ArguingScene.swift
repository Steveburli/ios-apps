import SwiftUI
import ArgumentKit

/// One line of the cartoon argument: the engine's opponent lines plus your side of it.
/// Same script as web/js/cartoon.js.
struct ToonLine: Hashable {
    enum Who { case you, them, narrator }
    enum Mood { case worried, glad, beaten }

    let phase: Int
    let who: Who
    let text: String
    var mood: Mood?

    /// Adds your protest when a pillar is knocked out, and a last word that depends on
    /// whether the tower stood.
    static func script(_ lines: [Engine.Line], toppled: Bool) -> [ToonLine] {
        var out: [ToonLine] = []
        var protested = false
        for line in lines {
            let who: Who = line.who == .them ? .them : .narrator
            if line.phase == 3 {
                let mood: Mood = toppled ? .beaten : .glad
                out.append(ToonLine(phase: 3, who: who, text: line.text, mood: mood))
                out.append(ToonLine(phase: 3, who: .you,
                                    text: toppled ? "Back to the drawing board. I need better foundations." : "Still standing. Your move.",
                                    mood: mood))
                continue
            }
            let hurts = line.phase == 1 || (line.who == .narrator && line.phase == 2)
            out.append(ToonLine(phase: line.phase, who: who, text: line.text, mood: hurts ? .worried : nil))
            if line.phase == 1 && !protested {
                out.append(ToonLine(phase: 1, who: .you, text: "Hey, that one was holding up the roof!", mood: .worried))
                protested = true
            }
        }
        return out
    }
}

/// The argument as a cartoon: you on the left, the opponent on the right, trading lines.
struct ArguingScene: View {
    let label: String
    /// Everything said so far; the scene shows the latest.
    let lines: [ToonLine]

    var speaking: ToonLine? { lines.last { $0.who != .narrator } }
    var caption: ToonLine? { lines.last { $0.who == .narrator } }
    var mood: ToonLine.Mood? { lines.last?.mood }

    var youPose: StickFigure.Pose {
        guard let speaking else { return .idle }
        switch (speaking.who, mood) {
        case (.you, .glad?): return .cheer
        case (.you, .beaten?): return .slump
        case (.you, _): return .pointRight
        case (_, .worried?): return .shrug
        default: return .idle
        }
    }

    var themPose: StickFigure.Pose {
        guard let speaking else { return .idle }
        if speaking.who == .them { return .pointLeft }
        return mood == .glad ? .shrug : .idle
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                if let speaking, speaking.who == .you {
                    bubble(speaking.text, color: Theme.ink)
                    Spacer(minLength: 40)
                } else if let speaking {
                    Spacer(minLength: 40)
                    bubble(speaking.text, color: Theme.failing)
                }
            }
            .frame(minHeight: 64, alignment: .top)
            .animation(.easeOut(duration: 0.2), value: speaking)
            HStack(alignment: .bottom) {
                VStack(spacing: 2) {
                    StickFigure(color: Theme.ink, pose: youPose,
                                mouth: speaking?.who == .you ? (mood == .glad ? .smile : mood == .beaten ? .frown : .talk)
                                    : (mood == .worried ? .frown : .flat),
                                sweating: mood == .worried || mood == .beaten, sash: false)
                    Text("You").font(Theme.mono(11)).foregroundStyle(Theme.muted)
                }
                Spacer()
                VStack(spacing: 2) {
                    StickFigure(color: Theme.failing, pose: themPose,
                                mouth: speaking?.who == .them ? .talk : (mood == .beaten ? .smile : .flat),
                                sweating: false, sash: true)
                    Text(label).font(Theme.mono(11)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 24)
            Rectangle().fill(Theme.line).frame(height: 3).offset(y: -22).padding(.horizontal, 8)
            if let caption {
                Text(caption.text)
                    .font(.footnote.italic())
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(10)
        .background(Theme.skyBottom, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(speaking.map { ($0.who == .you ? "You: " : "\(label): ") + $0.text } ?? label)
    }

    func bubble(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(color, lineWidth: 2))
            .fixedSize(horizontal: false, vertical: true)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}

/// A stick figure whose arms move between poses.
struct StickFigure: View {
    enum Pose: Equatable {
        case idle, pointLeft, pointRight, shrug, cheer, slump

        /// Left and right arm angles from hanging straight down; positive turns clockwise.
        var arms: (Double, Double) {
            switch self {
            case .idle: return (14, -14)
            case .pointLeft: return (104, -12)
            case .pointRight: return (12, -104)
            case .shrug: return (118, -118)
            case .cheer: return (158, -158)
            case .slump: return (4, -4)
            }
        }
    }

    enum Mouth { case talk, smile, frown, flat }

    let color: Color
    let pose: Pose
    let mouth: Mouth
    let sweating: Bool
    let sash: Bool

    static let width: CGFloat = 90, height: CGFloat = 130
    let headY: CGFloat = 22, shoulderY: CGFloat = 50

    var body: some View {
        let cx = Self.width / 2
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                let head = Path(ellipseIn: CGRect(x: cx - 16, y: headY - 16, width: 32, height: 32))
                context.fill(head, with: .color(Theme.surface))
                context.stroke(head, with: .color(color), lineWidth: 3)
                for dx in [-6.0, 6.0] {
                    context.fill(Path(ellipseIn: CGRect(x: cx + dx - 2, y: headY - 5, width: 4, height: 4)), with: .color(Theme.ink))
                }
                var face = Path()
                switch mouth {
                case .talk:
                    context.fill(Path(ellipseIn: CGRect(x: cx - 4, y: headY + 4, width: 8, height: 6)), with: .color(Theme.ink))
                case .smile:
                    face.move(to: CGPoint(x: cx - 6, y: headY + 5))
                    face.addQuadCurve(to: CGPoint(x: cx + 6, y: headY + 5), control: CGPoint(x: cx, y: headY + 11))
                case .frown:
                    face.move(to: CGPoint(x: cx - 6, y: headY + 10))
                    face.addQuadCurve(to: CGPoint(x: cx + 6, y: headY + 10), control: CGPoint(x: cx, y: headY + 4))
                case .flat:
                    face.move(to: CGPoint(x: cx - 5, y: headY + 7))
                    face.addLine(to: CGPoint(x: cx + 5, y: headY + 7))
                }
                context.stroke(face, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                var limbs = Path()
                limbs.move(to: CGPoint(x: cx, y: headY + 16))
                limbs.addLine(to: CGPoint(x: cx, y: 90))
                limbs.move(to: CGPoint(x: cx, y: 90))
                limbs.addLine(to: CGPoint(x: cx - 15, y: Self.height - 2))
                limbs.move(to: CGPoint(x: cx, y: 90))
                limbs.addLine(to: CGPoint(x: cx + 15, y: Self.height - 2))
                context.stroke(limbs, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                if sash {
                    var s = Path()
                    s.move(to: CGPoint(x: cx - 9, y: headY + 22))
                    s.addLine(to: CGPoint(x: cx + 9, y: headY + 22))
                    s.addLine(to: CGPoint(x: cx + 6, y: headY + 32))
                    s.addLine(to: CGPoint(x: cx - 6, y: headY + 32))
                    s.closeSubpath()
                    context.fill(s, with: .color(color))
                }
                if sweating {
                    let drop = Path(ellipseIn: CGRect(x: cx + 20, y: headY - 14, width: 6, height: 9))
                    context.fill(drop, with: .color(Theme.skyTop))
                    context.stroke(drop, with: .color(Theme.accent), lineWidth: 1.5)
                }
            }
            arm(angle: pose.arms.0, cx: cx)
            arm(angle: pose.arms.1, cx: cx)
        }
        .frame(width: Self.width, height: Self.height)
        .animation(.spring(response: 0.35, dampingFraction: 0.55), value: pose)
    }

    func arm(angle: Double, cx: CGFloat) -> some View {
        Capsule()
            .fill(color)
            .frame(width: 4, height: 38)
            .rotationEffect(.degrees(angle), anchor: .top)
            .position(x: cx, y: shoulderY + 19)
    }
}
