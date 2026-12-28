import XCTest
@testable import RecipeKit

final class FeaturesTests: XCTestCase {
    func testIdeaIsARecipeWithNothingToCook() {
        XCTAssertTrue(Recipe(title: "Spaghetti", notes: "Use the good pasta").isIdea)
        XCTAssertFalse(Recipe(title: "Spaghetti", ingredients: ["1 lb spaghetti"]).isIdea)
        XCTAssertFalse(Recipe(title: "Spaghetti", steps: ["Boil the pasta."]).isIdea)
    }

    func testRecipesFittingACategory() {
        let chili = Recipe(title: "Black Bean Chili", ingredients: ["1 can beans", "2 tbsp chili powder"], tags: ["Dinner/Mains"])
        let minestrone = Recipe(title: "Minestrone Soup", ingredients: ["1 onion", "2 cups broth"])
        let cake = Recipe(title: "Lemon Cake", ingredients: ["2 cups flour", "1 lemon"])
        let lemonade = Recipe(title: "Pink Lemonade", ingredients: ["4 lemons", "1 cup sugar"], tags: ["Drink"])
        let library = [chili, minestrone, cake, lemonade]

        XCTAssertEqual(RecipeTags.recipes(fitting: "Soup", among: library).map(\.title), ["Black Bean Chili", "Minestrone Soup"])
        XCTAssertEqual(RecipeTags.recipes(fitting: "Dessert", among: library).map(\.title), ["Lemon Cake"])
        XCTAssertEqual(RecipeTags.recipes(fitting: "Lemons", among: library).map(\.title), ["Lemon Cake", "Pink Lemonade"])
        XCTAssertEqual(RecipeTags.recipes(fitting: "Dinner/Mains", among: library).map(\.title), [])
        XCTAssertEqual(RecipeTags.recipes(fitting: "Dinner", among: [chili]).map(\.title), [])
    }

    func testNewTagFindsFittingRecipesButNotTheOnesItIsOn() {
        let tagged = Recipe(title: "Tomato Soup", tags: ["Soup"])
        let other = Recipe(title: "Pumpkin Soup")
        let unrelated = Recipe(title: "Toast")
        XCTAssertEqual(RecipeTags.recipes(fitting: "Soup", among: [tagged, other, unrelated]).map(\.title), ["Pumpkin Soup"])
    }

    func testImportedRecipesAreFiledUnderExistingTags() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = Library(root: directory)
        try library.recipes.save(Recipe(title: "Lemon Cake", tags: ["Dessert"]))
        let pie = try library.add(ImportResult(recipe: Recipe(title: "Berry Pie", ingredients: ["2 cups berries", "1 crust"], steps: ["Bake."])))
        XCTAssertEqual(pie.tags, ["Dessert"])
        let toast = try library.add(ImportResult(recipe: Recipe(title: "Toast", ingredients: ["bread", "butter"], steps: ["Toast."])))
        XCTAssertEqual(toast.tags, [])
    }

    func testDurationDetector() {
        func seconds(_ text: String) -> [Int] { DurationDetector.find(in: text).map(\.seconds) }
        XCTAssertEqual(seconds("Simmer for 10 minutes."), [600])
        XCTAssertEqual(seconds("Bake 1 hour 30 minutes, then rest 5 min"), [5400, 300])
        XCTAssertEqual(seconds("Cook 15-20 mins"), [1200])
        XCTAssertEqual(seconds("Boil 1.5 hours"), [5400])
        XCTAssertEqual(seconds("Stir for 30 seconds"), [30])
        XCTAssertEqual(seconds("Add 2 cups flour"), [])
    }

    func testTextParserWithHeadings() {
        let text = """
        Lemon Ricotta Pancakes
        Serves 4
        Prep time: 10 minutes
        Cook time: 20 minutes
        Light and fluffy.
        INGREDIENTS
        • 1 cup ricotta
        • 2 eggs
        METHOD
        1. Whisk the ricotta and
        eggs until smooth.
        2. Cook on a hot pan for 3 minutes per side.
        """
        let recipe = RecipeTextParser.parse(text)
        XCTAssertEqual(recipe.title, "Lemon Ricotta Pancakes")
        XCTAssertEqual(recipe.servings, 4)
        XCTAssertEqual(recipe.prepMinutes, 10)
        XCTAssertEqual(recipe.cookMinutes, 20)
        XCTAssertEqual(recipe.summary, "Light and fluffy.")
        XCTAssertEqual(recipe.ingredients, ["1 cup ricotta", "2 eggs"])
        XCTAssertEqual(recipe.steps, ["Whisk the ricotta and eggs until smooth.", "Cook on a hot pan for 3 minutes per side."])
    }

    func testTextParserWithoutHeadings() {
        let recipe = RecipeTextParser.parse("Toast\n2 slices bread\n1 tbsp butter\nToast the bread and butter it.")
        XCTAssertEqual(recipe.ingredients, ["2 slices bread", "1 tbsp butter"])
        XCTAssertEqual(recipe.steps, ["Toast the bread and butter it."])
    }

    func testFeedParsesRSSAndAtom() throws {
        let rss = """
        <?xml version="1.0"?><rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/"><channel><title>Cook Blog</title>
        <item><title>Soup &amp; Bread</title><link>https://example.com/soup</link><pubDate>Wed, 01 Oct 2026 10:00:00 +0000</pubDate>
        <description><![CDATA[<p>Warm <b>soup</b>.</p><img src="/soup.jpg">]]></description></item></channel></rss>
        """
        let parsedRSS = try FeedParser.parse(Data(rss.utf8), baseURL: URL(string: "https://example.com/feed"))
        XCTAssertEqual(parsedRSS.title, "Cook Blog")
        XCTAssertEqual(parsedRSS.entries.first?.title, "Soup & Bread")
        XCTAssertEqual(parsedRSS.entries.first?.summary, "Warm soup.")
        XCTAssertEqual(parsedRSS.entries.first?.imageURL?.absoluteString, "https://example.com/soup.jpg")
        XCTAssertNotNil(parsedRSS.entries.first?.published)

        let atom = """
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Atom Eats</title>
        <entry><title>Tart</title><link rel="alternate" href="https://example.com/tart"/><updated>2026-10-01T10:00:00Z</updated><summary>Sweet.</summary></entry></feed>
        """
        let parsedAtom = try FeedParser.parse(Data(atom.utf8))
        XCTAssertEqual(parsedAtom.title, "Atom Eats")
        XCTAssertEqual(parsedAtom.entries.map(\.link.absoluteString), ["https://example.com/tart"])
        XCTAssertThrowsError(try FeedParser.parse(Data("<html></html>".utf8)))

        let media = """
        <rss xmlns:media="http://search.yahoo.com/mrss/"><channel><title>Paper</title>
        <item><title>Stew</title><link>https://example.com/stew</link>
        <media:content width="140" url="https://example.com/small.jpg"/><media:content width="460" url="https://example.com/large.jpg"/>
        <media:content medium="video" url="https://example.com/clip.mp4"/></item></channel></rss>
        """
        XCTAssertEqual(try FeedParser.parse(Data(media.utf8)).entries.first?.imageURL?.absoluteString, "https://example.com/large.jpg")
    }

    func testFeedPicksFullSizeImages() throws {
        let rss = """
        <rss><channel><title>Blog</title>
        <item><title>Muffins</title><link>https://example.com/muffins</link><description><![CDATA[<img src="https://example.com/m-300x200.jpg" srcset="https://example.com/m-300x200.jpg 300w, https://example.com/m-1200x800.jpg 1200w, https://example.com/m-768x512.jpg 768w">]]></description></item>
        <item><title>Pierogi</title><link>https://example.com/pierogi</link><description><![CDATA[<img src="https://i0.wp.com/example.com/wp-content/uploads/p.jpg?fit=640%2C427&amp;quality=89&amp;ssl=1">]]></description></item>
        </channel></rss>
        """
        let entries = try FeedParser.parse(Data(rss.utf8)).entries
        XCTAssertEqual(entries.map { $0.imageURL?.absoluteString }, [
            "https://example.com/m-1200x800.jpg",
            "https://i0.wp.com/example.com/wp-content/uploads/p.jpg?quality=89&ssl=1",
        ])
    }

    func testSinglePostsAreNotFollowable() async {
        let video = await FeedService.followable(URL(string: "https://www.youtube.com/watch?v=abc")!)
        let post = await FeedService.followable(URL(string: "https://example.com/2026/10/soup/")!)
        let thread = await FeedService.followable(URL(string: "https://www.reddit.com/r/recipes/comments/abc/soup/")!)
        XCTAssertNil(video)
        XCTAssertNil(post)
        XCTAssertNil(thread)
    }

    func testSubredditsFromNamesAndLinks() {
        let feed = "https://www.reddit.com/r/recipes/.rss"
        for text in ["r/recipes", "/r/recipes", " r/recipes/ ", "reddit.com/r/recipes", "https://www.reddit.com/r/recipes/",
                     "https://old.reddit.com/r/recipes/top/?t=week", "https://m.reddit.com/r/recipes/comments/abc/soup/"] {
            XCTAssertEqual(FeedService.subreddit(text)?.url.absoluteString, feed, text)
            XCTAssertEqual(FeedService.subreddit(text)?.name, "recipes", text)
        }
        for text in ["recipes", "https://example.com/r/recipes", "r/", "https://www.reddit.com/user/someone"] {
            XCTAssertNil(FeedService.subreddit(text), text)
        }
    }

    func testRedditAtomEntriesKeepTheirThumbnails() throws {
        let atom = """
        <?xml version="1.0" encoding="UTF-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom" xmlns:media="http://search.yahoo.com/mrss/"><title>Recipes</title>
        <entry><author><name>/u/cook</name></author><content type="html">&lt;p&gt;Soup&lt;/p&gt;</content>
        <id>t3_abc</id><media:thumbnail url="https://b.thumbs.redditmedia.com/soup.jpg" />
        <link href="https://www.reddit.com/r/recipes/comments/abc/tomato_soup/" /><updated>2026-11-04T18:00:00+00:00</updated>
        <title>Tomato Soup</title></entry>
        </feed>
        """
        let entry = try XCTUnwrap(FeedParser.parse(Data(atom.utf8)).entries.first)
        XCTAssertEqual(entry.title, "Tomato Soup")
        XCTAssertEqual(entry.link.absoluteString, "https://www.reddit.com/r/recipes/comments/abc/tomato_soup/")
        XCTAssertEqual(entry.imageURL?.absoluteString, "https://b.thumbs.redditmedia.com/soup.jpg")
        XCTAssertNotNil(entry.published)
    }

    func testFeedPageURL() {
        let feed = URL(string: "https://example.com/feed/")!
        XCTAssertEqual(FeedService.pageURL(feed, page: 1), feed)
        XCTAssertEqual(FeedService.pageURL(feed, page: 3).absoluteString, "https://example.com/feed/?paged=3")
    }

    func testCollections() {
        let a = Recipe(title: "A", tags: ["soup"], isFavorite: true)
        let b = Recipe(title: "B", wantToCook: true)
        let all = [a, b]
        XCTAssertEqual(RecipeCollection.favorites.filter(all), [a])
        XCTAssertEqual(RecipeCollection.wantToCook.filter(all), [b])
        XCTAssertEqual(RecipeCollection.uncategorized.filter(all), [b])
        XCTAssertEqual(RecipeCollection.category("Soup").filter(all), [a])
    }

    func testPrintHTMLEscapes() {
        let html = RecipePrint.html(for: Recipe(title: "Mac & <Cheese>", ingredients: ["1 cup milk"], steps: ["Stir."]))
        XCTAssertTrue(html.contains("Mac &amp; &lt;Cheese&gt;"))
        XCTAssertTrue(html.contains("<li>1 cup milk</li>"))
    }
}

final class CategoryTreeTests: XCTestCase {
    func testBuildsNestedTreeWithImpliedParents() {
        let tree = CategoryTree.build(from: ["Dinner/Pasta", "Dinner/Mains/Curry", "Breakfast", "dinner/Soup"])
        XCTAssertEqual(tree.map(\.name), ["Breakfast", "Dinner"])
        XCTAssertEqual(tree[1].children.map(\.name), ["Mains", "Pasta", "Soup"])
        XCTAssertEqual(tree[1].children[0].children.map(\.path), ["Dinner/Mains/Curry"])
    }

    func testTagsFromCommaSeparatedInput() {
        XCTAssertEqual(CategoryTree.tags(from: " Dinner / Pasta, ,Soup,"), ["Dinner/Pasta", "Soup"])
    }

    func testBuildFollowsTheChosenOrderThenAlphabetical() {
        let tags = ["Dinner/Pasta", "Dinner/Soup", "Breakfast", "Dessert"]
        let tree = CategoryTree.build(from: tags, order: ["Dessert", "Dinner", "Dinner/Soup", "Dinner/Pasta"])
        XCTAssertEqual(tree.map(\.name), ["Dessert", "Dinner", "Breakfast"])
        XCTAssertEqual(tree[1].children.map(\.name), ["Soup", "Pasta"])
    }

    func testNestingACategoryRewritesItsSubtreeAndOrder() {
        let result = CategoryTree.moved(
            "Pasta", toParent: "Dinner", before: nil,
            tags: ["Pasta", "Pasta/Fresh", "Dinner/Soup", "Dessert"], order: []
        )
        XCTAssertEqual(result.tags, ["Dinner/Pasta", "Dinner/Pasta/Fresh", "Dinner/Soup", "Dessert"])
        let tree = CategoryTree.build(from: result.tags, order: result.order)
        XCTAssertEqual(tree.map(\.name), ["Dessert", "Dinner"])
        XCTAssertEqual(tree[1].children.map(\.name), ["Soup", "Pasta"])
        XCTAssertEqual(tree[1].children[1].children.map(\.path), ["Dinner/Pasta/Fresh"])
    }

    func testReorderingWithinALevelPlacesItBeforeTheSibling() {
        let result = CategoryTree.moved(
            "Sweets", toParent: nil, before: "Breakfast",
            tags: ["Breakfast", "Dinner", "Sweets"], order: []
        )
        XCTAssertEqual(result.tags, ["Breakfast", "Dinner", "Sweets"])
        XCTAssertEqual(CategoryTree.build(from: result.tags, order: result.order).map(\.name), ["Sweets", "Breakfast", "Dinner"])
    }

    func testMovingToTheTopLevelUnnestsAndMergesDuplicates() {
        let result = CategoryTree.moved(
            "Dinner/Soup", toParent: nil, before: nil,
            tags: ["Dinner/Soup", "Soup", "Dinner/Pasta"], order: []
        )
        XCTAssertEqual(result.tags, ["Soup", "Soup", "Dinner/Pasta"])
        XCTAssertEqual(CategoryTree.build(from: result.tags, order: result.order).map(\.name), ["Dinner", "Soup"])
    }

    func testACategoryCannotMoveIntoItself() {
        XCTAssertFalse(CategoryTree.canMove("Dinner", toParent: "Dinner/Pasta"))
        XCTAssertFalse(CategoryTree.canMove("Dinner", toParent: "dinner"))
        XCTAssertTrue(CategoryTree.canMove("Dinner/Pasta", toParent: nil))
        XCTAssertTrue(CategoryTree.canMove("Pasta", toParent: "Dinner"))
    }

    func testNextSiblingSkipsTheDraggedCategory() {
        let tree = CategoryTree.build(from: ["Breakfast", "Dinner/Pasta", "Dinner/Soup", "Dinner/Stew", "Sweets"])
        XCTAssertEqual(CategoryTree.nextSibling(after: "Breakfast", in: tree), "Dinner")
        XCTAssertEqual(CategoryTree.nextSibling(after: "Dinner/Pasta", in: tree), "Dinner/Soup")
        XCTAssertEqual(CategoryTree.nextSibling(after: "Dinner/Pasta", excluding: "Dinner/Soup", in: tree), "Dinner/Stew")
        XCTAssertNil(CategoryTree.nextSibling(after: "Sweets", in: tree))
    }

    func testOrderPersistsInTheLibraryFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("order-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = Library(root: root).categoryOrder
        XCTAssertEqual(store.load(), [])
        try store.save(["Dessert", "Dinner"])
        XCTAssertEqual(store.load(), ["Dessert", "Dinner"])
    }

    func testCategoryFilterIncludesDescendants() {
        let pasta = Recipe(title: "Pasta", tags: ["Dinner/Pasta"])
        let soup = Recipe(title: "Soup", tags: ["Lunch"])
        let all = [pasta, soup]
        XCTAssertEqual(RecipeCollection.category("Dinner").filter(all), [pasta])
        XCTAssertEqual(RecipeCollection.category("dinner/pasta").filter(all), [pasta])
        XCTAssertEqual(RecipeCollection.category("Din").filter(all), [])
        XCTAssertEqual(RecipeCollection.category("Dinner/Pasta").title, "Pasta")
        XCTAssertEqual(CategoryTree.displayName("Dinner / Pasta"), "Dinner › Pasta")
    }
}

final class RecipeImagePromptTests: XCTestCase {
    func testDescriptionCapturesTheDish() {
        let recipe = Recipe(
            title: "Shakshuka", summary: "Eggs poached in a spiced tomato sauce.",
            ingredients: ["2 tbsp olive oil", "1 onion, diced", "1 red bell pepper, sliced", "1 can (400g) crushed tomatoes", "4 eggs", "Salt", "Fresh parsley, to serve"],
            steps: ["Soften the onion in the oil.", "Simmer the tomatoes for 10 minutes.", "Crack in the eggs and cover. Scatter with parsley and serve from the pan."],
            tags: ["Breakfast", "YouTube"]
        )
        let text = RecipePrompt.text(recipe)
        XCTAssertTrue(text.hasPrefix("Shakshuka. Eggs poached in a spiced tomato sauce."))
        XCTAssertTrue(text.contains("Made with onion, red bell pepper, crushed tomatoes, eggs, fresh parsley."))
        XCTAssertFalse(text.contains("olive oil"))
        XCTAssertTrue(text.contains("simmered"))
        XCTAssertTrue(text.contains("Presented: Scatter with parsley and serve from the pan."))
        XCTAssertTrue(text.hasSuffix("Category: Breakfast."))
    }

    func testMinimalRecipeStillDescribes() {
        XCTAssertEqual(RecipeImagePrompt.description(for: Recipe(title: "Toast")), "Toast.")
    }
}

private enum RecipePrompt {
    static func text(_ recipe: Recipe) -> String { RecipeImagePrompt.description(for: recipe) }
}

final class MealChoiceTests: XCTestCase {
    func testAutomaticFollowsTheClock() {
        XCTAssertEqual(Meal.fitting(hour: 8), .breakfast)
        XCTAssertEqual(Meal.fitting(hour: 12), .lunch)
        XCTAssertEqual(Meal.fitting(hour: 16), .snack)
        XCTAssertEqual(Meal.fitting(hour: 19), .dinner)
        XCTAssertEqual(Meal.fitting(hour: 23), .snack)
        XCTAssertEqual(Meal.fitting(hour: 2), .snack)
    }

    func testFixedChoicesIgnoreTheClock() {
        let evening = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 20))!
        XCTAssertEqual(MealChoice.automatic.resolved(at: evening), .dinner)
        XCTAssertEqual(MealChoice.breakfast.resolved(at: evening), .breakfast)
        XCTAssertEqual(MealChoice.lunch.resolved(at: evening), .lunch)
    }
}
