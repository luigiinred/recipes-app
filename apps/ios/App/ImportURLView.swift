import RecipeKit
import SwiftUI

/// Paste a link and watch its recipe fill in.
struct ImportURLView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @SheetDismiss private var dismiss
    /// A recipe that came out incomplete, to check in the editor.
    let onReview: (ImportResult) -> Void
    /// The recipe once it's yours, or one you already had.
    let onOpen: (Recipe) -> Void
    /// Read as soon as it opens.
    var link: URL?
    var importer: LinkReading.Importer?

    @State private var address = ""
    @State private var reading: LinkReading?
    @State private var errorMessage: String?
    @State private var offersAppleIntelligence = false
    @State private var isSaving = false
    @State private var isLeaving = false

    init(reading: LinkReading? = nil, link: URL? = nil, importer: LinkReading.Importer? = nil, onReview: @escaping (ImportResult) -> Void, onOpen: @escaping (Recipe) -> Void) {
        _reading = State(initialValue: reading)
        self.link = link
        self.importer = importer
        self.onReview = onReview
        self.onOpen = onOpen
    }

    var body: some View {
        NavigationStack {
            Group {
                if let reading {
                    let found = FoundRecipe(link: reading.url)
                    FoundRecipePage(found: found, reading: reading) { finished($0) }
                        .onChange(of: library.found.state(of: found)) { _, state in
                            isSaving = state == .saving
                            guard case .saved(let id) = state, let recipe = library.recipe(id: id) else { return }
                            guard !isLeaving else { return }
                            isLeaving = true
                            onOpen(recipe)
                            dismiss()
                        }
                        .transition(.opacity)
                } else {
                    form.transition(.opacity)
                }
            }
            .onAppear { if let link, reading == nil { address = link.absoluteString; start(address) } }
            .animation(Motion.turn, value: reading != nil)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
                if reading == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        ConfirmButton(title: "Read Recipe", isDisabled: RecipeAddress.pasted(typed) == nil) { start(address) }
                    }
                }
            }
        }
        .onDisappear { reading?.cancel() }
        #if os(macOS)
        .sheetFrame(minWidth: 480, minHeight: reading == nil ? 260 : 620)
        #endif
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    TextField("Recipe page, video or post", text: $address)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.go)
                        #endif
                        .autocorrectionDisabled()
                        .textFieldStyle(.plain)
                        .padding(.leading, 16)
                        .onSubmit { start(address) }
                        .accessibilityIdentifier("import.address")
                    PasteButton(payloadType: String.self) { texts in
                        guard let text = texts.first else { return }
                        address = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        start(address)
                    }
                    .buttonBorderShape(.capsule)
                    .labelStyle(.titleAndIcon)
                    .padding(6)
                }
                .frame(minHeight: 52)
                .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                if let errorMessage { WarningLabel(message: errorMessage) }
                if offersAppleIntelligence { appleIntelligence }
                Group {
                    Text("Works with recipe pages, YouTube, Pinterest, and public Instagram, TikTok and Facebook posts.")
                    Text("Faster next time: tap Share in Safari, then Recipes.")
                }
                .appFont(.subheadline)
                .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .themedCanvas()
        .panelTitle("Paste a Link")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .presentationDetents([.medium, .large])
        #endif
    }

    private var appleIntelligence: some View {
        let status = AppleIntelligence.status
        return VStack(alignment: .leading, spacing: 8) {
            Button("Try with Apple Intelligence", systemImage: "apple.intelligence") {
                start(address) { try await RecipeImporter.importResultWithAppleIntelligence(from: $0, progress: $1) }
            }
            .buttonStyle(.bordered)
            .disabled(!status.isAvailable)
            Text(status.isAvailable ? "Reads the page on this device and writes the recipe out for you to check." : status.explanation)
                .appFont(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var typed: String {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.contains("://") || text.isEmpty ? text : "https://" + text
    }

    private func start(_ text: String, with read: LinkReading.Importer? = nil) {
        guard reading == nil, !typed.isEmpty else { return }
        guard let url = RecipeAddress.pasted(typed) else {
            Haptic.problem.play()
            errorMessage = "That doesn't look like a web address."
            return
        }
        if let known = library.recipe(at: url) { return openKnown(known) }
        errorMessage = nil
        offersAppleIntelligence = false
        reading = if let read = read ?? importer { LinkReading(url, with: read) } else { LinkReading(url) }
    }

    private func openKnown(_ recipe: Recipe) {
        isLeaving = true
        ToastCenter.shared.show("Already in My Recipes")
        onOpen(recipe)
        dismiss()
    }

    private func finished(_ outcome: Result<ImportResult, Error>) {
        guard !isLeaving else { return }
        switch outcome {
        case .success(let result):
            if let known = library.recipe(at: result.recipe.sourceURL.flatMap(URL.init(string:))) { return openKnown(known) }
            guard !result.isComplete, !isSaving else { return }
            isLeaving = true
            dismiss()
            onReview(result)
        case .failure(let error):
            guard FoundRecipes.failure(error) != .cancelled else { return }
            Haptic.problem.play()
            RatingStore.shared.had(.failedImport)
            errorMessage = FoundRecipes.failure(error) == .offline ? "You're offline. Try again when you're back." : error.localizedDescription
            offersAppleIntelligence = (error as? RecipeError) == .invalid(RecipeImporter.noRecipeMessage)
            reading = nil
        }
    }
}
