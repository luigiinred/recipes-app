import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Discover", .serialized)
@MainActor
struct DiscoverSnapshotTests {
    #if os(iOS)
    @Test("recipes home lists Discover under the collections")
    func home() {
        assertPageSnapshots(of: RecipesHomeView(selection: .constant(nil)).environment(HomeBrowsing()).environmentObject(SampleData.discover()))
    }

    @Test("iPad recipes home with a friend's cookbook followed")
    func iPadHome() {
        assertPageSnapshots(of: RootView(tab: .recipes).environmentObject(SampleData.discover()), inNavigationStack: false, coverage: .iPad)
    }

    @Test("a friend's link opens Discover on their cookbook")
    func friendsLink() {
        assertPageSnapshots(of: OpenedFriendsLink().environmentObject(SampleData.discover()), inNavigationStack: false, coverage: .adaptive)
    }
    #endif

    @Test("a friend's cookbook, chosen by name")
    func cookbook() {
        assertPageSnapshots(of: DiscoverPage(selected: .cookbook(SampleData.discoverSource.id)).environmentObject(SampleData.discover()))
    }

    @Test("a friend's recipe offers to save it")
    func recipe() {
        let found = FoundRecipe(recipe: SampleData.chili, in: SampleData.discoverSource)
        let read = ImportResult(recipe: SampleData.chili, imageData: SampleData.images[SampleData.chili.id])
        assertPageSnapshots(of: FoundRecipePage(found: found, result: read).environmentObject(RecipeLibrary(recipes: [])).environmentObject(SampleData.discover()))
    }

    @Test("a friend's link asks before following")
    func followCookbook() throws {
        let link = try #require(SampleData.discoverSource.link)
        assertPageSnapshots(of: FriendsLinkSheet(link: link).environmentObject(SampleData.discover()), inNavigationStack: false, coverage: .sheet)
    }

    @Test("everything followed, cookbooks first")
    func following() {
        assertPageSnapshots(of: FollowingPage().environmentObject(SampleData.discover()), coverage: .screen)
    }

    @Test("Mealie settings list the Discover servers")
    func settings() {
        assertPageSnapshots(
            of: MealieSettingsPage().environmentObject(SampleData.discover()),
            macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet
        )
    }

    @Test("Mealie sharing leads to a link and to the cookbooks you follow")
    func sharing() {
        let mealie = MealieSyncController(previewing: .idle, address: "https://mealie.example.com", username: "timmy")
        assertPageSnapshots(
            of: MealieSharingPage().environmentObject(mealie).environmentObject(SampleData.discover()),
            macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet
        )
    }

    @Test("following a cookbook asks for an address, a name and maybe a key")
    func connect() {
        assertPageSnapshots(of: ConnectCookbookSheet().environmentObject(SampleData.discover()), inNavigationStack: false, coverage: .sheet)
    }

    @Test("sharing says what a friend can do, and never shows the link", arguments: MealieLink.Kind.shareable)
    func share(_ kind: MealieLink.Kind) {
        let mealie = MealieSyncController(previewing: .idle, address: "https://mealie.example.com", username: "sam")
        assertPageSnapshots(of: ShareCookbookSheet(kind: kind).environmentObject(mealie), named: kind.rawValue, inNavigationStack: false, coverage: .sheet)
    }

    @Test("an invite link asks for the new user's account")
    func join() {
        let link = MealieLink(server: URL(string: "https://mealie.example.com")!, token: "invite", kind: .invite)
        assertPageSnapshots(of: JoinMealieSheet(link: link), inNavigationStack: false, coverage: .sheet)
    }

    #if os(iOS)
    @Test("a library search also shows matches on Mealie servers")
    func search() {
        assertPageSnapshots(
            of: RecipesHomeView(selection: .constant(nil), query: "chili", showsQuickFilters: true)
                .environment(HomeBrowsing())
                .environmentObject(SampleData.discover())
        )
    }
    #endif
}

#if os(iOS)
/// Opening a link uses it up, so each canvas needs a router of its own.
private struct OpenedFriendsLink: View {
    @StateObject private var router = AppRouter()

    var body: some View {
        RootView()
            .environmentObject(router)
            .onAppear { router.open(cookbook: SampleData.discoverSource.id) }
    }
}
#endif
