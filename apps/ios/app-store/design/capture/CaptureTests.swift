import RecipeKit
#if os(macOS)
import ScreenCaptureKit
#endif
import SnapshotTesting
import SwiftUI
import XCTest
@testable import Recipes

@MainActor
final class CaptureTests: XCTestCase {
    let out = ProcessInfo.processInfo.environment["CAPTURE_OUT"] ?? "/tmp/recipes-captures"
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 12))!
    lazy var set = try! ScreenshotLibrary(now: now)
    func recipe(_ title: String) -> Recipe { set.recipes.first { $0.title == title }! }

    struct Canvas { let name: String, size: CGSize, safe: (CGFloat, CGFloat), scale: CGFloat; var phone = false }

    #if os(iOS)
    func canvases() -> [Canvas] {
        [Canvas(name: "iphone", size: CGSize(width: 402, height: 874), safe: (62, 34), scale: 3, phone: true),
         Canvas(name: "ipad", size: CGSize(width: 1376, height: 1032), safe: (32, 20), scale: 2),
         Canvas(name: "iphone-duo-open", size: CGSize(width: 951, height: 669), safe: (34, 20), scale: 3),
         Canvas(name: "iphone-duo", size: CGSize(width: 466, height: 678), safe: (40, 24), scale: 3, phone: true)]
    }
    #else
    func canvases() -> [Canvas] { [Canvas(name: "mac", size: CGSize(width: 1280, height: 800), safe: (0, 0), scale: 2)] }
    #endif

    func feeds() -> ([Feed], FeedLoader) {
        let photo = { (slug: String) in Bundle.main.url(forResource: "ScreenshotData", withExtension: nil)!.appendingPathComponent("photos/\(slug).jpg") }
        let posts: [(String, [(String, String, String, Double)])] = [
            ("Weeknight Table", [("Creamy Tomato Soup in Half an Hour", "Smooth, rich and mostly from the pantry.", "tomato-soup", 2), ("Herby Lentil Salad for Lunch", "Make it once and eat well all week.", "lentil-salad", 26)]),
            ("Sunday Pasta Club", [("Pappardelle With Mushrooms and Sage", "Brown the mushrooms properly and the rest is easy.", "pappardelle", 5), ("The Pesto I Make All Summer", "One big batch, five quick dinners.", "pesto-pasta", 50)]),
            ("Small Plates", [("Burrata in Warm Tomato Sauce", "Cool cream, hot garlic, plenty of bread.", "burrata", 1), ("A Better Fig Toast", "Ricotta, honey and black pepper.", "fig-toast", 30)]),
        ]
        var list: [Feed] = [], seed: [String: FeedLoader.State] = [:]
        for (title, entries) in posts {
            let feed = Feed(url: "https://example.com/\(title.replacingOccurrences(of: " ", with: "-")).xml", title: title)
            list.append(feed)
            seed[feed.url] = .loaded(entries.map { FeedEntry(title: $0.0, link: URL(string: "https://example.com/\($0.2)")!, published: Date().addingTimeInterval(-3600 * $0.3), summary: $0.1, imageURL: photo($0.2)) })
        }
        return (list, FeedLoader(seed: seed))
    }

    let sourceID = UUID()
    func shoot(_ scene: String, _ view: some View, phone: AnyView? = nil, size: CGSize? = nil, stack: Bool = false, step: Int = 3, plan: [MealPlanEntry]? = nil, discover: Bool = false) {
        let only = ProcessInfo.processInfo.environment["CAPTURE_ONLY"]
        MascotCast.deterministic = true
        for canvas in canvases() where only == nil || only == canvas.name {
            let burrata = recipe("Burrata in Tomato Sauce"), (feedList, loader) = feeds()
            let library = RecipeLibrary(recipes: set.recipes, mealPlan: plan ?? set.plan, groceries: set.groceries, feeds: feedList, images: set.images, stepImages: set.stepImages, remindersStatus: .synced(now))
            let source = DiscoverSource(id: sourceID, server: "https://mealie.example.com", token: "sample", username: "sam", label: "Sam’s Kitchen")
            let shared = DiscoverController(previewing: discover ? [DiscoverCatalog(previewing: source, recipes: set.recipes.filter { !$0.isIdea }, images: set.images)] : [])
            let chosen = canvas.phone ? phone ?? AnyView(view) : AnyView(view)
            let base = stack ? AnyView(NavigationStack { chosen }) : chosen
            SampleData.defaults.set(true, forKey: "planShowsMonth"); SampleData.defaults.set(true, forKey: AppSettings.Key.homeTipDismissed); SampleData.defaults.set(true, forKey: AppSettings.Key.feedDiscoverDismissed)
            let root = base
                .environmentObject(library).environmentObject(loader)
                .environmentObject(CookSession(current: burrata.id, stepIndex: [burrata.id: step]))
                .environmentObject(TimerCenter(seed: [CookTimer(label: "Burrata · step 2", duration: 1200, endsAt: now.addingTimeInterval(443))]))
                .environmentObject(AppRouter()).environmentObject(MealieSyncController(previewing: .disconnected)).environmentObject(shared)
                .environment(\.referenceDate, now).appTheme().defaultAppStorage(SampleData.defaults)
                .scrollEdgeEffectHidden(true, for: .all)
            let shown = size ?? canvas.size
            #if os(iOS)
            UIView.setAnimationsEnabled(false)
            let traits = UITraitCollection { t in
                t.userInterfaceIdiom = canvas.phone ? .phone : .pad; t.displayScale = canvas.scale
                t.horizontalSizeClass = canvas.phone ? .compact : .regular; t.verticalSizeClass = .regular
                t.userInterfaceStyle = .light; t.preferredContentSizeCategory = .large
            }
            let config = ViewImageConfig(safeArea: size == nil ? UIEdgeInsets(top: canvas.safe.0, left: 0, bottom: canvas.safe.1, right: 0) : .zero, size: shown, traits: traits)
            _ = verifySnapshot(of: root, as: .wait(for: 1.6, on: .image(drawHierarchyInKeyWindow: true, layout: .device(config: config))), named: canvas.name, record: .all, snapshotDirectory: "\(out)/raw", testName: scene)
            #else
            let host = NSHostingController(rootView: root)
            host.sceneBridgingOptions = .all
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: shown), styleMask: size == nil ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.isReleasedWhenClosed = false
            window.contentViewController = host
            window.setContentSize(shown)
            window.setFrameOrigin(CGPoint(x: 40, y: 40))
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(2.4))
            let url = URL(fileURLWithPath: "\(out)/raw/\(scene).\(canvas.name).png")
            let target = size == nil ? window.contentView!.superview! : window.contentView!
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(target.bounds.width * 2), pixelsHigh: Int(target.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            bitmap.size = target.bounds.size
            target.cacheDisplay(in: target.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
            window.close()
            #endif
        }
    }

    #if os(macOS)
    func testMacSidebar() {
        for (name, section) in [("home", AppSection.home), ("recipes", .recipes), ("plan", .plan), ("groceries", .groceries), ("feeds", .feeds)] {
            shoot("sidebar-\(name)", AppSidebar(section: .constant(section)).scrollContentBackground(.hidden).background(Color(red: 0.955, green: 0.945, blue: 0.94)), size: CGSize(width: 190, height: 748))
        }
    }
    func testMac() {
        shoot("recipe", RootView(selection: recipe("Burrata in Tomato Sauce").id))
        shoot("library", RootView(section: .recipes))
        shoot("home", RootView())
        shoot("cook", CookModeView())
        shoot("plan", RootView(section: .plan))
        shoot("groceries", RootView(section: .groceries))
        shoot("feeds", RootView(section: .feeds))
        testShare()
        let empty = [("Pesto Pasta Salad", 2, Meal.dinner), ("Creamy Tomato Soup", 3, .dinner), ("Thai Red Curry", 4, .dinner), ("Pappardelle with Mushrooms and Sage", 5, .dinner), ("Burrata in Tomato Sauce", 6, .dinner)]
        SmartPlanSheet.captured = empty.map { PlanSuggestion(recipeID: recipe($0.0).id, day: "2026-11-0\($0.1)", meal: $0.2) }
        defer { SmartPlanSheet.captured = nil }
        shoot("smartplan", RootView(section: .plan), plan: set.plan.filter { $0.meal != .dinner })
        shoot("smartsheet", SmartPlanSheet(weekStart: Calendar.current.date(byAdding: .day, value: -3, to: now)!), size: CGSize(width: 540, height: 640), plan: [])
    }
    #else
    func testRecipe() { RootView.hidesSidebar = true; defer { RootView.hidesSidebar = false }; shoot("recipe", RootView(tab: .recipes, recipeSelection: recipe("Burrata in Tomato Sauce").id)) }
    func testLibrary() { shoot("library", RootView(tab: .recipes, recipesPath: [.allRecipes])) }
    func testHome() { shoot("home", RootView(tab: .recipes)) }
    func testCook() { shoot("cook", CookModeView()) }
    func testTimer() { shoot("timer", CookModeView(), step: 1) }
    #if os(iOS)
    func testDevtools() {
        shoot("devtools-after", DeveloperToolsView(), stack: true)
        shoot("devtools-before", OldDeveloperToolsView(), stack: true)
    }
    #endif
    func testPlan() { shoot("plan", RootView(tab: .plan), phone: AnyView(RootView(recipesPath: [.plan]))) }
    func testGroceries() { shoot("groceries", RootView(tab: .groceries), phone: AnyView(RootView(recipesPath: [.groceries]))) }
    func testFeeds() { shoot("feeds", RootView(tab: .feeds), phone: AnyView(RootView(recipesPath: [.feeds]))) }
    func testDiscover() { shoot("discover", RootView(tab: .recipes, recipesPath: [.discover(sourceID, .collection(.all))]), discover: true) }
    func testSmartPlan() {
        let empty = [("Pesto Pasta Salad", 2, Meal.dinner), ("Creamy Tomato Soup", 3, .dinner), ("Thai Red Curry", 4, .dinner), ("Pappardelle with Mushrooms and Sage", 5, .dinner), ("Burrata in Tomato Sauce", 6, .dinner)]
        SmartPlanSheet.captured = empty.map { PlanSuggestion(recipeID: recipe($0.0).id, day: "2026-11-0\($0.1)", meal: $0.2) }
        defer { SmartPlanSheet.captured = nil }
        shoot("smartplan", RootView(tab: .plan, showsSmartPlan: true), plan: set.plan.filter { $0.meal != .dinner })
        shoot("smartphone", SmartPlanSheet(weekStart: Calendar.current.date(byAdding: .day, value: -3, to: now)!), plan: [])
        shoot("smartsheet", SmartPlanSheet(weekStart: Calendar.current.date(byAdding: .day, value: -3, to: now)!), size: CGSize(width: 540, height: 790), plan: [])
    }
    #endif
    func testShare() {
        var saved = recipe("Caprese Salad"); saved.isFavorite = false
        ShareModel.captured = .saved(saved, note: nil)
        ShareModel.capturedSource = .init(url: URL(string: "https://example.com/feed")!, title: "Weeknight Table", following: false)
        defer { ShareModel.captured = nil; ShareModel.capturedSource = nil }
        shoot("share", ShareView(loadURL: { nil }, finish: {}, cancel: {}, openApp: { _ in }), size: CGSize(width: 402, height: 620))
        shoot("sharewide", ShareView(loadURL: { nil }, finish: {}, cancel: {}, openApp: { _ in }), size: CGSize(width: 540, height: 600))
    }
}
