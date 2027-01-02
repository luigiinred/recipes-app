import RecipeKit
import SwiftUI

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
            .settingsForm()
            .settingsPage("Connect to Mealie")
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

/// The server you sync with: who you're signed in as, how the last sync went, what it syncs, and signing out.
struct MealieServerPage: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Key.mealieSyncPlan) private var syncPlan = true
    @AppStorage(AppSettings.Key.mealieSyncGroceries) private var syncGroceries = true
    @AppStorage(AppSettings.Key.mealieList) private var listName = "Recipes"
    @State private var isConfirmingSignOut = false

    private var isSyncing: Bool { mealie.status == .syncing }

    var body: some View {
        ThemedForm {
            identity
            Section {
                Button { Task { await mealie.syncNow() } } label: {
                    LabeledContent { Text(isSyncing ? "" : mealie.syncSummary) } label: {
                        Label { Text(isSyncing ? "Syncing…" : "Sync Now") } icon: { WorkingIcon(symbol: "arrow.triangle.2.circlepath", isWorking: isSyncing) }
                            .labelStyle(.settingsAction)
                    }
                }
                .disabled(isSyncing)
                if let address = mealie.address, let url = MealieClient.normalizedServer(address) {
                    Link(destination: url) { Label("Open Mealie", systemImage: "safari").labelStyle(.settingsAction) }
                }
                if mealie.needsAttention { MealieSyncNotice() }
            } footer: {
                if let changes = mealie.lastReport?.changes, !isSyncing, !mealie.needsAttention { Text(changes) }
            }
            Section {
                Toggle("Planned Meals", isOn: $syncPlan)
                Toggle("Groceries", isOn: $syncGroceries)
                if syncGroceries {
                    LabeledContent("Shopping List") {
                        TextField("Shopping List", text: $listName, prompt: Text("Recipes")).labelsHidden().multilineTextAlignment(.trailing)
                    }
                }
            } header: {
                Text("Also Sync")
            } footer: {
                Text("Recipes, photos and timelines always sync. Groceries go to one Mealie shopping list, made for you if it doesn't exist.")
            }
            Section {
                Button("Sign Out…") { isConfirmingSignOut = true }
            } footer: {
                Text("Stops syncing and forgets the token on all your devices. Your recipes stay here and in Mealie.")
            }
        }
        .settingsForm()
        .settingsPage(mealie.host)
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
                    Text(mealie.host).appFont(.title3, weight: .semibold).lineLimit(2).truncationMode(.middle)
                    if let username = mealie.username, !username.isEmpty {
                        Text("Signed in as \(username)").appFont(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }
}

/// Why the last sync stopped or what it couldn't do, with what to do about it.
struct MealieSyncNotice: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @State private var deleting: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .labelStyle(NoticeLabelStyle())
            Text(message).appFont(.subheadline).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }.fixedSize()
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(mealie.status == .syncing)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.well, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .listRowSeparator(.hidden)
        .confirmsMassDeletion($deleting)
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Try Again") { Task { await mealie.syncNow() } }
            .buttonStyle(.borderedProminent)
            .fontWeight(.semibold)
        if let count = mealie.refusedDeletions {
            Button("Sync Anyway…") { deleting = count }
                .buttonStyle(.borderless)
                .fontWeight(.semibold)
                .tint(.primary)
                .padding(.horizontal, 12)
        }
    }

    private var title: String {
        if mealie.refusedDeletions != nil { return "Sync is paused" }
        if case .synced = mealie.status { return "Some things didn't sync" }
        return "Mealie didn't sync"
    }

    private var message: String {
        if let count = mealie.refusedDeletions {
            return "It would delete \(count) \(count == 1 ? "item" : "items"), which looks like a mistake. None of them were deleted."
        }
        switch mealie.status {
        case .failed(let message, _): return message
        case .synced(_, let problems): return problems.prefix(3).joined(separator: "\n")
        default: return ""
        }
    }

    private struct NoticeLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 8) {
                configuration.icon.foregroundStyle(.orange)
                configuration.title.fontWeight(.semibold)
            }
        }
    }
}

extension MealieSyncController {
    /// True when the last sync left something for the person to do. A refusal stays up while a sync tries again.
    var needsAttention: Bool {
        if refusedDeletions != nil { return true }
        return switch status {
        case .failed: true
        case .synced(_, let problems): !problems.isEmpty
        default: false
        }
    }

    /// "Last synced 2 hours ago", with why not since if Mealie can't be reached.
    var syncSummary: String {
        let last = lastSynced.map { "Last synced \($0.formatted(.relative(presentation: .named)))" } ?? "Not synced yet"
        return isOffline ? "Offline. \(last)" : last
    }
}

extension View {
    /// Names how much a refused sync would delete, and deletes no more than that.
    func confirmsMassDeletion(_ count: Binding<Int?>) -> some View { modifier(MassDeletionConfirmation(count: count)) }
}

private struct MassDeletionConfirmation: ViewModifier {
    @EnvironmentObject private var mealie: MealieSyncController
    @Binding var count: Int?

    func body(content: Content) -> some View {
        content.alert(
            count.map { "Delete \($0) \($0 == 1 ? "Item" : "Items")?" } ?? "",
            isPresented: Binding(get: { count != nil }, set: { if !$0 { count = nil } }), presenting: count
        ) { count in
            Button("Delete and Sync", role: .destructive) { Task { await mealie.syncDeleting(count) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Planned meals or groceries that are missing on one side are deleted from the other. Your recipes stay.")
        }
    }
}

extension MealieSync.Report {
    /// "3 recipes received, 1 sent", or "Nothing to change".
    var changes: String {
        func line(_ counts: MealieSync.Counts, _ one: String, _ many: String) -> String? {
            let total = counts.deletedHere + counts.deletedInMealie
            let parts = [(counts.received, "received"), (counts.sent, "sent"), (total, "removed")].filter { $0.0 > 0 }
            guard let first = parts.first else { return nil }
            return (["\(first.0) \(first.0 == 1 ? one : many) \(first.1)"] + parts.dropFirst().map { "\($0.0) \($0.1)" }).joined(separator: ", ")
        }
        let lines = [line(recipes, "recipe", "recipes"), line(mealPlan, "planned meal", "planned meals"), line(groceries, "grocery item", "grocery items")].compactMap { $0 }
        return lines.isEmpty ? "Nothing to change last time." : lines.joined(separator: ". ") + "."
    }
}
