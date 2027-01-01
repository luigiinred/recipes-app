#if os(iOS)
import Testing
import UIKit
@testable import Recipes

@MainActor
struct AppIconTests {
    @Test("every icon choice is built into the app and has a preview", arguments: AppIconChoice.allCases)
    func choiceIsBundled(_ choice: AppIconChoice) throws {
        #expect(UIImage(named: choice.previewName) != nil)
        guard let name = choice.alternateName else { return }
        let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(alternates[name] != nil)
    }
}
#endif
