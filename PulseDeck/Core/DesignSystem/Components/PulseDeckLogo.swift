import SwiftUI

/// Brand mark: two records (Ice + Saffron) overlapping on a matte key, with a rani-pink
/// "needle" spark. Animated, the records turn and the spark breathes.
struct PulseDeckLogo: View {
    var size: CGFloat = 96
    var isAnimating = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimating)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let spin = isAnimating ? (time * 120).truncatingRemainder(dividingBy: 360) : 0
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x1E1E21), Color(hex: 0x0B0B0C)], startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom), lineWidth: max(1, size * 0.012))
                    )
                record(tint: Theme.Palette.deckA)
                    .rotationEffect(.degrees(spin))
                    .offset(x: -size * 0.12)
                record(tint: Theme.Palette.deckB)
                    .rotationEffect(.degrees(-spin))
                    .offset(x: size * 0.12)
                    .blendMode(.screen)
                Circle()
                    .fill(Theme.Palette.rani)
                    .frame(width: size * 0.09, height: size * 0.09)
                    .scaleEffect(isAnimating ? 0.85 + 0.15 * sin(time * 4) : 1)
                    .offset(x: size * 0.25, y: -size * 0.25)
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }

    private func record(tint: Color) -> some View {
        ZStack {
            Circle().stroke(tint, lineWidth: size * 0.045)
            Circle().stroke(tint.opacity(0.35), lineWidth: size * 0.012).padding(size * 0.07)
            Capsule().fill(tint).frame(width: size * 0.025, height: size * 0.09).offset(y: -size * 0.13)
        }
        .frame(width: size * 0.48, height: size * 0.48)
    }
}
