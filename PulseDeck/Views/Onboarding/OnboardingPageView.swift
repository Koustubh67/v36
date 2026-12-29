import SwiftUI

extension OnboardingPage.Accent {
    var color: Color {
        switch self {
        case .deckA: Theme.Palette.deckA
        case .marigold: Theme.Palette.marigold
        case .rani: Theme.Palette.rani
        }
    }
}

struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeroView(hero: page.hero)
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .padding(.top, 8)

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 14) {
                Text(page.eyebrow)
                    .font(Theme.Typography.badge(11))
                    .tracking(2.4)
                    .foregroundStyle(page.accent.color)
                Text(page.title)
                    .font(Theme.Typography.display(36))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineSpacing(-4)
                    .fixedSize(horizontal: false, vertical: true)
                Text(page.message)
                    .font(Theme.Typography.body(16))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(page.highlights, id: \.self) { highlight in
                        HStack(spacing: 10) {
                            Rectangle()
                                .fill(page.accent.color)
                                .frame(width: 10, height: 2)
                            Text(highlight)
                                .font(Theme.Typography.label(14))
                                .foregroundStyle(Theme.Palette.textPrimary)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 28)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 12)
        }
    }
}

/// Animated illustration per page — real components, not stock art.
struct OnboardingHeroView: View {
    let hero: OnboardingPage.Hero

    var body: some View {
        switch hero {
        case .decks: DecksHero()
        case .pads: PadsHero()
        case .folders: FoldersHero()
        }
    }
}

private struct DecksHero: View {
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let fader = sin(elapsed * 0.9) * 0.85
            VStack(spacing: 22) {
                HStack(spacing: 18) {
                    record(.a, position: elapsed, playing: true)
                    record(.b, position: elapsed * 0.97 + 0.6, playing: true)
                }
                CrossfaderView(value: fader, isEnabled: false) { _ in }
                    .padding(.horizontal, 40)
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 24)
        .accessibilityHidden(true)
    }

    private func record(_ id: DeckID, position: TimeInterval, playing: Bool) -> some View {
        VinylPlatter(
            deckID: id,
            artworkURL: nil,
            seed: id == .a ? "onboarding-a" : "onboarding-b-mix",
            position: position,
            isPlaying: playing,
            loadState: .ready,
            onJog: { _ in },
            onJogEnd: {},
            onTapEmpty: {}
        )
        .frame(width: 150, height: 150)
        .allowsHitTesting(false)
    }
}

private struct PadsHero: View {
    private let pads: [PadSound] = [.tablaDha, .tablaGe, .tablaNa, .tablaTin, .dhol, .dholTilli, .ghungroo, .airHorn]
    /// Keherwa-ish lighting order so the grid "plays" a groove.
    private let sequence = [0, 1, 2, 3, 2, 5, 4, 2, 0, 6, 2, 3, 2, 5, 4, 7]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let beat = context.date.timeIntervalSinceReferenceDate * 3.2
            let step = Int(beat) % sequence.count
            let lit = sequence[step]
            let fade = 1 - (beat - beat.rounded(.down))
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(74), spacing: 12), count: 4), spacing: 12) {
                ForEach(Array(pads.enumerated()), id: \.offset) { index, sound in
                    let intensity = index == lit ? fade : 0
                    VStack(alignment: .leading, spacing: 0) {
                        Image(systemName: sound.symbol)
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                        Text(sound.title)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(intensity > 0.5 ? Theme.Palette.ink : sound.group.tint)
                    .padding(10)
                    .frame(width: 74, height: 74, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Theme.Palette.elevated)
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(sound.group.tint.opacity(intensity)))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.Palette.bevel))
                    .shadow(color: sound.group.tint.opacity(intensity * 0.6), radius: 16)
                    .scaleEffect(1 - intensity * 0.05)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct FoldersHero: View {
    @State private var appeared = false
    private let folders: [(emoji: String, name: String, color: Int, detail: String)] = [
        ("🎉", "Party", 0, "12 mixes"),
        ("❤️", "Love", 0, "8 songs"),
        ("💪", "Workout", 1, "5 mixes"),
    ]

    var body: some View {
        ZStack {
            ForEach(Array(folders.enumerated()), id: \.offset) { index, folder in
                let tint = Color(hex: FolderStyle.palette[folder.color])
                HStack(spacing: 14) {
                    Text(folder.emoji).font(.system(size: 34))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(folder.name)
                            .font(Theme.Typography.title(18))
                            .foregroundStyle(Theme.Palette.textPrimary)
                        Text(folder.detail)
                            .font(Theme.Typography.label(13))
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                    Spacer()
                    NowPlayingBars(isAnimating: index == 0, tint: tint, height: 18)
                }
                .padding(18)
                .frame(width: 280)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(0.35), Theme.Palette.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(tint.opacity(0.3)))
                .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
                .rotationEffect(.degrees(appeared ? Double(index - 1) * -6 : 0))
                .offset(y: appeared ? CGFloat(index) * 70 - 70 : 0)
                .zIndex(Double(folders.count - index))
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7).delay(0.15)) { appeared = true }
        }
        .onDisappear { appeared = false }
        .accessibilityHidden(true)
    }
}
