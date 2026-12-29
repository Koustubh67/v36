import SwiftUI

/// Rotary control for a bipolar −1…+1 value (EQ, filter). Knurled cap with an engraved
/// scale. Drag up/down to turn, double-tap to reset. VoiceOver: swipe up/down.
struct KnobView: View {
    let label: String
    let value: Double
    var tint: Color = Theme.Palette.deckA
    var size: CGFloat = 46
    let onChange: (Double) -> Void

    @State private var dragStartValue: Double?

    private var scale: some View {
        ForEach(0..<13, id: \.self) { index in
            let isCentre = index == 6
            Capsule()
                .fill(Color.white.opacity(isCentre ? 0.45 : 0.14))
                .frame(width: 1.2, height: isCentre ? 6 : 4)
                .offset(y: -size * 0.5 - 7)
                .rotationEffect(.degrees(-135 + Double(index) * 22.5))
        }
    }

    private var arc: some View {
        let from = CGFloat(min(0.5, 0.5 + value * 0.375))
        let to = CGFloat(max(0.5, 0.5 + value * 0.375))
        return Circle()
            .trim(from: from, to: to)
            .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            .rotationEffect(.degrees(90))
            .frame(width: size + 6, height: size + 6)
    }

    private var cap: some View {
        let fill = RadialGradient(colors: [Color(hex: 0x34343A), Color(hex: 0x17171A)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.7)
        let edge = LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.02)], startPoint: .top, endPoint: .bottom)
        return Circle()
            .fill(fill)
            .overlay(Circle().strokeBorder(edge, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.6), radius: 5, y: 3)
            .frame(width: size, height: size)
    }

    private var pointer: some View {
        Capsule()
            .fill(Theme.Palette.cream)
            .frame(width: 2.5, height: size * 0.3)
            .offset(y: -size * 0.24)
            .rotationEffect(.degrees(value * 135))
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                scale
                arc
                cap
                pointer
            }
            .frame(width: size + 18, height: size + 18)
            .contentShape(Circle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { gesture in
                        let start = dragStartValue ?? value
                        if dragStartValue == nil { dragStartValue = value }
                        onChange(min(max(start - gesture.translation.height / 110, -1), 1))
                    }
                    .onEnded { _ in dragStartValue = nil }
            )
            .onTapGesture(count: 2) { onChange(0) }
            .sensoryFeedback(.selection, trigger: abs(value) < 0.02)

            Text(label)
                .engraved(Theme.Palette.textSecondary, size: 9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(value + 0.1, 1))
            case .decrement: onChange(max(value - 0.1, -1))
            @unknown default: break
            }
        }
    }
}
