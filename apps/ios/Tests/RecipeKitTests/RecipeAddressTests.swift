import XCTest
@testable import RecipeKit

final class RecipeAddressTests: XCTestCase {
    func testOneAddressWrittenManyWaysHasOneKey() {
        let key = RecipeAddress.key("https://example.com/squash-soup")
        for address in [
            "http://example.com/squash-soup", "https://www.example.com/squash-soup/", "HTTPS://Example.com/squash-soup#recipe",
            "https://m.example.com/squash-soup", "example.com/squash-soup", " https://example.com/squash-soup?utm_source=feed&utm_medium=rss ",
            "https://example.com/squash-soup/?fbclid=abc",
        ] { XCTAssertEqual(RecipeAddress.key(address), key, address) }
    }

    func testDifferentRecipesStayApart() {
        let key = RecipeAddress.key("https://example.com/squash-soup")
        for address in ["https://example.com/Squash-Soup", "https://example.com/squash-soup/print", "https://example.org/squash-soup", "https://example.com/squash-soup?p=2"] {
            XCTAssertNotEqual(RecipeAddress.key(address), key, address)
        }
        XCTAssertNotEqual(RecipeAddress.key("https://example.com/?p=1"), RecipeAddress.key("https://example.com/?p=2"))
    }

    func testQueryOrderDoesNotMatter() {
        XCTAssertEqual(RecipeAddress.key("https://example.com/r?a=1&b=2"), RecipeAddress.key("https://example.com/r?b=2&a=1&utm_campaign=x"))
    }

    func testEveryLinkToAVideoIsTheSameVideo() {
        let key = RecipeAddress.key("https://www.youtube.com/watch?v=abcdefghijk")
        for address in ["https://youtu.be/abcdefghijk?si=xyz", "https://m.youtube.com/watch?v=abcdefghijk&t=30", "https://www.youtube.com/shorts/abcdefghijk"] {
            XCTAssertEqual(RecipeAddress.key(address), key, address)
        }
    }

    func testOnlyWebAddressesHaveAKey() {
        XCTAssertNil(RecipeAddress.key(nil))
        XCTAssertNil(RecipeAddress.key(""))
        XCTAssertNil(RecipeAddress.key("file:///tmp/soup"))
    }

    func testPastedAddressIsTheWholeText() {
        XCTAssertEqual(RecipeAddress.pasted(" https://example.com/soup ")?.absoluteString, "https://example.com/soup")
        XCTAssertEqual(RecipeAddress.pasted("example.com/soup")?.absoluteString, "https://example.com/soup")
        for text in ["squash soup", "soup", "1/2", "and/or", "soup.", "see https://example.com/soup", "3.5"] { XCTAssertNil(RecipeAddress.pasted(text), text) }
    }

    func testBareAddressDropsSignInAndQuery() {
        XCTAssertEqual(RecipeAddress.bare(URL(string: "https://sam:secret@mealie.example.com/g/home?token=abc#x")!).absoluteString, "https://mealie.example.com/g/home")
    }

    func testOnlyWebAddressesAreFetched() async {
        for address in ["file:///etc/hosts", "data:text/html,hi", "ftp://example.com/soup", "javascript:alert(1)", "https:///soup"] {
            let url = URL(string: address)!
            XCTAssertFalse(url.isWeb, address)
            do {
                _ = try await RecipeImporter.importResult(from: url)
                XCTFail("Read \(address)")
            } catch { XCTAssertEqual((error as? URLError)?.code, .unsupportedURL, address) }
        }
        XCTAssertTrue(URL(string: "HTTP://example.com/soup")!.isWeb)
    }

    func testAFeedOnlyLeadsToTheWeb() throws {
        let feed = """
        <rss version="2.0"><channel><title>Soups</title>
        <item><title>Local</title><link>file:///etc/hosts</link></item>
        <item><title>Soup</title><link>https://example.com/soup</link><enclosure url="file:///etc/hosts" type="image/jpeg"/></item>
        </channel></rss>
        """
        let entries = try FeedParser.parse(Data(feed.utf8), baseURL: URL(string: "https://example.com/feed")!).entries
        XCTAssertEqual(entries.map(\.title), ["Soup"])
        XCTAssertNil(entries.first?.imageURL)
    }
}
