import RecipeKit
import SwiftUI

/// What deleting everything takes with it, a way to keep a copy, and a word to type before the button works.
struct DeleteAllPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var mealie: MealieSyncController
    @Environment(\.dismiss) private var dismiss
    @State private var eraser: LibraryEraser
    @State private var isErasing = false
    @FocusState private var isTyping: Bool

    private static let button = "delete"

    init(typed: String = "") { _eraser = State(initialValue: LibraryEraser(typed: typed)) }

    private var consequences: String {
        var lines = ["You can't undo this."]
        if library.isICloud { lines.append("They're also deleted from your other devices that use iCloud.") }
        if mealie.isConnected { lines.append("Mealie is disconnected first, so your recipes stay on the server.") }
        lines.append("Your settings and the sites you follow stay.")
        return lines.joined(separator: " ")
    }

    var body: some View {
        let counts = LibraryCounts(library)
        ScrollViewReader { page in
            ThemedForm {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Delete all your recipes?").appFont(.title2, weight: .heavy).accessibilityAddTraits(.isHeader)
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 10) {
                            ForEach(counts.rows, id: \.name) { row in
                                GridRow {
                                    Text(row.number.formatted()).fontWeight(.bold).monospacedDigit().gridColumnAlignment(.trailing)
                                    Text(row.name)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        Text(consequences).appFont(.subheadline).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 16, trailing: 16))
                    .listRowBackground(Color.clear)
                }
                Section { ExportButton { Text("Export Everything First") } }
                Section("Type \(LibraryEraser.word) to Confirm") {
                    TextField(LibraryEraser.word, text: $eraser.typed, prompt: Text(LibraryEraser.word))
                        .labelsHidden()
                        .autocorrectionDisabled()
                        .focused($isTyping)
                        .submitLabel(.done)
                        #if os(iOS)
                        .textInputAutocapitalization(.characters)
                        #endif
                }
                Section {
                    Button(role: .destructive) { Task { await erase() } } label: {
                        Text(isErasing ? "Deleting…" : "Delete \(LibraryCounts.count(counts.recipes, "Recipe"))")
                            .appFont(.headline)
                            .foregroundStyle(eraser.isConfirmed ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(eraser.isConfirmed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.well), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!eraser.isConfirmed || isErasing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .id(Self.button)
                }
            }
            .settingsForm()
            .settingsPage("Delete All Recipes")
            // The list doesn't make way for the keyboard by itself, which would cover the word and the button it turns on.
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: { _, _ in showButton(page) }
            .onChange(of: eraser.typed) { showButton(page) }
        }
        .interactiveDismissDisabled(isErasing)
    }

    private func showButton(_ page: ScrollViewProxy) {
        guard isTyping else { return }
        Task { withAnimation(Motion.turn) { page.scrollTo(Self.button, anchor: .center) } }
    }

    private func erase() async {
        isErasing = true
        defer { isErasing = false }
        if await eraser.erase(library, disconnecting: mealie) { dismiss() }
    }
}

/// Empties the library, and refuses until the word has been typed.
struct LibraryEraser {
    static let word = "DELETE"
    var typed = ""

    var isConfirmed: Bool { typed.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(Self.word) == .orderedSame }

    @MainActor
    func erase(_ library: RecipeLibrary, disconnecting mealie: MealieSyncController) async -> Bool {
        guard isConfirmed else { return false }
        // Mealie first: an emptied library would otherwise look like deletions to send to the server.
        await mealie.detach()
        await library.eraseAll()
        return true
    }
}
