import SwiftUI

/// The app's own link, to send to a friend.
enum AppShare {
    static let message = "I keep all my recipes in Recipes. It's free, open source, and has no ads or account."
}

/// Shares the app from a button, and says so only when something was really shared, which `ShareLink` can't.
struct AppShareButton<Label: View>: View {
    @State private var source = ShareSource()
    let link: URL
    let onShared: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button { source.share([AppShare.message, link], onShared: onShared) } label: { label }
            .background { ShareAnchor(source: source).accessibilityHidden(true) }
    }
}

#if os(iOS)
@MainActor
private final class ShareSource {
    weak var view: UIView?

    func share(_ items: [Any], onShared: @escaping () -> Void) {
        guard let view, var host = view.window?.rootViewController else { return }
        while let next = host.presentedViewController, !next.isBeingDismissed { host = next }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, completed, _, _ in if completed { onShared() } }
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = view.bounds
        host.present(sheet, animated: true)
    }
}

private struct ShareAnchor: UIViewRepresentable {
    let source: ShareSource

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        source.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
#else
@MainActor
private final class ShareSource: NSObject, NSSharingServicePickerDelegate {
    weak var view: NSView?
    private var onShared: () -> Void = {}

    func share(_ items: [Any], onShared: @escaping () -> Void) {
        guard let view else { return }
        self.onShared = onShared
        let picker = NSSharingServicePicker(items: items)
        picker.delegate = self
        picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service != nil { onShared() }
    }
}

private struct ShareAnchor: NSViewRepresentable {
    let source: ShareSource

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        source.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
#endif
