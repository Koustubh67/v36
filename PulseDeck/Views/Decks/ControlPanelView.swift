import SwiftUI

/// Tabbed control surface under the decks.
struct ControlPanelView: View {
    @Bindable var viewModel: DecksViewModel

    var body: some View {
        VStack(spacing: 14) {
            PanelTabs(selection: $viewModel.panel, panels: panels)
            Group {
                switch viewModel.panel {
                case .sounds: SoundsPanel(viewModel: viewModel)
                case .cues: CuesPanel(viewModel: viewModel)
                case .loops: LoopsPanel(viewModel: viewModel)
                case .fx: FXPanel(viewModel: viewModel)
                case .mixer: EQPanel(viewModel: viewModel)
                }
            }
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.panel)
    }

    private var panels: [DecksViewModel.Panel] {
        viewModel.soundPadsEnabled ? DecksViewModel.Panel.allCases : DecksViewModel.Panel.allCases.filter { $0 != .sounds }
    }
}

private struct PanelTabs: View {
    @Binding var selection: DecksViewModel.Panel
    let panels: [DecksViewModel.Panel]
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(panels) { panel in
                Button {
                    selection = panel
                } label: {
                    VStack(spacing: 6) {
                        Text(panel.title.uppercased())
                            .font(Theme.Typography.badge(11))
                            .tracking(1.4)
                            .foregroundStyle(selection == panel ? Theme.Palette.textPrimary : Theme.Palette.textTertiary)
                        ZStack {
                            Capsule().fill(Color.clear).frame(height: 3)
                            if selection == panel {
                                Capsule()
                                    .fill(Theme.Palette.cream)
                                    .frame(width: 22, height: 3)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: Theme.Metrics.minTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == panel ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selection)
    }
}

// MARK: - Sounds

private struct SoundsPanel: View {
    let viewModel: DecksViewModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(PadGroup.allCases) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle().fill(group.tint).frame(width: 6, height: 6)
                        Text(group.title).engraved(group.tint.opacity(0.9), size: 10)
                    }
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(PadSound.allCases.filter { $0.group == group }) { sound in
                            SoundPadButton(sound: sound) { viewModel.triggerPad(sound) }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Rhythm loops").engraved(Theme.Palette.textSecondary, size: 10)
                    Spacer()
                    Text("Follows \(Int(viewModel.mixer.loopBPM.rounded())) BPM").engraved(size: 9)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(PadLoop.allCases) { loop in
                        RhythmToggle(loop: loop, isOn: viewModel.isRhythmOn(loop)) { viewModel.toggleRhythm(loop) }
                    }
                }
            }

            VStack(spacing: 10) {
                LevelSlider(title: "Pads", value: viewModel.mixer.padLevel, tint: Theme.Palette.marigold) { viewModel.setPadLevel($0) }
                LevelSlider(title: "Loops", value: viewModel.mixer.loopLevel, tint: Theme.Palette.rani) { viewModel.setLoopLevel($0) }
            }
            Text("Tip: tap the pads on the beat — try Dha, Ge, Na, Tin over any Bollywood track.")
                .font(Theme.Typography.label(12))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .panel(padding: 14, corner: 20)
    }
}

/// Rubber pad that lights up in its group colour when hit.
private struct SoundPadButton: View {
    let sound: PadSound
    let action: () -> Void
    @State private var flash: Double = 0
    @State private var hits = 0

    var body: some View {
        let tint = sound.group.tint
        Button {
            action()
            hits += 1
            flash = 1
            withAnimation(.easeOut(duration: 0.5)) { flash = 0 }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: sound.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(flash > 0.5 ? Theme.Palette.ink : tint)
                Spacer(minLength: 4)
                Text(sound.title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(flash > 0.5 ? Theme.Palette.ink : Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.Palette.elevated)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint.opacity(flash)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Theme.Palette.bevel, tint.opacity(0.18)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: tint.opacity(flash * 0.6), radius: 14)
        }
        .buttonStyle(PadPressStyle())
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.8), trigger: hits)
        .accessibilityLabel("\(sound.title) pad")
    }
}

private struct PadPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

private struct RhythmToggle: View {
    let loop: PadLoop
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: loop.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isOn ? Theme.Palette.ink : Theme.Palette.rani)
                    .symbolEffect(.pulse, isActive: isOn)
                VStack(alignment: .leading, spacing: 1) {
                    Text(loop.title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isOn ? Theme.Palette.ink : Theme.Palette.textPrimary)
                        .lineLimit(1)
                    Text(loop.subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isOn ? Theme.Palette.ink.opacity(0.7) : Theme.Palette.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(isOn ? Theme.Palette.rani : Theme.Palette.elevated))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.Palette.bevel.opacity(isOn ? 0 : 1)))
            .shadow(color: Theme.Palette.rani.opacity(isOn ? 0.4 : 0), radius: 12)
        }
        .buttonStyle(PadPressStyle())
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityLabel(loop.title)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

private struct LevelSlider: View {
    let title: String
    let value: Double
    let tint: Color
    let onChange: (Double) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title).engraved(size: 9).frame(width: 44, alignment: .leading)
            Slider(value: Binding(get: { value }, set: onChange), in: 0...1)
                .tint(tint)
            Text("\(Int(value * 100))")
                .font(Theme.Typography.telemetry(11))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 28, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) volume")
    }
}

// MARK: - Cues

private struct CuesPanel: View {
    let viewModel: DecksViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                column(.a)
                column(.b)
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb.fill").foregroundStyle(Theme.Palette.marigold)
                Text("Tap an empty pad to mark a spot. Tap it again to jump there. Tap × (or hold) to clear it.")
                    .font(Theme.Typography.label(12))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .panel(padding: 14, corner: 20)
    }

    private func column(_ id: DeckID) -> some View {
        let deck = viewModel.deck(id)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Deck \(id.rawValue)").engraved(id.tint, size: 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(0..<viewModel.hotCueCount, id: \.self) { index in
                    HotCuePad(
                        index: index,
                        time: deck.hotCues[index],
                        tint: id.tint,
                        onTap: { viewModel.hotCue(id, index: index) },
                        onClear: { viewModel.clearHotCue(id, index: index) }
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct HotCuePad: View {
    let index: Int
    let time: TimeInterval?
    let tint: Color
    let onTap: () -> Void
    let onClear: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(index + 1)")
                        .font(Theme.Typography.title(16))
                    Text(time.map(\.clockText) ?? "SET")
                        .font(Theme.Typography.telemetry(10, weight: .bold))
                        .opacity(time == nil ? 0.6 : 1)
                }
                .foregroundStyle(time == nil ? Theme.Palette.ok : Theme.Palette.ink)
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(time == nil ? Theme.Palette.elevated : Theme.Palette.ok)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(time == nil ? Theme.Palette.ok.opacity(0.3) : .clear, lineWidth: 1)
                )
            }
            .buttonStyle(PadPressStyle())
            // Long-press menu (never also fires the tap, unlike a raw long-press gesture).
            .contextMenu {
                if time != nil {
                    Button(role: .destructive, action: onClear) {
                        Label("Clear cue \(index + 1)", systemImage: "xmark.circle")
                    }
                }
            }
            .accessibilityLabel(time == nil ? "Hot cue \(index + 1), empty. Double-tap to set" : "Hot cue \(index + 1) at \(time?.clockText ?? ""). Double-tap to jump")
            .accessibilityAction(named: "Clear") { onClear() }

            if time != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Theme.Palette.ok)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Theme.Palette.ink))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: 6, y: -6)
                .accessibilityLabel("Clear hot cue \(index + 1)")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: time == nil)
        .sensoryFeedback(.impact(weight: .light), trigger: time == nil)
    }
}

// MARK: - Loops

private struct LoopsPanel: View {
    let viewModel: DecksViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                column(.a)
                column(.b)
            }
            Text("Repeat the last few beats — great for building up before a drop. Tap again to let go.")
                .font(Theme.Typography.label(12))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .panel(padding: 14, corner: 20)
    }

    private func column(_ id: DeckID) -> some View {
        let deck = viewModel.deck(id)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Deck \(id.rawValue)").engraved(id.tint, size: 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(viewModel.loopSizes, id: \.self) { beats in
                    let isActive = deck.activeLoopBeats == beats
                    Button {
                        viewModel.toggleLoop(id, beats: beats)
                    } label: {
                        VStack(spacing: 1) {
                            Text("\(Int(beats))")
                                .font(Theme.Typography.title(16))
                            Text(beats == 1 ? "BEAT" : "BEATS")
                                .font(Theme.Typography.badge(8))
                        }
                    }
                    .buttonStyle(KeyButtonStyle(tint: id.tint, isLit: isActive, height: 54, corner: 14))
                    .disabled(!deck.isReady)
                    .accessibilityLabel("Loop \(Int(beats)) beats")
                    .accessibilityValue(isActive ? "On" : "Off")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - FX

private struct FXPanel: View {
    let viewModel: DecksViewModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            column(.a)
            column(.b)
        }
        .panel(padding: 14, corner: 20)
    }

    private func column(_ id: DeckID) -> some View {
        let deck = viewModel.deck(id)
        return VStack(spacing: 10) {
            Text("Deck \(id.rawValue)").engraved(id.tint, size: 10).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Button("ECHO") { viewModel.toggleEcho(id) }
                    .buttonStyle(KeyButtonStyle(tint: Theme.Palette.mint, isLit: deck.echoOn, height: 46))
                Button("VERB") { viewModel.toggleReverb(id) }
                    .buttonStyle(KeyButtonStyle(tint: Theme.Palette.mint, isLit: deck.reverbOn, height: 46))
            }
            KnobView(label: "Filter", value: deck.filter, tint: Theme.Palette.mint, size: 50) { viewModel.setFilter(id, value: $0) }
            Text("Left = muffled · Right = thin")
                .font(Theme.Typography.label(11))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - EQ / mixer

private struct EQPanel: View {
    let viewModel: DecksViewModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            column(.a)
            Rectangle().fill(Theme.Palette.hairline).frame(width: 1)
            column(.b)
        }
        .panel(padding: 14, corner: 20)
    }

    private func column(_ id: DeckID) -> some View {
        let deck = viewModel.deck(id)
        let range = viewModel.sliderRange(for: id)
        return VStack(spacing: 12) {
            Text("Deck \(id.rawValue)").engraved(id.tint, size: 10).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(DeckController.EQBand.allCases, id: \.self) { band in
                    KnobView(label: band.title, value: deck.eqValue(band), tint: id.tint, size: 34) { viewModel.setEQ(id, band: band, value: $0) }
                        .frame(maxWidth: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Volume").engraved(size: 8)
                Slider(value: Binding(get: { deck.volume }, set: { viewModel.setVolume(id, value: $0) }), in: 0...1)
                    .tint(id.tint)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tempo").engraved(size: 8)
                    Spacer()
                    Text(deck.tempoPercent.signedPercentText)
                        .font(Theme.Typography.telemetry(10))
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                Slider(value: Binding(get: { deck.tempoPercent }, set: { viewModel.setTempo(id, percent: $0) }), in: -range...range)
                    .tint(id.tint)
            }
            Button {
                viewModel.toggleKeyLock(id)
            } label: {
                Label("Key lock", systemImage: deck.keyLock ? "lock.fill" : "lock.open")
                    .font(.system(size: 12, weight: .bold))
            }
            .buttonStyle(KeyButtonStyle(tint: id.tint, isLit: deck.keyLock, height: 36, corner: 10))
            .accessibilityHint("Keeps the singer's pitch the same when you change tempo")
        }
        .frame(maxWidth: .infinity)
    }
}
