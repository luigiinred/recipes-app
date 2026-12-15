import SwiftUI

/// The app's photo card, App Store style: the photo fills a rounded card, and a blur of the photo at its foot
/// carries an optional kicker, the title, and a line of detail.
struct PhotoCard<Photo: View, Detail: View>: View {
    var kicker: String?
    let title: String
    var aspectRatio: CGFloat = 4 / 3
    @ViewBuilder let photo: Photo
    @ViewBuilder var detail: Detail

    static var cornerRadius: CGFloat { 24 }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let kicker, !kicker.isEmpty {
                Text(kicker).appFont(.caption, weight: .bold).textCase(.uppercase).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
            }
            Text(title).appFont(.title3, weight: .bold).lineLimit(2).foregroundStyle(.white)
            detail.foregroundStyle(.white)
        }
        .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fade: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.45)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay { photo }
            .overlay {
                // Blurs over the page color, so a see-through placeholder doesn't blur to black.
                photo
                    .background(.background)
                    .blur(radius: 22, opaque: false)
                    .mask(alignment: .bottom) { caption.hidden().background(fade) }
            }
            .overlay(alignment: .bottom) {
                caption
                    .background { LinearGradient(colors: [.clear, .black.opacity(0.3)], startPoint: .top, endPoint: .bottom).mask(fade) }
                    .environment(\.colorScheme, .dark)
            }
            .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}

extension PhotoCard where Detail == EmptyView {
    init(kicker: String? = nil, title: String, aspectRatio: CGFloat = 4 / 3, @ViewBuilder photo: () -> Photo) {
        self.init(kicker: kicker, title: title, aspectRatio: aspectRatio, photo: photo, detail: { EmptyView() })
    }
}
