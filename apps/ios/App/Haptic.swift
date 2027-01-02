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

    var feedback: SensoryFeedback {
        switch self {
        case .tick: .selection
        case .snap: .impact(weight: .light)
        case .drop: .impact(weight: .medium)
        case .done: .success
        case .problem: .error
        }
    }

    /// For buttons in menus, swipe actions and sheets, which are gone before a view could play it.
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
    func haptic<T: Equatable>(_ haptic: Haptic, trigger: T) -> some View {
        sensoryFeedback(haptic.feedback, trigger: trigger)
    }

    func haptic<T: Equatable>(_ haptic: Haptic, trigger: T, when condition: @escaping (_ old: T, _ new: T) -> Bool) -> some View {
        sensoryFeedback(haptic.feedback, trigger: trigger, condition: condition)
    }
}
