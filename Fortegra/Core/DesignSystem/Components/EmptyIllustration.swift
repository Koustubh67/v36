import SwiftUI

/// Hand-drawn (vector) scenes for empty screens, in the app's own palette — no bundled
/// images, crisp at any size, and gently animated so empty never feels dead.
enum EmptyArt {
    /// A folder with a record sliding out — empty folders.
    case folder
    /// A record with a "+" badge — My Music before anything is imported.
    case music
    /// A magnifier over a flat waveform — no search results.
    case search
    /// A record with a broken signal — couldn't load.
    case offline

    var tint: Color {
        switch self {
        case .folder: Theme.Palette.rani
        case .music: Theme.Palette.mint
        case .search: Theme.Palette.deckA
        case .offline: Theme.Palette.deckB
        }
    }
}

struct EmptyIllustration: View {
    let art: EmptyArt
    @State private var animate = false

    var body: some View {
        let tint = art.tint
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [tint.opacity(0.26), tint.opacity(0)], center: .center, startRadius: 6, endRadius: 96))
                .frame(width: 200, height: 200)
            scene(tint: tint)
        }
        .frame(width: 200, height: 150)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { animate = true }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func scene(tint: Color) -> some View {
        switch art {
        case .folder:
            ZStack {
                FolderShape()
                    .fill(LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.25)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 128, height: 96)
                    .offset(y: 8)
                MiniRecord(label: Theme.Palette.marigold, size: 78)
                    .rotationEffect(.degrees(animate ? 40 : -10))
                    .offset(x: 18, y: animate ? -26 : -16)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 136, height: 70)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(.white.opacity(0.18))
                    )
                    .overlay(alignment: .center) {
                        Capsule().fill(.white.opacity(0.35)).frame(width: 34, height: 5)
                    }
                    .offset(y: 30)
                Sparkle(color: Theme.Palette.cream, size: 10)
                    .offset(x: -64, y: animate ? -44 : -36)
                Sparkle(color: Theme.Palette.marigold, size: 7)
                    .offset(x: 70, y: animate ? -2 : -10)
            }
        case .music:
            ZStack {
                MiniRecord(label: tint, size: 112)
                    .rotationEffect(.degrees(animate ? 24 : -24))
                Circle()
                    .fill(tint)
                    .frame(width: 38, height: 38)
                    .overlay(Image(systemName: "plus").font(.system(size: 18, weight: .heavy)).foregroundStyle(Theme.Palette.ink))
                    .shadow(color: tint.opacity(0.5), radius: 10)
                    .offset(x: 44, y: 38)
                    .scaleEffect(animate ? 1.04 : 0.96)
                Image(systemName: "music.note")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.Palette.cream)
                    .offset(x: -62, y: animate ? -40 : -30)
                Image(systemName: "music.quarternote.3")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.Palette.marigold)
                    .offset(x: 64, y: animate ? -46 : -38)
            }
        case .search:
            ZStack {
                HStack(spacing: 4) {
                    ForEach(0..<15, id: \.self) { index in
                        Capsule()
                            .fill(Theme.Palette.textTertiary.opacity(0.6))
                            .frame(width: 4, height: index % 4 == 0 ? 10 : 6)
                    }
                }
                .offset(y: 30)
                Circle()
                    .strokeBorder(tint, lineWidth: 8)
                    .background(Circle().fill(tint.opacity(0.12)))
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "questionmark")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(Theme.Palette.cream)
                    )
                    .overlay(alignment: .bottomTrailing) {
                        Capsule()
                            .fill(tint)
                            .frame(width: 34, height: 10)
                            .rotationEffect(.degrees(45))
                            .offset(x: 18, y: 18)
                    }
                    .offset(x: animate ? 10 : -10, y: -10)
            }
        case .offline:
            ZStack {
                MiniRecord(label: tint, size: 104)
                    .opacity(0.9)
                Circle()
                    .fill(Theme.Palette.elevated)
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(tint.opacity(0.6), lineWidth: 1.5))
                    .overlay(Image(systemName: "wifi.slash").font(.system(size: 18, weight: .bold)).foregroundStyle(tint))
                    .offset(x: 42, y: 36)
                    .scaleEffect(animate ? 1.05 : 0.95)
            }
        }
    }
}

/// A small vinyl record: grooves, coloured label, spindle.
private struct MiniRecord: View {
    let label: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0x17120D))
            ForEach(1..<5, id: \.self) { ring in
                Circle()
                    .strokeBorder(.white.opacity(0.06), lineWidth: 1)
                    .padding(size * 0.06 * CGFloat(ring))
            }
            Circle()
                .fill(LinearGradient(colors: [label, label.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.36, height: size * 0.36)
            Circle().fill(Theme.Palette.cream).frame(width: size * 0.05, height: size * 0.05).offset(y: -size * 0.11)
            Circle().fill(Theme.Palette.canvas).frame(width: size * 0.06, height: size * 0.06)
            Circle()
                .fill(AngularGradient(colors: [.white.opacity(0), .white.opacity(0.12), .white.opacity(0)], center: .center))
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.white.opacity(0.1)))
        .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
    }
}

/// Folder back with a tab, drawn as one path.
private struct FolderShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 14
        let tabWidth = rect.width * 0.42
        let tabHeight: CGFloat = 14
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + tabWidth - 10, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + tabWidth + 6, y: rect.minY + tabHeight), control: CGPoint(x: rect.minX + tabWidth, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY + tabHeight))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + tabHeight + radius), control: CGPoint(x: rect.maxX, y: rect.minY + tabHeight))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct Sparkle: View {
    let color: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: "sparkle")
            .font(.system(size: size * 1.6, weight: .bold))
            .foregroundStyle(color)
    }
}

/// Fades content out under the status bar so scrolled text never collides with the clock.
struct StatusBarScrim: View {
    var body: some View {
        GeometryReader { proxy in
            LinearGradient(stops: [
                .init(color: Theme.Palette.canvas, location: 0),
                .init(color: Theme.Palette.canvas.opacity(0.9), location: 0.6),
                .init(color: Theme.Palette.canvas.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(width: proxy.size.width, height: proxy.safeAreaInsets.top + 18)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
