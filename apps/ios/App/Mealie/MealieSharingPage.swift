import RecipeKit
import SwiftUI

/// Lets someone into your Mealie cookbook, and leads to the ones you follow.
struct MealieSharingPage: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @EnvironmentObject private var discover: DiscoverController
    @State private var sharing = false

    var body: some View {
        ThemedForm {
            Section {
                if mealie.canShareAccess {
                    Button { sharing = true } label: { Label("Share Your Recipes", systemImage: "square.and.arrow.up") }
                } else {
                    NavigationLink { MealieSettingsPage() } label: { Label("Connect to Mealie First", image: "MealieLogo") }
                }
            } footer: {
                Text("Send a friend a link to your recipes. To take it back, delete its key under API Tokens in Mealie.")
            }
            Section {
                NavigationLink { FollowingPage() } label: {
                    LabeledContent { Text(discover.sources.isEmpty ? "" : "\(discover.sources.count)") } label: { Label("Cookbooks You Follow", systemImage: "book") }
                }
            } footer: {
                Text("Their recipes show up in Discover.")
            }
        }
        .formStyle(.grouped)
        .settingsSpacing()
        .themedCanvas()
        .navigationTitle("Mealie Sharing")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .panel(isPresented: $sharing) { ShareCookbookSheet() }
    }
}

extension MealieLink.Kind {
    static let shareable: [Self] = [.discover, .invite, .sync]

    /// Finishes "They can".
    var ability: String {
        switch self {
        case .discover: "look and save copies"
        case .invite: "make their own account"
        case .sync: "use your account"
        }
    }

    var detail: String {
        switch self {
        case .discover: "Your recipes appear in their Discover."
        case .invite: "They sign up on your server, and its recipes sync with their app."
        case .sync: "Their app syncs your recipes, plan and groceries as you."
        }
    }

    var warning: String {
        switch self {
        case .discover: "Send it only to people you trust. Someone could take the key out of this link and change your recipes."
        case .invite: "It works once. They see and can change the same recipes as you."
        case .sync: "Send it only to people you trust. Anyone who opens it can read and change your recipes as you."
        }
    }

    var message: String {
        switch self {
        case .discover: "Open this on a phone with Recipes to look through my recipes."
        case .invite: "Open this on a phone with Recipes to make an account on my Mealie server."
        case .sync: "Open this on a phone with Recipes to sync with my Mealie server."
        }
    }
}

extension MealieLink: Identifiable {
    public var id: String { url.absoluteString }
}

/// What a friend may do, and one button that sends the link. Its key is made when the button is tapped.
struct ShareCookbookSheet: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @SheetDismiss private var dismiss
    @State private var kind: MealieLink.Kind
    @State private var isMaking = false
    @State private var link: MealieLink?
    @State private var failure: String?

    init(kind: MealieLink.Kind = .discover) { _kind = State(initialValue: kind) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) { sentence }
                        VStack(alignment: .leading, spacing: 4) { sentence }
                    }
                    .appFont(.title2, weight: .bold)
                    Text(kind.detail).contentTransition(.opacity)
                    Label { Text(kind.warning) } icon: { Image(systemName: "key") }
                        .appFont(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    if let failure { WarningLabel(message: failure) }
                    send
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .themedCanvas()
            .panelTitle("Share Your Recipes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.medium, .large])
            .sheet(item: $link) { link in
                ActivitySheet(link: link, finished: dismiss).presentationDetents([.medium, .large])
            }
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { CancelButton() } }
        }
        #if os(macOS)
        .sheetFrame(minWidth: 440, minHeight: 360)
        #endif
    }

    @ViewBuilder
    private var sentence: some View {
        Text("They can")
        Menu {
            Picker("They can", selection: $kind.animation(Motion.turn)) {
                ForEach(MealieLink.Kind.shareable, id: \.self) { Text($0.ability.capitalizedFirst).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(kind.ability).multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .foregroundStyle(.tint)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isMaking)
        .onChange(of: kind) { (link, failure) = (nil, nil) }
    }

    @ViewBuilder
    private var send: some View {
        #if os(macOS)
        if let link {
            ShareLink(item: link.url, message: Text(link.kind.message)) { Label("Send Link", systemImage: "square.and.arrow.up") }.controlSize(.large)
        } else {
            makeButton("Make Link")
        }
        #else
        makeButton("Send Link")
        #endif
    }

    private func makeButton(_ title: String) -> some View {
        Button { Task { await make() } } label: {
            Label(title, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 34)
        }
        .appFont(.headline)
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .disabled(isMaking)
        .accessibilityIdentifier("cookbook.send")
    }

    private func make() async {
        isMaking = true
        failure = nil
        defer { isMaking = false }
        do { link = try await mealie.makeShareLink(kind: kind) } catch { failure = error.localizedDescription }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

#if os(iOS)
private struct ActivitySheet: UIViewControllerRepresentable {
    let link: MealieLink
    let finished: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [link.kind.message, link.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, sent, _, _ in if sent { finished() } }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif

/// Opened from an invite link: makes a new user on the server, then syncs with it as them.
struct JoinMealieSheet: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @SheetDismiss private var dismiss
    let link: MealieLink
    @State private var fullName = ""
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var isJoining = false
    @State private var failure: String?

    private var host: String { link.server.host() ?? link.server.absoluteString }

    private var isComplete: Bool {
        [fullName, email, username].allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty } && password.count >= 8
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    TextField("Name", text: $fullName)
                        #if os(iOS)
                        .textContentType(.name)
                        #endif
                    TextField("Email", text: $email)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        #endif
                    TextField("Username", text: $username)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        #endif
                    SecureField("Password", text: $password)
                        #if os(iOS)
                        .textContentType(.newPassword)
                        #endif
                } header: {
                    Text("Your Account on \(host)")
                } footer: {
                    if let failure {
                        WarningLabel(message: failure)
                    } else {
                        Text(footer)
                    }
                }
            }
            .formStyle(.grouped)
            .panelTitle("Join Mealie")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
                ToolbarItem(placement: .confirmationAction) {
                    if isJoining {
                        ProgressView()
                    } else {
                        ConfirmButton(title: "Join", isDisabled: !isComplete) { Task { await join() } }
                    }
                }
            }
        }
        .interactiveDismissDisabled(isJoining)
        #if os(macOS)
        .sheetFrame(minWidth: 420, minHeight: 360)
        #endif
    }

    private var footer: String {
        let replaced = mealie.isConnected ? " This replaces your current Mealie connection on every device signed in to your iCloud account." : ""
        return "Someone invited you to their Mealie server. Recipes makes your account, then syncs your recipes with theirs. Passwords need at least 8 characters.\(replaced)"
    }

    private func join() async {
        isJoining = true
        failure = nil
        defer { isJoining = false }
        let registration = MealieClient.Registration(
            fullName: fullName.trimmingCharacters(in: .whitespaces), email: email.trimmingCharacters(in: .whitespaces),
            username: username.trimmingCharacters(in: .whitespaces), password: password
        )
        do {
            try await mealie.join(link, as: registration)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
