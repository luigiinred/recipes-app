import CoreGraphics
import CoreSpotlight
import Foundation
import RecipeKit

enum ImageChange {
    case unchanged
    case set(Data)
    case remove
}

struct LoadProgress: Equatable {
    var done: Int
    var total: Int
}

extension RecipeLibrary {
    /// The first read from iCloud, when it's long enough to be worth counting out.
    var countedLoad: LoadProgress? { loadProgress.flatMap { isFirstRead && !isLoaded && $0.total >= 100 ? $0 : nil } }
}

struct StepImageChanges {
    var added: [UUID: Data] = [:]
    var removed: [UUID] = []
}

/// Everything planning and cooking can change, as it was at one moment.
struct PlanValues {
    struct Queue: Equatable {
        var wantToCook: Bool
        var queuedAt: Date?
        var timeline: [TimelineEvent]
    }

    let entries: [UUID: MealPlanEntry]
    let notes: [UUID: UpNextNote]
    let recipes: [UUID: Queue]

    @MainActor
    init(_ library: RecipeLibrary) {
        entries = Dictionary(library.mealPlan.map { ($0.id, $0) }) { $1 }
        notes = Dictionary(library.upNextNotes.map { ($0.id, $0) }) { $1 }
        recipes = Dictionary(library.recipes.map { ($0.id, Queue(wantToCook: $0.wantToCook, queuedAt: $0.queuedAt, timeline: $0.timeline)) }) { $1 }
    }
}

/// A tag that was just created and the other recipes that look like they belong under it.
struct TagScan: Identifiable {
    let tag: String
    let candidates: [Recipe]
    var id: String { tag }
}

@MainActor
final class RecipeLibrary: ObservableObject {
    @Published private(set) var recipes: [Recipe] = [] {
        didSet { (recipesByID, recipesByAddress, builtTree, builtUpNext) = (nil, nil, nil, nil) }
    }
    @Published private(set) var mealPlan: [MealPlanEntry] = []
    @Published private(set) var upNextNotes: [UpNextNote] = [] { didSet { builtUpNext = nil } }
    @Published private(set) var groceries: [GroceryItem] = []
    @Published private(set) var feeds: [Feed] = []
    @Published private(set) var categoryOrder: [String] = [] { didSet { builtTree = nil } }
    @Published private(set) var shelfGroups = ShelfGroups()
    private var groupsWrite: Task<Void, Never>?
    /// A reload begun before the last choice was saved would bring back the one before it.
    private var groupWrites = 0
    @Published private(set) var imageStamps: [UUID: Date] = [:]
    @Published private(set) var stepImageStamps: [UUID: Date] = [:]
    @Published private(set) var isICloud = false
    @Published private(set) var isLoaded = false
    /// Nothing was saved on this device, so there is only a wait to show until the library folder is read.
    @Published private(set) var isFirstRead = false
    @Published private(set) var loadProgress: LoadProgress?
    /// Recipes in iCloud that haven't reached this device.
    @Published private(set) var waitingCount = 0
    @Published private(set) var remindersStatus = RemindersStatus.unavailable
    @Published private(set) var errorMessage: String?
    @Published private(set) var tagScans: [TagScan] = []

    /// Worked out once per change; the Kitchen asks for these many times each time it draws.
    private var recipesByID: [UUID: Recipe]?
    private var recipesByAddress: [String: Recipe]?
    private var addressKeys: [String: String] = [:]
    #if !SHARE_EXTENSION
    private(set) lazy var found = FoundRecipes(library: self)
    #endif
    private var builtTree: [CategoryNode]?
    private var builtUpNext: [UpNextItem]?
    private var library: Library?
    private var isOpening = false
    private var waitingForLibrary: [CheckedContinuation<Library, Never>] = []
    private var hasReadLibrary = false
    private let cache: LocalLibraryCache?
    private var savedSnapshot: LibrarySnapshot?
    private(set) var snapshotWrite: Task<Void, Never>?
    private var remoteImage: (@Sendable (UUID) async -> Data?)?
    private var reminders: RemindersSync?
    private var remindersChanged = false
    private var remindersCheckedAt: Date?
    private var reconciledGroceries: [GroceryItem]?
    private static let remindersInterval: TimeInterval = 300
    #if os(iOS) && !SHARE_EXTENSION
    private let widgets = WidgetSync()
    #endif
    private static let remindersKey = "syncGroceriesWithReminders"
    private let photos: RecipePhotos

    init() {
        cache = RecipeLocation.cacheForApp
        photos = RecipePhotos(cache: cache)
    }

    /// A library on disk without the app's iCloud lookup or Reminders, for tests.
    init(opening library: Library, cache: LocalLibraryCache? = nil) {
        self.library = library
        self.cache = cache
        photos = RecipePhotos(cache: cache)
    }

    init(
        recipes: [Recipe], mealPlan: [MealPlanEntry] = [], upNextNotes: [UpNextNote] = [], groceries: [GroceryItem] = [], feeds: [Feed] = [], categoryOrder: [String] = [], shelfGroups: ShelfGroups = ShelfGroups(),
        images: [UUID: Data] = [:], stepImages: [UUID: Data] = [:], isICloud: Bool = true, remindersStatus: RemindersStatus = .unavailable,
        isLoaded: Bool = true, waitingCount: Int = 0, firstRead: LoadProgress? = nil
    ) {
        cache = nil
        photos = RecipePhotos(cache: nil, keepsAll: true)
        self.remindersStatus = remindersStatus
        self.recipes = recipes
        self.mealPlan = mealPlan
        self.upNextNotes = upNextNotes
        self.groceries = groceries
        self.feeds = feeds
        self.categoryOrder = categoryOrder
        self.shelfGroups = shelfGroups
        self.isICloud = isICloud
        self.isLoaded = isLoaded
        self.waitingCount = waitingCount
        loadProgress = firstRead
        isFirstRead = firstRead != nil
        for (id, data) in images {
            guard let image = RecipeImageProcessing.thumbnail(from: data, maxPixelSize: Self.thumbnailSize) else { continue }
            photos.add(image, for: id, stamp: .distantPast)
            imageStamps[id] = .distantPast
        }
        for (id, data) in stepImages {
            guard let image = RecipeImageProcessing.thumbnail(from: data, maxPixelSize: Self.thumbnailSize) else { continue }
            photos.add(image, for: id, stamp: .distantPast)
            stepImageStamps[id] = .distantPast
        }
    }

    /// Someone else's recipes, held in memory with no library behind them, so every change is a no-op. Photos are fetched as they're shown.
    init(browsing remoteImage: @escaping @Sendable (UUID) async -> Data?) {
        cache = nil
        photos = RecipePhotos(cache: nil)
        self.remoteImage = remoteImage
    }

    func browse(_ recipes: [Recipe], imageIDs: Set<UUID>) {
        guard library == nil else { return }
        self.recipes = recipes
        imageStamps = Dictionary(uniqueKeysWithValues: imageIDs.map { ($0, .distantPast) })
        isLoaded = true
    }

    func browse(_ recipe: Recipe) {
        guard library == nil, let index = recipes.firstIndex(where: { $0.id == recipe.id }) else { return }
        recipes[index] = recipe
    }

    static let thumbnailSize = PhotoSize.large.maxPixelSize

    var categoryTree: [CategoryNode] {
        if let builtTree { return builtTree }
        let tree = CategoryTree.build(from: recipes.flatMap(\.tags), order: categoryOrder)
        builtTree = tree
        return tree
    }

    var tags: [String] {
        Array(Set(recipes.flatMap(\.tags))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// The recipe with every tag already in the library that fits it.
    func filed(_ recipe: Recipe) -> Recipe {
        var recipe = recipe
        recipe.tags = RecipeTags.standardized(recipe.tags + RecipeTags.matching(tags, for: recipe))
        return recipe
    }

    func finishTagScan() {
        if !tagScans.isEmpty { tagScans.removeFirst() }
    }

    func recipe(id: UUID?) -> Recipe? {
        guard let id else { return nil }
        if let recipesByID { return recipesByID[id] }
        let index = Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        recipesByID = index
        return index[id]
    }

    /// The recipe saved from a web address, however that address was written.
    func recipe(at address: URL?) -> Recipe? { address.flatMap { RecipeAddress.key($0) }.flatMap(recipe(atKey:)) }

    func recipe(atKey key: String) -> Recipe? {
        if let recipesByAddress { return recipesByAddress[key] }
        var index: [String: Recipe] = [:]
        for recipe in recipes {
            guard let address = recipe.sourceURL, let key = addressKeys[address] ?? RecipeAddress.key(address) else { continue }
            addressKeys[address] = key
            if let other = index[key], other.createdAt <= recipe.createdAt { continue }
            index[key] = recipe
        }
        recipesByAddress = index
        return index[key]
    }

    func hasImage(_ id: UUID) -> Bool { imageStamps[id] != nil }

    /// A copy already in memory: of `size`, or the largest there is.
    func cachedThumbnail(for id: UUID, size: PhotoSize? = nil) -> CGImage? {
        imageStamps[id].flatMap { photos.cached(id, stamp: $0, size: size) }
    }

    func loadThumbnail(for id: UUID, size: PhotoSize = .large) async -> CGImage? {
        guard let stamp = imageStamps[id] else { return nil }
        return await photos.load(id, stamp: stamp, size: size) {
            if let library = await openedLibrary() { return .stored(library.images) }
            return await remoteImage?(id).map(PhotoSource.downloaded)
        }
    }

    func cachedStepImage(for id: UUID) -> CGImage? {
        stepImageStamps[id].flatMap { photos.cached(id, stamp: $0) }
    }

    func loadStepImage(for id: UUID) async -> CGImage? {
        guard let stamp = stepImageStamps[id] else { return nil }
        return await photos.load(id, stamp: stamp, size: .large) { await openedLibrary().map { .stored($0.stepImages) } }
    }

    func run() async {
        isOpening = true
        await showSavedCopy()
        if let remembered = RecipeLocation.rememberedForApp() {
            open(remembered)
            await reload()
        }
        let resolved = await Task.detached { RecipeLocation.resolveForApp() }.value
        RecipeLocation.remember(resolved)
        if library?.root.standardizedFileURL != resolved.root.standardizedFileURL {
            open(resolved)
        }
        let reminders = RemindersSync()
        self.reminders = reminders
        let watcher = Task { for await _ in reminders.changes { self.remindersChanged = true } }
        defer { watcher.cancel() }
        remindersStatus = remindersEnabled ? .needsAccess : .off
        let inbox = await Task.detached { ShareInbox.shared }.value
        while !Task.isCancelled {
            if let inbox, let library { await Task.detached { inbox.empty(into: library) }.value }
            await reload()
            await syncReminders()
            await publishWidgets()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// The on-device copy goes up first; reading the library folder, and iCloud, only ever update it.
    func showSavedCopy() async {
        if let cache, let snapshot = await Task.detached(operation: { cache.loadSnapshot() }).value {
            showCopy(snapshot)
        } else {
            isFirstRead = true
        }
    }

    private func open(_ resolved: RecipeLocation.Resolved) {
        let opened = resolved.library
        library = opened
        isICloud = resolved.isICloud
        for waiting in waitingForLibrary { waiting.resume(returning: opened) }
        waitingForLibrary = []
    }

    /// The library, once `run` has found it; changes made in the first moments after launch wait for it instead of being dropped.
    private func openedLibrary() async -> Library? {
        if let library { return library }
        guard isOpening else { return nil }
        return await withCheckedContinuation { waitingForLibrary.append($0) }
    }

    private func showCopy(_ snapshot: LibrarySnapshot) {
        recipes = snapshot.recipes
        mealPlan = snapshot.mealPlan
        upNextNotes = snapshot.upNextNotes
        groceries = snapshot.groceries
        feeds = snapshot.feeds
        categoryOrder = snapshot.categoryOrder
        shelfGroups = snapshot.shelfGroups ?? ShelfGroups()
        imageStamps = snapshot.imageStamps
        stepImageStamps = snapshot.stepImageStamps
        isICloud = snapshot.isICloud
        savedSnapshot = snapshot
        isLoaded = true
    }

    /// What Kitchen opens on comes before the rest.
    private var photosInOrder: [UUID] {
        mealPlan.compactMap(\.recipeID) + recipes.filter { $0.wantToCook || $0.isFavorite }.map(\.id) + recipes.map(\.id)
    }

    private func saveSnapshot(of library: Library) {
        guard let cache else { return }
        photos.prepare(photosInOrder, stamps: imageStamps, in: library.images)
        let snapshot = LibrarySnapshot(
            root: library.root, isICloud: isICloud, recipes: recipes, mealPlan: mealPlan, upNextNotes: upNextNotes, groceries: groceries,
            feeds: feeds, categoryOrder: categoryOrder, shelfGroups: shelfGroups, imageStamps: imageStamps, stepImageStamps: stepImageStamps
        )
        guard snapshot != savedSnapshot else { return }
        savedSnapshot = snapshot
        let previous = snapshotWrite
        snapshotWrite = Task.detached(priority: .utility) {
            await previous?.value
            try? cache.save(snapshot)
        }
    }

    private func publishWidgets() async {
        #if os(iOS) && !SHARE_EXTENSION
        guard let library, isLoaded else { return }
        await widgets.publish(recipes: recipes, mealPlan: mealPlan, groceries: groceries, imageIDs: Set(imageStamps.keys), library: library)
        #endif
    }

    var remindersEnabled: Bool {
        UserDefaults.standard.register(defaults: [Self.remindersKey: true])
        return UserDefaults.standard.bool(forKey: Self.remindersKey)
    }

    func setRemindersEnabled(_ enabled: Bool) async {
        UserDefaults.standard.set(enabled, forKey: Self.remindersKey)
        remindersStatus = enabled ? .needsAccess : .off
        remindersCheckedAt = nil
        await syncReminders(asksNow: true)
    }

    private func syncReminders(asksNow: Bool = false) async {
        guard let reminders, let library, remindersEnabled else {
            if reminders != nil { setRemindersStatus(.off) }
            return
        }
        if !remindersChanged, groceries == reconciledGroceries, let remindersCheckedAt, -remindersCheckedAt.timeIntervalSinceNow < Self.remindersInterval { return }
        // The system asks only once, so that waits for a grocery to sync.
        guard asksNow || reminders.hasAccess || reminders.isDenied || !groceries.isEmpty else { return setRemindersStatus(.needsAccess) }
        guard await reminders.requestAccess() else {
            setRemindersStatus(reminders.isDenied ? .denied : .needsAccess)
            return
        }
        remindersChanged = false
        do {
            let local = groceries
            let outcome = try await reminders.reconcile(local: local)
            if !outcome.save.isEmpty || !outcome.delete.isEmpty {
                let result = await Task.detached {
                    Result {
                        for item in outcome.save { try library.groceries.save(item) }
                        for item in outcome.delete { try library.groceries.delete(item) }
                    }
                }.value
                if case .failure(let error) = result { setRemindersStatus(.failed(error.localizedDescription)); return }
                await reload()
            }
            reconciledGroceries = local
            remindersCheckedAt = Date()
            setRemindersStatus(.synced(Date()))
        } catch {
            setRemindersStatus(.failed(error.localizedDescription))
        }
    }

    private func setRemindersStatus(_ status: RemindersStatus) {
        if case .synced = status, case .synced = remindersStatus { return }
        if status != remindersStatus { remindersStatus = status }
    }

    func reload() async {
        guard let library else { return }
        let isFirstLoad = !isLoaded
        let coordinated = hasReadLibrary
        let report: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            guard isFirstLoad, let self, done == total || done.isMultiple(of: max(1, total / 20)) else { return }
            Task { await self.updateLoadProgress(LoadProgress(done: done, total: total)) }
        }
        let found: @Sendable ([Recipe]) -> Void = { [weak self] recipes in
            guard isFirstLoad, let self else { return }
            Task { await self.showFirstRecipes(recipes) }
        }
        let result = await Task.detached {
            Result { try (library.recipes.listing(progress: report, found: found, coordinated: coordinated), library.mealPlan.listing(), library.upNextNotes.listing(), library.groceries.listing(), library.feeds.listing(), library.images.stampListing(), library.stepImages.stampListing(), library.categoryOrder.load(), try? library.shelfGroups.load()) }
        }.value
        switch result {
        case .success(let (recipeListing, planListing, noteListing, groceryListing, feedListing, imageListing, stepImageListing, order, groups)):
            hasReadLibrary = true
            // Files iCloud has evicted from this device keep the copy already on screen until they download again.
            var recipes = recipeListing.keeping(self.recipes)
            if !recipeListing.notLocal.isEmpty { recipes.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending } }
            let plan = planListing.keeping(mealPlan)
            let notes = noteListing.keeping(upNextNotes)
            let groceries = groceryListing.keeping(self.groceries)
            let feeds = feedListing.keeping(self.feeds)
            let stamps = imageListing.stamps.merging(imageStamps.filter { imageListing.notLocal.contains($0.key) }) { read, _ in read }
            let stepStamps = stepImageListing.stamps.merging(stepImageStamps.filter { stepImageListing.notLocal.contains($0.key) }) { read, _ in read }
            if recipes != self.recipes {
                self.recipes = recipes
                if reminders != nil { Self.index(recipes) }
            }
            if plan != mealPlan { mealPlan = plan }
            if notes != upNextNotes { upNextNotes = notes }
            if groceries != self.groceries { self.groceries = groceries }
            let sortedFeeds = feeds.sorted { $0.createdAt < $1.createdAt }
            if sortedFeeds != self.feeds { self.feeds = sortedFeeds }
            if order != categoryOrder { categoryOrder = order }
            if groupWrites == 0, let groups, groups != shelfGroups { shelfGroups = groups }
            if stamps != imageStamps { imageStamps = stamps }
            if stepStamps != stepImageStamps { stepImageStamps = stepStamps }
            let waiting = recipeListing.notLocal.subtracting(recipes.map(\.id)).count
            if waiting != waitingCount { waitingCount = waiting }
            if !isLoaded { isLoaded = true }
            // Assigning a published value redraws every screen watching the library, even when it's the same value.
            if loadProgress != nil { loadProgress = nil }
            if errorMessage != nil { errorMessage = nil }
            saveSnapshot(of: library)
        case .failure(let error):
            if errorMessage != error.localizedDescription { errorMessage = error.localizedDescription }
        }
    }

    private func showFirstRecipes(_ found: [Recipe]) {
        guard !isLoaded, found.count > recipes.count else { return }
        recipes = found
    }

    private func updateLoadProgress(_ progress: LoadProgress) {
        guard !isLoaded, progress.done >= loadProgress?.done ?? 0 else { return }
        loadProgress = progress
    }

    private static func index(_ recipes: [Recipe]) {
        #if !SHARE_EXTENSION
        let entities = recipes.map(RecipeEntity.init)
        Task.detached {
            try? await CSSearchableIndex.default().indexAppEntities(entities)
        }
        #endif
    }

    func save(_ recipe: Recipe, image: ImageChange = .unchanged, steps: StepImageChanges = StepImageChanges()) async {
        let known = Set(tags.map { $0.lowercased() })
        let created = RecipeTags.standardized(recipe.tags).filter { !known.contains($0.lowercased()) }
        await perform { library in
            for (id, data) in steps.added { try library.stepImages.save(data, for: id) }
            try library.recipes.save(recipe)
            for id in steps.removed { try library.stepImages.delete(for: id) }
            switch image {
            case .unchanged: break
            case .set(let data): try library.images.save(data, for: recipe.id)
            case .remove: try library.images.delete(for: recipe.id)
            }
        }
        for tag in created {
            let candidates = RecipeTags.recipes(fitting: tag, among: recipes)
            if !candidates.isEmpty { tagScans.append(TagScan(tag: tag, candidates: candidates)) }
        }
    }

    func setStepPhoto(_ photo: Data?, for step: StepTarget) async throws -> StepPhotoChange {
        guard let shown = recipe(id: step.recipeID), let library = await openedLibrary() else { throw CocoaError(.fileNoSuchFile) }
        let change = try await Task.detached { try library.setStepPhoto(photo, for: step, of: shown) }.value
        await reload()
        return change
    }

    func add(_ result: ImportResult) async -> Recipe? {
        guard let library = await openedLibrary() else { return nil }
        let outcome = await Task.detached { Result { try library.add(result) } }.value
        await reload()
        switch outcome {
        case .success(let saved): return saved
        case .failure(let error):
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func delete(_ recipe: Recipe) async {
        await perform { try $0.deleteRecipe(recipe) }
    }

    /// Fills in step timestamps from the video's captions; returns how many steps got one.
    func findTimestamps(for recipe: Recipe) async -> Int {
        guard let times = await RecipeVideo.timestamps(for: recipe) else { return 0 }
        var changed = recipe
        changed.stepTimestamps = times
        await save(changed)
        return times.compactMap { $0 }.count
    }

    func setFavorite(_ recipe: Recipe, _ value: Bool) async {
        var changed = recipe
        changed.isFavorite = value
        await save(changed)
    }

    /// Files a recipe under a category unless it is already in it or one of its subcategories.
    func addTag(_ recipeID: UUID, to category: String) async {
        guard var changed = recipe(id: recipeID) else { return }
        let tag = CategoryTree.normalized(category)
        guard !tag.isEmpty, !changed.tags.contains(where: { CategoryTree.tag($0, isIn: tag) }) else { return }
        changed.tags.append(tag)
        await save(changed)
    }

    /// Moves a category, with everything beneath it, under `parent` (or to the top level) ahead of its sibling `before`.
    func moveCategory(_ path: String, toParent parent: String?, before sibling: String?) async {
        guard CategoryTree.canMove(path, toParent: parent) else { return }
        let destination = CategoryTree.destination(moving: path, toParent: parent)
        let order = CategoryTree.moved(path, toParent: parent, before: sibling, tags: recipes.flatMap(\.tags), order: categoryOrder).order
        let changed = recipes.compactMap { recipe -> Recipe? in
            var seen = Set<String>()
            let tags = recipe.tags.map { CategoryTree.rename($0, from: path, to: destination) }.filter { seen.insert($0.lowercased()).inserted }
            guard tags != recipe.tags else { return nil }
            var moved = recipe
            moved.tags = tags
            return moved
        }
        await perform { library in
            for recipe in changed { try library.recipes.save(recipe) }
            try library.categoryOrder.save(order)
            try? library.shelfGroups.update { $0.rename(path, to: destination) }
        }
        let defaults = UserDefaults.standard, key = AppSettings.Key.declinedForShelves
        guard let saved = defaults.string(forKey: key), recipes.contains(where: { $0.tags.contains { CategoryTree.tag($0, isIn: destination) } }) else { return }
        var declined = DeclinedForShelves(rawValue: saved)
        declined.rename(path, to: destination)
        defaults.set(declined.rawValue, forKey: key)
    }

    /// Shows a change to the shelves' groups at once, and saves one after another.
    func changeGroups(_ change: @escaping @Sendable (inout ShelfGroups) -> Void) {
        change(&shelfGroups)
        groupWrites += 1
        let previous = groupsWrite
        groupsWrite = Task {
            await previous?.value
            guard let library = await openedLibrary() else { return groupWrites -= 1 }
            let result = await Task.detached { Result { try library.shelfGroups.update(replacesDamaged: true, change) } }.value
            groupWrites -= 1
            if case .failure(let error) = result { errorMessage = error.localizedDescription }
            if groupWrites == 0 { await reload() }
        }
    }

    /// Gives a category another path, carrying everything beneath it along, and returns what puts it back. Nil when it couldn't be saved.
    func renameCategory(_ path: String, to destination: String) async -> (() async -> Void)? {
        guard let library = await openedLibrary() else { return nil }
        let result = await Task.detached { Result { try library.renameCategory(path, to: destination) } }.value
        await reload()
        switch result {
        case .success(let rename): return { [self] in await perform { try $0.undo(rename) } }
        case .failure(let error):
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Takes a recipe out of a category by dropping its tags in that category and beneath it.
    func removeTags(_ recipe: Recipe, in category: String) async {
        var changed = recipe
        changed.tags.removeAll { CategoryTree.tag($0, isIn: category) }
        await save(changed)
    }

    func setRating(_ recipe: Recipe, _ value: Int?) async {
        var changed = recipe
        changed.rating = value
        await save(changed)
    }

    func setQueued(_ recipe: Recipe, _ value: Bool) async {
        var changed = recipe
        changed.wantToCook = value
        changed.queuedAt = value ? Date() : nil
        show(recipes: [changed])
        await save(changed)
    }

    /// Makes a change to the plan or Up Next, and returns what puts back the exact values it replaced.
    func undoable(_ change: () async -> Void) async -> () async -> Void {
        let before = PlanValues(self)
        await change()
        let after = PlanValues(self)
        return { [self] in await restore(before, over: after) }
    }

    func planValues() -> PlanValues { PlanValues(self) }

    /// Touches only what differs between the two, so anything else that changed in between stays.
    func restore(_ before: PlanValues, over after: PlanValues) async {
        let entries = before.entries.values.filter { after.entries[$0.id] != $0 }
        let added = after.entries.values.filter { before.entries[$0.id] == nil }
        let notes = before.notes.values.filter { after.notes[$0.id] != $0 }
        let addedNotes = after.notes.values.filter { before.notes[$0.id] == nil }
        let recipes = before.recipes.compactMap { id, value -> Recipe? in
            guard let changed = after.recipes[id], changed != value, var recipe = recipe(id: id) else { return nil }
            recipe.wantToCook = value.wantToCook
            recipe.queuedAt = value.queuedAt
            recipe.timeline = value.timeline
            return recipe
        }
        show(recipes: recipes, entries: entries, removingEntries: Set(added.map(\.id)), notes: notes, removingNotes: Set(addedNotes.map(\.id)))
        await perform { library in
            for entry in entries { try library.mealPlan.save(entry) }
            for entry in added { try library.mealPlan.delete(entry) }
            for note in notes { try library.upNextNotes.save(note) }
            for note in addedNotes { try library.upNextNotes.delete(note) }
            for recipe in recipes { try library.recipes.save(recipe) }
        }
    }

    /// Logs a time the recipe was cooked. Cooking it takes it out of Up Next.
    func logMade(_ recipe: Recipe, on date: Date = Date(), note: String = "") async {
        var changed = self.recipe(id: recipe.id) ?? recipe
        changed.timeline.append(TimelineEvent(date: date, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
        changed.wantToCook = false
        changed.queuedAt = nil
        await save(changed)
    }

    func removeEvent(_ event: TimelineEvent, from recipe: Recipe) async {
        var changed = self.recipe(id: recipe.id) ?? recipe
        changed.timeline.removeAll { $0.id == event.id }
        await save(changed)
    }

    func add(_ feed: Feed) async {
        await perform { try $0.feeds.save(feed) }
    }

    func remove(_ feed: Feed) async {
        await perform { try $0.feeds.delete(feed) }
    }

    @discardableResult
    func plan(_ recipe: Recipe, on day: Date, meal: Meal, before target: MealPlanEntry? = nil) async -> MealPlanEntry {
        let entry = MealPlanEntry(recipeID: recipe.id, title: recipe.title, day: DayKey.string(from: day), meal: meal)
        let placed = placing(entry, on: entry.day, before: target)
        var dequeued = recipe
        dequeued.wantToCook = false
        dequeued.queuedAt = nil
        let wasQueued = recipe.wantToCook
        show(recipes: wasQueued ? [dequeued] : [], entries: placed)
        await perform { library in
            for entry in placed { try library.mealPlan.save(entry) }
            if wasQueued { try library.recipes.save(dequeued) }
        }
        return placed.first { $0.id == entry.id } ?? entry
    }

    /// Moves a meal to `day`, just before `target` or after the rest of its kind, renumbering the day so the order sticks.
    func place(_ entry: MealPlanEntry, on day: String, before target: MealPlanEntry?) async {
        guard target?.id != entry.id else { return }
        let placed = placing(entry, on: day, before: target)
        show(entries: placed)
        await perform { library in for entry in placed { try library.mealPlan.save(entry) } }
    }

    /// `entry` set on `day` before `target`, taking its kind of meal, plus that day's other meals whose numbers changed.
    private func placing(_ entry: MealPlanEntry, on day: String, before target: MealPlanEntry?) -> [MealPlanEntry] {
        var moved = entry
        moved.day = day
        if let target { moved.meal = target.meal }
        var ordered = mealPlan.filter { $0.day == day && $0.id != entry.id }.sorted(by: MealPlanEntry.dayOrder)
        let index = target.flatMap { target in ordered.firstIndex { $0.id == target.id } }
            ?? ordered.lastIndex { $0.meal.order <= moved.meal.order }.map { $0 + 1 } ?? 0
        ordered.insert(moved, at: index)
        var changed: [MealPlanEntry] = []
        for (number, var item) in ordered.enumerated() {
            let position = Double(number)
            guard item.id == entry.id || item.position != position else { continue }
            item.position = position
            item.updatedAt = Date()
            changed.append(item)
        }
        return changed
    }

    func update(_ entry: MealPlanEntry) async {
        var entry = entry
        entry.updatedAt = Date()
        show(entries: [entry])
        await perform { [entry] in try $0.mealPlan.save(entry) }
    }

    func remove(_ entry: MealPlanEntry) async {
        show(removingEntries: [entry.id])
        await perform { try $0.mealPlan.delete(entry) }
    }

    func addIdea(title: String, notes: String, image: Data? = nil) async -> Recipe {
        let idea = Recipe(title: title, notes: notes)
        await save(idea, image: image.map(ImageChange.set) ?? .unchanged)
        return idea
    }

    func removeEntry(id: UUID) async {
        guard let entry = mealPlan.first(where: { $0.id == id }) else { return }
        await remove(entry)
    }

    /// Puts a smart plan on the calendar; recipes that were in Up Next leave the queue.
    func plan(_ suggestions: [PlanSuggestion]) async {
        let entries = suggestions.compactMap { suggestion -> MealPlanEntry? in
            guard let recipe = recipe(id: suggestion.recipeID) else { return nil }
            return MealPlanEntry(recipeID: recipe.id, title: recipe.title, day: suggestion.day, meal: suggestion.meal)
        }
        let used = Set(suggestions.map(\.recipeID))
        let dequeued = recipes.filter { used.contains($0.id) && $0.wantToCook }.map { recipe -> Recipe in
            var changed = recipe
            changed.wantToCook = false
            changed.queuedAt = nil
            return changed
        }
        await perform { library in
            for entry in entries { try library.mealPlan.save(entry) }
            for recipe in dequeued { try library.recipes.save(recipe) }
        }
    }

    var upNext: [UpNextItem] {
        if let builtUpNext { return builtUpNext }
        let queue = UpNextItem.queue(recipes: recipes, notes: upNextNotes)
        builtUpNext = queue
        return queue
    }

    /// Reorders Up Next after a drag by renumbering the queue times of the recipes and notes that moved.
    func moveQueued(from source: IndexSet, to destination: Int) async {
        let queue = upNext
        guard queue.count > 1 else { return }
        var ordered = queue
        ordered.move(fromOffsets: source, toOffset: destination)
        let newest = queue.map(\.queuedAt).max() ?? Date()
        var recipes: [Recipe] = []
        var notes: [UpNextNote] = []
        for (index, item) in ordered.enumerated() {
            let time = newest.addingTimeInterval(-Double(index))
            guard item.queuedAt != time else { continue }
            switch item {
            case .recipe(var recipe): recipe.queuedAt = time; recipes.append(recipe)
            case .note(var note): note.queuedAt = time; notes.append(note)
            }
        }
        show(recipes: recipes, notes: notes)
        await perform { library in
            for recipe in recipes { try library.recipes.save(recipe) }
            for note in notes { try library.upNextNotes.save(note) }
        }
    }

    func moveQueued(_ id: UUID, to index: Int) async {
        guard let from = upNext.firstIndex(where: { $0.id == id }) else { return }
        await moveQueued(from: IndexSet(integer: from), to: index)
    }

    /// Takes a meal off the calendar and puts its recipe, or its words, back at the top of Up Next.
    func unplan(_ entry: MealPlanEntry) async {
        if let recipe = recipe(id: entry.recipeID) {
            var queued = recipe
            queued.wantToCook = true
            queued.queuedAt = Date()
            show(recipes: [queued], removingEntries: [entry.id])
            await perform { [queued] library in
                try library.mealPlan.delete(entry)
                try library.recipes.save(queued)
            }
        } else {
            let isQueued = upNext.contains { $0.title.localizedCaseInsensitiveCompare(entry.title) == .orderedSame }
            let note = UpNextNote(title: entry.title)
            show(removingEntries: [entry.id], notes: isQueued ? [] : [note])
            await perform { library in
                try library.mealPlan.delete(entry)
                if !isQueued { try library.upNextNotes.save(note) }
            }
        }
    }

    /// Puts typed words in Up Next, unless they're already there.
    func queue(text: String) async {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !upNext.contains(where: { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) else { return }
        let note = UpNextNote(title: title)
        show(notes: [note])
        await perform { try $0.upNextNotes.save(note) }
    }

    /// Queues a recipe in a note's place in Up Next.
    func use(_ recipe: Recipe, for note: UpNextNote) async {
        var queued = recipe
        queued.wantToCook = true
        queued.queuedAt = note.queuedAt
        show(recipes: [queued], removingNotes: [note.id])
        await perform { [queued] library in
            try library.recipes.save(queued)
            try library.upNextNotes.delete(note)
        }
    }

    func removeFromUpNext(_ item: UpNextItem) async {
        switch item {
        case .recipe(let recipe): await setQueued(recipe, false)
        case .note(let note): await remove(note)
        }
    }

    /// Puts a removed item back in the place it had.
    func restoreToUpNext(_ item: UpNextItem) async {
        switch item {
        case .recipe(let recipe):
            guard var current = self.recipe(id: recipe.id) else { return }
            current.wantToCook = true
            current.queuedAt = recipe.queuedAt
            show(recipes: [current])
            await save(current)
        case .note(let note):
            show(notes: [note])
            await perform { try $0.upNextNotes.save(note) }
        }
    }

    func remove(_ note: UpNextNote) async {
        show(removingNotes: [note.id])
        await perform { try $0.upNextNotes.delete(note) }
    }

    /// Puts typed words on the calendar as they are, without making a recipe of them.
    @discardableResult
    func plan(text: String, on day: Date, meal: Meal, before target: MealPlanEntry? = nil) async -> MealPlanEntry {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = MealPlanEntry(title: title, day: DayKey.string(from: day), meal: meal)
        guard !title.isEmpty else { return entry }
        let placed = placing(entry, on: entry.day, before: target)
        show(entries: placed)
        await perform { library in for entry in placed { try library.mealPlan.save(entry) } }
        return placed.first { $0.id == entry.id } ?? entry
    }

    /// Puts meals back as they were, order and all.
    func restore(_ entries: [MealPlanEntry]) async {
        show(entries: entries)
        await perform { library in for entry in entries { try library.mealPlan.save(entry) } }
    }

    func queueNote(titled title: String) async -> UpNextNote {
        let note = UpNextNote(title: title)
        show(notes: [note])
        await perform { try $0.upNextNotes.save(note) }
        return note
    }

    /// Planning a note takes it out of Up Next, as planning a recipe does.
    func plan(_ note: UpNextNote, on day: Date, meal: Meal, before target: MealPlanEntry? = nil) async {
        let entry = MealPlanEntry(title: note.title, day: DayKey.string(from: day), meal: meal)
        let placed = placing(entry, on: entry.day, before: target)
        show(entries: placed, removingNotes: [note.id])
        await perform { library in
            for entry in placed { try library.mealPlan.save(entry) }
            try library.upNextNotes.delete(note)
        }
    }

    /// Turns a note into an idea that keeps its place in Up Next, or queues the recipe already named that.
    @discardableResult
    func makeIdea(from note: UpNextNote) async -> Recipe {
        var idea = existingRecipe(titled: note.title) ?? Recipe(title: note.title)
        idea.wantToCook = true
        idea.queuedAt = note.queuedAt
        await perform { [idea] library in
            try library.recipes.save(idea)
            try library.upNextNotes.delete(note)
        }
        return idea
    }

    /// Links a typed meal to an idea of the same name, saving the idea if there isn't one.
    @discardableResult
    func makeIdea(from entry: MealPlanEntry) async -> Recipe {
        let existing = existingRecipe(titled: entry.title)
        let idea = existing ?? Recipe(title: entry.title)
        var linked = entry
        linked.recipeID = idea.id
        linked.updatedAt = Date()
        await perform { [linked] library in
            if existing == nil { try library.recipes.save(idea) }
            try library.mealPlan.save(linked)
        }
        return idea
    }

    private func existingRecipe(titled title: String) -> Recipe? {
        recipes.first { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
    }

    func addGroceries(_ items: [GroceryItem]) async {
        let waiting = groceries.filter { !$0.isChecked }
        let fresh = items.filter { item in
            !waiting.contains { $0.name.lowercased() == item.name.lowercased() && $0.quantity == item.quantity }
        }
        show(groceries: fresh)
        await perform { library in for item in fresh { try library.groceries.save(item) } }
    }

    func setChecked(_ item: GroceryItem, _ checked: Bool) async {
        var item = item
        item.isChecked = checked
        item.updatedAt = Date()
        show(groceries: [item])
        await perform { [item] in try $0.groceries.save(item) }
    }

    func remove(_ item: GroceryItem) async {
        show(removingGroceries: [item.id])
        await perform { try $0.groceries.delete(item) }
    }

    func clearCompleted() async {
        let done = groceries.filter(\.isChecked)
        show(removingGroceries: Set(done.map(\.id)))
        await perform { library in for item in done { try library.groceries.delete(item) } }
    }

    func clearAllGroceries() async {
        let all = groceries
        show(removingGroceries: Set(all.map(\.id)))
        await perform { library in for item in all { try library.groceries.delete(item) } }
    }

    /// Saves fixed sample content, replacing earlier copies of it.
    func addSamples(
        recipes: [Recipe], images: [UUID: Data], stepImages: [UUID: Data], plan: [MealPlanEntry], groceries: [GroceryItem]
    ) async {
        await perform { library in
            for recipe in recipes { try library.recipes.save(recipe) }
            for (id, data) in images { try library.images.save(data, for: id) }
            for (id, data) in stepImages { try library.stepImages.save(data, for: id) }
            for entry in plan { try library.mealPlan.save(entry) }
            for item in groceries { try library.groceries.save(item) }
        }
    }

    func duplicateCount() async -> Int {
        guard let library = await openedLibrary() else { return 0 }
        return await Task.detached { (try? library.duplicates().reduce(0) { $0 + $1.removed.count }) ?? 0 }.value
    }

    func removeDuplicates() async {
        await perform { try $0.removeDuplicates() }
    }

    func eraseAll() async {
        await perform { try $0.eraseAll() }
    }

    func exportJSON(progress: @escaping @Sendable (LoadProgress) -> Void = { _ in }) async throws -> Data {
        guard let library = await openedLibrary() else { throw RecipeError.invalid("The library isn't ready yet.") }
        return try await Task.detached { try library.export { progress(LoadProgress(done: $0, total: $1)) }.jsonData() }.value
    }

    /// Puts a change on screen before it's written, so a drop lands at once; the reload after the write confirms it.
    private func show(recipes changed: [Recipe] = [], entries: [MealPlanEntry] = [], removingEntries: Set<UUID> = [],
                      notes: [UpNextNote] = [], removingNotes: Set<UUID> = [],
                      groceries changedGroceries: [GroceryItem] = [], removingGroceries: Set<UUID> = []) {
        guard library != nil || isOpening else { return }
        if !changed.isEmpty { recipes.upsert(changed) }
        if !removingEntries.isEmpty { mealPlan.removeAll { removingEntries.contains($0.id) } }
        if !entries.isEmpty { mealPlan.upsert(entries) }
        if !removingNotes.isEmpty { upNextNotes.removeAll { removingNotes.contains($0.id) } }
        if !notes.isEmpty { upNextNotes.upsert(notes) }
        if !removingGroceries.isEmpty { groceries.removeAll { removingGroceries.contains($0.id) } }
        if !changedGroceries.isEmpty { groceries.upsert(changedGroceries) }
    }

    private func perform(_ work: @escaping @Sendable (Library) throws -> some Any) async {
        guard let library = await openedLibrary() else { return }
        let result = await Task.detached { Result { _ = try work(library) } }.value
        if case .failure(let error) = result { errorMessage = error.localizedDescription }
        await reload()
    }
}

private extension Array where Element: Identifiable {
    mutating func upsert(_ items: [Element]) {
        for item in items {
            if let index = firstIndex(where: { $0.id == item.id }) { self[index] = item } else { append(item) }
        }
    }
}
