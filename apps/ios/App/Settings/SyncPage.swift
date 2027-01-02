import RecipeKit
import SwiftUI

/// Everywhere else recipes and groceries go, and everyone whose recipes come in.
struct SyncPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var mealie: MealieSyncController
    @EnvironmentObject private var discover: DiscoverController
    @State private var connecting = false
    @State private var sharing = false
    @State private var following = false

    private var followed: Int { library.feeds.count + discover.sources.count }

    private var reminders: String {
        switch library.remindersStatus {
        case .denied: "Recipes can't reach Reminders. Allow it in Settings → Privacy & Security → Reminders."
        case .failed(let message): "Reminders didn't sync: \(message)"
        default: "Your grocery list can also show in Apple's Reminders app."
        }
    }

    var body: some View {
        ThemedForm {
            Section {
                LabeledContent { Text(library.isICloud ? "On" : "This Device Only") } label: { Label("iCloud", systemImage: "icloud").labelStyle(.settings) }
                Toggle(isOn: Binding(
                    get: { library.remindersEnabled && library.remindersStatus.hasAccess },
                    set: { on in Task { await library.setRemindersEnabled(on) } }
                )) {
                    Label("Groceries in Reminders", systemImage: "checklist").labelStyle(.settings)
                }
            } footer: {
                Text((library.isICloud ? "Recipes sync with iCloud on their own." : "Turn on iCloud Drive for Recipes in your system settings to have them on your other devices.")
                     + " " + reminders)
            }
            Section {
                if mealie.isConnected {
                    NavigationLink { MealieServerPage() } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mealie.host).fontWeight(.semibold).lineLimit(2).truncationMode(.middle)
                                Text(mealie.status == .syncing ? "Syncing…" : mealie.syncSummary).appFont(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "server.rack")
                        }
                    }
                    if mealie.needsAttention, !mealie.isOffline { MealieSyncNotice() }
                } else {
                    Button { connecting = true } label: { Label("Connect to Mealie…", image: "MealieLogo").labelStyle(.settingsAction) }
                }
                if mealie.canShareAccess {
                    Button { sharing = true } label: { Label("Share Your Recipes…", systemImage: "square.and.arrow.up").labelStyle(.settingsAction) }
                }
            } header: {
                Text("Mealie")
            } footer: {
                if !mealie.isConnected {
                    Text("Mealie is a recipe server you run yourself. Connect yours to sync recipes, photos, planned meals and groceries.")
                } else if mealie.canShareAccess {
                    Text("To take back a link you shared, delete its key under API Tokens in Mealie.")
                }
            }
            Section {
                NavigationLink { FollowingPage() } label: {
                    LabeledContent { if followed > 0 { Text(followed.formatted()) } } label: { Label("Following", systemImage: "person.2").labelStyle(.settings) }
                }
                NavigationLink { FindSitesPage() } label: { Label("Find Sites", systemImage: "globe") }
                Button { following = true } label: { Label("Follow a Friend's Cookbook…", systemImage: "book").labelStyle(.settingsAction) }
            } header: {
                Text("Discover")
            } footer: {
                Text("The sites and cookbooks whose recipes show in Discover.")
            }
        }
        .settingsForm()
        .settingsPage("Sync & Sharing")
        .panel(isPresented: $connecting) { AddMealieServerSheet() }
        .panel(isPresented: $sharing) { ShareCookbookSheet() }
        .panel(isPresented: $following) { ConnectCookbookSheet() }
    }
}

extension RemindersStatus {
    /// The setting alone is on by default, before anyone has been asked.
    var hasAccess: Bool {
        switch self {
        case .syncing, .synced, .failed: true
        case .unavailable, .off, .needsAccess, .denied: false
        }
    }
}
