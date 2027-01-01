import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Discover's days, sites and links", .serialized)
@MainActor
struct DiscoverTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func post(_ title: String, days: Double?, photo: String? = nil) -> FoundRecipe {
        FoundRecipe(entry: FeedEntry(title: title, link: URL(string: "https://example.com/\(title)")!,
                                     published: days.map { now.addingTimeInterval(-86400 * $0) }, imageURL: photo.flatMap(URL.init(string:))), source: "Salt and Stove")
    }

    @Test("posts fall into days, newest first, undated ones last")
    func days() {
        let days = FoundDay.days([post("a", days: 0), post("b", days: 0.1), post("c", days: 1), post("d", days: 3), post("e", days: 5),
                                  post("f", days: 20), post("g", days: 25), post("h", days: 400), post("i", days: nil)], now: now, calendar: calendar)
        #expect(days.map { $0.finds.map(\.title) } == [["a", "b"], ["c"], ["d", "e"], ["f", "g"], ["h"], ["i"]])
        #expect(Set(days.map(\.id)).count == days.count)
        #expect(days.first?.title == "Today")
        #expect(days[1].title == "Yesterday")
        #expect(days.last?.title == "Earlier")
    }

    @Test("a first day with little in it takes the next ones beside it")
    func filling() {
        let days = FoundDay.days([post("a", days: 0), post("b", days: 1), post("c", days: 3), post("d", days: 4), post("e", days: 40)], now: now, calendar: calendar)
        #expect(FoundDay.filling(days, to: 4).map { $0.finds.map(\.title) } == [["a", "b", "c", "d"], ["e"]])
        #expect(FoundDay.filling(days, to: 1) == days)
    }

    @Test("the lead is the newest post with a photo large enough to show large")
    func lead() {
        let day = FoundDay.days([post("a", days: 0), post("b", days: 0, photo: "https://example.com/b-150x150.jpg"), post("c", days: 0, photo: "https://example.com/c.jpg")], now: now, calendar: calendar)
        #expect(day.first?.lead?.title == "c")
        #expect(FoundDay.isLarge(URL(string: "https://example.com/c-1200x800.jpg")))
        #expect(!FoundDay.isLarge(URL(string: "https://example.com/c.jpg?w=300")))
    }

    // MARK: Find Sites

    private func finder(site: Bool = false, mealie: Bool = false, channels: @escaping @Sendable (String) async throws -> [YouTubeChannel] = { _ in [] }) -> SiteFinder {
        SiteFinder(
            discover: { url in
                guard site else { throw URLError(.badServerResponse) }
                return (url.appending(path: "feed"), "Salt and Stove")
            },
            isMealie: { _ in mealie }, search: channels
        )
    }

    @Test("an address is a site, a Mealie cookbook or nothing to follow")
    func addresses() async {
        let site = finder(site: true)
        await site.check("saltandstove.example.com")
        #expect(site.answer == .site(.init(url: "https://saltandstove.example.com/feed", title: "Salt and Stove", detail: "saltandstove.example.com")))
        let cookbook = finder(mealie: true)
        await cookbook.check("mealie.example.com")
        #expect(cookbook.answer == .cookbook("mealie.example.com"))
        let nothing = finder()
        await nothing.check("example.com")
        guard case .nothing = nothing.answer else { Issue.record("expected nothing"); return }
    }

    @Test("what was typed is an address only when it looks like one")
    func typed() {
        #expect(SiteFinder.address(in: "example.com/recipes")?.absoluteString == "https://example.com/recipes")
        #expect(SiteFinder.address(in: "r/recipes") != nil)
        #expect(SiteFinder.address(in: "smitten kitchen") == nil)
        #expect(SiteFinder.address(in: "pasta") == nil)
        #expect(SiteFinder.address(in: "") == nil)
    }

    @Test("a name searches channels, and a failure isn't an empty answer")
    func names() async {
        let failing = finder { _ in throw URLError(.timedOut) }
        await failing.look(for: "pasta", pause: .zero)
        #expect(failing.channelsFailed)
        #expect(!failing.isSearching)
        let empty = finder()
        await empty.look(for: "pasta", pause: .zero)
        #expect(!empty.channelsFailed)
        #expect(SiteFinder.catalog("baking").isEmpty == false)
    }

    // MARK: Paste a link

    private final class Flag: @unchecked Sendable { var isSet = false }

    @Test("cancelling a link stops the work, and nothing is saved")
    func cancelledLink() async throws {
        let wasCancelled = Flag()
        let reading = LinkReading(URL(string: "https://example.com/soup")!) { _, _ in
            do { try await Task.sleep(for: .seconds(30)) } catch { wasCancelled.isSet = true; throw error }
            return ImportResult(recipe: Recipe(title: "Soup", ingredients: ["Water"]))
        }
        let library = RecipeLibrary(recipes: [])
        let save = Task { try await library.found.save(FoundRecipe(link: reading.url)) { try await reading.result() } }
        try await Task.sleep(for: .milliseconds(50))
        reading.cancel()
        await #expect(throws: FoundRecipes.Failure.cancelled) { try await save.value }
        #expect(wasCancelled.isSet)
        #expect(library.recipes.isEmpty)
    }

    @Test("a link read after it was cancelled is thrown away")
    func lateLink() async {
        let reading = LinkReading(URL(string: "https://example.com/soup")!) { _, _ in
            try? await Task.sleep(for: .milliseconds(80))
            return ImportResult(recipe: Recipe(title: "Soup", ingredients: ["Water"]))
        }
        reading.cancel()
        await #expect(throws: CancellationError.self) { try await reading.result() }
    }
}
