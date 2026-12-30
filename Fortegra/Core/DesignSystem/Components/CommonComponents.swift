import SwiftUI
import UIKit

// MARK: - Artwork

struct ArtworkView: View {
    let url: URL?
    var size: CGFloat = 48
    var cornerRadius: CGFloat = 10
    /// Seeds the placeholder so every track without art still gets its own colourway.
    var seed: String = ""

    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ArtworkPlaceholder(seed: seed, symbolSize: size * 0.32)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(Theme.Palette.hairline))
        .accessibilityHidden(true)
    }
}

/// Cover art that fills (and crops to) whatever frame it's given — for tall reel cards.
struct CoverImage: View {
    let url: URL?
    var seed: String = ""

    var body: some View {
        // Color.clear sizes to the offered frame; the cropped image can't widen the layout.
        Color.clear
            .overlay {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        ArtworkPlaceholder(seed: seed, symbolSize: 28)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// Deterministic two-tone placeholder (never a generic grey square).
struct ArtworkPlaceholder: View {
    let seed: String
    var symbolSize: CGFloat = 16

    var body: some View {
        let palette: [Color] = [Theme.Palette.deckA, Theme.Palette.deckB, Theme.Palette.rani, Theme.Palette.marigold, Theme.Palette.mint]
        let hash = seed.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        let first = palette[hash % palette.count]
        let second = palette[(hash / 7) % palette.count]
        ZStack {
            Theme.Palette.elevated
            LinearGradient(colors: [first.opacity(0.55), second.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "waveform")
                .font(.system(size: symbolSize, weight: .bold))
                .foregroundStyle(Theme.Palette.cream.opacity(0.75))
        }
    }
}

// MARK: - Badges & pills

/// Small source tag on track rows. Streams are marked so users know they can't be exported.
struct SourceBadge: View {
    let source: TrackSource

    var body: some View {
        Text(source.badgeTitle)
            .font(Theme.Typography.badge(8))
            .tracking(1)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(color.opacity(0.45), lineWidth: 1))
            .accessibilityLabel(source.badgeTitle)
    }

    private var color: Color {
        switch source {
        case .audiusStream: Theme.Palette.locked
        case .beatPack: Theme.Palette.ok
        case .local: Theme.Palette.mint
        }
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var pulsing = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .shadow(color: color.opacity(pulsing ? 0.9 : 0), radius: 4)
            Text(text)
                .engraved(Theme.Palette.textSecondary, size: 9)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.Palette.surface))
        .overlay(Capsule().strokeBorder(Theme.Palette.hairline))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Buttons

/// Cream key with ink text — the one loud action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    /// Solid fill override; the brand gold gradient when nil.
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold).width(.expanded))
            .foregroundStyle(Theme.Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Theme.Palette.goldGradient)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.Palette.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(configuration.isPressed ? Theme.Palette.pressed : Theme.Palette.elevated))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.Palette.hairline))
    }
}

/// Raised rubber key used for transport and small toggles. Lit = filled with the tint.
struct KeyButtonStyle: ButtonStyle {
    var tint: Color
    var isLit = false
    var height: CGFloat = Theme.Metrics.minTouch
    var corner: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typography.telemetry(12, weight: .bold))
            .foregroundStyle(isLit ? Theme.Palette.ink : tint)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(isLit ? AnyShapeStyle(tint) : AnyShapeStyle(configuration.isPressed ? Theme.Palette.pressed : Theme.Palette.elevated))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Theme.Palette.bevel, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: isLit ? tint.opacity(0.35) : .clear, radius: 10)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Filter chip ("Bollywood", "🇮🇳 India").
struct ChipButtonStyle: ButtonStyle {
    var isSelected: Bool
    var tint: Color = Theme.Palette.action

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(isSelected ? Theme.Palette.ink : Theme.Palette.textPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Capsule().fill(isSelected ? tint : Theme.Palette.elevated))
            .overlay(Capsule().strokeBorder(isSelected ? .clear : Theme.Palette.hairline))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Round A / B load key on track rows.
struct DeckLoadButton: View {
    let deck: DeckID
    var isLoaded = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(deck.rawValue)
                .font(Theme.Typography.telemetry(14, weight: .heavy))
                .foregroundStyle(isLoaded ? Theme.Palette.ink : deck.tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(isLoaded ? deck.tint : Theme.Palette.elevated))
                .overlay(Circle().strokeBorder(deck.tint.opacity(isLoaded ? 0 : 0.4), lineWidth: 1))
                .frame(width: 38, height: Theme.Metrics.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play on \(deck.title)")
    }
}

// MARK: - Section header & banners

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var trailing: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.Typography.title(18))
                    .foregroundStyle(Theme.Palette.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.Typography.label(13))
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
            }
            Spacer()
            if let trailing {
                if let action {
                    Button(trailing, action: action)
                        .font(Theme.Typography.label(13))
                        .foregroundStyle(Theme.Palette.textSecondary)
                } else {
                    Text(trailing)
                        .engraved()
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct BannerView: View {
    let text: String
    var icon = "exclamationmark.triangle.fill"
    var tint: Color = Theme.Palette.warn

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(text)
                .font(Theme.Typography.label(13))
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.3)))
    }
}

struct ToastView: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(toast.text)
                .font(Theme.Typography.label(14))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Capsule().fill(Theme.Palette.elevated))
        .overlay(Capsule().strokeBorder(Theme.Palette.bevel))
        .shadow(color: .black.opacity(0.55), radius: 24, y: 10)
        .padding(.horizontal, Theme.Metrics.gutter)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }

    private var icon: String {
        switch toast.style {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .error: "exclamationmark.circle.fill"
        }
    }

    private var color: Color {
        switch toast.style {
        case .info: Theme.Palette.deckA
        case .success: Theme.Palette.ok
        case .error: Theme.Palette.danger
        }
    }
}

/// Illustrated empty state with up to two actions, used on every screen that can be empty.
struct EmptyStateView: View {
    let art: EmptyArt
    let title: String
    let message: String
    var actionTitle: String?
    var actionIcon: String?
    var action: (() -> Void)?
    var secondaryTitle: String?
    var secondaryAction: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            EmptyIllustration(art: art)
                .padding(.bottom, 2)
            Text(title)
                .font(Theme.Typography.title(19))
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(Theme.Typography.body(14))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(action: action) {
                    if let actionIcon {
                        Label(actionTitle, systemImage: actionIcon)
                    } else {
                        Text(actionTitle)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 8)
            }
            if let secondaryTitle, let secondaryAction {
                Button(secondaryTitle, action: secondaryAction)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 12)
    }
}

/// Mini player for "listen first" previews: what's playing, progress, pause, and the
/// buttons that put the song on a deck (or into the deck being picked for).
struct PreviewBar: View {
    let preview: PreviewPlayer
    var pickTarget: DeckID?
    var onLoad: ((DeckID) -> Void)?
    var onPick: ((Track) -> Void)?

    var body: some View {
        if let track = preview.track {
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(Theme.Palette.cream)
                        .frame(width: max(4, proxy.size.width * preview.progress), height: 2)
                        .animation(.linear(duration: 0.25), value: preview.progress)
                }
                .frame(height: 2)
                HStack(spacing: 12) {
                    ZStack {
                        ArtworkView(url: track.artworkURL, size: 42, cornerRadius: 9, seed: track.id)
                        if preview.isBuffering {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.black.opacity(0.5))
                            ProgressView().tint(Theme.Palette.cream).scaleEffect(0.7)
                        }
                    }
                    .frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(Theme.Typography.headline(14))
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .lineLimit(1)
                        Text(preview.isPlaying ? "Listening · \(track.artist)" : track.artist)
                            .font(Theme.Typography.label(12))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button {
                        preview.toggle(track)
                    } label: {
                        Image(systemName: preview.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.Palette.ink)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Theme.Palette.action))
                            .frame(width: Theme.Metrics.minTouch, height: Theme.Metrics.minTouch)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preview.isPlaying ? "Pause preview" : "Play preview")
                    if let pickTarget, let onPick {
                        Button {
                            onPick(track)
                        } label: {
                            Text("ADD TO \(pickTarget.rawValue)")
                                .font(Theme.Typography.badge(11))
                                .tracking(1)
                                .foregroundStyle(Theme.Palette.ink)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Capsule().fill(pickTarget.tint))
                        }
                        .buttonStyle(.plain)
                    } else if let onLoad {
                        DeckLoadButton(deck: .a) { onLoad(.a) }
                        DeckLoadButton(deck: .b) { onLoad(.b) }
                    }
                    Button {
                        preview.stop()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.Palette.textTertiary)
                            .frame(width: 28, height: Theme.Metrics.minTouch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stop preview")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.Palette.elevated.opacity(0.72)))
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.Palette.bevel))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Artwork overlay that shows a song can be previewed, and its state while it is.
struct PreviewBadge: View {
    let isPreviewing: Bool
    let isPlaying: Bool

    var body: some View {
        if isPreviewing {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.black.opacity(0.5))
                if isPlaying {
                    NowPlayingBars(isAnimating: true, tint: Theme.Palette.cream)
                } else {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.Palette.cream)
                }
            }
        } else {
            Image(systemName: "play.fill")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(Theme.Palette.ink)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.Palette.action.opacity(0.92)))
                .padding(4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}

// MARK: - Motion

/// Little equaliser that dances while a row's track is playing.
struct NowPlayingBars: View {
    var isAnimating: Bool
    var tint: Color = Theme.Palette.cream
    var height: CGFloat = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isAnimating)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(tint)
                        .frame(width: 3, height: barHeight(index: index, time: time))
                }
            }
            .frame(height: height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    private func barHeight(index: Int, time: TimeInterval) -> CGFloat {
        guard isAnimating else { return height * 0.3 }
        let i = Double(index)
        let speed: Double = 6.3 + i * 1.7
        let phase: Double = sin(time * speed + i * 1.3)
        let fraction: Double = 0.35 + 0.65 * abs(phase)
        return height * CGFloat(fraction)
    }
}

// MARK: - Texture

/// Fine film grain laid over the canvas so large dark areas feel like a physical surface.
struct GrainOverlay: View {
    var opacity: Double = 0.05

    var body: some View {
        Image(uiImage: GrainTexture.image)
            .resizable(resizingMode: .tile)
            .opacity(opacity)
            .blendMode(.overlay)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

enum GrainTexture {
    /// Generated once (deterministic) — no bundled image needed.
    static let image: UIImage = {
        let side = 96
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            var state: UInt32 = 0x9E37_79B9
            for y in 0..<side {
                for x in 0..<side {
                    state ^= state << 13
                    state ^= state >> 17
                    state ^= state << 5
                    let value = CGFloat(state % 255) / 255
                    context.cgContext.setFillColor(UIColor(white: value, alpha: 1).cgColor)
                    context.cgContext.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }()
}
