import RecipeKit
import SwiftUI

/// A friend's link, asked about before anything is fetched from it.
struct FriendsLinkSheet: View {
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var router: AppRouter
    @SheetDismiss private var dismiss
    @Environment(\.verticalSizeClass) private var height
    let link: MealieLink
    @State private var isFollowing = false
    @State private var failure: String?

    private var host: String { link.server.host() ?? "" }

    var body: some View {
        NavigationStack {
            ScrollView {
                let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 28)) : AnyLayout(VStackLayout(spacing: 20))
                layout {
                    PaperPicture(food: .bowl)
                        .frame(width: 180, height: 132)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                    VStack(spacing: 16) {
                        Text("Follow this cookbook?").appFont(.title2, weight: .heavy).accessibilityAddTraits(.isHeader)
                        Text("It's on **\(host)**. Look through it in Discover and save what you like. Nothing of yours is shared.")
                            .foregroundStyle(.secondary)
                        if let failure { WarningLabel(message: failure) }
                        VStack(spacing: 4) {
                            Button { Task { await follow() } } label: { Text(isFollowing ? "Connecting" : "Follow").frame(maxWidth: .infinity, minHeight: 34) }
                                .buttonStyle(.borderedProminent)
                                .buttonBorderShape(.capsule)
                                .disabled(isFollowing)
                                .accessibilityIdentifier("cookbook.follow")
                            Button("Not Now") { dismiss() }.buttonStyle(.borderless).frame(minHeight: 44)
                        }
                        .appFont(.headline)
                    }
                    .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: height == .compact ? 620 : 460)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .themedCanvas()
            .panelTitle("Shared With You")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { CancelButton() } }
        }
        .interactiveDismissDisabled(isFollowing)
        #if os(macOS)
        .sheetFrame(minWidth: 420, minHeight: 440)
        #endif
    }

    private func follow() async {
        isFollowing = true
        failure = nil
        do {
            let source = try await discover.follow(link)
            router.open(cookbook: source.id)
            dismiss()
        } catch {
            failure = ConnectCookbookSheet.explain(error)
            isFollowing = false
        }
    }
}

/// Follows a Mealie cookbook by its address, or gives one you follow a new key.
struct ConnectCookbookSheet: View {
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var mealie: MealieSyncController
    @SheetDismiss private var dismiss
    private let replacing: DiscoverSource?
    private let asksAddress: Bool
    @State private var address: String
    @State private var name = ""
    @State private var key = ""
    @State private var isConnecting = false
    @State private var failure: String?

    init(address: String = "") {
        replacing = nil
        asksAddress = address.isEmpty
        _address = State(initialValue: address)
    }

    init(replacing source: DiscoverSource) {
        replacing = source
        asksAddress = false
        _address = State(initialValue: source.server)
    }

    static func explain(_ error: Error) -> String {
        switch error as? MealieError {
        case .unauthorized: "This key didn't work. Ask for a new one."
        case .notPublic: "This cookbook isn't public. Ask its owner for a link or a key."
        case .notMealie: "That doesn't look like a Mealie address."
        default: error.isOffline ? "You're offline. Try again when you're back." : "It didn't answer. Check the address, or try again later."
        }
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    if asksAddress {
                        TextField("Address", text: $address, prompt: Text(verbatim: "mealie.example.com"))
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            #endif
                    } else {
                        LabeledContent("Address", value: FoundCredit.host(of: MealieClient.normalizedServer(address)))
                    }
                    if replacing == nil { TextField("Name, such as Sam's Cookbook", text: $name) }
                } footer: {
                    if let failure { WarningLabel(message: failure) }
                }
                Section {
                    SecureField(replacing == nil ? "Key (optional)" : "New key", text: $key)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                } footer: {
                    Text(replacing == nil ? "Leave it empty for a public cookbook. Its owner can make a key under API Tokens in Mealie." : "Recipes you've saved from it stay as they are.")
                }
                if replacing == nil, asksAddress, let connection = mealie.connection {
                    Section {
                        Button("Use the Server I Sync With", systemImage: "arrow.triangle.2.circlepath") {
                            address = connection.server
                            key = connection.token
                            if name.isEmpty { name = "My Mealie" }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .panelTitle(replacing == nil ? "Follow a Cookbook" : "Replace Key")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmButton(title: replacing == nil ? "Follow" : "Save", isDisabled: isConnecting || address.trimmingCharacters(in: .whitespaces).isEmpty || (replacing != nil && key.isEmpty)) {
                        Task { await connect() }
                    }
                }
            }
        }
        #if os(macOS)
        .sheetFrame(minWidth: 420, minHeight: 260)
        #endif
    }

    private func connect() async {
        isConnecting = true
        failure = nil
        defer { isConnecting = false }
        do {
            if let replacing { try await discover.replaceKey(of: replacing, with: key) } else { try await discover.add(address: address, token: key, label: name) }
            dismiss()
        } catch {
            failure = Self.explain(error)
        }
    }
}
