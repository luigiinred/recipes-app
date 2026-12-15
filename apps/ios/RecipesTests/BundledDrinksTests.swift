import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Bundled drinks")
struct BundledDrinksTests {
    @Test("the app ships every drink with its photo")
    func shipsDrinksAndPhotos() throws {
        let folder = try #require(Bundle.main.url(forResource: "DrinksData", withExtension: nil))
        let photos = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("photos").path)
        #expect(photos.count > 400)
        #expect(CocktailDB.saved(at: folder.appendingPathComponent("cocktaildb.json"), photos: folder.appendingPathComponent("photos")) != nil)
    }
}
