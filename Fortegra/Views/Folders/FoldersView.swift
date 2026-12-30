import SwiftUI
import UniformTypeIdentifiers

/// "Folders" tab: user folders (Party 🎉, Love ❤️…) with saved mixes and songs, plus
/// My Music (imported files).
struct FoldersView: View {
    @State private var viewModel: FoldersViewModel
    @State private var path: [FolderRoute] = []

    init(viewModel: FoldersViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if !viewModel.isCloudAvailable {
                        BannerView(text: "Folders sync through the cloud, which isn't available right now.", icon: "icloud.slash")
                    }
                    NavigationLink(value: FolderRoute.myMusic) {
                        MyMusicCard(count: viewModel.localLibrary.tracks.count)
                    }
                    .buttonStyle(CardPressStyle())

                    if viewModel.folders.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(viewModel.folders) { folder in
                                NavigationLink(value: FolderRoute.folder(folder.id)) {
                                    FolderCard(folder: folder, summary: viewModel.summary(for: folder), artwork: viewModel.artwork(for: folder))
                                }
                                .buttonStyle(CardPressStyle())
                                .contextMenu {
                                    Button { viewModel.renamingFolder = folder } label: { Label("Rename", systemImage: "pencil") }
                                    Button(role: .destructive) { viewModel.delete(folder) } label: { Label("Delete folder", systemImage: "trash") }
                                }
                            }
                        }
                        if !viewModel.suggestedPresets.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Quick add").engraved(size: 10)
                                presetChips
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Metrics.gutter)
                .padding(.bottom, 32)
            }
            .background(Theme.Palette.canvas.ignoresSafeArea())
            .overlay(alignment: .top) { StatusBarScrim() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: FolderRoute.self) { route in
                switch route {
                case .myMusic:
                    MyMusicView(viewModel: viewModel)
                case .folder(let id):
                    if let folder = viewModel.store.folder(id: id) {
                        FolderDetailView(folder: folder, viewModel: viewModel)
                    } else {
                        EmptyStateView(art: .folder, title: "Folder not found", message: "It may have been deleted.")
                            .frame(maxHeight: .infinity)
                            .background(Theme.Palette.canvas.ignoresSafeArea())
                    }
                }
            }
            .fileImporter(isPresented: $viewModel.isImporterPresented, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                viewModel.handleImport(result)
            }
        }
        .onAppear { viewModel.onAppear() }
        #if DEBUG
        .task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            switch DebugAutomation.folderRoute {
            case "mymusic": path = [.myMusic]
            case "first": if let first = viewModel.folders.first { path = [.folder(first.id)] }
            default: break
            }
        }
        #endif
        .sheet(isPresented: $viewModel.isCreatePresented) {
            FolderEditorSheet(title: "New folder", initialName: "", initialEmoji: "🎉", initialColor: 0) { name, emoji, color in
                viewModel.createFolder(name: name, emoji: emoji, color: color)
            }
        }
        .sheet(item: $viewModel.renamingFolder) { folder in
            FolderEditorSheet(title: "Edit folder", initialName: folder.name, initialEmoji: folder.emoji, initialColor: folder.color, showsColor: false) { name, emoji, _ in
                viewModel.rename(folder, name: name, emoji: emoji)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            Text("Folders")
                .font(Theme.Typography.display(34))
                .foregroundStyle(Theme.Palette.textPrimary)
            Spacer()
            Button {
                viewModel.isCreatePresented = true
            } label: {
                Label("New", systemImage: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.Palette.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Capsule().fill(Theme.Palette.action))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New folder")
        }
        .padding(.top, 4)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            EmptyIllustration(art: .folder)
                .frame(maxWidth: .infinity)
            Text("Make your first folder")
                .font(Theme.Typography.title(20))
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(maxWidth: .infinity)
            Text("Keep mixes and songs for every mood. Pick a starter or create your own.")
                .font(Theme.Typography.body(14))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(FolderStyle.presets) { preset in
                    Button {
                        viewModel.createPreset(preset)
                    } label: {
                        VStack(spacing: 6) {
                            Text(preset.emoji).font(.system(size: 30))
                            Text(preset.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.Palette.textPrimary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 92)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.Palette.elevated))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.Palette.hairline))
                    }
                    .buttonStyle(CardPressStyle())
                    .accessibilityLabel("Create \(preset.name) folder")
                }
            }
        }
        .panel(padding: 18)
    }

    private var presetChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(viewModel.suggestedPresets) { preset in
                    Button("\(preset.emoji) \(preset.name)") { viewModel.createPreset(preset) }
                        .buttonStyle(ChipButtonStyle(isSelected: false))
                }
            }
            .padding(.horizontal, Theme.Metrics.gutter)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Theme.Metrics.gutter)
    }
}

enum FolderRoute: Hashable {
    case myMusic
    case folder(String)
}

// MARK: - Cards

private struct FolderCard: View {
    let folder: MixFolder
    let summary: String
    let artwork: [URL]

    var body: some View {
        let tint = Color(hex: FolderStyle.palette[FolderStyle.clampedColor(folder.color)])
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(folder.emoji).font(.system(size: 38))
                Spacer()
                HStack(spacing: -12) {
                    ForEach(Array(artwork.enumerated()), id: \.offset) { _, url in
                        ArtworkView(url: url, size: 30, cornerRadius: 15)
                            .overlay(Circle().strokeBorder(Theme.Palette.surface, lineWidth: 2))
                    }
                }
            }
            Spacer(minLength: 18)
            Text(folder.name)
                .font(Theme.Typography.title(17))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            Text(summary)
                .font(Theme.Typography.label(12))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 156, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.32), Theme.Palette.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(tint.opacity(0.25)))
        .accessibilityElement(children: .combine)
    }
}

private struct MyMusicCard: View {
    let count: Int

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Palette.mint.opacity(0.16))
                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.Palette.mint)
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text("My Music")
                    .font(Theme.Typography.headline(16))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(count == 0 ? "Add songs from your phone" : "\(count) imported song\(count == 1 ? "" : "s")")
                    .font(Theme.Typography.label(13))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .panel(padding: 14, corner: 20)
    }
}

struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Folder detail

struct FolderDetailView: View {
    let folder: MixFolder
    let viewModel: FoldersViewModel
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let items = viewModel.items(in: folder)
        let mixes = items.filter { $0.kind == .mix }
        let songs = items.filter { $0.kind == .song }
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(folder.emoji).font(.system(size: 52))
                    Text(folder.name)
                        .font(Theme.Typography.display(30))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text(viewModel.summary(for: folder))
                        .font(Theme.Typography.label(14))
                        .foregroundStyle(Theme.Palette.textSecondary)
                    if !items.isEmpty {
                        HStack(spacing: 8) {
                            Button {
                                viewModel.presentImport(into: folder)
                            } label: {
                                Label("Add from device", systemImage: "iphone.and.arrow.forward")
                            }
                            .buttonStyle(ChipButtonStyle(isSelected: true))
                            Button {
                                viewModel.findSongs()
                            } label: {
                                Label("Find songs", systemImage: "sparkle.magnifyingglass")
                            }
                            .buttonStyle(ChipButtonStyle(isSelected: false))
                        }
                        .padding(.top, 10)
                    }
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if items.isEmpty {
                EmptyStateView(
                    art: .folder,
                    title: "Nothing saved yet",
                    message: "Add songs from your phone, or tap Save on the Decks screen to keep a mix here.",
                    actionTitle: "Add from device",
                    actionIcon: "iphone.and.arrow.forward",
                    action: { viewModel.presentImport(into: folder) },
                    secondaryTitle: "Find songs in Explore",
                    secondaryAction: { viewModel.findSongs() }
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if !mixes.isEmpty {
                Section {
                    ForEach(mixes) { item in
                        Button { viewModel.open(item) } label: { MixRow(item: item) }
                            .listRowBackground(Color.clear)
                            .swipeActions { Button("Delete", role: .destructive) { viewModel.remove(item) } }
                    }
                } header: {
                    Text("Mixes").engraved(size: 10)
                }
            }
            if !songs.isEmpty {
                Section {
                    ForEach(songs) { item in
                        SongRow(
                            track: item.trackA,
                            isPreviewing: viewModel.isPreviewing(item.trackA),
                            isPreviewPlaying: viewModel.isPreviewPlaying(item.trackA),
                            onPreview: { viewModel.togglePreview(item.trackA) },
                            onLoad: { deck in viewModel.load(item.trackA, into: deck) }
                        )
                        .listRowBackground(Color.clear)
                        .swipeActions { Button("Remove", role: .destructive) { viewModel.remove(item) } }
                    }
                } header: {
                    Text("Songs").engraved(size: 10)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.Palette.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PreviewBar(preview: viewModel.preview, onLoad: { deck in
                if let track = viewModel.preview.track { viewModel.load(track, into: deck) }
            })
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.preview.track?.id)
        }
        .onDisappear { viewModel.stopPreview() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { viewModel.presentImport(into: folder) } label: { Label("Add songs from device", systemImage: "iphone.and.arrow.forward") }
                    Button { viewModel.renamingFolder = folder } label: { Label("Rename", systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete folder", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(Theme.Palette.textPrimary)
                }
                .accessibilityLabel("Folder options")
            }
        }
        .confirmationDialog("Delete \(folder.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete folder and its contents", role: .destructive) {
                viewModel.delete(folder)
                dismiss()
            }
        } message: {
            Text("Saved mixes and songs in this folder will be removed. The songs themselves stay available in Explore.")
        }
    }
}

private struct MixRow: View {
    let item: FolderItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                ArtworkView(url: item.trackA.artworkURL, size: 46, cornerRadius: 10, seed: item.trackA.id)
                if let trackB = item.trackB {
                    ArtworkView(url: trackB.artworkURL, size: 30, cornerRadius: 8, seed: trackB.id)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.canvas, lineWidth: 2))
                        .offset(x: 8, y: 8)
                }
            }
            .frame(width: 56, height: 56, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(Theme.Typography.headline(15))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                Text(item.subtitle)
                    .font(Theme.Typography.label(12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text("OPEN MIX")
                .font(Theme.Typography.badge(10))
                .tracking(1.2)
                .foregroundStyle(Theme.Palette.ink)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(Theme.Palette.action))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Loads both songs onto the decks")
    }
}

/// Tap the song to listen first; A / B puts it on a deck to edit.
private struct SongRow: View {
    let track: Track
    let isPreviewing: Bool
    let isPreviewPlaying: Bool
    let onPreview: () -> Void
    let onLoad: (DeckID) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onPreview) {
                HStack(spacing: 12) {
                    ZStack {
                        ArtworkView(url: track.artworkURL, size: 46, cornerRadius: 10, seed: track.id)
                        PreviewBadge(isPreviewing: isPreviewing, isPlaying: isPreviewPlaying)
                    }
                    .frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title)
                            .font(Theme.Typography.headline(15))
                            .foregroundStyle(isPreviewing ? Theme.Palette.cream : Theme.Palette.textPrimary)
                            .lineLimit(1)
                        Text(track.artist.isEmpty ? track.duration.clockText : track.artist)
                            .font(Theme.Typography.label(12))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isPreviewPlaying ? "Pauses the preview" : "Plays a preview so you can listen first")
            DeckLoadButton(deck: .a) { onLoad(.a) }
            DeckLoadButton(deck: .b) { onLoad(.b) }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - My Music

struct MyMusicView: View {
    @Bindable var viewModel: FoldersViewModel

    var body: some View {
        let tracks = viewModel.localLibrary.tracks
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("My Music")
                        .font(Theme.Typography.display(30))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text("Add songs you own (MP3, M4A, WAV, AIFF). They're copied into Fortegra and stay on this iPhone — never uploaded.")
                        .font(Theme.Typography.body(14))
                        .foregroundStyle(Theme.Palette.textSecondary)
                    if !tracks.isEmpty {
                        importButton.padding(.top, 6)
                    }
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            if tracks.isEmpty {
                EmptyStateView(
                    art: .music,
                    title: "No songs on your phone yet",
                    message: "Pick audio files from the Files app — downloads, AirDrop, iCloud Drive — and mix them here.",
                    actionTitle: viewModel.localLibrary.isImporting ? "Importing…" : "Add from device",
                    actionIcon: "iphone.and.arrow.forward",
                    action: { viewModel.presentImport() }
                )
                .disabled(viewModel.localLibrary.isImporting)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(tracks) { track in
                        SongRow(
                            track: track,
                            isPreviewing: viewModel.isPreviewing(track),
                            isPreviewPlaying: viewModel.isPreviewPlaying(track),
                            onPreview: { viewModel.togglePreview(track) },
                            onLoad: { deck in viewModel.load(track, into: deck) }
                        )
                        .listRowBackground(Color.clear)
                        .swipeActions { Button("Delete", role: .destructive) { viewModel.removeLocal(track) } }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.Palette.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PreviewBar(preview: viewModel.preview, onLoad: { deck in
                if let track = viewModel.preview.track { viewModel.load(track, into: deck) }
            })
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.preview.track?.id)
        }
        .onDisappear { viewModel.stopPreview() }
    }

    private var importButton: some View {
        Button {
            viewModel.presentImport()
        } label: {
            Label(viewModel.localLibrary.isImporting ? "Importing…" : "Add from device", systemImage: "iphone.and.arrow.forward")
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(viewModel.localLibrary.isImporting)
    }
}

// MARK: - Create / edit

struct FolderEditorSheet: View {
    let title: String
    let showsColor: Bool
    let onSave: (String, String, Int) -> Void
    @State private var name: String
    @State private var emoji: String
    @State private var color: Int
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    init(title: String, initialName: String, initialEmoji: String, initialColor: Int, showsColor: Bool = true, onSave: @escaping (String, String, Int) -> Void) {
        self.title = title
        self.showsColor = showsColor
        self.onSave = onSave
        _name = State(initialValue: initialName)
        _emoji = State(initialValue: initialEmoji)
        _color = State(initialValue: FolderStyle.clampedColor(initialColor))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Spacer()
                        Text(emoji)
                            .font(.system(size: 64))
                            .frame(width: 120, height: 120)
                            .background(Circle().fill(Color(hex: FolderStyle.palette[color]).opacity(0.22)))
                        Spacer()
                    }
                    TextField("Folder name", text: $name)
                        .font(Theme.Typography.title(20))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.Palette.elevated))
                        .focused($nameFocused)
                        .onChange(of: name) { _, newValue in
                            if newValue.count > MixFolder.nameLimit { name = String(newValue.prefix(MixFolder.nameLimit)) }
                        }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Icon").engraved(size: 10)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                            ForEach(FolderStyle.emojis, id: \.self) { option in
                                Button {
                                    emoji = option
                                } label: {
                                    Text(option)
                                        .font(.system(size: 22))
                                        .frame(maxWidth: .infinity, minHeight: 40)
                                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(option == emoji ? Theme.Palette.pressed : Color.clear))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(option == emoji ? .isSelected : [])
                            }
                        }
                    }
                    if showsColor {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Colour").engraved(size: 10)
                            HStack(spacing: 12) {
                                ForEach(FolderStyle.palette.indices, id: \.self) { index in
                                    Button {
                                        color = index
                                    } label: {
                                        Circle()
                                            .fill(Color(hex: FolderStyle.palette[index]))
                                            .frame(width: 32, height: 32)
                                            .overlay(Circle().strokeBorder(Theme.Palette.cream, lineWidth: index == color ? 3 : 0).padding(-4))
                                            .frame(width: Theme.Metrics.minTouch, height: Theme.Metrics.minTouch)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Colour \(index + 1)")
                                    .accessibilityAddTraits(index == color ? .isSelected : [])
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.Palette.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundStyle(Theme.Palette.textSecondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                let isValid = !name.trimmingCharacters(in: .whitespaces).isEmpty
                Button("Save") {
                    onSave(name, emoji, color)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.45)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .background(Theme.Palette.canvas)
            }
            .onAppear { nameFocused = name.isEmpty }
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.Palette.canvas)
    }
}
