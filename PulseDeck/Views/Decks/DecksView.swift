import SwiftUI

/// Home screen. Top to bottom: header → scrolling waveforms → the two decks → the centre
/// console (meters, mix balance, crossfader) → tabbed controls.
struct DecksView: View {
    @State private var viewModel: DecksViewModel
    let makePicker: (DeckID) -> ExploreViewModel
    let makeSave: () -> SaveToFolderViewModel
    var maintenanceMessage: String?
    var isCloudLive = false

    init(viewModel: DecksViewModel, makePicker: @escaping (DeckID) -> ExploreViewModel, makeSave: @escaping () -> SaveToFolderViewModel, maintenanceMessage: String?, isCloudLive: Bool) {
        _viewModel = State(initialValue: viewModel)
        self.makePicker = makePicker
        self.makeSave = makeSave
        self.maintenanceMessage = maintenanceMessage
        self.isCloudLive = isCloudLive
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.Palette.canvas.ignoresSafeArea()
            AmbientBackdrop(mixer: viewModel.mixer)
            GrainOverlay().ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    header
                    if viewModel.showsGuideBanner {
                        GuideBanner(onOpen: viewModel.presentGuide, onDismiss: viewModel.dismissGuideBanner)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if let maintenanceMessage {
                        BannerView(text: maintenanceMessage, icon: "wrench.and.screwdriver.fill")
                    }
                    WaveformPanel(mixer: viewModel.mixer)
                    HStack(alignment: .top, spacing: 10) {
                        DeckColumnView(deck: viewModel.deck(.a), viewModel: viewModel)
                        DeckColumnView(deck: viewModel.deck(.b), viewModel: viewModel)
                    }
                    CenterConsoleView(viewModel: viewModel)
                    ControlPanelView(viewModel: viewModel)
                }
                .padding(.horizontal, Theme.Metrics.gutter)
                .padding(.bottom, 28)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: viewModel.showsGuideBanner)
            }
            .scrollIndicators(.hidden)

            StatusBarScrim()
        }
        .onAppear { viewModel.onAppear() }
        #if DEBUG
        .task {
            guard let deck = DebugAutomation.openPicker else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            viewModel.chooseSong(for: deck)
        }
        #endif
        .sheet(item: $viewModel.pickerTarget) { target in
            TrackPickerSheet(deck: target, viewModel: makePicker(target)) { track in
                viewModel.load(track, into: target)
            }
        }
        .sheet(isPresented: $viewModel.isSavePresented) {
            SaveToFolderSheet(viewModel: makeSave())
        }
        .sheet(isPresented: $viewModel.isGuidePresented) {
            HowToMixSheet()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            PulseDeckLogo(size: 30, isAnimating: viewModel.mixer.isAnythingPlaying)
            VStack(alignment: .leading, spacing: 1) {
                Text("PulseDeck")
                    .font(Theme.Typography.title(17))
                    .foregroundStyle(Theme.Palette.textPrimary)
                BeatReadout(mixer: viewModel.mixer)
            }
            Spacer()
            HeaderIconButton(symbol: "questionmark", label: "How to mix") { viewModel.presentGuide() }
            Button {
                viewModel.presentSave()
            } label: {
                Label("Save", systemImage: "folder.badge.plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.Palette.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Capsule().fill(Theme.Palette.cream))
            }
            .buttonStyle(.plain)
            .opacity(viewModel.hasAnyTrack ? 1 : 0.45)
            .accessibilityLabel("Save mix to a folder")
        }
        .padding(.top, 6)
    }
}

// MARK: - Header bits

private struct HeaderIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Theme.Palette.elevated))
                .overlay(Circle().strokeBorder(Theme.Palette.hairline))
                .frame(width: Theme.Metrics.minTouch, height: Theme.Metrics.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Master tempo with a dot that flashes on every beat of the on-air deck.
private struct BeatReadout: View {
    let mixer: MixerEngine

    var body: some View {
        let live = mixer.liveDeck
        let bpm = mixer.masterBPM
        let beatPhase = bpm.map { (live.position * $0 / 60).truncatingRemainder(dividingBy: 1) } ?? 1
        let onBeat = live.isPlaying && beatPhase < 0.18
        HStack(spacing: 6) {
            Circle()
                .fill(onBeat ? live.id.tint : Theme.Palette.textTertiary.opacity(0.4))
                .frame(width: 6, height: 6)
                .shadow(color: onBeat ? live.id.tint : .clear, radius: 4)
            Text(bpm.map { String(format: "%.1f BPM", $0) } ?? "— BPM")
                .font(Theme.Typography.telemetry(11, weight: .semibold))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bpm.map { "Tempo \(Int($0.rounded())) beats per minute" } ?? "No tempo")
    }
}

private struct GuideBanner: View {
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("🎧")
                .font(.system(size: 26))
            VStack(alignment: .leading, spacing: 2) {
                Text("New to DJing?")
                    .font(Theme.Typography.headline(15))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("Learn to mix two songs in 30 seconds.")
                    .font(Theme.Typography.label(13))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer(minLength: 4)
            Button("Show me", action: onOpen)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.Palette.ink)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(Theme.Palette.marigold))
                .buttonStyle(.plain)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss tip")
        }
        .panel(padding: 12, corner: 18)
    }
}

// MARK: - Backdrop

/// Blurred cover art of whatever is on air, cross-fading between decks with the fader.
private struct AmbientBackdrop: View {
    let mixer: MixerEngine

    var body: some View {
        let gains = MixerEngine.crossfadeGains(for: mixer.crossfader)
        // Color.clear takes exactly the offered size; the art lives in an overlay so a
        // scaled-to-fill cover can never widen the screen's layout.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 460)
            .overlay {
                ZStack {
                    art(mixer.deckA.track?.artworkURL, opacity: mixer.deckA.track == nil ? 0 : gains.a)
                    art(mixer.deckB.track?.artworkURL, opacity: mixer.deckB.track == nil ? 0 : gains.b)
                    LinearGradient(colors: [Theme.Palette.canvas.opacity(0.35), Theme.Palette.canvas], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipped()
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.easeInOut(duration: 0.6), value: mixer.deckA.track?.id)
        .animation(.easeInOut(duration: 0.6), value: mixer.deckB.track?.id)
    }

    private func art(_ url: URL?, opacity: Double) -> some View {
        Color.clear
            .overlay {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            }
            .clipped()
            .blur(radius: 60)
        .saturation(1.3)
        .opacity(0.55 * opacity)
    }
}

// MARK: - Waveforms

private struct WaveformPanel: View {
    let mixer: MixerEngine

    var body: some View {
        VStack(spacing: 6) {
            row(mixer.deckA)
            row(mixer.deckB)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.Palette.sunken.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.Palette.hairline))
    }

    private func row(_ deck: DeckController) -> some View {
        ZStack(alignment: .topLeading) {
            ScrollingWaveform(
                peaks: deck.peaks,
                position: deck.position,
                duration: deck.duration,
                tint: deck.id.tint,
                hotCues: deck.hotCues
            )
            .frame(height: 42)
            HStack(spacing: 6) {
                Text(deck.id.rawValue)
                    .font(Theme.Typography.badge(9))
                    .foregroundStyle(Theme.Palette.ink)
                    .frame(width: 14, height: 14)
                    .background(RoundedRectangle(cornerRadius: 3).fill(deck.id.tint))
                Spacer()
                if deck.track != nil {
                    Text("-" + deck.remaining.clockText)
                        .font(Theme.Typography.telemetry(10, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .padding(.horizontal, 4)
                        .background(Theme.Palette.sunken.opacity(0.7))
                }
            }
        }
    }
}
