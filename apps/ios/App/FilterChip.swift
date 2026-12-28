import SwiftUI

/// A filter chip on Liquid Glass; a picked one is tinted with the accent.
struct FilterChip: View {
    @Environment(\.appAccent) private var accent
    let title: String
    var selected = false
    var symbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                if let symbol { Image(systemName: symbol).appFont(.caption, weight: .bold) }
            }
            .appFont(.subheadline, weight: .medium)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .glassEffect(selected ? .regular.tint(accent).interactive() : .regular.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
