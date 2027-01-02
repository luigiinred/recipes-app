@testable import RecipeKit
import XCTest

final class SocialImportTests: XCTestCase {
    private func url(_ string: String) -> URL { URL(string: string)! }

    func testLinksGoToTheirOwnImporter() {
        for link in ["https://www.instagram.com/reel/AbC/", "https://instagram.com/cook/p/AbC/?igsh=1"] { XCTAssertTrue(InstagramImporter.handles(url(link))) }
        for link in ["https://www.tiktok.com/@cook/video/123", "https://vm.tiktok.com/ZMabc/"] { XCTAssertTrue(TikTokImporter.handles(url(link))) }
        for link in ["https://pin.it/abc", "https://www.pinterest.com/pin/1/", "https://in.pinterest.com/pin/1/", "https://www.pinterest.co.uk/pin/1/", "https://pinterest.de/pin/1/"] {
            XCTAssertTrue(PinterestImporter.handles(url(link)), link)
        }
        XCTAssertFalse(InstagramImporter.handles(url("https://notinstagram.com/p/AbC/")))
        XCTAssertFalse(TikTokImporter.handles(url("https://example.com/tiktok.com")))
        XCTAssertFalse(PinterestImporter.handles(url("https://mypinterest.com/pin/1/")))
        XCTAssertFalse(PinterestImporter.handles(url("https://pinterest.example.com/pin/1/")))
    }

    func testInstagramCaption() throws {
        let html = """
        <meta property="og:title" content="Cook Along on Instagram: &quot;Full recipe in caption &lt;3
        Tomato Pasta 🍅🍝
        My favorite.

        INGREDIENTS
        - 4 garlic cloves
        - 200g tomatoes

        Steps
        Slice the garlic.
        Boil the pasta.
        #pasta&quot;" />
        <meta property="og:url" content="https://www.instagram.com/cook/reel/AbC/" />
        """
        let post = try XCTUnwrap(InstagramImporter.post(fromHTML: html))
        XCTAssertEqual(post.author, "Cook Along")
        let (recipe, complete) = SocialPostImporter.build(from: post, extracted: nil)
        XCTAssertTrue(complete)
        XCTAssertEqual(recipe.title, "Tomato Pasta")
        XCTAssertEqual(recipe.summary, "My favorite.")
        XCTAssertEqual(recipe.ingredients, ["4 garlic cloves", "200g tomatoes"])
        XCTAssertEqual(recipe.steps, ["Slice the garlic.", "Boil the pasta."])
        XCTAssertEqual(recipe.tags, ["Instagram"])
        XCTAssertNil(InstagramImporter.post(fromHTML: #"<meta property="og:title" content="Instagram" />"#))
    }

    func testInstagramEmbedAndShortcodes() {
        let html = #"<div class="Caption"><a class="CaptionUsername" href="/cook/">cook</a><br /><br />Soup &amp; bread<br />2 eggs<div class="CaptionComments"></div></div>"#
        XCTAssertEqual(InstagramImporter.caption(inEmbed: html), "Soup & bread\n2 eggs")
        XCTAssertEqual(InstagramImporter.shortcode(in: url("https://www.instagram.com/cook/reel/AbC/")), "AbC")
        XCTAssertEqual(InstagramImporter.shortcode(in: url("https://www.instagram.com/p/AbC/")), "AbC")
        XCTAssertNil(InstagramImporter.shortcode(in: url("https://www.instagram.com/cook/")))
    }

    func testStepsWithoutAHeading() {
        let post = SocialPost(site: "Instagram", url: "", author: "", text: "Burrata Pasta\nIngredients\n1/2 lb spaghetti\n9 oz burrata\n1️⃣ Cook the pasta.\n2️⃣ Blend the sauce.")
        let recipe = SocialPostImporter.build(from: post, extracted: nil).0
        XCTAssertEqual(recipe.ingredients, ["1/2 lb spaghetti", "9 oz burrata"])
        XCTAssertEqual(recipe.steps, ["Cook the pasta.", "Blend the sauce."])
    }

    func testAPostThatOpensWithItsIngredientsKeepsThem() {
        let post = SocialPost(site: "TikTok", url: "", author: "Cook Along", text: "Ingredients:\n2 eggs\n1 cup milk\nMethod:\nWhisk.")
        let recipe = SocialPostImporter.build(from: post, extracted: nil).0
        XCTAssertEqual(recipe.title, "Recipe from Cook Along")
        XCTAssertEqual(recipe.ingredients, ["2 eggs", "1 cup milk"])
    }

    func testTikTokPost() throws {
        let html = #"""
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">{"__DEFAULT_SCOPE__":{"webapp.video-detail":{"itemInfo":{"itemStruct":{
        "id":"123","desc":"Garlic Chicken 💍 Ingredients: - 4 chicken breasts - 50g (1.8 oz) butter - 500ml (approx. 17 fl oz) low-salt stock Method: 1. Season the chicken for 8-10 minutes. 2. Add the butter. #chicken #foodtiktok",
        "author":{"uniqueId":"cook","nickname":"Cook Along"},
        "video":{"originCover":"https://example.com/a.jpg","subtitleInfos":[{"LanguageCodeName":"spa-ES","Url":"https://example.com/es"},{"LanguageCodeName":"eng-US","Url":"https://example.com/en"}]}}}}}}</script>
        """#
        let found = try XCTUnwrap(TikTokImporter.post(fromHTML: html))
        XCTAssertEqual(found.captionsURL?.absoluteString, "https://example.com/en")
        XCTAssertEqual(found.post.url, "https://www.tiktok.com/@cook/video/123")
        let (recipe, complete) = SocialPostImporter.build(from: found.post, extracted: nil)
        XCTAssertTrue(complete)
        XCTAssertEqual(recipe.title, "Garlic Chicken")
        XCTAssertEqual(recipe.ingredients, ["4 chicken breasts", "50g (1.8 oz) butter", "500ml (approx. 17 fl oz) low-salt stock"])
        XCTAssertEqual(recipe.steps, ["Season the chicken for 8-10 minutes.", "Add the butter."])
        XCTAssertNil(TikTokImporter.post(fromHTML: "<title>TikTok</title>"))
    }

    func testCaptionsThatAlreadyHaveLinesAreKept() {
        XCTAssertEqual(TikTokImporter.lines(from: "Soup\n2 cups stock - hot\n#soup"), "Soup\n2 cups stock - hot")
    }

    func testWebVTT() {
        let segments = SocialPage.captions("WEBVTT\n\n\n00:00:00.040 --> 00:00:00.680\nHey,\n\n00:01:08.840 --> 00:01:10.860\ngarlic chicken.\n")
        XCTAssertEqual(segments.map(\.text), ["Hey,", "garlic chicken."])
        XCTAssertEqual(segments.last?.start, 68.84)
    }

    func testPins() throws {
        let linked = #"<meta content="https://example.com/bread/" data-app="true" name="pinterestapp:source" property="pinterestapp:source"/>"#
        XCTAssertEqual(PinterestImporter.source(inHTML: linked)?.absoluteString, "https://example.com/bread/")
        XCTAssertNil(PinterestImporter.source(inHTML: linked.replacingOccurrences(of: "example.com", with: "www.pinterest.com")))
        let html = #"""
        <script data-app="true" type="application/ld+json">{"@type":"SocialMediaPosting","author":{"name":"Cook"},"headline":"Bean Soup","articleBody":"Ingredients…"}</script>
        <script>{"closeupUnifiedDescription":"Ingredients:\n2 cans beans\n1 cup stock\nMethod:\nSimmer the \"beans\"."}</script>
        """#
        let recipe = SocialPostImporter.build(from: try XCTUnwrap(PinterestImporter.post(fromHTML: html)), extracted: nil).0
        XCTAssertEqual(recipe.title, "Bean Soup")
        XCTAssertEqual(recipe.ingredients, ["2 cans beans", "1 cup stock"])
        XCTAssertEqual(recipe.steps, [#"Simmer the "beans"."#])
    }

    func testAnIngredientIsNamedWhateverItsNumber() {
        let source = SocialPostImporter.words("Crush the tomatoes, then add an onion.")
        XCTAssertTrue(SocialPostImporter.isNamed("2 cups crushed tomatoes", in: source))
        XCTAssertTrue(SocialPostImporter.isNamed("3 onions", in: source))
        XCTAssertFalse(SocialPostImporter.isNamed("1 lb beef", in: source))
    }
}
