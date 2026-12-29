import SwiftUI

/// One deck: label + tempo, the spinning record, song info, transport and sync.
struct DeckColumnView: View {
    let deck: DeckController
    let viewModel: DecksViewModel

    var body: some View {
        let tint = deck.id.tint
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(deck.id.rawValue)
                    .font(Theme.Typography.display(22))
                    .foregroundStyle(tint)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(deck.effectiveBPM.map { String(format: "%.1f", $0) } ?? "—")
                        .font(Theme.Typography.telemetry(15, weight: .bold))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text(deck.track?.musicalKey ?? "BPM")
                        .engraved(size: 8)
                        .lineLimit(1)
                }
            }

            VinylPlatter(
                deckID: deck.id,
                artworkURL: deck.track?.artworkURL,
                seed: deck.track?.id ?? deck.id.rawValue,
                position: deck.position,
                isPlaying: deck.showsPlaying,
                loadState: deck.loadState,
                onJog: { viewModel.jog(deck.id, degrees: $0) },
                onJogEnd: { viewModel.endJog(deck.id) },
                onTapEmpty: { viewModel.chooseSong(for: deck.id) }
            )

            songInfo

            OverviewStrip(overview: deck.overview, progress: deck.progress, tint: tint) { fraction in
                viewModel.seek(deck.id, fraction: fraction)
            }
            .frame(height: 12)
            .opacity(deck.isReady ? 1 : 0.3)
            .disabled(!deck.isReady)

            HStack(spacing: 8) {
                Button("CUE") { viewModel.cue(deck.id) }
                    .buttonStyle(KeyButtonStyle(tint: Theme.Palette.cream, height: 46))
                    .disabled(!deck.isReady)
                    .accessibilityLabel("Cue \(deck.id.title)")
                Button {
                    viewModel.togglePlay(deck.id)
                } label: {
                    Image(systemName: deck.showsPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .bold))
                }
                .buttonStyle(KeyButtonStyle(tint: tint, isLit: deck.showsPlaying, height: 46))
                .sensoryFeedback(.impact(weight: .medium), trigger: deck.showsPlaying)
                .accessibilityLabel(deck.showsPlaying ? "Pause \(deck.id.title)" : "Play \(deck.id.title)")
            }

            HStack(spacing: 8) {
                Button("SYNC") { viewModel.sync(deck.id) }
                    .buttonStyle(KeyButtonStyle(tint: tint, height: 34, corner: 10))
                    .disabled(!deck.isReady)
                    .accessibilityHint("Matches this song's speed to the other deck")
                Button {
                    viewModel.resetTempo(deck.id)
                } label: {
                    Text(deck.tempoPercent.signedPercentText)
                        .font(Theme.Typography.telemetry(11, weight: .bold))
                        .foregroundStyle(deck.tempoPercent == 0 ? Theme.Palette.textTertiary : tint)
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tempo \(deck.tempoPercent.signedPercentText). Double-tap to reset")
            }
        }
        .panel(padding: 12, corner: 20, fill: Theme.Palette.surface.opacity(0.92))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(tint.opacity(deck.showsPlaying ? 0.55 : 0), lineWidth: 1)
                .animation(.easeOut(duration: 0.3), value: deck.showsPlaying)
        )
    }

    @ViewBuilder
    private var songInfo: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let track = deck.track {
                Text(track.title)
                    .font(Theme.Typography.headline(14))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                Text(statusLine(for: track))
                    .font(Theme.Typography.label(12))
                    .foregroundStyle(isFailed ? Theme.Palette.danger : Theme.Palette.textSecondary)
                    .lineLimit(1)
            } else {
                Text("Empty deck")
                    .font(Theme.Typography.headline(14))
                    .foregroundStyle(Theme.Palette.textSecondary)
                Text("Tap + to add a song")
                    .font(Theme.Typography.label(12))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 36, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { viewModel.chooseSong(for: deck.id) }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Double-tap to choose a different song")
    }

    private var isFailed: Bool {
        if case .failed = deck.loadState { return true }
        return false
    }

    private func statusLine(for track: Track) -> String {
        if let next = deck.upNext {
            let percent = Int((deck.upNextProgress * 100).rounded())
            return percent > 0 && percent < 100 ? "Next: \(next.title) · \(percent)%" : "Next: \(next.title)"
        }
        if let status = deck.loadState.statusText { return status }
        return track.artist
    }
}

/// The bridge between the decks: level meters, how much of each deck the crowd hears,
/// and the crossfader.
struct CenterConsoleView: View {
    let viewModel: DecksViewModel

    var body: some View {
        let mixer = viewModel.mixer
        let gains = MixerEngine.crossfadeGains(for: mixer.crossfader)
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                LevelMeter(level: mixer.deckA.level, tint: Theme.Palette.deckA, segments: 10, axis: .horizontal)
                    .frame(height: 6)
                MixBalance(shareA: gains.a * gains.a, shareB: gains.b * gains.b)
                LevelMeter(level: mixer.deckB.level, tint: Theme.Palette.deckB, segments: 10, axis: .horizontal)
                    .frame(height: 6)
                    .scaleEffect(x: -1, y: 1)
            }
            CrossfaderView(value: mixer.crossfader) { value in
                viewModel.setCrossfader(value)
            }
        }
        .panel(padding: 14, corner: 20)
    }
}

/// "70 · MIX · 30" — the share of each deck in the output (constant-power, sums to 100).
private struct MixBalance: View {
    let shareA: Double
    let shareB: Double

    var body: some View {
        HStack(spacing: 8) {
            Text("\(Int((shareA * 100).rounded()))")
                .foregroundStyle(Theme.Palette.deckA.opacity(0.35 + 0.65 * shareA))
                .frame(minWidth: 26, alignment: .trailing)
            Text("MIX")
                .foregroundStyle(Theme.Palette.textTertiary)
                .tracking(1.6)
            Text("\(Int((shareB * 100).rounded()))")
                .foregroundStyle(Theme.Palette.deckB.opacity(0.35 + 0.65 * shareB))
                .frame(minWidth: 26, alignment: .leading)
        }
        .font(Theme.Typography.telemetry(12))
        .monospacedDigit()
        .contentTransition(.numericText())
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(Theme.Palette.sunken))
        .overlay(Capsule().strokeBorder(Theme.Palette.hairline))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mix: \(Int((shareA * 100).rounded())) percent A, \(Int((shareB * 100).rounded())) percent B")
    }
}
