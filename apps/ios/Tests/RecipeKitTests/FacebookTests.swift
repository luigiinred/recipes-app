import XCTest
@testable import RecipeKit

final class FacebookTests: XCTestCase {
    func testLinks() {
        func handles(_ s: String) -> Bool { FacebookImporter.handles(URL(string: s)!) }
        XCTAssertTrue(handles("https://www.facebook.com/share/r/AbC123/?mibextid=xyz"))
        XCTAssertTrue(handles("https://m.facebook.com/reel/1234567890"))
        XCTAssertTrue(handles("https://fb.watch/abc123/"))
        XCTAssertFalse(handles("https://notfacebook.com/reel/1234567890"))

        func id(_ s: String) -> String? { FacebookImporter.videoID(from: URL(string: s)!) }
        XCTAssertEqual(id("https://www.facebook.com/reel/1234567890/?s=1"), "1234567890")
        XCTAssertEqual(id("https://www.facebook.com/watch/?v=1234567890"), "1234567890")
        XCTAssertEqual(id("https://www.facebook.com/cook/videos/best-soup/1234567890/"), "1234567890")
        XCTAssertEqual(id("https://www.facebook.com/cook/videos/1234567890"), "1234567890")
        XCTAssertNil(id("https://www.facebook.com/share/r/AbC123/"))
        XCTAssertNil(id("https://www.facebook.com/cook/posts/1234567890"))
    }

    func testRedirectTarget() {
        let html = #"<meta http-equiv="refresh" content="0;url=https://www.facebook.com/story.php?story_fbid=1234567890&amp;id=42" />"#
        XCTAssertEqual(FacebookImporter.redirectTarget(in: html)?.absoluteString, "https://www.facebook.com/story.php?story_fbid=1234567890&id=42")
    }

    func testPostFromPage() throws {
        let html = """
        <meta property="og:title" content="Best soup | Cook Along | Facebook" />
        <meta property="og:description" content="You won&#x2019;t believe this &#x1f924;

        #soup" />
        <meta property="og:image" content="https://example.com/a.jpg?x=1&amp;y=2" />
        """
        let post = try XCTUnwrap(FacebookImporter.post(fromHTML: html))
        XCTAssertEqual(post.author, "Cook Along")
        XCTAssertEqual(post.text, "You won’t believe this 🤤\n\n#soup")
        XCTAssertEqual(post.imageURL, "https://example.com/a.jpg?x=1&y=2")
        XCTAssertNil(FacebookImporter.post(fromHTML: "<title>Log into Facebook</title>"))
        XCTAssertNil(FacebookImporter.post(fromHTML: """
        <meta property="og:title" content="Log in or sign up to view" />
        <meta property="og:description" content="See posts, photos and more on Facebook." />
        """))
    }

    func testCaptionsBelongToTheVideo() {
        let html = #"""
        {"video_available_captions_locales":[{"captions_url":"https:\/\/example.com\/other.srt","locale":"en_US"}],"owner":1,"id":"99999"}
        {"seo_llm_content":{"title":"Bean Soup","summary":"Soup."},"video_available_captions_locales":[{"captions_url":"https:\/\/example.com\/es.srt","locale":"es_LA"},{"captions_url":"https:\/\/example.com\/en.srt","locale":"en_US"}],"id":"1234567890"}
        """#
        XCTAssertEqual(FacebookImporter.captionsURL(in: html, videoID: "1234567890")?.absoluteString, "https://example.com/en.srt")
        XCTAssertNil(FacebookImporter.captionsURL(in: html, videoID: "55555"))
        XCTAssertEqual(FacebookImporter.videoTitle(in: html), "Bean Soup")
    }

    func testRecipeVideo() {
        func video(_ s: String) -> RecipeVideo? { Recipe(title: "Soup", sourceURL: s).video }
        XCTAssertEqual(video("https://www.facebook.com/reel/1234567890/"), .facebook("1234567890"))
        XCTAssertEqual(video("https://youtu.be/dQw4w9WgXcQ"), .youTube("dQw4w9WgXcQ"))
        XCTAssertNil(video("https://www.facebook.com/cook/posts/1234567890"))
        XCTAssertEqual(FacebookImporter.aspectRatio(inEmbed: #"{"aspect_ratio":0.5625}"#), 0.5625)
        XCTAssertNil(FacebookImporter.aspectRatio(inEmbed: "{}"))
    }

    func testSRT() {
        let segments = SocialPage.captions("1\r\n00:00:00,000 --> 00:00:03,500\r\nPour the beans\r\ninto the broth\r\n\r\n2\r\n00:01:03,500 --> 00:01:05,000\r\nand whisk.\r\n")
        XCTAssertEqual(segments.map(\.text), ["Pour the beans into the broth", "and whisk."])
        XCTAssertEqual(segments.map(\.start), [0, 63.5])
        XCTAssertEqual(segments.first?.duration, 3.5)
    }

    func testPostWithWrittenRecipeIsComplete() {
        let post = SocialPost(site: "Facebook", url: "https://www.facebook.com/cook/posts/1", author: "Cook Along", text: """
        Easy Shakshuka
        Ingredients:
        2 tbsp olive oil
        4 eggs
        Instructions:
        1. Warm the oil.
        2. Crack in the eggs and cover.
        #breakfast
        """)
        let (recipe, complete) = SocialPostImporter.build(from: post, extracted: nil)
        XCTAssertTrue(complete)
        XCTAssertEqual(recipe.title, "Easy Shakshuka")
        XCTAssertEqual(recipe.ingredients, ["2 tbsp olive oil", "4 eggs"])
        XCTAssertEqual(recipe.steps.count, 2)
        XCTAssertEqual(recipe.tags, ["Facebook"])
    }

    func testMadeUpRecipesAreRejected() {
        func grounded(_ ingredients: [String], _ source: String) -> Bool {
            SocialPostImporter.isGrounded(.init(ingredients: ingredients, steps: ["Cook."], servings: nil, summary: ""), in: source)
        }
        XCTAssertFalse(grounded(["1 cheese", "1 cup milk"], "You won't believe what comes out"))
        XCTAssertTrue(grounded(["1 can refried beans", "2 egg"], "Pour a can of refried beans and two eggs"))
    }

    func testAmountsTheSourceNeverGivesAreDropped() {
        func ingredients(_ list: [String], _ source: String) -> [String]? {
            SocialPostImporter.grounded(.init(ingredients: list, steps: ["Cook."], servings: nil, summary: ""), in: source)?.ingredients
        }
        XCTAssertEqual(
            ingredients(["1 1/2 cups butter", "1 tsp salt", "6 eggs"], "a couple of slices of butter, just a teaspoon salt, crack the eggs"),
            ["butter", "1 tsp salt", "eggs"]
        )
        XCTAssertEqual(
            ingredients(["1 1/2 cups flour", "200 g sugar", "2 eggs"], "one and a half cups of flour, 200g sugar and two eggs"),
            ["1 1/2 cups flour", "200 g sugar", "2 eggs"]
        )
        XCTAssertNil(ingredients(["1 cheesecake", "1 1/2 cups flour"], "thanks for watching, subscribe for more"))
    }

    func testUnitRepeatedInTheQuantity() {
        XCTAssertEqual(TranscriptRecipeExtractor.ingredientText(quantity: "pepper", unit: "pinches", item: "pepper"), "pepper")
        func text(_ quantity: String, _ unit: String, _ item: String) -> String {
            TranscriptRecipeExtractor.ingredientText(quantity: quantity, unit: unit, item: item)
        }
        XCTAssertEqual(text("1 can", "cans", "refried beans"), "1 can refried beans")
        XCTAssertEqual(text("1 lb", "lb", "chicken"), "1 lb chicken")
        XCTAssertEqual(text("1 spoon", "sprigs", "cumin"), "1 spoon cumin")
        XCTAssertEqual(text("1 1/2", "cups", "flour"), "1 1/2 cups flour")
        XCTAssertEqual(text("2", "none", "eggs"), "2 eggs")
    }

    func testTeaserUsesTheRecipeFromCaptions() {
        let post = SocialPost(site: "Facebook", url: "https://www.facebook.com/reel/1234567890/", author: "Cook Along", text: "You won't believe it\n#soup", videoTitle: "Bean Soup")
        XCTAssertFalse(SocialPostImporter.build(from: post, extracted: nil).1)
        let extracted = TranscriptRecipeExtractor.Extracted(ingredients: ["1 can beans", "2 cups broth"], steps: ["Whisk and simmer."], servings: nil, summary: "Creamy soup.")
        let (recipe, complete) = SocialPostImporter.build(from: post, extracted: extracted)
        XCTAssertTrue(complete)
        XCTAssertEqual(recipe.title, "Bean Soup")
        XCTAssertEqual(recipe.summary, "Creamy soup.")
    }
}
