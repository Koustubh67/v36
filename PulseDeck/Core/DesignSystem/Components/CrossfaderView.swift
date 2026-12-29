import SwiftUI

/// Horizontal crossfader, −1 (Deck A) … +1 (Deck B). Machined cap, engraved scale, a
/// centre detent with a haptic click, and A/B labels that brighten with each side's level.
struct CrossfaderView: View {
    let value: Double
    var isEnabled = true
    let onChange: (Double) -> Void

    private let capWidth: CGFloat = 54

    var body: some View {
        HStack(spacing: 10) {
            sideLabel(.a, gain: MixerEngine.crossfadeGains(for: value).a)
            GeometryReader { proxy in
                let travel = max(1, proxy.size.width - capWidth)
                let x = CGFloat((value + 1) / 2) * travel
                ZStack(alignment: .leading) {
                    // Engraved scale.
                    HStack(spacing: 0) {
                        ForEach(0..<11, id: \.self) { index in
                            Rectangle()
                                .fill(Color.white.opacity(index == 5 ? 0.5 : 0.14))
                                .frame(width: 1, height: index == 5 ? 26 : (index.isMultiple(of: 5) ? 18 : 10))
                            if index < 10 { Spacer(minLength: 0) }
                        }
                    }
                    .padding(.horizontal, capWidth / 2)
                    // Slot.
                    Capsule()
                        .fill(Theme.Palette.sunken)
                        .overlay(Capsule().strokeBorder(Theme.Palette.hairline))
                        .frame(height: 6)
                        .padding(.horizontal, capWidth / 2 - 6)
                    // Cap.
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x3A3A3F), Color(hex: 0x1C1C1F)], startPoint: .top, endPoint: .bottom))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [.white.opacity(0.25), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                        )
                        .overlay(
                            HStack(spacing: 3) {
                                ForEach(0..<3, id: \.self) { _ in
                                    Capsule().fill(Color.black.opacity(0.45)).frame(width: 2, height: 22)
                                }
                            }
                        )
                        .overlay(Rectangle().fill(Theme.Palette.cream).frame(width: 2, height: 30))
                        .frame(width: capWidth, height: 40)
                        .shadow(color: .black.opacity(0.6), radius: 6, y: 3)
                        .offset(x: x)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard isEnabled else { return }
                            let raw = (gesture.location.x - capWidth / 2) / travel
                            var next = Double(min(max(raw, 0), 1)) * 2 - 1
                            if abs(next) < 0.05 { next = 0 } // centre detent
                            onChange(next)
                        }
                )
            }
            .frame(height: 48)
            sideLabel(.b, gain: MixerEngine.crossfadeGains(for: value).b)
        }
        .opacity(isEnabled ? 1 : 0.6)
        .sensoryFeedback(.impact(weight: .light), trigger: value == 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Crossfader")
        .accessibilityValue(value < -0.05 ? "Toward Deck A" : (value > 0.05 ? "Toward Deck B" : "Centre"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(value + 0.2, 1))
            case .decrement: onChange(max(value - 0.2, -1))
            @unknown default: break
            }
        }
    }

    private func sideLabel(_ id: DeckID, gain: Double) -> some View {
        Text(id.rawValue)
            .font(Theme.Typography.title(16))
            .foregroundStyle(id.tint.opacity(0.35 + 0.65 * gain))
            .frame(width: 18)
    }
}
