import SwiftUI

/// Segmented LED meter driven by a deck's real output level (0…1, dB-scaled).
struct LevelMeter: View {
    let level: Double
    let tint: Color
    var segments = 12
    var axis: Axis = .vertical

    var body: some View {
        let lit = Int((min(max(level, 0), 1) * Double(segments)).rounded())
        let layout = axis == .vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        layout {
            ForEach(0..<segments, id: \.self) { slot in
                // Vertical meters fill bottom-up; horizontal fill left-to-right.
                let index = axis == .vertical ? segments - 1 - slot : slot
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(color(for: index).opacity(index < lit ? 1 : 0.1))
            }
        }
        .animation(.linear(duration: 0.06), value: lit)
        .accessibilityHidden(true)
    }

    private func color(for index: Int) -> Color {
        if index >= segments - 1 { return Theme.Palette.danger }
        if index >= segments - 3 { return Theme.Palette.cream }
        return tint
    }
}
