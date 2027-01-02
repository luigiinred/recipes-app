import Foundation

/// Keeps a library folder in step with a Mealie server: recipes with their photos, the meal plan and one shopping list.
///
/// Each pass compares three things per item: the library now, Mealie now, and what both had after the last pass.
/// Whoever changed since then wins, and when both did, the later recipe edit wins. Recipes, their photos and timelines
/// are never deleted on either side: one removed here stays in Mealie, and one removed there stays here. Mealie has no change feed, so
/// that last-pass snapshot lives in a per-device state file kept outside the library folder.
public struct MealieSync: Sendable {
    public struct Options: Sendable, Equatable {
        public var shoppingListName: String
        public var syncMealPlan: Bool
        public var syncGroceries: Bool
        public var allowMassDeletion: Bool
        /// The number of deletions someone agreed to; a pass that needs more is refused again.
        public var agreedDeletions: Int

        public init(
            shoppingListName: String = "Recipes", syncMealPlan: Bool = true, syncGroceries: Bool = true, allowMassDeletion: Bool = false, agreedDeletions: Int = 0
        ) {
            self.shoppingListName = shoppingListName
            self.syncMealPlan = syncMealPlan
            self.syncGroceries = syncGroceries
            self.allowMassDeletion = allowMassDeletion
            self.agreedDeletions = agreedDeletions
        }
    }

    public struct Counts: Codable, Equatable, Sendable {
        public var sent = 0
        public var received = 0
        public var deletedInMealie = 0
        public var deletedHere = 0
        /// Items edited on both sides since the last pass.
        public var conflicts = 0

        public init() {}

        var changedAnything: Bool { sent + received + deletedInMealie + deletedHere > 0 }
    }

    public struct Report: Codable, Equatable, Sendable {
        public var recipes = Counts()
        /// Recipes on the server when the pass started.
        public var serverRecipes = 0
        public var photos = Counts()
        public var mealPlan = Counts()
        public var groceries = Counts()
        public var timeline = Counts()
        /// Items Mealie refused or that changed mid-pass; the next pass tries them again.
        public var problems: [String] = []

        public init() {}

        public var changedAnything: Bool { recipes.changedAnything || photos.changedAnything || mealPlan.changedAnything || groceries.changedAnything || timeline.changedAnything }
    }

    struct RecipeLink: Codable, Equatable {
        var remoteID: String
        var slug: String
        var localHash: String
        var remoteStamp: Double
        var imageHash: String?
        var imageToken: String?
        var imageMtime: Double?
        var imageSize: Int?
        /// The app id on the Mealie recipe, empty when it has none. Nil until it's needed.
        var appID: String?
    }

    struct HashLink: Codable, Equatable {
        var remoteID: String
        var hash: String
    }

    struct State: Codable {
        var server: String
        var userID: String?
        var shoppingListID: String?
        var shoppingListName: String?
        var recipes: [String: RecipeLink] = [:]
        var mealPlan: [String: HashLink] = [:]
        var groceries: [String: HashLink] = [:]
        /// Timeline event ids here to the Mealie events they match. Optional so older state files still load.
        var timelineLinks: [String: String]?
    }

    let library: Library
    let server: URL
    let api: any MealieAPI
    let stateURL: URL
    let options: Options

    public init(library: Library, server: URL, api: any MealieAPI, stateURL: URL, options: Options = Options()) {
        self.library = library
        self.server = server
        self.api = api
        self.stateURL = stateURL
        self.options = options
    }

    /// Where a device keeps its last-pass snapshot for one library and one server. Not inside the library, which iCloud shares between devices.
    public static func defaultStateURL(library: URL, server: URL) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return stateURL(library: library, server: server, home: NSHomeDirectory(), base: base)
    }

    /// iOS can move the app's container on update, so the name leaves out the part of the path above home.
    static func stateURL(library: URL, server: URL, home: String, base: URL) -> URL {
        let folder = base.appendingPathComponent("MealieSync", isDirectory: true)
        func file(_ path: String) -> URL {
            folder.appendingPathComponent("\(ServerSync.sha256(Data("\(path)\n\(server.absoluteString)".utf8)).prefix(16)).json")
        }
        let path = library.standardizedFileURL.path
        let home = URL(fileURLWithPath: home, isDirectory: true).standardizedFileURL.path
        guard path.hasPrefix(home + "/") else { return file(path) }
        let url = file("~" + path.dropFirst(home.count))
        if !FileManager.default.fileExists(atPath: url.path) { try? FileManager.default.moveItem(at: file(path), to: url) }
        return url
    }

    /// Makes the next pass start over, matching recipes by what they are instead of treating missing ones as deleted.
    public static func forgetHistory() {
        try? FileManager.default.removeItem(at: defaultStateURL(library: RecipeLocation.localRoot, server: URL(fileURLWithPath: "/")).deletingLastPathComponent())
    }

    /// The Mealie slug a recipe was last synced as on this device, if it has been.
    public static func slug(forRecipe id: UUID, stateURL: URL, server: URL) -> String? {
        guard let data = try? Data(contentsOf: stateURL), let state = try? JSONDecoder().decode(State.self, from: data),
              state.server == server.absoluteString else { return nil }
        return state.recipes[id.uuidString]?.slug
    }

    @discardableResult
    public func sync() async throws -> Report {
        var state = loadState()
        let user = try await api.currentUser()
        if state.userID != nil, state.userID != user.id { state = State(server: server.absoluteString) }
        state.userID = user.id
        var report = Report()
        do {
            let remoteRecipes = try await syncRecipes(&state, user: user, report: &report)
            try await syncTimeline(&state, user: user, remoteRecipes: remoteRecipes, report: &report)
            if options.syncMealPlan { try await syncMealPlan(&state, report: &report) }
            if options.syncGroceries { try await syncGroceries(&state, report: &report) }
        } catch {
            saveState(state)
            throw error
        }
        saveState(state)
        return report
    }

    // MARK: - Recipes

    struct LocalRecipe {
        var recipe: Recipe
        var hash: String
    }

    private enum RecipeStep {
        case create(LocalRecipe)
        case push(LocalRecipe, remote: MealieRecipeSummary)
        case pull(MealieRecipeSummary, localID: UUID, detail: MealieObject?, expectedHash: String?)
    }

    /// Returns the ids of the recipes Mealie has.
    private func syncRecipes(_ state: inout State, user: MealieUser, report: inout Report) async throws -> Set<String> {
        // In one order everywhere, with "stew" before "stew-1", so devices sharing a library pair recipes the same way.
        let summaries = try await api.recipeList().sorted { ($0.slug.count, $0.slug) < ($1.slug.count, $1.slug) }
        report.serverRecipes = summaries.count
        let ratings = try await api.ratings()
        let remoteByID = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let scan = try readLocalRecipes()
        let local = scan.recipes
        var steps: [RecipeStep] = []

        // Recipes whose last create left Mealie's default content behind, with that empty recipe.
        var unfilled: [UUID: MealieRecipeSummary] = [:]
        for (key, link) in state.recipes where link.localHash.isEmpty {
            guard let id = UUID(uuidString: key), !scan.placeholders.contains(id), let theirs = remoteByID[link.remoteID],
                  MealieRecipeMapping.isUntouchedPlaceholder(try await api.recipe(slug: theirs.slug)) else { continue }
            if local[id] != nil { unfilled[id] = theirs }
            state.recipes[key] = nil
        }
        let unfilledRemotes = Set(unfilled.values.map(\.id))
        let localKeys = local.mapValues { RecipeDuplicates.contentKey($0.recipe) }
        let unlinkedKeys = Set(localKeys.filter { state.recipes[$0.key.uuidString] == nil }.values)
        var knownKeys = Set(localKeys.values)
        /// Whether the library already has this Mealie recipe under another id.
        func isCopy(_ detail: MealieObject) -> Bool {
            if knownKeys.contains(Self.contentKey(of: detail)) { return true }
            guard let original = MealieRecipeMapping.appID(in: detail).flatMap({ local[$0] }) else { return false }
            return RecipeDuplicates.baseTitle(original.recipe.title) == RecipeDuplicates.baseTitle(detail.string("name") ?? "")
        }

        for (key, link) in state.recipes.sorted(by: { $0.key < $1.key }) {
            guard let id = UUID(uuidString: key), !scan.placeholders.contains(id) else { continue }
            let mine = local[id], theirs = remoteByID[link.remoteID]
            let remoteChanged = theirs.map { $0.updatedAt.timeIntervalSince1970 != link.remoteStamp } ?? false
            switch (mine, theirs) {
            case (nil, nil): state.recipes[key] = nil
            case (nil, let theirs?):
                if remoteChanged {
                    let detail = try await api.recipe(slug: theirs.slug)
                    if isCopy(detail) {
                        state.recipes[key]?.remoteStamp = theirs.updatedAt.timeIntervalSince1970
                    } else {
                        steps.append(.pull(theirs, localID: id, detail: detail, expectedHash: nil))
                    }
                } else if !unlinkedKeys.isEmpty, unlinkedKeys.contains(Self.contentKey(of: try await api.recipe(slug: theirs.slug))) {
                    // A copy of it is still here, so a duplicate was removed, not the recipe. The copy takes over below.
                    state.recipes[key] = nil
                }
                // Otherwise the link stays, which keeps the recipe in Mealie and out of this library.
            case (let mine?, nil):
                // Unedited, it stays on this device only. An edit sends it to Mealie again.
                if mine.hash != link.localHash { state.recipes[key] = nil }
            case (let mine?, let theirs?):
                let localChanged = mine.hash != link.localHash
                if localChanged, remoteChanged {
                    report.recipes.conflicts += 1
                    steps.append(mine.recipe.updatedAt > theirs.updatedAt ? .push(mine, remote: theirs) : .pull(theirs, localID: id, detail: nil, expectedHash: mine.hash))
                } else if localChanged {
                    steps.append(.push(mine, remote: theirs))
                } else if remoteChanged {
                    steps.append(.pull(theirs, localID: id, detail: nil, expectedHash: mine.hash))
                }
            }
        }

        let linkedRemote = Set(state.recipes.values.map(\.remoteID))
        var unlinkedLocal = local.filter { state.recipes[$0.key.uuidString] == nil }
        var claimed = Set(local.keys).union(scan.placeholders)
        var unmatched: [(summary: MealieRecipeSummary, detail: MealieObject)] = []
        for remote in summaries where !linkedRemote.contains(remote.id) && !unfilledRemotes.contains(remote.id) {
            unmatched.append((remote, try await api.recipe(slug: remote.slug)))
        }

        // The surest match first across all recipes, so a lookalike can't take a recipe's place.
        // Mealie's own id never changes, while the app id there is whichever device wrote last.
        let matchers: [(MealieRecipeSummary, MealieObject) -> UUID?] = [
            { remote, _ in UUID(uuidString: remote.id) },
            { _, detail in MealieRecipeMapping.appID(in: detail) },
            { _, detail in
                let key = Self.contentKey(of: detail)
                return unlinkedLocal.values.filter { localKeys[$0.recipe.id] == key }.min { $0.recipe.createdAt < $1.recipe.createdAt }?.recipe.id
            },
        ]
        for matcher in matchers {
            var rest: [(summary: MealieRecipeSummary, detail: MealieObject)] = []
            for (remote, detail) in unmatched {
                guard !MealieRecipeMapping.isUntouchedPlaceholder(detail), let id = matcher(remote, detail), let mine = unlinkedLocal[id] else {
                    rest.append((remote, detail))
                    continue
                }
                unlinkedLocal[id] = nil
                adopt(remote, detail: detail, for: mine, rating: ratings[remote.id], state: &state, steps: &steps, report: &report)
            }
            unmatched = rest
        }

        var linkedKeys = Set(localKeys.filter { state.recipes[$0.key.uuidString] != nil }.values)
        let alreadyInMealie = unlinkedLocal.isEmpty ? [] : try await idsInMealie(remoteByID, state: &state)
        var held = 0
        for mine in unlinkedLocal.values.sorted(by: { $0.recipe.createdAt < $1.recipe.createdAt }) {
            let id = mine.recipe.id
            guard unfilled[id] != nil || !alreadyInMealie.contains(id), linkedKeys.insert(localKeys[id] ?? "").inserted else {
                held += 1
                continue
            }
            let title = RecipeDuplicates.baseTitle(mine.recipe.title)
            let spare = unmatched.firstIndex {
                MealieRecipeMapping.isUntouchedPlaceholder($0.detail) && RecipeDuplicates.baseTitle($0.detail.string("name") ?? "") == title
            }
            if let empty = unfilled[id] ?? spare.map({ unmatched.remove(at: $0).summary }) {
                state.recipes[id.uuidString] = RecipeLink(remoteID: empty.id, slug: empty.slug, localHash: "", remoteStamp: empty.updatedAt.timeIntervalSince1970)
                steps.append(.push(mine, remote: empty))
            } else {
                steps.append(.create(mine))
            }
        }
        if held > 0 {
            report.problems.append("\(held) duplicate \(held == 1 ? "recipe stays" : "recipes stay") on this device and \(held == 1 ? "isn't" : "aren't") sent to Mealie.")
        }

        for (remote, detail) in unmatched where !MealieRecipeMapping.isUntouchedPlaceholder(detail) && !isCopy(detail) {
            knownKeys.insert(Self.contentKey(of: detail))
            let id = [MealieRecipeMapping.appID(in: detail), UUID(uuidString: remote.id)].compactMap { $0 }.first { !claimed.contains($0) } ?? UUID()
            claimed.insert(id)
            steps.append(.pull(remote, localID: id, detail: detail, expectedHash: nil))
        }

        let labels = LabelCache(api: api)
        var tokens = Dictionary(summaries.map { ($0.id, $0.imageToken) }, uniquingKeysWith: { $1 })
        for step in steps {
            do {
                try await perform(step, state: &state, user: user, ratings: ratings, labels: labels, tokens: &tokens, report: &report)
            } catch MealieError.server(let status, let message) {
                report.problems.append("\(title(of: step)): \(message) (\(status))")
            }
        }

        let current = try readLocalRecipes().recipes
        for (key, link) in state.recipes.sorted(by: { $0.key < $1.key }) {
            guard let id = UUID(uuidString: key), current[id] != nil, let token = tokens[link.remoteID] else { continue }
            do {
                try await syncPhoto(id: id, link: link, remoteToken: token, state: &state, report: &report)
            } catch MealieError.server(_, let message) {
                report.problems.append("Photo for \(current[id]?.recipe.title ?? key): \(message)")
            }
        }
        return Set(tokens.keys)
    }

    /// Every recipe id Mealie knows, whether its own or an app's. A local recipe with one of these is already there,
    /// even when another device paired it with a different recipe.
    private func idsInMealie(_ remoteByID: [String: MealieRecipeSummary], state: inout State) async throws -> Set<UUID> {
        var ids = Set(remoteByID.keys.compactMap(UUID.init))
        for (key, link) in state.recipes {
            guard let remote = remoteByID[link.remoteID] else { continue }
            var appID = link.appID
            if appID == nil {
                appID = MealieRecipeMapping.appID(in: try await api.recipe(slug: remote.slug))?.uuidString ?? ""
                state.recipes[key]?.appID = appID
            }
            if let id = appID.flatMap(UUID.init) { ids.insert(id) }
        }
        return ids
    }

    private func adopt(
        _ remote: MealieRecipeSummary, detail: MealieObject, for mine: LocalRecipe, rating: MealieRating?,
        state: inout State, steps: inout [RecipeStep], report: inout Report
    ) {
        let id = mine.recipe.id
        state.recipes[id.uuidString] = RecipeLink(remoteID: remote.id, slug: remote.slug, localHash: mine.hash, remoteStamp: remote.updatedAt.timeIntervalSince1970)
        let theirs = MealieRecipeMapping.recipe(from: detail, rating: rating, existing: mine.recipe, id: id)
        guard MealieRecipeMapping.fingerprint(theirs) != MealieRecipeMapping.fingerprint(mine.recipe) else { return }
        report.recipes.conflicts += 1
        steps.append(mine.recipe.updatedAt > remote.updatedAt ? .push(mine, remote: remote) : .pull(remote, localID: id, detail: detail, expectedHash: mine.hash))
    }

    private static func contentKey(of remote: MealieObject) -> String {
        RecipeDuplicates.contentKey(MealieRecipeMapping.recipe(from: remote, rating: nil, existing: nil, id: UUID()))
    }

    private func title(of step: RecipeStep) -> String {
        switch step {
        case .create(let mine), .push(let mine, _): mine.recipe.title
        case .pull(let remote, _, _, _): remote.slug
        }
    }

    private func perform(
        _ step: RecipeStep, state: inout State, user: MealieUser, ratings: [String: MealieRating],
        labels: LabelCache, tokens: inout [String: String?], report: inout Report
    ) async throws {
        switch step {
        case .create(let mine):
            var slug = try await api.createRecipe(name: mine.recipe.title)
            var detail = try await api.recipe(slug: slug)
            if let existing = try await recipeCreatedElsewhere(for: mine.recipe, created: detail, slug: slug) {
                detail = existing
                slug = existing.string("slug") ?? slug
            }
            let current = ratings[detail.string("id") ?? ""]
            if let remoteID = detail.string("id") {
                state.recipes[mine.recipe.id.uuidString] = RecipeLink(remoteID: remoteID, slug: slug, localHash: "", remoteStamp: Self.stamp(of: detail))
                saveState(state)
            }
            try await push(mine, to: detail, current: current, user: user, labels: labels, state: &state, tokens: &tokens)
            report.recipes.sent += 1
        case .push(let mine, let remote):
            let detail = try await api.recipe(slug: remote.slug)
            if MealieRecipeMapping.matches(mine.recipe, detail, rating: ratings[remote.id]) {
                state.recipes[mine.recipe.id.uuidString]?.localHash = mine.hash
                state.recipes[mine.recipe.id.uuidString]?.remoteStamp = Self.stamp(of: detail)
                return
            }
            try await push(mine, to: detail, current: ratings[remote.id], user: user, labels: labels, state: &state, tokens: &tokens)
            report.recipes.sent += 1
        case .pull(let remote, let id, let known, let expected):
            let detail: MealieObject
            if let known { detail = known } else { detail = try await api.recipe(slug: remote.slug) }
            let existing = readLocalRecipe(id)
            guard existing?.hash == expected else {
                report.problems.append("\(existing?.recipe.title ?? remote.slug) changed while syncing; it will sync on the next pass.")
                return
            }
            // Rewriting a file another device also syncs would look like an edit there, and the two would never settle.
            if let existing, state.recipes[id.uuidString] != nil, MealieRecipeMapping.matches(existing.recipe, detail, rating: ratings[remote.id]) {
                state.recipes[id.uuidString]?.localHash = existing.hash
                state.recipes[id.uuidString]?.remoteStamp = Self.stamp(of: detail)
                state.recipes[id.uuidString]?.slug = detail.string("slug") ?? remote.slug
                return
            }
            let recipe = MealieRecipeMapping.recipe(from: detail, rating: ratings[remote.id], existing: existing?.recipe, id: id)
            let data = try RecipeCoding.makeEncoder().encode(recipe)
            try FileIO.write(data, to: library.recipes.fileURL(for: id))
            let old = state.recipes[id.uuidString]
            state.recipes[id.uuidString] = RecipeLink(
                remoteID: remote.id, slug: detail.string("slug") ?? remote.slug, localHash: ServerSync.sha256(data), remoteStamp: recipe.updatedAt.timeIntervalSince1970,
                imageHash: old?.remoteID == remote.id ? old?.imageHash : nil, imageToken: old?.remoteID == remote.id ? old?.imageToken : nil,
                imageMtime: old?.imageMtime, imageSize: old?.imageSize
            )
            report.recipes.received += 1
        }
    }

    /// Another device can create the same recipe during this pass; Mealie then adds a number to the name of this one.
    private func recipeCreatedElsewhere(for recipe: Recipe, created: MealieObject, slug: String) async throws -> MealieObject? {
        guard created.string("name") != recipe.title, let suffix = slug.range(of: #"-\d+$"#, options: .regularExpression) else { return nil }
        let other: MealieObject
        do { other = try await api.recipe(slug: String(slug[..<suffix.lowerBound])) } catch MealieError.server(404, _) { return nil }
        guard other.string("id") != created.string("id") else { return nil }
        return MealieRecipeMapping.appID(in: other) == recipe.id ? other : nil
    }

    /// Mealie refuses a name another recipe has, so a recipe that shares one keeps the numbered name Mealie gave it.
    private func update(_ slug: String, with body: MealieObject, currentName: String?) async throws -> MealieObject {
        do {
            return try await api.updateRecipe(slug: slug, body)
        } catch MealieError.server(let status, let message) {
            guard let currentName, let title = body.string("name"), currentName != title,
                  RecipeDuplicates.baseTitle(currentName) == RecipeDuplicates.baseTitle(title) else { throw MealieError.server(status, message) }
            var renamed = body
            renamed["name"] = currentName
            return try await api.updateRecipe(slug: slug, renamed)
        }
    }

    private func push(
        _ mine: LocalRecipe, to detail: MealieObject, current: MealieRating?, user: MealieUser,
        labels: LabelCache, state: inout State, tokens: inout [String: String?]
    ) async throws {
        let names = MealieRecipeMapping.labels(for: mine.recipe, remote: detail)
        let tags = try await labels.tags(named: names.tags)
        let categories = try await labels.categories(named: names.categories)
        let body = MealieRecipeMapping.body(for: mine.recipe, patching: detail, tags: tags, categories: categories)
        let slug = detail.string("slug") ?? ""
        let updated = try await update(slug, with: body, currentName: detail.string("name"))
        let finalSlug = updated.string("slug") ?? slug

        let wanted = mine.recipe.rating.map(Double.init)
        let currentRating = current?.rating.flatMap { $0 > 0 ? $0 : nil }
        if wanted != currentRating || mine.recipe.isFavorite != (current?.isFavorite ?? false) {
            try await api.setRating(userID: user.id, slug: finalSlug, rating: wanted, isFavorite: mine.recipe.isFavorite)
        }

        let final = try await api.recipe(slug: finalSlug)
        guard let remoteID = final.string("id") else { throw MealieError.notMealie }
        let old = state.recipes[mine.recipe.id.uuidString]
        let keepsPhoto = old?.remoteID == remoteID
        state.recipes[mine.recipe.id.uuidString] = RecipeLink(
            remoteID: remoteID, slug: final.string("slug") ?? finalSlug, localHash: mine.hash,
            remoteStamp: Self.stamp(of: final),
            imageHash: keepsPhoto ? old?.imageHash : nil, imageToken: keepsPhoto ? old?.imageToken : nil,
            imageMtime: keepsPhoto ? old?.imageMtime : nil, imageSize: keepsPhoto ? old?.imageSize : nil
        )
        tokens[remoteID] = .some(final.string("image"))
    }

    // MARK: - Photos

    private func syncPhoto(id: UUID, link: RecipeLink, remoteToken: String?, state: inout State, report: inout Report) async throws {
        var link = link
        let url = library.images.fileURL(for: id)
        let local = localPhoto(at: url, link: link)
        let localChanged = local?.hash != link.imageHash
        let remoteChanged = remoteToken != link.imageToken
        guard localChanged || remoteChanged else { return }

        if let local, let remoteToken, let original = try await api.recipeImage(id: link.remoteID), RecipeImageProcessing.looksSame(local.data, original) {
            link.imageToken = remoteToken
            link.imageHash = local.hash
            link.imageMtime = local.mtime
            link.imageSize = local.data.count
        } else if localChanged, let local {
            let before = try await api.recipe(slug: link.slug)
            let unchanged = Self.stamp(of: before) == link.remoteStamp
            try await api.setRecipeImage(slug: link.slug, data: local.data)
            report.photos.sent += 1
            if remoteChanged { report.photos.conflicts += 1 }
            let after = try await api.recipe(slug: link.slug)
            link.imageToken = after.string("image")
            if unchanged { link.remoteStamp = Self.stamp(of: after) }
            link.imageHash = local.hash
            link.imageMtime = local.mtime
            link.imageSize = local.data.count
        } else if remoteChanged, let remoteToken {
            guard let original = try await api.recipeImage(id: link.remoteID), let jpeg = RecipeImageProcessing.jpegData(from: original) else { return }
            try library.images.save(jpeg, for: id)
            link.imageToken = remoteToken
            link.imageHash = ServerSync.sha256(jpeg)
            link.imageMtime = Self.mtime(of: url)
            link.imageSize = jpeg.count
            report.photos.received += 1
        } else {
            // Removed on one side: remember that, and leave the other side's photo alone.
            link.imageToken = remoteToken
            link.imageHash = local?.hash
            link.imageMtime = local?.mtime
            link.imageSize = local?.data.count
        }
        state.recipes[id.uuidString] = link
    }

    private struct LocalPhoto {
        var data: Data
        var hash: String
        var mtime: Double
    }

    private func localPhoto(at url: URL, link: RecipeLink) -> LocalPhoto? {
        guard FileManager.default.fileExists(atPath: url.path), let data = try? FileIO.read(url) else { return nil }
        let mtime = Self.mtime(of: url)
        if let hash = link.imageHash, link.imageMtime == mtime, link.imageSize == data.count { return LocalPhoto(data: data, hash: hash, mtime: mtime) }
        return LocalPhoto(data: data, hash: ServerSync.sha256(data), mtime: mtime)
    }

    // MARK: - Disk

    struct Scan {
        var recipes: [UUID: LocalRecipe] = [:]
        var placeholders: Set<UUID> = []
    }

    /// Files that can't be read, or that iCloud hasn't downloaded yet, are reported as placeholders, not as missing.
    func readLocalRecipes() throws -> Scan {
        let directory = library.recipes.directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var scan = Scan()
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            if FileIO.startDownloadIfPlaceholder(url, in: directory) {
                let name = url.lastPathComponent.dropFirst().dropLast(".icloud".count)
                if let id = UUID(uuidString: String(name.dropLast(".json".count))) { scan.placeholders.insert(id) }
                continue
            }
            guard url.pathExtension == "json" else { continue }
            if let mine = readRecipe(at: url) {
                scan.recipes[mine.recipe.id] = mine
            } else if let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) {
                scan.placeholders.insert(id)
            }
        }
        return scan
    }

    func readLocalRecipe(_ id: UUID) -> LocalRecipe? {
        readRecipe(at: library.recipes.fileURL(for: id))
    }

    private func readRecipe(at url: URL) -> LocalRecipe? {
        guard let data = try? FileIO.read(url), let recipe = try? RecipeCoding.makeDecoder().decode(Recipe.self, from: data) else { return nil }
        return LocalRecipe(recipe: recipe, hash: ServerSync.sha256(data))
    }

    static func stamp(of recipe: MealieObject) -> Double {
        (recipe.string("updatedAt").flatMap(MealieDate.parse) ?? .distantPast).timeIntervalSince1970
    }

    static func mtime(of url: URL) -> Double {
        ((try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()).timeIntervalSince1970
    }

    private func loadState() -> State {
        let fresh = State(server: server.absoluteString)
        guard let data = try? Data(contentsOf: stateURL), let state = try? JSONDecoder().decode(State.self, from: data), state.server == fresh.server else { return fresh }
        return state
    }

    private func saveState(_ state: State) {
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: stateURL, options: .atomic) }
    }
}

/// Mealie's tags and categories by name, created on first use.
final class LabelCache {
    private let api: any MealieAPI
    private var tagsByName: [String: MealieObject]?
    private var categoriesByName: [String: MealieObject]?

    init(api: any MealieAPI) {
        self.api = api
    }

    func tags(named names: [String]) async throws -> [MealieObject] {
        if tagsByName == nil { tagsByName = Self.index(try await api.tags()) }
        var result: [MealieObject] = []
        for name in names {
            if let existing = tagsByName?[name.lowercased()] {
                result.append(existing)
            } else {
                let created = try await api.createTag(name: name)
                tagsByName?[name.lowercased()] = created
                result.append(created)
            }
        }
        return result
    }

    func categories(named names: [String]) async throws -> [MealieObject] {
        if categoriesByName == nil { categoriesByName = Self.index(try await api.categories()) }
        return names.compactMap { categoriesByName?[$0.lowercased()] }
    }

    private static func index(_ objects: [MealieObject]) -> [String: MealieObject] {
        Dictionary(objects.compactMap { object in object.string("name").map { (CategoryTree.normalized($0).lowercased(), object) } }, uniquingKeysWith: { first, _ in first })
    }
}
