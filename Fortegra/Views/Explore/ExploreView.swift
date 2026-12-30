import SwiftUI

/// Explore tab, and (with `pickTarget`) the "add a song to Deck A" picker.
struct ExploreView: View {
    @Bindable var viewModel: ExploreViewModel
    var pickTarget: DeckID?
    var onPick: ((Track) -> Void)?
    var makeSaveSong: ((Track) -> SaveToFolderViewModel)?

    private var isPicker: Bool { pickTarget != nil }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24, pinnedViews: []) {
                header
                SearchField(text: $viewModel.query)
                if viewModel.isSearching {
                    searchResults
                } else {
                    sceneChips
                    if let scene = viewModel.scene {
                        sceneResults(scene)
                    } else {
                        shelves
                    }
                }
            }
            .padding(.horizontal, Theme.Metrics.gutter)
            .padding(.top, isPicker ? 8 : 4)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.Palette.canvas.ignoresSafeArea())
        .overlay(alignment: .top) {
            if !isPicker { StatusBarScrim() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PreviewBar(
                preview: viewModel.preview,
                pickTarget: pickTarget,
                onLoad: isPicker ? nil : { deck in
                    if let track = viewModel.preview.track { viewModel.load(track, into: deck) }
                },
                onPick: onPick
            )
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.preview.track?.id)
        }
        .refreshable { viewModel.reloadShelves() }
        .onAppear { viewModel.onAppear() }
        .onDisappear { viewModel.stopPreview() }
        .sheet(item: $viewModel.folderCandidate) { track in
            if let makeSaveSong { SaveToFolderSheet(viewModel: makeSaveSong(track)) }
        }
        .toolbar(isPicker ? .visible : .hidden, for: .navigationBar)
        #if DEBUG
        .task {
            guard !isPicker, let region = DebugAutomation.switchRegion else { return }
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            viewModel.selectRegion(region)
        }
        #endif
        // Solid bar in the picker so the chips don't show through behind "Close".
        .toolbarBackground(Theme.Palette.canvas, for: .navigationBar)
        .toolbarBackground(isPicker ? .visible : .automatic, for: .navigationBar)
        .navigationTitle(isPicker ? "Add to \(pickTarget?.title ?? "")" : "")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            if !isPicker {
                Text("Explore")
                    .font(Theme.Typography.display(34))
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            Spacer()
            Menu {
                ForEach(ExploreRegion.allCases) { region in
                    Button {
                        viewModel.selectRegion(region)
                    } label: {
                        if region == viewModel.region {
                            Label("\(region.flag)  \(region.title)", systemImage: "checkmark")
                        } else {
                            Text("\(region.flag)  \(region.title)")
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(viewModel.region.flag).font(.system(size: 18))
                    Text(viewModel.region.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(Capsule().fill(Theme.Palette.elevated))
                .overlay(Capsule().strokeBorder(Theme.Palette.hairline))
            }
            .accessibilityLabel("Country: \(viewModel.region.title)")
        }
    }

    private var sceneChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button("For you") { viewModel.selectScene(nil) }
                    .buttonStyle(ChipButtonStyle(isSelected: viewModel.scene == nil))
                ForEach(viewModel.scenes) { scene in
                    Button(scene.title) { viewModel.selectScene(scene) }
                        .buttonStyle(ChipButtonStyle(isSelected: viewModel.scene == scene))
                }
            }
            .padding(.horizontal, Theme.Metrics.gutter)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Theme.Metrics.gutter)
        .sensoryFeedback(.selection, trigger: viewModel.scene)
    }

    // MARK: Shelves

    @ViewBuilder
    private var shelves: some View {
        if !viewModel.myMusic.isEmpty {
            shelfSection(title: "My Music", subtitle: "Songs you imported") {
                CardRail(tracks: viewModel.myMusic, viewModel: viewModel, style: .square, onTap: tap)
            }
        }
        let recent = viewModel.tracks(for: .recent)
        if !recent.isEmpty {
            shelfSection(title: ExploreShelf.recent.title, subtitle: ExploreShelf.recent.subtitle) {
                CardRail(tracks: Array(recent.prefix(12)), viewModel: viewModel, style: .small, onTap: tap)
            }
        }

        switch viewModel.shelfState {
        case .loading where viewModel.tracks(for: .trending).isEmpty:
            VStack(spacing: 10) { ForEach(0..<6, id: \.self) { _ in TrackRowPlaceholder() } }
        case .failed(let message) where viewModel.tracks(for: .trending).isEmpty:
            VStack(spacing: 12) {
                EmptyStateView(art: .offline, title: "Couldn't load music", message: message,
                               actionTitle: "Try again", actionIcon: "arrow.clockwise", action: { viewModel.reloadShelves() })
            }
        default:
            let trending = viewModel.tracks(for: .trending)
            if !trending.isEmpty {
                shelfSection(title: viewModel.region == .global ? ExploreShelf.trending.title : "Top in \(viewModel.region.flag) \(viewModel.region.title)", subtitle: viewModel.subtitle(for: .trending)) {
                    VStack(spacing: 4) {
                        ForEach(Array(trending.prefix(10).enumerated()), id: \.element.id) { index, track in
                            row(track, rank: index + 1)
                        }
                    }
                }
            }
            let reels = viewModel.tracks(for: .reelReady)
            if !reels.isEmpty {
                shelfSection(title: ExploreShelf.reelReady.title, subtitle: viewModel.subtitle(for: .reelReady)) {
                    CardRail(tracks: reels, viewModel: viewModel, style: .reel, onTap: tap)
                }
            }
            let legends = viewModel.tracks(for: .legends)
            if !legends.isEmpty {
                shelfSection(title: ExploreShelf.legends.title, subtitle: viewModel.subtitle(for: .legends)) {
                    CardRail(tracks: legends, viewModel: viewModel, style: .square, onTap: tap)
                }
            }
            let fresh = viewModel.tracks(for: .fresh)
            if !fresh.isEmpty {
                shelfSection(title: ExploreShelf.fresh.title, subtitle: viewModel.subtitle(for: .fresh)) {
                    VStack(spacing: 4) {
                        ForEach(fresh.prefix(8)) { track in row(track) }
                    }
                }
            }
        }
    }

    private func shelfSection<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, subtitle: subtitle)
            content()
        }
    }

    // MARK: Scene & search

    @ViewBuilder
    private func sceneResults(_ scene: ExploreScene) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: scene.title, subtitle: "Popular right now")
            switch viewModel.sceneState {
            case .loading:
                ForEach(0..<6, id: \.self) { _ in TrackRowPlaceholder() }
            case .failed(let message):
                EmptyStateView(art: .offline, title: "Couldn't load \(scene.title)", message: message,
                               actionTitle: "Try again", actionIcon: "arrow.clockwise", action: { viewModel.selectScene(scene) })
            default:
                let tracks = viewModel.visibleSceneTracks
                if tracks.isEmpty {
                    EmptyStateView(art: .search, title: "Nothing here yet", message: "Try another style, or search for an artist or song.",
                                   secondaryTitle: "Back to For you", secondaryAction: { viewModel.selectScene(nil) })
                } else {
                    VStack(spacing: 4) {
                        ForEach(tracks) { track in row(track) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        switch viewModel.searchState {
        case .loading:
            VStack(spacing: 10) { ForEach(0..<6, id: \.self) { _ in TrackRowPlaceholder() } }
        case .failed(let message):
            EmptyStateView(art: .offline, title: "Search failed", message: message)
        default:
            let results = viewModel.visibleSearchResults
            if results.isEmpty && viewModel.searchState == .loaded {
                EmptyStateView(art: .search, title: "No songs found", message: "Check the spelling, or try an artist, a mood or a style like “bhangra”.",
                               secondaryTitle: "Clear search", secondaryAction: { viewModel.query = "" })
            } else {
                VStack(spacing: 4) {
                    ForEach(results) { track in row(track) }
                }
            }
        }
    }

    // MARK: Rows

    private func row(_ track: Track, rank: Int? = nil) -> some View {
        TrackRowView(
            track: track,
            rank: rank,
            loadedDeck: viewModel.loadedDeck(for: track),
            isPlaying: viewModel.isPlaying(track),
            isPreviewing: viewModel.isPreviewing(track),
            isPreviewPlaying: viewModel.isPreviewPlaying(track),
            isPicker: isPicker,
            onTap: { tap(track) },
            onPick: onPick.map { pick in { pick(track) } },
            onLoad: { deck in viewModel.load(track, into: deck) },
            onAddToFolder: makeSaveSong == nil ? nil : { viewModel.folderCandidate = track },
            onReport: { viewModel.report(track) }
        )
    }

    /// Tapping a song always lets you hear it first; A / B (or ADD) puts it on a deck.
    private func tap(_ track: Track) {
        viewModel.togglePreview(track)
    }
}

// MARK: - Components

private struct SearchField: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Palette.textTertiary)
            TextField("Songs, artists, vibes…", text: $text)
                .font(Theme.Typography.body(16))
                .foregroundStyle(Theme.Palette.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isFocused)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Palette.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.Palette.elevated))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(isFocused ? Theme.Palette.cream.opacity(0.4) : Theme.Palette.hairline))
    }
}

struct TrackRowView: View {
    let track: Track
    var rank: Int?
    let loadedDeck: DeckID?
    let isPlaying: Bool
    var isPreviewing = false
    var isPreviewPlaying = false
    let isPicker: Bool
    let onTap: () -> Void
    var onPick: (() -> Void)?
    let onLoad: (DeckID) -> Void
    let onAddToFolder: (() -> Void)?
    let onReport: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    if let rank {
                        Text("\(rank)")
                            .font(Theme.Typography.display(rank < 10 ? 22 : 18))
                            .foregroundStyle(rank <= 3 ? Theme.Palette.cream : Theme.Palette.textTertiary)
                            .frame(width: 30)
                    }
                    ZStack {
                        ArtworkView(url: track.artworkURL, size: 52, cornerRadius: 10, seed: track.id)
                        if loadedDeck != nil && !isPreviewing {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.black.opacity(0.45))
                            NowPlayingBars(isAnimating: isPlaying, tint: loadedDeck?.tint ?? Theme.Palette.cream)
                        } else {
                            PreviewBadge(isPreviewing: isPreviewing, isPlaying: isPreviewPlaying)
                        }
                    }
                    .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title)
                            .font(Theme.Typography.headline(15))
                            .foregroundStyle(isPreviewing ? Theme.Palette.cream : Theme.Palette.textPrimary)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(Theme.Typography.label(13))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            SourceBadge(source: track.source)
                            Text(track.metadataLine)
                                .font(Theme.Typography.telemetry(10, weight: .medium))
                                .foregroundStyle(Theme.Palette.textTertiary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isPreviewPlaying ? "Pauses the preview" : "Plays a preview so you can listen first")

            if isPicker {
                Button {
                    onPick?()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Theme.Palette.cream)
                        .frame(width: Theme.Metrics.minTouch, height: Theme.Metrics.minTouch)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(track.title) to the deck")
            } else {
                DeckLoadButton(deck: .a, isLoaded: loadedDeck == .a) { onLoad(.a) }
                DeckLoadButton(deck: .b, isLoaded: loadedDeck == .b) { onLoad(.b) }
                TrackMenu(track: track, onLoad: onLoad, onAddToFolder: onAddToFolder, onReport: onReport)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct TrackMenu: View {
    let track: Track
    let onLoad: (DeckID) -> Void
    let onAddToFolder: (() -> Void)?
    let onReport: () -> Void

    var body: some View {
        Menu {
            Button { onLoad(.a) } label: { Label("Play on Deck A", systemImage: "a.circle") }
            Button { onLoad(.b) } label: { Label("Play on Deck B", systemImage: "b.circle") }
            if let onAddToFolder {
                Button(action: onAddToFolder) { Label("Add to folder", systemImage: "folder.badge.plus") }
            }
            if track.source == .audiusStream {
                Divider()
                Button(role: .destructive, action: onReport) {
                    Label("Report song", systemImage: "flag")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 32, height: Theme.Metrics.minTouch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More options for \(track.title)")
    }
}

/// Horizontal rail of artwork cards. `.reel` cards are tall 9:16, like the clips they're made for.
private struct CardRail: View {
    enum Style { case square, small, reel }

    let tracks: [Track]
    let viewModel: ExploreViewModel
    let style: Style
    let onTap: (Track) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(tracks) { track in
                    Button { onTap(track) } label: { card(track) }
                        .buttonStyle(PadPressCardStyle())
                        .contextMenu {
                            Button { viewModel.load(track, into: .a) } label: { Label("Play on Deck A", systemImage: "a.circle") }
                            Button { viewModel.load(track, into: .b) } label: { Label("Play on Deck B", systemImage: "b.circle") }
                            Button { viewModel.folderCandidate = track } label: { Label("Add to folder", systemImage: "folder.badge.plus") }
                            if track.source == .audiusStream {
                                Button(role: .destructive) { viewModel.report(track) } label: { Label("Report song", systemImage: "flag") }
                            }
                        }
                        .accessibilityLabel("\(track.title) by \(track.artist)")
                }
            }
            .padding(.horizontal, Theme.Metrics.gutter)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Theme.Metrics.gutter)
    }

    @ViewBuilder
    private func card(_ track: Track) -> some View {
        let loaded = viewModel.loadedDeck(for: track)
        switch style {
        case .reel:
            ZStack(alignment: .bottomLeading) {
                CoverImage(url: track.artworkURL, seed: track.id)
                    .frame(width: 136, height: 236)
                    .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                if viewModel.isPreviewing(track) {
                    Color.black.opacity(0.35)
                    NowPlayingBars(isAnimating: viewModel.isPreviewPlaying(track), tint: Theme.Palette.cream, height: 22)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Spacer()
                    Text(track.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                        Text(track.duration.clockText).font(Theme.Typography.telemetry(11))
                    }
                    .foregroundStyle(.white.opacity(0.8))
                }
                .padding(12)
                if loaded != nil {
                    NowPlayingBars(isAnimating: viewModel.isPlaying(track), tint: loaded?.tint ?? .white)
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(width: 136, height: 236)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        case .square, .small:
            let side: CGFloat = style == .square ? 148 : 112
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ArtworkView(url: track.artworkURL, size: side, cornerRadius: 16, seed: track.id)
                    PreviewBadge(isPreviewing: viewModel.isPreviewing(track), isPlaying: viewModel.isPreviewPlaying(track))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(width: side, height: side)
                    if loaded != nil {
                        NowPlayingBars(isAnimating: viewModel.isPlaying(track), tint: loaded?.tint ?? .white)
                            .padding(8)
                            .background(Circle().fill(.black.opacity(0.55)))
                            .padding(8)
                    }
                }
                Text(track.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: side, alignment: .leading)
        }
    }
}

private struct PadPressCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct TrackRowPlaceholder: View {
    @State private var shimmer = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.Palette.elevated).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 8) {
                Capsule().fill(Theme.Palette.elevated).frame(width: 170, height: 11)
                Capsule().fill(Theme.Palette.elevated).frame(width: 110, height: 9)
            }
            Spacer()
        }
        .opacity(shimmer ? 0.45 : 1)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: shimmer)
        .onAppear { shimmer = true }
        .accessibilityHidden(true)
    }
}
