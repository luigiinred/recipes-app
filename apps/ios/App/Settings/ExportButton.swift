import RecipeKit
import SwiftUI

/// How much the library holds.
struct LibraryCounts: Equatable {
    var recipes: Int
    var photos: Int
    var meals: Int
    var groceries: Int

    @MainActor init(_ library: RecipeLibrary) {
        recipes = library.recipes.count
        photos = library.imageStamps.count + library.stepImageStamps.count
        meals = library.mealPlan.count
        groceries = library.groceries.count
    }

    var exported: String {
        recipes == 0 ? "Nothing to export yet" : "\(Self.count(recipes, "recipe")), \(Self.count(photos, "photo")), your plan and groceries"
    }

    var rows: [(number: Int, name: String)] {
        [(recipes, Self.name(recipes, "recipe")), (photos, Self.name(photos, "photo")), (meals, Self.name(meals, "planned meal")), (groceries, Self.name(groceries, "grocery item"))]
    }

    static func count(_ number: Int, _ name: String) -> String { "\(number.formatted()) \(Self.name(number, name))" }

    private static func name(_ number: Int, _ name: String) -> String { number == 1 ? name : name + "s" }
}

/// Writes the whole library to a file, wherever it's offered.
struct ExportButton<Title: View>: View {
    @EnvironmentObject private var library: RecipeLibrary
    @ViewBuilder let title: Title
    @State private var document: LibraryExportDocument?
    @State private var isPresented = false
    @State private var isPreparing = false
    @State private var gathered: LoadProgress?
    @State private var failure: String?

    var body: some View {
        Button { Task { await prepare() } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Label { if isPreparing { Text("Getting It Ready…") } else { title } } icon: { Image(systemName: "square.and.arrow.up") }
                    .labelStyle(.settingsAction)
                Waiting(isWorking: isPreparing, ending: 0.6) { _, _ in ExportWaiting(progress: gathered).frame(maxWidth: .infinity) }
            }
        }
        .disabled(isPreparing)
        .fileExporter(isPresented: $isPresented, document: document, contentType: .json, defaultFilename: LibraryExportDocument.defaultFilename()) { result in
            if case .failure(let error) = result { failure = error.localizedDescription }
        }
        .alert("Couldn't Export", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func prepare() async {
        (isPreparing, gathered) = (true, nil)
        defer { isPreparing = false }
        do {
            document = LibraryExportDocument(data: try await library.exportJSON { now in Task { @MainActor in gathered = now } })
            isPresented = true
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// Recipes being gathered into one file, a slice for each twelfth of them.
private struct ExportWaiting: View {
    let progress: LoadProgress?

    var body: some View {
        VStack(spacing: 12) {
            CarrotCount(done: progress?.done ?? 0, total: progress?.total ?? 0)
            Text(progress.map { "\($0.done) of \($0.total) recipes" } ?? "Gathering your recipes")
                .appFont(.subheadline).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, 12)
    }
}
