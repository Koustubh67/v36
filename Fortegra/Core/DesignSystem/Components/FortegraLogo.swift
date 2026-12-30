import SwiftUI

/// Brand mark: the app icon artwork with rounded corners. Animated, it breathes gently.
struct FortegraLogo: View {
    var size: CGFloat = 96
    var isAnimating = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimating)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            Image("AppLogo")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
                .scaleEffect(isAnimating ? 1 + 0.02 * sin(time * 3) : 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
