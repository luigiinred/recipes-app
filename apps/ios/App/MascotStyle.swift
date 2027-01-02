import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

extension Color {
    /// The warm page color behind welcome and import pages: cream by day, a dark cocoa by night.
    static var paper: Color {
        #if os(iOS)
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.11, green: 0.09, blue: 0.08, alpha: 1) : UIColor(red: 0.99, green: 0.97, blue: 0.93, alpha: 1) })
        #else
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(red: 0.11, green: 0.09, blue: 0.08, alpha: 1) : NSColor(red: 0.99, green: 0.97, blue: 0.93, alpha: 1) })
        #endif
    }
}

private struct PaperBackground: ViewModifier {
    @Environment(\.appearance) private var appearance

    func body(content: Content) -> some View {
        content.background((appearance.canvas ?? Color.paper).ignoresSafeArea())
    }
}

extension View {
    func paperBackground() -> some View { modifier(PaperBackground()) }
}

/// A full-width rounded button in the accent color, or a quiet outline.
struct PaperButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appFont(.headline, weight: .semibold)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(Theme.accent))
            .background {
                if prominent {
                    RoundedRectangle(cornerRadius: Radius.medium, style: .continuous).fill(Theme.accent)
                } else {
                    RoundedRectangle(cornerRadius: Radius.medium, style: .continuous).strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1.5)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}
