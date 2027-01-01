import SwiftUI

extension View {
    /// Keeps a sheet with unsaved changes open when it's swiped down, and asks instead.
    func asksBeforeDismissing(_ isOn: Bool, ask: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(isOn)
            #if os(iOS)
            .background { DismissAttemptReader(attempted: ask) }
            #endif
    }
}

#if os(iOS)
/// SwiftUI reports no swipe on a sheet it won't dismiss, so this listens in front of the sheet's own delegate.
private struct DismissAttemptReader: UIViewControllerRepresentable {
    let attempted: () -> Void

    func makeUIViewController(context: Context) -> Reader { Reader() }
    func updateUIViewController(_ reader: Reader, context: Context) { reader.listener.attempted = attempted }

    final class Reader: UIViewController {
        let listener = Listener()

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            var top: UIViewController = self
            while let parent = top.parent { top = parent }
            guard top.presentingViewController != nil, let sheet = top.presentationController, sheet.delegate !== listener else { return }
            listener.original = sheet.delegate
            sheet.delegate = listener
        }
    }

    final class Listener: NSObject, UISheetPresentationControllerDelegate {
        weak var original: UIAdaptivePresentationControllerDelegate?
        var attempted: () -> Void = {}

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            original?.presentationControllerDidAttemptToDismiss?(presentationController)
            attempted()
        }

        override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || original?.responds(to: selector) == true }
        override func forwardingTarget(for selector: Selector!) -> Any? { original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector) }
    }
}
#endif
