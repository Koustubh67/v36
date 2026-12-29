import Foundation
import Observation

@MainActor
@Observable
final class OnboardingViewModel {
    let pages: [OnboardingPage]
    var currentIndex = 0

    @ObservationIgnored private let onFinish: () -> Void

    init(pages: [OnboardingPage] = OnboardingPage.all, onFinish: @escaping () -> Void) {
        self.pages = pages
        self.onFinish = onFinish
    }

    var currentPage: OnboardingPage { pages[min(max(currentIndex, 0), pages.count - 1)] }
    var isLastPage: Bool { currentIndex >= pages.count - 1 }
    var primaryButtonTitle: String { isLastPage ? "Start Mixing" : "Next" }

    func advance() {
        if isLastPage {
            onFinish()
        } else {
            currentIndex += 1
        }
    }

    func skip() {
        onFinish()
    }
}
