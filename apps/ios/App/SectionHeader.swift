import RecipeKit
import SwiftUI

/// The one heading for a section or shelf: the title on the left, an optional View All at the right.
struct SectionHeader: View {
    struct Accessory {
        let title: String
        var symbol = "chevron.right"
        /// Turns the chevron over, for a Show All that's open.
        var turned = false
        var accessibilityLabel: String?
        let action: () -> Void
    }

    let title: String
    var subtitle: String?
    var food: Food?
    var accessory: Accessory?
    /// Keeps the link by the title, where bar buttons cover the trailing edge.
    var linkBesideTitle = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let food {
                FoodDisc(food: food)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                    .padding(.trailing, 2)
            }
            VStack(alignment: .leading, spacing: 2) {
                // A list dims its headers' hierarchical styles, so these are plain colors.
                Text(title).appFont(.title3, weight: .bold).foregroundStyle(Color.primary).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).appFont(.subheadline).foregroundStyle(Color.secondary) }
            }
            if linkBesideTitle { Color.clear.frame(width: 4, height: 1) } else { Spacer(minLength: 8) }
            if let accessory {
                Button(action: accessory.action) {
                    HStack(spacing: 4) {
                        Text(accessory.title)
                        Image(systemName: accessory.symbol)
                            .appFont(.caption, weight: .semibold)
                            .rotationEffect(.degrees(accessory.turned ? 180 : 0))
                    }
                    .appFont(.subheadline, weight: .medium)
                    .foregroundStyle(.tint)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(accessory.accessibilityLabel ?? accessory.title)
            }
            if linkBesideTitle { Spacer(minLength: 0) }
        }
        .rises(once: "heading.\(title)")
    }
}
