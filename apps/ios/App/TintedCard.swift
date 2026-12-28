import SwiftUI

extension View {
    /// The soft accent card behind tiles that open a page and notes in the page.
    func tintedCard() -> some View { modifier(TintedCard()) }
}

private struct TintedCard: ViewModifier {
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            // A light wash of the accent all but disappears on black.
            .background(accent.opacity(colorScheme == .dark ? 0.2 : 0.1), in: shape)
            .contentShape(shape)
    }
}

/// A full-width tile that opens a page: a symbol, a title over a gray line, and a chevron.
struct LinkTile: View {
    @Environment(\.appAccent) private var accent
    let symbol: String
    let title: String
    var detail: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).appFont(.title2).foregroundStyle(accent).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(.headline).lineLimit(1)
                if let detail, !detail.isEmpty { Text(detail).appFont(.subheadline).foregroundStyle(Color.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").appFont(.footnote, weight: .semibold).foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tintedCard()
    }
}
