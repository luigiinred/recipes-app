import SwiftUI

/// Kind words, problems, and where the app comes from.
struct AboutPage: View {
    var listing = AppStoreLink.listing
    var version = AboutPage.currentVersion
    /// Nil looks at the build: debug and TestFlight builds have them.
    var showsDeveloperTools: Bool?
    @State private var isTestFlight = false
    @State private var showsTour = false

    private static var currentVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }

    private var isTestBuild: Bool {
        #if DEBUG
        true
        #else
        isTestFlight
        #endif
    }

    var body: some View {
        ThemedForm {
            if let listing {
                Section {
                    ShareLink(item: listing, message: Text("I keep all my recipes in Recipes. It's free, open source, and has no ads or account.")) {
                        Label("Tell a Friend Who Cooks", systemImage: "heart")
                    }
                } footer: {
                    Text("Word of mouth is our whole marketing budget.")
                }
            }
            Section {
                Link(destination: FeedbackLink.url(for: .bug)) { Label("Report a Bug", systemImage: "ladybug") }
                Link(destination: FeedbackLink.url(for: .feature)) { Label("Suggest a Change", systemImage: "lightbulb") }
            } header: {
                Text("Feedback")
            } footer: {
                Text("Opens a ready-to-fill GitHub issue with your app version and system already added. Nothing from your recipes is included. You'll need a free GitHub account to send it.")
            }
            Section {
                Button { showsTour = true } label: { Label("Show Welcome Tour", systemImage: "sparkles") }
                Link(destination: URL(string: "https://github.com/luigiinred/recipes-app")!) {
                    Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                if showsDeveloperTools ?? isTestBuild {
                    NavigationLink { DeveloperToolsView() } label: { Label("Developer Tools", systemImage: "wrench.and.screwdriver").labelStyle(.settings) }
                }
                LabeledContent("Version", value: version)
            } footer: {
                Text("Drinks come from TheCocktailDB.")
            }
        }
        .labelStyle(.settingsAction)
        .settingsForm()
        .settingsPage("About & Feedback")
        #if os(iOS)
        .fullScreenCover(isPresented: $showsTour) { OnboardingView { showsTour = false } }
        #else
        .sheet(isPresented: $showsTour) { OnboardingView { showsTour = false } }
        #endif
        .task { isTestFlight = await ReviewPrompt.isTestFlight }
    }
}
