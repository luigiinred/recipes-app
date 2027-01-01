import RecipeKit
import SwiftUI

/// Every Mealie server: the one you sync with and the ones you browse in Discover.
struct MealieSettingsPage: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @EnvironmentObject private var discover: DiscoverController
    @State private var addingSync = false
    @State private var addingShared = false

    var body: some View {
        ThemedForm {
            Section {
                if mealie.isConnected {
                    NavigationLink { MealieServerPage() } label: {
                        MealieServerRow(name: mealie.host, detail: syncDetail, isSyncServer: true)
                    }
                }
                ForEach(discover.sources) { source in
                    NavigationLink { MealieSharingPage() } label: {
                        MealieServerRow(name: source.name, detail: "Browse in Discover · \(source.host)", isSyncServer: false)
                    }
                }
                Button {
                    if mealie.isConnected { addingShared = true } else { addingSync = true }
                } label: {
                    Label("Add Server", systemImage: "plus.circle")
                }
            } header: {
                Text("Servers")
            } footer: {
                if !mealie.isConnected {
                    Text("Add your own Mealie server to sync recipes, photos, timelines, planned meals and groceries.")
                }
            }
            Section {
                NavigationLink { MealieSharingPage() } label: { Label("Sharing", systemImage: "person.2") }
            } footer: {
                Text("Invite someone, share this account or a read-only link, and choose the servers you browse in Discover.")
            }
        }
        .formStyle(.grouped)
        .settingsSpacing()
        .themedCanvas()
        .navigationTitle("Mealie")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .panel(isPresented: $addingSync) { AddMealieServerSheet() }
        .panel(isPresented: $addingShared) { AddDiscoverSheet() }
    }

    private var syncDetail: String {
        let who = mealie.username.map { " · \($0)" } ?? ""
        return "Syncing\(who)"
    }
}

/// A server's first letter in a circle: filled with the accent for the server you sync with.
struct MealieServerAvatar: View {
    @Environment(\.appAccent) private var accent
    let name: String
    var isSyncServer = true
    var size: CGFloat = 40

    var body: some View {
        Text(String(name.first(where: \.isLetter) ?? name.first ?? "M").uppercased())
            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
            .foregroundStyle(isSyncServer ? Color.white : accent)
            .frame(width: size, height: size)
            .background(isSyncServer ? AnyShapeStyle(accent) : AnyShapeStyle(accent.opacity(0.15)), in: Circle())
            .accessibilityHidden(true)
    }
}

struct MealieServerRow: View {
    @Environment(\.appAccent) private var accent
    let name: String
    let detail: String
    let isSyncServer: Bool

    var body: some View {
        HStack(spacing: 12) {
            MealieServerAvatar(name: name, isSyncServer: isSyncServer)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).lineLimit(1)
                Text(detail).appFont(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if isSyncServer {
                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(accent)
                    .accessibilityLabel("Syncing")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Pairs this device with your own Mealie server, with Continue pinned under the form.
struct AddMealieServerSheet: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @SheetDismiss private var dismiss
    @State private var address = ""
    @State private var token = ""
    @State private var isConnecting = false
    @State private var failure: String?
    @FocusState private var focused: Field?

    private enum Field { case address, token }

    private var canContinue: Bool {
        !isConnecting && MealieClient.normalizedServer(address) != nil && !token.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    field("URL") {
                        TextField("URL", text: $address, prompt: Text(verbatim: "https://mealie.example.com"))
                            .focused($focused, equals: .address)
                            .submitLabel(.next)
                            .onSubmit { focused = .token }
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            #endif
                    }
                } header: {
                    Text("Server")
                } footer: {
                    Text("Use https:// unless the server is on your home network.")
                }
                Section {
                    field("API Token") {
                        SecureField("API Token", text: $token, prompt: Text("Paste from Mealie"))
                            .focused($focused, equals: .token)
                            .submitLabel(.go)
                            .onSubmit { if canContinue { Task { await connect() } } }
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                    }
                } footer: {
                    if let failure {
                        WarningLabel(message: failure)
                    } else {
                        Text("In Mealie, open your profile, choose API Tokens, and create one. Everything copies both ways. Recipes are never deleted by syncing: one you remove here stays in Mealie, and one removed in Mealie stays here.")
                    }
                }
            }
            .formStyle(.grouped)
            .settingsSpacing()
            .themedCanvas()
            .navigationTitle("Add Server")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
            }
            .safeAreaInset(edge: .bottom) { continueButton }
            .onAppear { focused = .address }
        }
    }

    private func field(_ title: String, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).appFont(.subheadline, weight: .semibold)
            input().autocorrectionDisabled()
        }
        .padding(.vertical, 4)
    }

    private var continueButton: some View {
        Button {
            Task { await connect() }
        } label: {
            Text(isConnecting ? "Connecting…" : "Continue")
                .appFont(.headline)
            .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(!canContinue)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func connect() async {
        isConnecting = true
        failure = nil
        defer { isConnecting = false }
        do {
            try await mealie.connect(address: address, token: token)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// The server you sync with: who you're signed in as, how syncing is going, what it syncs, and signing out.
struct MealieServerPage: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Key.mealieSyncPlan) private var syncPlan = true
    @AppStorage(AppSettings.Key.mealieSyncGroceries) private var syncGroceries = true
    @AppStorage(AppSettings.Key.mealieList) private var listName = "Recipes"
    @State private var isConfirmingSignOut = false

    var body: some View {
        ThemedForm {
            identity
            server
            statsSection
            Section {
                Toggle("Planned Meals", isOn: $syncPlan)
                Toggle("Groceries", isOn: $syncGroceries)
                if syncGroceries {
                    TextField("Shopping list", text: $listName, prompt: Text("Recipes"))
                }
            } header: {
                Text("Also Sync")
            } footer: {
                Text("Recipes, photos and timelines always sync. Groceries go to one Mealie shopping list, made for you if it doesn't exist.")
            }
            Section {
                Button("Sign Out of This Server", role: .destructive) { isConfirmingSignOut = true }
            } footer: {
                Text("Stops syncing and forgets the token. Your recipes stay here and in Mealie.")
            }
        }
        .formStyle(.grouped)
        .settingsSpacing()
        .themedCanvas()
        .navigationTitle(mealie.host)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .confirmationDialog("Sign out of \(mealie.host)?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                mealie.disconnect()
                dismiss()
            }
        }
    }

    private var identity: some View {
        Section {
            HStack(spacing: 16) {
                MealieServerAvatar(name: mealie.host, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(mealie.host).appFont(.title3, weight: .semibold).lineLimit(1)
                    if let username = mealie.username, !username.isEmpty {
                        Text("Signed in as \(username)").appFont(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var server: some View {
        Section {
            LabeledContent("URL", value: mealie.address ?? "")
            if let address = mealie.address, let url = MealieClient.normalizedServer(address) {
                Link(destination: url) { Label("Open Mealie", systemImage: "safari") }
            }
            syncRow
            if case .failed(_, let canForce) = mealie.status, canForce {
                Button("Sync Anyway") { Task { await mealie.syncNow(allowMassDeletion: true) } }
            }
        } header: {
            Text("Server")
        } footer: {
            if case .failed(let message, _) = mealie.status {
                WarningLabel(message: message)
            } else if case .synced(_, let problems) = mealie.status, !problems.isEmpty {
                Text(problems.prefix(3).joined(separator: "\n"))
            } else {
                Text("Edits made in Mealie appear here within a couple of minutes.")
            }
        }
    }

    @ViewBuilder
    private var statsSection: some View {
        Section {
            LabeledContent("Recipes Here", value: library.recipes.count.formatted())
            if let report = mealie.lastReport {
                LabeledContent("Recipes on the Server", value: report.serverRecipes.formatted())
                LabeledContent("Recipes Last Sync", value: report.recipes.summary)
                LabeledContent("Photos Last Sync", value: report.photos.summary)
                if syncPlan { LabeledContent("Planned Meals Last Sync", value: report.mealPlan.summary) }
                if syncGroceries { LabeledContent("Groceries Last Sync", value: report.groceries.summary) }
            }
        } header: {
            Text("Library")
        } footer: {
            if mealie.lastReport == nil { Text("Server counts show after the first sync finishes.") }
        }
    }

    private var isSyncing: Bool { mealie.status == .syncing }

    /// One row starts a sync and shows how the last one went; its arrows turn while a sync runs.
    private var syncRow: some View {
        Button {
            guard !isSyncing else { return }
            Task { await mealie.syncNow() }
        } label: {
            LabeledContent {
                syncStatus
            } label: {
                Label {
                    Text(isSyncing ? "Syncing…" : "Sync Now")
                        .contentTransition(.numericText())
                } icon: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .symbolEffect(.rotate, options: .repeat(.continuous), isActive: isSyncing)
                }
            }
        }
        .animation(.snappy, value: isSyncing)
        .accessibilityHint(isSyncing ? "A sync is running." : "Syncs with Mealie now.")
    }

    @ViewBuilder
    private var syncStatus: some View {
        switch mealie.status {
        case .disconnected, .idle:
            Text("Not synced yet")
        case .syncing:
            EmptyView()
        case .synced(let date, let problems):
            if problems.isEmpty {
                Text("Synced \(date.formatted(.relative(presentation: .named)))")
            } else {
                Text("\(problems.count) \(problems.count == 1 ? "problem" : "problems")").foregroundStyle(.orange)
            }
        case .failed:
            Text("Didn't sync").foregroundStyle(.red)
        }
    }
}

struct AddDiscoverSheet: View {
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var mealie: MealieSyncController
    @SheetDismiss private var dismiss
    @State private var address = ""
    @State private var token = ""
    @State private var label = ""
    @State private var isAdding = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    TextField("Server address", text: $address, prompt: Text(verbatim: "https://mealie.example.com"))
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        #endif
                    TextField("Name (optional)", text: $label)
                } footer: {
                    if let failure {
                        WarningLabel(message: failure)
                    } else {
                        Text("No account needed: Recipes shows the server's public recipes. Paste a group's page (…/g/name) to browse that group. A name tells apart servers added more than once.")
                    }
                }
                Section {
                    SecureField("API token (optional)", text: $token)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                } header: {
                    Text("Private Recipes")
                } footer: {
                    Text("With a token, or a Share Read-Only link that fills it in, you see everything that user can see, not only public recipes.")
                }
                if let connection = mealie.connection {
                    Section {
                        Button {
                            address = connection.server
                            token = connection.token
                            if label.isEmpty { label = "My Mealie" }
                        } label: {
                            Label("Use the Server I Sync With", systemImage: "arrow.triangle.2.circlepath")
                        }
                    } footer: {
                        Text("Browses your own server read-only, the way someone you share it with would see it.")
                    }
                }
            }
            .formStyle(.grouped)
            .panelTitle("Add Discover Server")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
                ToolbarItem(placement: .confirmationAction) {
                    if isAdding {
                        ProgressView()
                    } else {
                        ConfirmButton(title: "Add", isDisabled: address.trimmingCharacters(in: .whitespaces).isEmpty) {
                            Task { await add() }
                        }
                    }
                }
            }
        }
        #if os(macOS)
        .sheetFrame(minWidth: 420, minHeight: 260)
        #endif
    }

    private func add() async {
        isAdding = true
        failure = nil
        defer { isAdding = false }
        do {
            try await discover.add(address: address, token: token, label: label)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}

extension MealieSync.Counts {
    /// "3 received, 1 sent", or "No changes".
    var summary: String {
        let parts = [
            received > 0 ? "\(received) received" : nil,
            sent > 0 ? "\(sent) sent" : nil,
            deletedHere + deletedInMealie > 0 ? "\(deletedHere + deletedInMealie) removed" : nil,
        ].compactMap { $0 }
        return parts.isEmpty ? "No changes" : parts.joined(separator: ", ")
    }
}
