import PhotosUI
import RecipeKit
import SwiftUI

struct StepPhotoRequest: Equatable {
    enum Source { case camera, library, file }
    let step: StepTarget
    let source: Source
}

/// What can be done with one step's photo, for any menu.
struct StepPhotoChoices: View {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe
    let step: Int
    @Binding var request: StepPhotoRequest?

    var body: some View {
        if let target = StepTarget(recipe, index: step) {
            let hasPhoto = recipe.stepImage(forStep: step) != nil
            #if os(iOS)
            if MealCamera.isAvailable {
                Button(hasPhoto ? "Take New Photo" : "Take Photo", systemImage: "camera") { request = StepPhotoRequest(step: target, source: .camera) }
            }
            #endif
            Button(hasPhoto ? "Choose New Photo" : "Choose Photo", systemImage: "photo.on.rectangle") { request = StepPhotoRequest(step: target, source: .library) }
            #if os(macOS)
            Button("Choose File…", systemImage: "folder") { request = StepPhotoRequest(step: target, source: .file) }
            #endif
            if hasPhoto {
                Button("Remove Photo", systemImage: "trash", role: .destructive) { Task { await library.changeStepPhoto(nil, for: target) } }
            }
        }
    }
}

/// Beside the Steps heading: pick a step, then where its photo comes from.
struct StepPhotosButton: View {
    @Environment(\.accentInk) private var ink
    let recipe: Recipe
    @Binding var request: StepPhotoRequest?

    var body: some View {
        Menu {
            ForEach(recipe.steps.indices, id: \.self) { step in
                Menu {
                    StepPhotoChoices(recipe: recipe, step: step, request: $request)
                } label: {
                    if recipe.stepImage(forStep: step) != nil {
                        Label(title(of: step), systemImage: "photo")
                    } else {
                        Text(title(of: step))
                    }
                }
            }
        } label: {
            Label("Add Photo", systemImage: "camera")
                .appFont(.subheadline, weight: .semibold)
                .foregroundStyle(ink)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .padding(.vertical, -13)
        .accessibilityLabel("Add a photo to a step")
        .accessibilityIdentifier("recipe.addStepPhoto")
    }

    private func title(of step: Int) -> String {
        let text = recipe.steps[step]
        return "\(step + 1). " + (text.count > 36 ? text.prefix(36).trimmingCharacters(in: .whitespaces) + "…" : text)
    }
}

/// Cook Mode's photo button, for the step on screen.
struct CookPhotoButton: View {
    let recipe: Recipe
    let step: Int
    let onBand: Bool
    @Binding var request: StepPhotoRequest?

    var body: some View {
        Menu {
            StepPhotoChoices(recipe: recipe, step: step, request: $request)
        } label: {
            if onBand {
                Image(systemName: "camera")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: Circle())
                    .contentShape(Circle())
            } else {
                Label("Photo", systemImage: "camera")
            }
        }
        .tint(.primary)
        #if os(macOS)
        .fixedSize()
        #endif
        .accessibilityLabel(recipe.stepImage(forStep: step) == nil ? "Add a photo to step \(step + 1)" : "Change the photo for step \(step + 1)")
        .accessibilityIdentifier("cook.stepPhoto")
    }
}

extension View {
    /// Press and hold a step to add or change its photo. On a Mac, an image can also be dropped on it.
    @ViewBuilder
    func stepPhotoActions(_ recipe: Recipe, step: Int, request: Binding<StepPhotoRequest?>?) -> some View {
        if let request { modifier(StepPhotoActions(recipe: recipe, step: step, request: request)) } else { self }
    }

    /// Shows the camera or a picker when `request` is set, then saves what comes back to that step.
    func stepPhotoPickers(_ request: Binding<StepPhotoRequest?>) -> some View { modifier(StepPhotoPickers(request: request)) }
}

private struct StepPhotoActions: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe
    let step: Int
    @Binding var request: StepPhotoRequest?

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            #if os(iOS)
            // Selecting text takes the same press and hold.
            .textSelection(.disabled)
            #endif
            .contextMenu {
                StepPhotoChoices(recipe: recipe, step: step, request: $request)
                Divider()
                Button("Copy Step", systemImage: "doc.on.doc", action: copy)
            } preview: {
                Text(recipe.steps[step])
                    .appFont(.title3)
                    .frame(maxWidth: 340, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 14)
                    .appTheme()
            }
            .accessibilityActions { StepPhotoChoices(recipe: recipe, step: step, request: $request) }
            #if os(macOS)
            .onDrop(of: [.image], isTargeted: nil) { providers in
                guard let provider = providers.first, let target = StepTarget(recipe, index: step) else { return false }
                _ = provider.loadDataRepresentation(for: .image) { data, _ in
                    if let data { Task { @MainActor in await library.changeStepPhoto(data, for: target) } }
                }
                return true
            }
            #endif
    }

    private func copy() {
        #if os(iOS)
        UIPasteboard.general.string = recipe.steps[step]
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(recipe.steps[step], forType: .string)
        #endif
    }
}

private struct StepPhotoPickers: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary
    @Binding var request: StepPhotoRequest?
    @State private var step: StepTarget?
    @State private var takingPhoto = false
    @State private var pickingPhoto = false
    @State private var choosingFile = false
    @State private var picked: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, new in
                guard let new else { return }
                step = new.step
                switch new.source {
                case .camera: takingPhoto = true
                case .library: pickingPhoto = true
                case .file: choosingFile = true
                }
                request = nil
            }
            .photosPicker(isPresented: $pickingPhoto, selection: $picked, matching: .images)
            .onChange(of: picked) { _, item in
                guard let item, let step else { return }
                picked = nil
                Task { await library.changeStepPhoto((try? await item.loadTransferable(type: Data.self)) ?? Data(), for: step) }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $takingPhoto) {
                MealCamera { data in
                    takingPhoto = false
                    save(data)
                } onCancel: { takingPhoto = false }
                .ignoresSafeArea()
            }
            #else
            .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                let isScoped = url.startAccessingSecurityScopedResource()
                defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                save((try? Data(contentsOf: url)) ?? Data())
            }
            #endif
    }

    private func save(_ data: Data) {
        guard let step else { return }
        Task { await library.changeStepPhoto(data, for: step) }
    }
}

extension RecipeLibrary {
    /// Saves, or with nil removes, a step's photo and says so, with Undo.
    func changeStepPhoto(_ photo: Data?, for step: StepTarget) async {
        var jpeg: Data?
        if let photo {
            jpeg = await Task.detached { RecipeImageProcessing.jpegData(from: photo, maxPixelSize: 1200) }.value
            guard jpeg != nil else {
                ToastCenter.shared.show("Couldn't read that photo", symbol: "exclamationmark.circle.fill")
                return
            }
        }
        await applyStepPhoto(jpeg, for: step) { change in
            let number = change.step.index + 1
            let undo: () async -> Void = { await self.applyStepPhoto(change.previous, for: change.step) { _ in } }
            ToastCenter.shared.show(
                jpeg == nil ? "Removed the photo from step \(number)" : "Added a photo to step \(number)",
                symbol: jpeg == nil ? "minus.circle.fill" : "checkmark.circle.fill", undo: change.canUndo ? undo : nil
            )
        }
    }

    private func applyStepPhoto(_ jpeg: Data?, for step: StepTarget, then done: (StepPhotoChange) -> Void) async {
        do {
            done(try await setStepPhoto(jpeg, for: step))
        } catch {
            ToastCenter.shared.show("Couldn't change that step's photo", symbol: "exclamationmark.circle.fill")
        }
    }
}
