import SwiftUI

struct SettingsView: View {
    let viewModel: SettingsViewModel
    @State private var confirmFreeUp = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Text("Settings")
                        .font(Theme.Typography.display(34))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .padding(.top, 4)

                    hero

                    group("Learn") {
                        SettingsRow(icon: "graduationcap.fill", tint: Theme.Palette.marigold, title: "How to mix", detail: "6 quick steps", action: viewModel.showMixingTips)
                    }

                    group("Storage") {
                        SettingsRow(icon: "externaldrive.fill", tint: Theme.Palette.deckA, title: "Free up space", value: viewModel.savedSongsText, detail: "Songs kept after playing, so they start faster", action: { confirmFreeUp = true })
                        divider
                        SettingsRow(icon: "iphone", tint: Theme.Palette.mint, title: "Songs from your phone", value: "\(viewModel.importedCount)", action: viewModel.openMyMusic)
                        if viewModel.hiddenCount > 0 {
                            divider
                            SettingsRow(icon: "eye.slash.fill", tint: Theme.Palette.deckB, title: "Hidden songs", value: "\(viewModel.hiddenCount)", detail: "Tap to show them again", action: viewModel.clearHiddenSongs)
                        }
                    }

                    group("Your data") {
                        SettingsRow(icon: "trash.fill", tint: Theme.Palette.danger, title: "Delete all my data", detail: "Folders, mixes, your songs and settings", isDestructive: true, action: { confirmDelete = true })
                    }

                    Text("Version \(viewModel.appVersionText)")
                        .font(Theme.Typography.telemetry(11))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
                .padding(.horizontal, Theme.Metrics.gutter)
                .padding(.bottom, 32)
            }
            .background(Theme.Palette.canvas.ignoresSafeArea())
            .overlay(alignment: .top) { StatusBarScrim() }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { viewModel.onAppear() }
            .confirmationDialog("Free up space?", isPresented: $confirmFreeUp, titleVisibility: .visible) {
                Button("Free up \(viewModel.savedSongsText)", role: .destructive) { viewModel.freeUpSpace() }
            } message: {
                Text(viewModel.hasSavedSongs
                     ? "PulseDeck keeps songs you played so they start faster next time. Removing them is safe: they load again when you play them. Your folders and songs from your phone stay."
                     : "Nothing to remove right now. Songs you play are kept here so they start faster next time.")
            }
            .alert("Delete all your data?", isPresented: $confirmDelete) {
                Button("Delete everything", role: .destructive) { viewModel.deleteAllData() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes your folders, saved mixes, songs from your phone, kept songs and settings — on this phone and in the cloud. It can't be undone.")
            }
            .overlay {
                if viewModel.isErasing {
                    ZStack {
                        Color.black.opacity(0.55).ignoresSafeArea()
                        VStack(spacing: 12) {
                            ProgressView().tint(Theme.Palette.cream)
                            Text("Deleting your data…")
                                .font(Theme.Typography.label(14))
                                .foregroundStyle(Theme.Palette.textSecondary)
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private var hero: some View {
        HStack(spacing: 14) {
            PulseDeckLogo(size: 58, isAnimating: true)
            VStack(alignment: .leading, spacing: 4) {
                Text("PulseDeck")
                    .font(Theme.Typography.title(20))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("Your pocket DJ booth")
                    .font(Theme.Typography.label(13))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer()
        }
        .panel(padding: 16, corner: 22)
    }

    private var divider: some View {
        Rectangle().fill(Theme.Palette.hairline).frame(height: 1).padding(.leading, 58)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).engraved(size: 10)
            VStack(spacing: 0) { content() }
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.Palette.surface))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.Palette.hairline))
        }
    }
}

private struct SettingsRow: View {
    let icon: String
    let tint: Color
    let title: String
    var value: String?
    var detail: String?
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.Palette.ink)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.Typography.headline(16))
                        .foregroundStyle(isDestructive ? Theme.Palette.danger : Theme.Palette.textPrimary)
                    if let detail {
                        Text(detail)
                            .font(Theme.Typography.label(12))
                            .foregroundStyle(Theme.Palette.textTertiary)
                    }
                }
                Spacer()
                if let value {
                    Text(value)
                        .font(Theme.Typography.telemetry(13))
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
    }
}

private struct SettingsRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Theme.Palette.pressed.opacity(configuration.isPressed ? 1 : 0))
    }
}
