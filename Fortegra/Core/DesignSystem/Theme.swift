import SwiftUI

/// Fortegra design language: matte studio hardware. Warm brown surfaces, cream type, gold actions,
/// colour only where something is live (a playing deck, a lit pad). Static cards never
/// glow — light means "this is doing something right now".
enum Theme {
    enum Palette {
        // Backgrounds
        static let canvas = Color(hex: 0x17120D)       // bg-primary
        static let sunken = Color(hex: 0x0E0A07)       // waveform wells, inset tracks
        static let surface = Color(hex: 0x24170D)      // bg-secondary, panels
        static let elevated = Color(hex: 0x35200F)     // bg-card, pads, keys, raised controls
        static let pressed = Color(hex: 0x4D3216)
        static let border = Color(hex: 0x79501D)
        static let hairline = border.opacity(0.5)
        static let bevel = border.opacity(0.85)        // 1px top highlight on raised parts

        // Brand
        static let action = Color(hex: 0xFFC928)       // royal gold, primary actions
        static let cream = Color(hex: 0xFFF3D1)        // primary type
        static let deckA = Color(hex: 0xFFE88A)        // accent gold
        static let deckB = Color(hex: 0xFF7A1A)        // tiger orange
        static let marigold = Color(hex: 0xFFC928)     // tabla pads
        static let rani = Color(hex: 0xD71920)         // primary red: desi pads, brand spark
        static let mint = Color(hex: 0xD99A00)         // accent bronze: FX pads

        // Status
        static let ok = Color(hex: 0x3DDC84)
        static let warn = Color(hex: 0xFFB547)
        static let locked = Color(hex: 0xD6B88B)
        static let danger = Color(hex: 0xFF5A4E)

        // Text
        static let textPrimary = cream
        static let textSecondary = Color(hex: 0xD6B88B)
        static let textTertiary = textSecondary.opacity(0.7)
        static let ink = Color(hex: 0x241400)          // text on gold / lit pads

        static let goldGradient = LinearGradient(colors: [Color(hex: 0xFFE88A), Color(hex: 0xFFC928), Color(hex: 0xD99A00)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    enum Metrics {
        static let gutter: CGFloat = 16
        static let corner: CGFloat = 22
        static let smallCorner: CGFloat = 12
        static let minTouch: CGFloat = 44
    }

    enum Typography {
        /// Wide, heavy display face (SF Pro Expanded) — the brand voice.
        static func display(_ size: CGFloat = 32) -> Font { .system(size: size, weight: .heavy).width(.expanded) }
        static func title(_ size: CGFloat = 20) -> Font { .system(size: size, weight: .bold).width(.expanded) }
        static func headline(_ size: CGFloat = 16) -> Font { .system(size: size, weight: .semibold) }
        static func body(_ size: CGFloat = 15) -> Font { .system(size: size, weight: .regular) }
        static func label(_ size: CGFloat = 13) -> Font { .system(size: size, weight: .medium) }
        /// Hardware readouts: BPM, timers, pitch. SF Mono so digits never jitter.
        static func telemetry(_ size: CGFloat = 13, weight: Font.Weight = .semibold) -> Font {
            .system(size: size, weight: weight, design: .monospaced)
        }
        /// Tiny uppercase engraving used for control captions ("PITCH", "HI").
        static func badge(_ size: CGFloat = 9) -> Font { .system(size: size, weight: .bold, design: .monospaced) }
    }
}

extension DeckID {
    var tint: Color { self == .a ? Theme.Palette.deckA : Theme.Palette.deckB }
}

extension PadGroup {
    var tint: Color {
        switch self {
        case .tabla: Theme.Palette.marigold
        case .desi: Theme.Palette.rani
        case .drums: Theme.Palette.cream
        case .fx: Theme.Palette.mint
        }
    }
}

// MARK: - Surfaces

/// A machined panel: flat fill, hairline edge and a 1px top bevel — no glow.
struct PanelModifier: ViewModifier {
    var padding: CGFloat = 16
    var corner: CGFloat = Theme.Metrics.corner
    var fill: Color = Theme.Palette.surface

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [Theme.Palette.bevel, Theme.Palette.hairline, Theme.Palette.hairline.opacity(0.3)], startPoint: .top, endPoint: .bottom),
                                lineWidth: 1
                            )
                    )
            )
    }
}

extension View {
    func panel(padding: CGFloat = 16, corner: CGFloat = Theme.Metrics.corner, fill: Color = Theme.Palette.surface) -> some View {
        modifier(PanelModifier(padding: padding, corner: corner, fill: fill))
    }

    /// Engraved caption style: tiny mono uppercase with generous tracking.
    func engraved(_ color: Color = Theme.Palette.textTertiary, size: CGFloat = 9) -> some View {
        font(Theme.Typography.badge(size)).tracking(1.4).foregroundStyle(color).textCase(.uppercase)
    }
}
