#if os(iOS)
import SwiftUI
import UIKit

/// `Color.accentColor` follows UIKit's tint, which SwiftUI's `.tint` reaches inside a navigation stack but not in a full-screen cover or a sheet.
/// Only the window takes the accent: every view inherits it, while bar buttons keep the text color.
@MainActor
enum ThemeTint {
    static func apply(_ shade: Shade) {
        let tint = UIColor(shade.accent)
        for window in UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows }).flatMap({ $0 }) {
            window.tintColor = tint
            // Backgrounds UIKit draws itself come in a raised gray as well as black.
            window.traitOverrides.userInterfaceLevel = shade.isRaisedDark ? .elevated : .base
        }
    }
}

/// Navigation titles and tab labels are drawn by UIKit, which ignores SwiftUI's font design, so they get the app's serif here.
@MainActor
enum ThemeFonts {
    private static var applied = false

    static func apply() {
        // Snapshot tests render the same views in one process; they keep UIKit's own fonts so references stay stable.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil, !applied else { return }
        applied = true

        let title: [NSAttributedString.Key: Any] = [.font: font(.headline, .semibold)]
        let largeTitle: [NSAttributedString.Key: Any] = [.font: font(.largeTitle, .heavy)]
        let tabLabel: [NSAttributedString.Key: Any] = [.font: font(.caption2, .medium)]

        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = title
        bar.largeTitleTextAttributes = largeTitle
        let item = UITabBarItem.appearance()
        for state in [UIControl.State.normal, .selected] { item.setTitleTextAttributes(tabLabel, for: state) }

        for window in UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows }).flatMap({ $0 }) {
            restyle(window, title: title, largeTitle: largeTitle, tabLabel: tabLabel)
        }
    }

    private static func font(_ textStyle: UIFont.TextStyle, _ weight: UIFont.Weight) -> UIFont {
        let size = UIFont.preferredFont(forTextStyle: textStyle).pointSize
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    /// Bars that are already on screen keep the attributes they were made with, so they are updated in place.
    private static func restyle(_ view: UIView, title: [NSAttributedString.Key: Any], largeTitle: [NSAttributedString.Key: Any], tabLabel: [NSAttributedString.Key: Any]) {
        if let bar = view as? UINavigationBar {
            bar.titleTextAttributes = title
            bar.largeTitleTextAttributes = largeTitle
            bar.setNeedsLayout()
        } else if let bar = view as? UITabBar {
            for item in bar.items ?? [] {
                for state in [UIControl.State.normal, .selected] { item.setTitleTextAttributes(tabLabel, for: state) }
            }
        }
        for subview in view.subviews { restyle(subview, title: title, largeTitle: largeTitle, tabLabel: tabLabel) }
    }
}
#endif
