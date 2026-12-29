import SwiftUI

/// "Add a song to Deck A" — Explore in picker mode.
struct TrackPickerSheet: View {
    let deck: DeckID
    @State var viewModel: ExploreViewModel
    let onPick: (Track) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ExploreView(viewModel: viewModel, pickTarget: deck, onPick: { track in
                onPick(track)
                dismiss()
            })
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Theme.Palette.textPrimary)
                }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Palette.canvas)
    }
}

/// Save the current mix, or add one song, into a folder (creating one inline if needed).
struct SaveToFolderSheet: View {
    @State var viewModel: SaveToFolderViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: Field?

    private enum Field { case title, newFolder }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(viewModel.isMix ? "Mix name" : "Song").engraved(size: 10)
                        TextField("Name", text: $viewModel.title)
                            .font(Theme.Typography.headline(17))
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Palette.elevated))
                            .focused($focusedField, equals: .title)
                            .submitLabel(.done)
                            .disabled(!viewModel.isMix)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Choose a folder").engraved(size: 10)
                        if viewModel.folders.isEmpty {
                            Text("You don't have folders yet — pick a starter or make your own.")
                                .font(Theme.Typography.label(13))
                                .foregroundStyle(Theme.Palette.textSecondary)
                            presetRow
                        } else {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                ForEach(viewModel.folders) { folder in
                                    FolderChoice(folder: folder, isSelected: viewModel.selectedFolderID == folder.id) {
                                        viewModel.selectedFolderID = folder.id
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("New folder").engraved(size: 10)
                        HStack(spacing: 10) {
                            Menu {
                                ForEach(FolderStyle.emojis, id: \.self) { emoji in
                                    Button(emoji) { viewModel.newFolderEmoji = emoji }
                                }
                            } label: {
                                Text(viewModel.newFolderEmoji)
                                    .font(.system(size: 24))
                                    .frame(width: 50, height: 50)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Palette.elevated))
                            }
                            .accessibilityLabel("Folder icon \(viewModel.newFolderEmoji)")
                            TextField("e.g. Party, Love, Gym", text: $viewModel.newFolderName)
                                .font(Theme.Typography.body(16))
                                .foregroundStyle(Theme.Palette.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 50)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Palette.elevated))
                                .focused($focusedField, equals: .newFolder)
                                .submitLabel(.done)
                                .onSubmit { viewModel.createFolder() }
                            Button {
                                viewModel.createFolder()
                                focusedField = nil
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Theme.Palette.ink)
                                    .frame(width: 50, height: 50)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Palette.cream))
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.newFolderName.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityLabel("Create folder")
                        }
                        if !viewModel.folders.isEmpty { presetRow }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.Palette.canvas)
            .navigationTitle(viewModel.headline)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundStyle(Theme.Palette.textSecondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if viewModel.save() { dismiss() }
                } label: {
                    Label("Save", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!viewModel.canSave)
                .opacity(viewModel.canSave ? 1 : 0.45)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .background(Theme.Palette.canvas)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Palette.canvas)
    }

    private var presetRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(FolderStyle.presets.filter { preset in !viewModel.folders.contains { $0.name.caseInsensitiveCompare(preset.name) == .orderedSame } }) { preset in
                    Button("\(preset.emoji) \(preset.name)") { viewModel.createPreset(preset) }
                        .buttonStyle(ChipButtonStyle(isSelected: false))
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

private struct FolderChoice: View {
    let folder: MixFolder
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let tint = Color(hex: FolderStyle.palette[FolderStyle.clampedColor(folder.color)])
        Button(action: action) {
            HStack(spacing: 10) {
                Text(folder.emoji).font(.system(size: 22))
                Text(folder.name)
                    .font(Theme.Typography.headline(15))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? tint : Theme.Palette.textTertiary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(isSelected ? tint.opacity(0.16) : Theme.Palette.elevated))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(isSelected ? tint : Theme.Palette.hairline, lineWidth: isSelected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Six-step beginner guide.
struct HowToMixSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let steps: [(symbol: String, tint: Color, title: String, body: String)] = [
        ("plus.circle.fill", Theme.Palette.deckA, "Add two songs", "Tap record A and pick a song, then do the same on record B."),
        ("play.fill", Theme.Palette.deckA, "Play Deck A", "Press ▶ on A. Keep the crossfader on the A side so the crowd hears A."),
        ("metronome.fill", Theme.Palette.deckB, "Match the speed", "Press SYNC on B. Now both songs move at the same tempo."),
        ("slider.horizontal.3", Theme.Palette.deckB, "Blend them", "Press ▶ on B and PulseDeck slides smoothly from A to B for you. Want to do it by hand? Grab the crossfader any time."),
        ("hands.clap.fill", Theme.Palette.marigold, "Add desi flavour", "Open Sounds and tap tabla or dhol pads on the beat, or switch on a rhythm loop."),
        ("folder.fill", Theme.Palette.rani, "Save it", "Tap Save to keep the mix in a folder like Party or Love."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Mix like a DJ in six steps")
                        .font(Theme.Typography.display(26))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 14) {
                            ZStack {
                                Circle().fill(step.tint.opacity(0.16))
                                Image(systemName: step.symbol)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(step.tint)
                            }
                            .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(index + 1). \(step.title)")
                                    .font(Theme.Typography.headline(16))
                                    .foregroundStyle(Theme.Palette.textPrimary)
                                Text(step.body)
                                    .font(Theme.Typography.body(14))
                                    .foregroundStyle(Theme.Palette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("Tip: touch a record to hold it, turn it to scratch, and let go to keep playing.")
                        .font(Theme.Typography.label(13))
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
                .padding(22)
            }
            .background(Theme.Palette.canvas)
            .safeAreaInset(edge: .bottom) {
                Button("Let's mix") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 22)
                    .padding(.bottom, 8)
                    .background(Theme.Palette.canvas)
            }
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Palette.canvas)
    }
}
