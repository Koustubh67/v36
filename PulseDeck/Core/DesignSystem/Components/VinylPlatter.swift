import SwiftUI

/// A record on a platter. The vinyl turns at 33⅓ rpm with the deck's playhead (so it
/// stops dead on pause and spins back on a seek), the light sheen stays fixed like a real
/// reflection. Touching the record holds it; circular drags scratch through `onJog`.
struct VinylPlatter: View {
    let deckID: DeckID
    let artworkURL: URL?
    let seed: String
    let position: TimeInterval
    let isPlaying: Bool
    let loadState: DeckLoadState
    let onJog: (Double) -> Void
    let onJogEnd: () -> Void
    let onTapEmpty: () -> Void

    @State private var lastAngle: Double?

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let rotation = (position / DeckController.secondsPerRevolution * 360).truncatingRemainder(dividingBy: 360)
            let tint = deckID.tint

            ZStack {
                // Platter rim with strobe dots that turn with the record.
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0x2A2A2E), Color(hex: 0x121214)], startPoint: .top, endPoint: .bottom))
                Circle()
                    .strokeBorder(LinearGradient(colors: [Theme.Palette.bevel, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                StrobeDots(count: 48, radius: size * 0.47, dotSize: size * 0.012)
                    .rotationEffect(.degrees(rotation))

                // The record.
                ZStack {
                    Circle().fill(Color(hex: 0x0B0B0C))
                    Grooves()
                        .padding(size * 0.06)
                    ArtworkView(url: artworkURL, size: size * 0.4, cornerRadius: size * 0.2, seed: seed)
                    Circle()
                        .fill(Theme.Palette.cream)
                        .frame(width: size * 0.035, height: size * 0.035)
                        .offset(y: -size * 0.15)
                    Circle()
                        .fill(Theme.Palette.canvas)
                        .overlay(Circle().strokeBorder(Theme.Palette.bevel))
                        .frame(width: size * 0.045, height: size * 0.045)
                }
                .padding(size * 0.055)
                .rotationEffect(.degrees(rotation))

                // Fixed light reflection — sells the spin.
                Circle()
                    .fill(AngularGradient(
                        colors: [.white.opacity(0), .white.opacity(0.09), .white.opacity(0), .white.opacity(0), .white.opacity(0.06), .white.opacity(0)],
                        center: .center, angle: .degrees(-30)
                    ))
                    .padding(size * 0.055)
                    .blendMode(.screen)
                    .allowsHitTesting(false)

                // Live ring / loading progress.
                Circle()
                    .trim(from: 0, to: ringFraction)
                    .stroke(tint.opacity(isPlaying || loadState.isLoading ? 0.95 : 0.22), style: StrokeStyle(lineWidth: size * 0.012, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(size * 0.006)
                    .animation(.easeOut(duration: 0.25), value: ringFraction)

                if loadState == .empty || isFailed {
                    emptyOverlay(size: size)
                } else if loadState.isLoading {
                    ProgressView()
                        .tint(Theme.Palette.cream)
                        .padding(10)
                        .background(Circle().fill(.black.opacity(0.55)))
                }
            }
            .frame(width: size, height: size)
            .position(center)
            .shadow(color: tint.opacity(isPlaying ? 0.22 : 0), radius: 18)
            .animation(.easeOut(duration: 0.4), value: isPlaying)
            .contentShape(Circle())
            .gesture(jogGesture(center: center), including: loadState == .ready ? .all : .subviews)
            .onTapGesture {
                if loadState == .empty || isFailed { onTapEmpty() }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(loadState == .empty ? "\(deckID.title), empty. Double-tap to add a song" : "\(deckID.title) record")
        .accessibilityHint(loadState == .empty ? "" : "Touch to hold the record, turn to scratch")
        .accessibilityAddTraits(loadState == .empty ? .isButton : [])
    }

    private var isFailed: Bool {
        if case .failed = loadState { return true }
        return false
    }

    private var ringFraction: CGFloat {
        if case .downloading(let progress) = loadState { return CGFloat(max(0.03, progress)) }
        return 1
    }

    private func emptyOverlay(size: CGFloat) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "plus")
                .font(.system(size: size * 0.11, weight: .bold))
            Text(isFailed ? "TRY AGAIN" : "ADD SONG")
                .font(Theme.Typography.badge(max(9, size * 0.055)))
                .tracking(1.5)
        }
        .foregroundStyle(Theme.Palette.ink)
        .frame(width: size * 0.42, height: size * 0.42)
        .background(Circle().fill(deckID.tint))
        .shadow(color: deckID.tint.opacity(0.45), radius: 14)
    }

    private func jogGesture(center: CGPoint) -> some Gesture {
        // Zero distance: the record stops the instant a finger lands on it, like vinyl.
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                guard loadState == .ready else { return }
                let angle = atan2(gesture.location.y - center.y, gesture.location.x - center.x) * 180 / .pi
                if let lastAngle {
                    var delta = angle - lastAngle
                    if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
                    onJog(delta)
                } else {
                    onJog(0)
                }
                lastAngle = angle
            }
            .onEnded { _ in
                lastAngle = nil
                onJogEnd()
            }
    }
}

private struct Grooves: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let maxRadius = min(size.width, size.height) / 2
            let minRadius = maxRadius * 0.46
            var radius = maxRadius
            var index = 0
            while radius > minRadius {
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                // A few wider "track gaps" like a real LP.
                let isGap = index % 9 == 8
                let opacity = isGap ? 0.0 : (index.isMultiple(of: 2) ? 0.055 : 0.03)
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)), lineWidth: 0.6)
                radius -= isGap ? 3.2 : 1.6
                index += 1
            }
        }
        .allowsHitTesting(false)
    }
}

private struct StrobeDots: View {
    let count: Int
    let radius: CGFloat
    let dotSize: CGFloat

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for index in 0..<count {
                let angle = Double(index) / Double(count) * 2 * .pi
                let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                let rect = CGRect(x: point.x - dotSize / 2, y: point.y - dotSize / 2, width: dotSize, height: dotSize)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(index.isMultiple(of: 4) ? 0.32 : 0.14)))
            }
        }
        .allowsHitTesting(false)
    }
}
