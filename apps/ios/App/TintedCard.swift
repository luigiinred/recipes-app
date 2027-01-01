import SwiftUI

extension View {
    /// The quiet card behind tiles that open a page and notes in the page.
    func tintedCard() -> some View { modifier(TintedCard()) }
}

private struct TintedCard: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
        content
            .background(.well, in: shape)
            .contentShape(shape)
    }
}

/// A full-width tile that opens a page: a symbol, a title over a gray line, and a chevron.
struct LinkTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let symbol: String
    let title: String
    var detail: String?

    var body: some View {
        let lines = typeSize.isAccessibilitySize ? nil : 1
        HStack(spacing: 14) {
            Image(systemName: symbol).appFont(.title2, weight: .semibold).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(.headline).lineLimit(lines)
                if let detail, !detail.isEmpty { Text(detail).appFont(.subheadline).foregroundStyle(Color.secondary).lineLimit(lines) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").appFont(.footnote, weight: .semibold).foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tintedCard()
    }
}
