import Foundation
import Observation

struct ToastMessage: Identifiable, Equatable {
    enum Style { case info, success, error }

    let id = UUID()
    let text: String
    let style: Style
}

/// App-wide navigation and transient feedback shared between tabs.
@MainActor
@Observable
final class NavigationState {
    var selectedTab: MainTab = .decks
    /// Settings → "Show mixing tips": the Decks screen opens the guide when it appears.
    var pendingGuide = false
    private(set) var toast: ToastMessage?

    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func showToast(_ text: String, style: ToastMessage.Style = .info) {
        toast = ToastMessage(text: text, style: style)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func reset() {
        selectedTab = .decks
        pendingGuide = false
        dismissToast()
    }

    func dismissToast() {
        toastTask?.cancel()
        toast = nil
    }
}
