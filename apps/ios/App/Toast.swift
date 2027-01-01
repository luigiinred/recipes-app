import SwiftUI

/// A short message at the bottom of the window, with an optional Undo or other action, that clears itself after a few seconds.
@MainActor
@Observable
final class ToastCenter {
    static let shared = ToastCenter()
    static let duration: Duration = .seconds(3)

    struct Toast: Identifiable {
        let id = UUID()
        let message: String
        let symbol: String
        let actionTitle: String
        let action: (() async -> Void)?
    }

    private(set) var current: Toast? {
        get {
            _ = changes
            return stored
        }
        set {
            stored = newValue
            changes += 1
        }
    }
    private var stored: Toast?
    // A page redrawing while `stored` is being set misses it, so this changes once it's in place.
    private var changes = 0
    private var dismissal: Task<Void, Never>?
    /// Pages on screen that show toasts themselves; with none, the window does.
    fileprivate var pages: [UUID] = []

    func show(_ message: String, symbol: String = "checkmark.circle.fill", undo: (() async -> Void)? = nil) {
        show(Toast(message: message, symbol: symbol, actionTitle: "Undo", action: undo), for: Self.duration)
    }

    /// Offers a next step rather than an undo, and stays up long enough to take it.
    func show(_ message: String, symbol: String = "checkmark.circle.fill", offering title: String, action: @escaping () async -> Void) {
        show(Toast(message: message, symbol: symbol, actionTitle: title, action: action), for: .seconds(7))
    }

    private func show(_ toast: Toast, for duration: Duration) {
        withAnimation(.snappy) { current = toast }
        dismissal?.cancel()
        dismissal = Task {
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            dismiss(toast.id)
        }
    }

    func dismiss(_ id: UUID? = nil) {
        guard id == nil || current?.id == id else { return }
        withAnimation(.snappy) { current = nil }
    }

    func performAction() {
        guard let action = current?.action else { return }
        dismiss()
        Task { await action() }
    }
}

extension View {
    func toastHost() -> some View { modifier(ToastHost()) }

    /// Shows toasts on this page instead of the window, level with the page's own bottom cards.
    func pageToastHost(clearance: CGFloat = 0) -> some View { modifier(PageToastHost(clearance: clearance)) }

    /// The glass card that floats at the bottom of a page.
    func bottomCard() -> some View {
        padding(.vertical, 12)
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .frame(minHeight: 60)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: 560)
    }
}

private struct ToastHost: ViewModifier {
    private let center = ToastCenter.shared
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Clears the search field at the bottom of the iPhone's pages.
    private var clearance: CGFloat { sizeClass == .compact ? 52 : 0 }
    #else
    private let clearance: CGFloat = 0
    #endif

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if center.pages.isEmpty, let toast = center.current { ToastCard(toast: toast).padding(.bottom, clearance) }
        }
    }
}

private struct PageToastHost: ViewModifier {
    /// Clears controls that float at the bottom of the page.
    let clearance: CGFloat
    private let center = ToastCenter.shared
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if center.pages.last == id, let toast = center.current { ToastCard(toast: toast).padding(.bottom, clearance) }
            }
            .onAppear { if !center.pages.contains(id) { center.pages.append(id) } }
            .onDisappear { center.pages.removeAll { $0 == id } }
    }
}

private struct ToastCard: View {
    @Environment(\.appAccent) private var accent
    private let center = ToastCenter.shared
    let toast: ToastCenter.Toast

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.symbol).appFont(.title3).foregroundStyle(accent)
            Text(toast.message).appFont(.subheadline, weight: .medium).lineLimit(2)
            Spacer(minLength: 8)
            if toast.action != nil {
                Button(toast.actionTitle) { center.performAction() }
                    .fixedSize()
                    .appFont(.subheadline, weight: .semibold)
                    .foregroundStyle(accent)
                    .buttonStyle(.borderless)
            }
        }
        .bottomCard()
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(toast.id)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: toast.actionTitle) { center.performAction() }
        .onTapGesture { center.dismiss() }
    }
}
