import Foundation
import RecipeKit

/// Runs the Mealie sync for the app: connects with an address and token, then syncs on a timer and soon after anything changes.
@MainActor
final class MealieSyncController: ObservableObject {
    enum Status: Equatable {
        case disconnected
        case idle
        case syncing
        case synced(Date, problems: [String])
        case failed(String, canForce: Bool)
    }

    @Published private(set) var status: Status
    @Published private(set) var connection: MealieCredentials.Connection?
    @Published private(set) var lastReport: MealieSync.Report?
    /// How many deletions the last sync refused to make without being asked. Stays through the retries until a sync succeeds.
    @Published private(set) var refusedDeletions: Int?
    /// When a sync last finished, kept through failures and restarts.
    @Published private(set) var lastSynced: Date?
    @Published private(set) var isOffline = false

    private let defaults: UserDefaults
    private var pokeRequested = false
    private var isRunning = false
    private var isPassRunning = false
    private static let interval = 120
    private static let settleSeconds = 5
    private static let launchDelay = 4

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        previewAddress = nil
        previewUsername = nil
        status = .disconnected
        connection = MealieCredentials.load()
            ?? MealieCredentials.migrateLegacy(
                server: defaults.string(forKey: AppSettings.Key.mealieServer),
                username: defaults.string(forKey: AppSettings.Key.mealieUser)
            )
        lastSynced = connection == nil ? nil : defaults.object(forKey: AppSettings.Key.mealieLastSynced) as? Date
        defaults.removeObject(forKey: AppSettings.Key.mealieServer)
        defaults.removeObject(forKey: AppSettings.Key.mealieUser)
        if connection != nil { status = .idle }
    }

    /// For previews and snapshots, which show a fixed state without touching the network or Keychain.
    init(previewing status: Status, address: String? = nil, username: String? = nil, report: MealieSync.Report? = nil,
         refusedDeletions: Int? = nil, lastSynced: Date? = nil, isOffline: Bool = false) {
        defaults = .standard
        self.lastSynced = lastSynced
        self.isOffline = isOffline
        self.refusedDeletions = refusedDeletions
        lastReport = report
        previewAddress = address
        previewUsername = username
        self.status = status
    }

    private let previewAddress: String?
    private let previewUsername: String?

    var address: String? { previewAddress ?? connection?.server }
    var username: String? { previewUsername ?? connection?.username }
    var host: String {
        guard let address else { return "Mealie" }
        return URL(string: address)?.host() ?? address
    }
    var canShareAccess: Bool { isConnected }

    var isConnected: Bool { previewAddress != nil || connection != nil }

    // MARK: - Connecting

    /// Checks the address and token against the server, then keeps them in the iCloud Keychain and starts syncing.
    func connect(address: String, token: String) async throws {
        guard let url = MealieClient.normalizedServer(address) else { throw MealieError.notMealie }
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = try await MealieClient(server: url, token: token).currentUser()
        let paired = MealieCredentials.Connection(server: url.absoluteString, username: user.username, token: token)
        guard MealieCredentials.save(paired) else { throw MealieCredentials.NotSaved() }
        connection = paired
        forgetLastSync()
        status = .idle
        request()
    }

    /// Makes a token just for this share, so access can be revoked without disconnecting any of your own devices.
    /// An invite link carries a one-use invitation instead, which signs up a new user of their own.
    func makeShareLink(kind: MealieLink.Kind = .sync) async throws -> MealieLink {
        guard let connection, let server = MealieClient.normalizedServer(connection.server) else { throw MealieError.notMealie }
        let client = MealieClient(server: server, token: connection.token)
        if kind == .invite { return MealieLink(server: server, token: try await client.createInvitation(), kind: .invite) }
        let purpose = kind == .discover ? "Recipes Discover" : "Recipes"
        let name = "\(purpose) shared \(Date().formatted(date: .abbreviated, time: .shortened))"
        return MealieLink(server: server, token: try await client.createAPIToken(name: name), kind: kind)
    }

    /// Signs up with an invitation, then connects this device as the new user.
    func join(_ link: MealieLink, as registration: MealieClient.Registration) async throws {
        let name = "Recipes \(Date().formatted(date: .abbreviated, time: .shortened))"
        let token = try await MealieClient.join(server: link.server, invitation: link.token, as: registration, tokenName: name)
        try await connect(address: link.server.absoluteString, token: token)
    }

    /// Stops syncing and forgets the token on every device. Recipes already copied either way stay where they are.
    func disconnect() {
        MealieCredentials.clear()
        connection = nil
        forgetLastSync()
        status = .disconnected
    }

    /// What one server refused must never be agreed to on another.
    private func forgetLastSync() {
        lastReport = nil
        refusedDeletions = nil
        lastSynced = nil
        isOffline = false
        defaults.removeObject(forKey: AppSettings.Key.mealieLastSynced)
    }

    /// Disconnects and waits out any pass under way, so erasing the library can't be taken for deletions to send to Mealie.
    func detach() async {
        if connection != nil { disconnect() }
        while isPassRunning { try? await Task.sleep(for: .milliseconds(100)) }
        MealieSync.forgetHistory()
    }

    struct ServerDuplicates {
        fileprivate let plan: MealieCleanup.Plan
        fileprivate let backup: [Data]
        var count: Int { plan.duplicates.count }
    }

    private var cleanup: MealieCleanup? {
        guard let connection, let url = MealieClient.normalizedServer(connection.server) else { return nil }
        return MealieCleanup(api: MealieClient(server: url, token: connection.token))
    }

    /// The empty numbered recipes earlier syncs left in Mealie, or nil without a server.
    func serverDuplicates() async throws -> ServerDuplicates? {
        guard let cleanup else { return nil }
        let (plan, backup) = try await cleanup.plan()
        return ServerDuplicates(plan: plan, backup: backup)
    }

    /// Saves every Mealie recipe to a file on this device first.
    func remove(_ duplicates: ServerDuplicates) async throws -> Int {
        guard let cleanup, duplicates.count > 0 else { return 0 }
        let stamp = Date().formatted(.iso8601.timeSeparator(.omitted))
        let file = URL.applicationSupportDirectory.appending(path: "MealieBackups/\(stamp).json")
        return try await cleanup.apply(duplicates.plan, backup: duplicates.backup, to: file)
    }

    /// Picks up a pairing made or removed on another device.
    func refresh() {
        guard previewAddress == nil else { return }
        let stored = MealieCredentials.load()
        guard stored != connection else { return }
        connection = stored
        forgetLastSync()
        if stored == nil {
            status = .disconnected
            MealieSync.forgetHistory()
        } else {
            if status == .disconnected { status = .idle }
            request()
        }
    }

    // MARK: - Syncing

    /// Asks for a pass soon; the loop folds several requests into one.
    func request() {
        guard isConnected else { return }
        pokeRequested = true
    }

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        // The first screen gets the processor to itself before the first pass reads the whole library.
        try? await Task.sleep(for: .seconds(Self.launchDelay))
        var waited = Self.interval
        while !Task.isCancelled {
            if !isConnected || waited >= Self.interval { refresh() }
            if isConnected, pokeRequested || waited >= Self.interval {
                pokeRequested = false
                await syncNow()
                try? await Task.sleep(for: .seconds(Self.settleSeconds))
                waited = Self.settleSeconds
            }
            let step = isConnected ? 1 : 5
            try? await Task.sleep(for: .seconds(step))
            waited += step
        }
    }

    func options(agreedDeletions: Int = 0) -> MealieSync.Options {
        MealieSync.Options(
            shoppingListName: defaults.string(forKey: AppSettings.Key.mealieList)?.nonEmpty ?? "Recipes",
            syncMealPlan: defaults.object(forKey: AppSettings.Key.mealieSyncPlan) as? Bool ?? true,
            syncGroceries: defaults.object(forKey: AppSettings.Key.mealieSyncGroceries) as? Bool ?? true,
            agreedDeletions: agreedDeletions
        )
    }

    /// Only for a confirmation that named the number: a sync that finds more to delete by then is refused again.
    func syncDeleting(_ agreed: Int) async {
        guard refusedDeletions != nil else { return }
        await syncNow(agreedDeletions: agreed)
    }

    func syncNow() async { await syncNow(agreedDeletions: 0) }

    private func syncNow(agreedDeletions: Int) async {
        guard let connection, let url = MealieClient.normalizedServer(connection.server) else {
            status = .disconnected
            return
        }
        let token = connection.token
        if isPassRunning { return }
        isPassRunning = true
        defer { isPassRunning = false }
        status = .syncing
        let resolved = await Task.detached { RecipeLocation.resolveForApp() }.value
        let options = options(agreedDeletions: agreedDeletions)
        let sync = MealieSync(
            library: Library(root: resolved.root), server: url, api: MealieClient(server: url, token: token),
            stateURL: MealieSync.defaultStateURL(library: resolved.root, server: url), options: options
        )
        do {
            let report = try await sync.sync()
            guard isConnected else { return }
            lastReport = report
            refusedDeletions = nil
            let now = Date()
            lastSynced = now
            isOffline = false
            defaults.set(now, forKey: AppSettings.Key.mealieLastSynced)
            status = .synced(now, problems: report.problems)
        } catch where !isConnected {
            return
        } catch let error as MealieError {
            var refused: Int?
            if case .tooManyDeletions(let count) = error { refused = count; refusedDeletions = count }
            if case .unreachable = error { isOffline = true } else { isOffline = false }
            status = .failed(error.localizedDescription, canForce: refused != nil)
        } catch {
            isOffline = false
            status = .failed(error.localizedDescription, canForce: false)
        }
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
