import RecipeKit
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// An ingredient with its amount in bold, the item in the surrounding style, and its preparation in grey italics.
struct IngredientLine: View {
    @Environment(\.recipeTint) private var recipeTint
    let text: String

    var body: some View {
        Text(Self.styled(text, amountColor: recipeTint))
    }

    static func styled(_ text: String, amountColor: Color? = nil) -> AttributedString {
        let ingredient = Ingredient(parsing: text)
        var result = AttributedString()
        if !ingredient.amount.isEmpty {
            var amount = AttributedString(ingredient.displayAmount + " ")
            amount.inlinePresentationIntent = .stronglyEmphasized
            amount.foregroundColor = amountColor
            result += amount
        }
        return result + AttributedString(ingredient.name) + note(ingredient)
    }

    static func note(_ ingredient: Ingredient) -> AttributedString {
        guard !ingredient.preparation.isEmpty else { return AttributedString() }
        var note = AttributedString(" " + ingredient.preparation)
        note.inlinePresentationIntent = .emphasized
        note.foregroundColor = .quietInk
        return note
    }
}

extension View {
    /// Press and hold an ingredient to see its amount in other units; choosing one copies it.
    func conversionMenu(for text: String) -> some View {
        modifier(ConversionMenu(text: text))
    }
}

private struct ConversionMenu: ViewModifier {
    @Environment(\.accentInk) private var ink
    let text: String

    func body(content: Content) -> some View {
        let ingredient = Ingredient(parsing: text)
        let options = ingredient.conversions
        if options.isEmpty {
            content
        } else {
            content.contextMenu {
                Section("\(ingredient.displayAmount) is") {
                    ForEach(options, id: \.self) { option in
                        Button(option, systemImage: "doc.on.doc") { Self.copy(option) }
                    }
                }
            } preview: {
                // The row has no background of its own, so lifting it would leave the words floating over the page.
                Text(IngredientLine.styled(text, amountColor: ink))
                    .appFont(.title3)
                    .padding(.horizontal, 20).padding(.vertical, 14)
                    .appTheme()
            }
        }
    }

    private static func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
