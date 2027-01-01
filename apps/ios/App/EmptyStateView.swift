import RecipeKit
import SwiftUI

/// A screen with nothing on it yet: a food on paper, a title, a line of help and optional buttons.
/// Without a food it shows a plain symbol, for errors and searches that found nothing.
struct EmptyStateView<Actions: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSize
    let symbol: String
    var food: Food?
    let title: String
    var message: String?
    @ViewBuilder var actions: Actions

    init(symbol: String, food: Food? = nil, title: String, message: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.food = food
        self.title = title
        self.message = message
        self.actions = actions()
    }

    private var artSize: CGFloat { sizeClass == .compact ? 200 : 240 }

    var body: some View {
        Group {
            if let food {
                ViewThatFits(in: .vertical) {
                    page { art(food, size: artSize) }
                    if verticalSize == .compact {
                        beside(food, size: 160)
                        beside(food, size: 120)
                    } else {
                        page { art(food, size: 120) }
                    }
                    ScrollView { page { EmptyView() }.frame(maxWidth: .infinity) }.scrollBounceBehavior(.basedOnSize)
                }
            } else {
                page { StateSymbol(name: symbol) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    private func beside(_ food: Food, size: CGFloat) -> some View {
        HStack(spacing: 0) {
            art(food, size: size)
            page(.leading) { EmptyView() }
        }
    }

    private func art(_ food: Food, size: CGFloat) -> some View {
        PaperPicture(food: food, scale: 0.88)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .lands()
    }

    private func page(_ alignment: HorizontalAlignment = .center, @ViewBuilder picture: () -> some View) -> some View {
        let textAlignment: TextAlignment = alignment == .center ? .center : .leading
        return VStack(alignment: alignment, spacing: 8) {
            picture().padding(.bottom, food == nil ? 8 : 20)
            Text(title).appFont(.title, weight: .semibold).multilineTextAlignment(textAlignment)
            if let message {
                Text(message).appFont(.body).foregroundStyle(.secondary).multilineTextAlignment(textAlignment).fixedSize(horizontal: false, vertical: true)
            }
            actions.buttonStyle(.bordered).padding(.top, 16)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, alignment == .center ? 28 : 0)
        .frame(maxWidth: 380, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(symbol: String, food: Food? = nil, title: String, message: String? = nil) {
        self.init(symbol: symbol, food: food, title: title, message: message) { EmptyView() }
    }

    static func search(_ text: String) -> Self {
        Self(symbol: "magnifyingglass", title: "No results for “\(text)”", message: "Check the spelling or try a new search.")
    }
}

/// The plain symbol at the top of a status screen.
struct StateSymbol: View {
    let name: String

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 44, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(minHeight: 56)
            .accessibilityHidden(true)
    }
}

/// Something went wrong or needs a look. The words stay in the text color, since the accent can be red too.
struct WarningLabel: View {
    let message: String
    var tint = Color.red

    var body: some View {
        Label {
            Text(message).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(tint)
        }
    }
}
