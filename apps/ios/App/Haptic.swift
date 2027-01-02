import SwiftUI

/// What a haptic means, the same everywhere. Each action plays one, and nothing plays for scrolling or for changes nobody made.
enum Haptic: CaseIterable {
    /// Moved to another choice.
    case tick
    /// Checked or switched something.
    case snap
    /// Something landed in its place.
    case drop
    /// Finished something.
    case done
    /// Something went wrong, always with a message on screen.
    case problem

    // SwiftUI's sensoryFeedback plays light and medium impacts alike, so these go through UIKit.
    @MainActor
    func play() {
        #if os(iOS)
        switch self {
        case .tick: UISelectionFeedbackGenerator().selectionChanged()
        case .snap: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .drop: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .done: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .problem: UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        #endif
    }

    /// Checking off the last thing on a list finishes it.
    static func checking(leaving remaining: Int) -> Haptic { remaining == 0 ? .done : .snap }
}

extension View {
    func haptic<T: Equatable>(_ haptic: Haptic, trigger: T, when condition: @escaping (_ old: T, _ new: T) -> Bool = { _, _ in true }) -> some View {
        onChange(of: trigger) { old, new in
            if condition(old, new) { haptic.play() }
        }
    }
}
