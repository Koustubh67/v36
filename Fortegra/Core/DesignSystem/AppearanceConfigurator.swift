import SwiftUI
import UIKit

/// Applies the matte-hardware theme to UIKit-backed chrome (tab bar, navigation bars).
enum AppearanceConfigurator {
    @MainActor
    static func apply() {
        let tabBar = UITabBarAppearance()
        tabBar.configureWithDefaultBackground()
        tabBar.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        tabBar.backgroundColor = UIColor(Theme.Palette.canvas).withAlphaComponent(0.72)
        tabBar.shadowColor = UIColor(white: 1, alpha: 0.06)
        let item = tabBar.stackedLayoutAppearance
        item.normal.iconColor = UIColor(Theme.Palette.textTertiary)
        item.normal.titleTextAttributes = [.foregroundColor: UIColor(Theme.Palette.textTertiary), .font: UIFont.systemFont(ofSize: 10, weight: .semibold)]
        item.selected.titleTextAttributes = [.foregroundColor: UIColor(Theme.Palette.action), .font: UIFont.systemFont(ofSize: 10, weight: .bold)]
        UITabBar.appearance().standardAppearance = tabBar
        UITabBar.appearance().scrollEdgeAppearance = tabBar

        let navBar = UINavigationBarAppearance()
        navBar.configureWithOpaqueBackground()
        navBar.backgroundColor = UIColor(Theme.Palette.canvas)
        navBar.shadowColor = .clear
        navBar.titleTextAttributes = [.foregroundColor: UIColor(Theme.Palette.cream)]
        navBar.largeTitleTextAttributes = [.foregroundColor: UIColor(Theme.Palette.cream)]
        UINavigationBar.appearance().standardAppearance = navBar
        UINavigationBar.appearance().scrollEdgeAppearance = navBar
        UINavigationBar.appearance().compactAppearance = navBar
    }
}
