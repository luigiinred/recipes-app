import SwiftUI

enum AppIconChoice: String, CaseIterable, Identifiable {
    case pot = "Pot"
    case fryingPan = "FryingPan"
    case eggsInSauce = "EggsInSauce"
    case pizza = "Pizza"
    case ramen = "Ramen"
    case pancakes = "Pancakes"
    case cherryPie = "CherryPie"
    case salad = "Salad"
    case tomato = "Tomato"
    case savedTomato = "SavedTomato"
    case classic = "Classic"

    var id: String { rawValue }
    var alternateName: String? { self == .pot ? nil : rawValue }
    var previewName: String { rawValue + "Preview" }

    var title: String {
        switch self {
        case .pot: "Pot"
        case .fryingPan: "Frying Pan"
        case .eggsInSauce: "Eggs in Sauce"
        case .pizza: "Pizza"
        case .ramen: "Ramen"
        case .pancakes: "Pancakes"
        case .cherryPie: "Cherry Pie"
        case .salad: "Salad"
        case .tomato: "Tomato"
        case .savedTomato: "Saved Tomato"
        case .classic: "Classic"
        }
    }

    @MainActor static var current: AppIconChoice {
        #if os(macOS)
        UserDefaults.standard.string(forKey: AppSettings.Key.macAppIcon).flatMap(Self.init) ?? .pot
        #else
        UIApplication.shared.alternateIconName.flatMap(Self.init) ?? .pot
        #endif
    }

    @MainActor func apply() async throws {
        #if os(macOS)
        UserDefaults.standard.set(rawValue, forKey: AppSettings.Key.macAppIcon)
        showInDock()
        #else
        try await UIApplication.shared.setAlternateIconName(alternateName)
        #endif
    }

    #if os(macOS)
    // macOS has no alternate icons: the Dock shows this image only while the app runs, so it's set at every launch.
    @MainActor func showInDock() {
        guard self != .pot else { return NSApplication.shared.applicationIconImage = nil }
        let renderer = ImageRenderer(content: AppIconImage(choice: self, size: 824).frame(width: 1024, height: 1024))
        NSApplication.shared.applicationIconImage = renderer.nsImage
    }
    #endif
}

struct AppIconImage: View {
    let choice: AppIconChoice
    let size: CGFloat

    var body: some View {
        Image(choice.previewName)
            .resizable()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

struct AppIconPicker: View {
    @State private var selected = AppIconChoice.current
    @State private var failed = false
    @ScaledMetric(relativeTo: .caption) private var nameWidth = 60.0
    @Environment(\.appearance) private var palette
    @Environment(\.appAccent) private var accent

    var body: some View {
        FittingGrid(columns: [5, 3, 2, 1], minimumWidth: max(nameWidth + 8, 88), spacing: 8, rowSpacing: 16) {
            ForEach(AppIconChoice.allCases) { choice in
                Button { choose(choice) } label: { cell(choice) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(choice.title) app icon")
                    .accessibilityAddTraits(selected == choice ? .isSelected : [])
            }
        }
        .padding(.vertical, 16)
        .background(palette.surface.map(AnyShapeStyle.init) ?? AnyShapeStyle(.background.secondary), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .alert("Couldn't Change the Icon", isPresented: $failed) {} message: { Text("Try again in a moment.") }
    }

    private func cell(_ choice: AppIconChoice) -> some View {
        let isSelected = selected == choice
        return VStack(spacing: 6) {
            AppIconImage(choice: choice, size: 64)
                .padding(4)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
                        .strokeBorder(isSelected ? accent : .clear, lineWidth: 3)
                }
            Text(choice.title)
                .appFont(.caption, weight: isSelected ? .bold : .regular)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func choose(_ choice: AppIconChoice) {
        let previous = selected
        selected = choice
        Task {
            do { try await choice.apply() } catch {
                selected = previous
                failed = true
            }
        }
    }
}
