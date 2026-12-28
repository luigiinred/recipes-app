import SwiftUI

extension GeometryProxy {
    /// The fold of an unfolded iPhone Duo held like a book, in this view's space, when it runs down through the view.
    var verticalFold: CGRect? {
        #if os(iOS)
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).first { $0.isActive && $0.frame.height > $0.frame.width }?.frame
        }
        #endif
        return nil
    }
}

extension View {
    /// Closes the sidebar while the device is unfolded, so this screen gets both pages.
    func collapsesSidebarWhenUnfolded() -> some View { modifier(UnfoldedSidebarCollapse()) }
}

private struct UnfoldedSidebarCollapse: ViewModifier {
    @Environment(\.sidebarVisibility) private var sidebar
    @State private var unfolded = false

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 27.1, *) {
            content
                .onHingeChange { _, new in unfolded = new.hinge.map { $0.status != .closed } ?? false }
                .onChange(of: unfolded) { if unfolded { sidebar?.wrappedValue = .detailOnly } }
        } else {
            content
        }
        #else
        content
        #endif
    }
}
