import SwiftUI

/// Zoomed waveform that scrolls past a fixed centre playhead, like a CDJ screen. Played
/// audio is dimmed, hot cues show as numbered flags.
struct ScrollingWaveform: View {
    let peaks: [Float]
    let position: TimeInterval
    let duration: TimeInterval
    let tint: Color
    var hotCues: [TimeInterval?] = []
    var binsPerSecond: Double = WaveformAnalyzer.binsPerSecond
    var windowSeconds: Double = 8

    var body: some View {
        Canvas { context, size in
            let midY = size.height / 2
            let centerX = size.width / 2
            let pointsPerSecond = size.width / windowSeconds

            // Centre line for orientation when nothing is loaded.
            if peaks.isEmpty {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: midY))
                line.addLine(to: CGPoint(x: size.width, y: midY))
                context.stroke(line, with: .color(.white.opacity(0.08)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            } else {
                let firstBin = max(0, Int(((position - windowSeconds / 2) * binsPerSecond).rounded(.down)))
                let lastBin = min(peaks.count - 1, Int(((position + windowSeconds / 2) * binsPerSecond).rounded(.up)))
                if firstBin <= lastBin {
                    let barWidth = max(1, pointsPerSecond / binsPerSecond * 0.62)
                    var played = Path()
                    var upcoming = Path()
                    for bin in firstBin...lastBin {
                        let time = Double(bin) / binsPerSecond
                        let x = centerX + (time - position) * pointsPerSecond
                        let amplitude = CGFloat(min(max(peaks[bin], 0), 1))
                        let height = max(1.5, amplitude * (size.height - 4))
                        let rect = CGRect(x: x - barWidth / 2, y: midY - height / 2, width: barWidth, height: height)
                        if x < centerX { played.addRoundedRect(in: rect, cornerSize: CGSize(width: 0.8, height: 0.8)) }
                        else { upcoming.addRoundedRect(in: rect, cornerSize: CGSize(width: 0.8, height: 0.8)) }
                    }
                    context.fill(played, with: .color(tint.opacity(0.32)))
                    context.fill(upcoming, with: .color(tint))
                }
            }

            // Hot cue flags.
            for (index, cue) in hotCues.enumerated() {
                guard let cue else { continue }
                let x = centerX + (cue - position) * pointsPerSecond
                guard x >= -10, x <= size.width + 10 else { continue }
                var marker = Path()
                marker.move(to: CGPoint(x: x, y: 0))
                marker.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(marker, with: .color(Theme.Palette.ok.opacity(0.9)), lineWidth: 1)
                let flag = CGRect(x: x, y: 0, width: 11, height: 11)
                context.fill(Path(roundedRect: flag, cornerRadius: 2), with: .color(Theme.Palette.ok))
                context.draw(
                    Text("\(index + 1)").font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundColor(Theme.Palette.ink),
                    at: CGPoint(x: x + 5.5, y: 5.5)
                )
            }

            // Fixed playhead.
            var head = Path()
            head.move(to: CGPoint(x: centerX, y: 0))
            head.addLine(to: CGPoint(x: centerX, y: size.height))
            context.stroke(head, with: .color(Theme.Palette.cream), lineWidth: 1.5)
            var notch = Path()
            notch.move(to: CGPoint(x: centerX - 4, y: 0))
            notch.addLine(to: CGPoint(x: centerX + 4, y: 0))
            notch.addLine(to: CGPoint(x: centerX, y: 5))
            notch.closeSubpath()
            context.fill(notch, with: .color(Theme.Palette.cream))
        }
        .accessibilityHidden(true)
    }
}

/// Whole-track overview bar; tap or drag to jump.
struct OverviewStrip: View {
    let overview: [Float]
    let progress: Double
    let tint: Color
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let count = max(overview.count, 1)
                let barWidth = size.width / CGFloat(count)
                let progressX = size.width * CGFloat(progress)
                for (index, value) in overview.enumerated() {
                    let x = CGFloat(index) * barWidth
                    let height = max(1, CGFloat(min(max(value, 0), 1)) * size.height)
                    let rect = CGRect(x: x, y: (size.height - height) / 2, width: max(0.6, barWidth - 0.6), height: height)
                    context.fill(Path(rect), with: .color(x < progressX ? tint.opacity(0.9) : Color.white.opacity(0.18)))
                }
                var head = Path()
                head.move(to: CGPoint(x: progressX, y: -2))
                head.addLine(to: CGPoint(x: progressX, y: size.height + 2))
                context.stroke(head, with: .color(Theme.Palette.cream), lineWidth: 1.5)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { gesture in
                        guard proxy.size.width > 0 else { return }
                        onSeek(min(max(gesture.location.x / proxy.size.width, 0), 1))
                    }
            )
        }
        .accessibilityElement()
        .accessibilityLabel("Song position")
        .accessibilityValue("\(Int(progress * 100)) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onSeek(min(progress + 0.05, 1))
            case .decrement: onSeek(max(progress - 0.05, 0))
            @unknown default: break
            }
        }
    }
}
