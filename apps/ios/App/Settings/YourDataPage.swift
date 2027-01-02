import RecipeKit
import SwiftUI

/// Tidying up, saving a copy, and the space saved posts take. Deleting everything is a page of its own, set apart.
struct YourDataPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.suggestCleanups) private var suggestsCleanups = true
    /// Fixed Apple Intelligence state for previews and snapshots, so they don't depend on the machine.
    private let intelligence: AppleIntelligence.Status
    @State private var savedBytes: Int?
    @State private var confirmingClear = false

    init(intelligence: AppleIntelligence.Status = AppleIntelligence.status, savedBytes: Int? = nil) {
        self.intelligence = intelligence
        _savedBytes = State(initialValue: savedBytes)
    }

    var body: some View {
        ThemedForm {
            if !library.recipes.isEmpty { tidyUp }
            if !AIAction.offered.isEmpty { prompts }
            Section {
                ExportButton {
                    SettingsTitle("Export Everything", detail: LibraryCounts(library).exported)
                }
                .disabled(library.recipes.isEmpty)
            } header: {
                Text("Save a Copy")
            } footer: {
                Text("One file that's yours to keep. This app can't open it again yet, but a self-hosted Recipes server can.")
            }
            if savedBytes != 0 { storage }
            if !library.recipes.isEmpty {
                Section {
                    NavigationLink { DeleteAllPage() } label: { Label("Delete All Recipes", systemImage: "trash") }
                } header: {
                    Color.clear.frame(height: 28).accessibilityHidden(true)
                }
            }
        }
        .settingsForm()
        .settingsPage("Your Data")
        .task {
            guard savedBytes == nil else { return }
            savedBytes = await Task.detached { FeedCache.standard.byteCount }.value
        }
        .alert("Clear Saved Posts?", isPresented: $confirmingClear) {
            Button("Clear", role: .destructive) { clearPosts() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Posts from the sites you follow load again the next time you're online.")
        }
    }

    private var tidyUp: some View {
        Section {
            Toggle(isOn: $suggestsCleanups) { Label("Suggest Improvements", systemImage: "sparkles").labelStyle(.settings) }
            if suggestsCleanups {
                NavigationLink { RecipesToTidyView() } label: {
                    LabeledContent { TidyCount() } label: { Label("Recipes to Tidy", systemImage: "wand.and.stars").labelStyle(.settings) }
                }
            }
            RemoveDuplicatesButton()
        } header: {
            Text("Tidy Up")
        } footer: {
            Text("You see every change before it's made."
                 + (suggestsCleanups && !intelligence.isAvailable ? " Grouping ingredients and splitting long steps need Apple Intelligence. \(intelligence.explanation)" : ""))
        }
    }

    private var prompts: some View {
        Section("Prompts") {
            ForEach(AIAction.offered) { PromptLink(action: $0) }
        }
    }

    private var storage: some View {
        Section("Storage") {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Label("Saved Posts", systemImage: "arrow.down.circle")
                    Spacer(minLength: 0)
                    savedSize.fixedSize()
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 8) {
                    Label("Saved Posts", systemImage: "arrow.down.circle")
                    HStack(spacing: 16) { savedSize }
                }
            }
        }
    }

    @ViewBuilder
    private var savedSize: some View {
        if let savedBytes {
            Text(savedBytes.formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
        } else {
            Text("38 MB").loadingPlaceholder()
        }
        Button("Clear") { confirmingClear = true }.buttonStyle(.borderless).fontWeight(.semibold).tint(.primary)
    }

    private func clearPosts() {
        FeedCache.standard.clear()
        withAnimation(Motion.turn) { savedBytes = 0 }
    }
}

/// How many recipes have a cleanup waiting, or a shimmer where the number will be while the first ones are checked.
private struct TidyCount: View {
    @EnvironmentObject private var library: RecipeLibrary
    private let advisor = CleanupAdvisor.shared

    var body: some View {
        let count = advisor.recipesToTidy(in: library.recipes).count
        if count > 0 {
            Text(count.formatted()).monospacedDigit()
        } else if advisor.scanProgress != nil {
            Text("12").loadingPlaceholder()
        }
    }
}

/// Counts the copies in the library and the empty ones in Mealie, and removes them only after saying how many there are.
private struct RemoveDuplicatesButton: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var mealie: MealieSyncController
    @State private var isWorking = false
    @State private var found: Found?
    @State private var message: String?

    private struct Found {
        var here: Int
        var server: MealieSyncController.ServerDuplicates?

        var message: String {
            let onServer = server?.count ?? 0
            var lines: [String] = []
            if here > 0 { lines.append("\(here) extra \(here == 1 ? "copy" : "copies") in your library. The copy that stays gets their photo, tags, notes, and planned meals.") }
            if onServer > 0 { lines.append("\(onServer) empty \(onServer == 1 ? "copy" : "copies") in Mealie. All of its recipes are backed up on this device first.") }
            return lines.joined(separator: "\n\n")
        }
    }

    var body: some View {
        Button { Task { await find() } } label: {
            Label { Text(isWorking ? "Looking for Duplicates…" : "Remove Duplicate Recipes…") } icon: { WorkingIcon(symbol: "square.on.square", isWorking: isWorking) }
                .labelStyle(.settingsAction)
        }
        .disabled(isWorking)
        .alert("Remove Duplicates?", isPresented: Binding(get: { found != nil }, set: { if !$0 { found = nil } }), presenting: found) { found in
            Button("Remove", role: .destructive) { Task { await remove(found) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text($0.message) }
        .alert("Duplicates", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func find() async {
        isWorking = true
        defer { isWorking = false }
        let here = await library.duplicateCount()
        do {
            let server = try await mealie.serverDuplicates()
            if here + (server?.count ?? 0) > 0 { found = Found(here: here, server: server) } else { message = "You have no duplicate recipes." }
        } catch {
            if here > 0 { found = Found(here: here) } else { message = "None in your library. Couldn't check Mealie: \(error.localizedDescription)" }
        }
    }

    private func remove(_ found: Found) async {
        isWorking = true
        defer { isWorking = false }
        if found.here > 0 { await library.removeDuplicates() }
        do {
            if let server = found.server { _ = try await mealie.remove(server) }
            message = "Duplicates removed."
        } catch {
            message = "Some empty copies are still in Mealie: \(error.localizedDescription)"
        }
        mealie.request()
    }
}
