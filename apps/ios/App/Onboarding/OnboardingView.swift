import RecipeKit
import SwiftUI

struct OnboardingView: View {
    @Environment(\.appAccent) private var accent
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var typeSize
    enum Step: Int, CaseIterable {
        case welcome, add
    }

    @EnvironmentObject private var library: RecipeLibrary
    let onFinish: () -> Void
    private let loadsPreviews: Bool

    @State private var step: Step
    @State private var reviewing: ScanDraft?
    @State private var importing: OnboardingSource?
    @State private var importTask: Task<Void, Never>?
    @State private var failures: [OnboardingSource.ID: String] = [:]
    @State private var previews: [OnboardingSource.ID: ImportResult] = [:]
    @State private var covers: [OnboardingSource.ID: CGImage] = [:]
    @State private var isLoadingPreviews = false
    @State private var play: ImportPlay?

    init(step: Step = .welcome, loadsPreviews: Bool = true, onFinish: @escaping () -> Void) {
        _step = State(initialValue: step)
        self.loadsPreviews = loadsPreviews
        self.onFinish = onFinish
    }

    private func savedRecipe(for source: OnboardingSource) -> Recipe? {
        library.recipes.first(where: source.matches)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !isShort {
                skip
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
            }
            GeometryReader { space in
                let isWide = space.size.width >= 700 && space.size.width > space.size.height && !typeSize.isAccessibilitySize
                ScrollView {
                    page(isWide: isWide)
                        .frame(maxWidth: isWide ? 820 : 560)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity, minHeight: isWide ? space.size.height : nil)
                        .id(step)
                        .transition(.opacity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
            footer
        }
        .themedCanvas()
        .background(.background)
        .animation(.snappy, value: step)
        .task { await loadPreviews() }
        #if os(macOS)
        .frame(width: 560, height: 700)
        #endif
        .overlay { if let importing { importCard(importing) } }
        .sheet(item: $reviewing) { draft in
            RecipeEditorView(
                recipe: draft.recipe, scannedText: draft.text, scannedTextTitle: draft.textTitle, notice: draft.notice,
                initialImage: draft.imageData, initialStepImages: draft.stepImages
            ) { saved, image, steps in
                Task { await library.save(saved, image: image, steps: steps) }
            }
        }
    }

    private var isShort: Bool { verticalSize == .compact }

    private var skip: some View {
        Button("Skip", action: onFinish)
            .buttonStyle(.plain)
            .appFont(.body, weight: .semibold)
            .foregroundStyle(Theme.accent)
            .opacity(step == .add ? 0 : 1)
            .disabled(step == .add)
            .accessibilityHint("Finishes setup and opens the Kitchen.")
    }

    @ViewBuilder
    private func page(isWide: Bool) -> some View {
        switch step {
        case .welcome: welcome(isWide: isWide)
        case .add: add(isWide: isWide)
        }
    }

    // MARK: Pages

    private func welcome(isWide: Bool) -> some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: isShort ? .top : .center, spacing: 40)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 28))
        return layout {
            welcomeCards(width: isWide ? (isShort ? 250 : 320) : nil)
            welcomeWords
        }
    }

    private var welcomeWords: some View {
        VStack(alignment: .leading, spacing: isShort ? 16 : 28) {
            OnboardingHeader(title: "Your recipes, all in one place",
                             subtitle: "Free, with no account and no ads. Your recipes are plain files that belong to you.")
            VStack(alignment: .leading, spacing: isShort ? 12 : 20) {
                OnboardingFeature(symbol: "square.and.arrow.down", title: "Save from anywhere",
                                  detail: "Paste a link, share from Safari or YouTube, or scan a cookbook page.")
                OnboardingFeature(symbol: "calendar", title: "Plan your week",
                                  detail: "Drag recipes onto days. Up Next keeps what you want to cook soon.")
                OnboardingFeature(symbol: "checklist", title: "One shopping list",
                                  detail: "Add a recipe's ingredients in a tap, sorted by aisle.")
            }
        }
    }

    /// The sample recipes' photos, fanned out like a stack of cards.
    private func welcomeCards(width: CGFloat?) -> some View {
        HStack(spacing: -36) {
            ForEach(Array(OnboardingSources.all.prefix(3).enumerated()), id: \.element.id) { index, source in
                Color.clear
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .overlay { sourceImage(source, saved: nil) }
                    .clipShape(RoundedRectangle(cornerRadius: PhotoCard<EmptyView, EmptyView>.cornerRadius, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                    .rotationEffect(.degrees(Double(index - 1) * 7))
                    .offset(y: index == 1 ? -8 : 6)
                    .zIndex(index == 1 ? 1 : 0)
            }
        }
        .frame(maxWidth: width ?? 300)
        .frame(maxWidth: width ?? .infinity)
        .padding(.top, width == nil ? 20 : 0)
        .accessibilityHidden(true)
    }

    private func add(isWide: Bool) -> some View {
        VStack(alignment: .leading, spacing: isShort ? 16 : 24) {
            OnboardingHeader(title: "Add your first recipe",
                             subtitle: "Tap one to bring it in, check it over, and save it. Or skip ahead and add your own.")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: isWide ? 4 : 2), spacing: 12) {
                ForEach(OnboardingSources.all) { source in sourceCard(source) }
            }
            OnboardingFeature(
                symbol: "square.and.arrow.up", title: "From Safari or YouTube",
                detail: "Tap Share, then Save to Recipes. If it isn't in the row of apps, tap More and turn it on."
            )
        }
    }

    // MARK: Pieces

    private func sourceCard(_ source: OnboardingSource) -> some View {
        let saved = savedRecipe(for: source)
        let food = saved.map(FoodMatcher.match) ?? FoodMatcher.food(named: source.title) ?? .bowl
        let onPaper = saved.map { !library.hasImage($0.id) } ?? (covers[source.id] == nil && !isLoading(source))
        return Button { startImport(source) } label: {
            Group {
                if onPaper {
                    PaperCard(title: source.title, food: food, aspectRatio: isShort ? 4 / 3 : 3 / 4) {
                        Text(failures[source.id] ?? source.site).appFont(.caption, weight: .medium).lineLimit(2)
                    }
                } else {
                    PhotoCard(title: source.title, aspectRatio: isShort ? 4 / 3 : 3 / 4) {
                        sourceImage(source, saved: saved)
                    } detail: {
                        if let failure = failures[source.id] {
                            Text(failure).appFont(.caption).foregroundStyle(.red).lineLimit(2)
                        } else {
                            Text(source.site).appFont(.caption, weight: .medium).lineLimit(1)
                        }
                    }
                }
            }
            .overlay(alignment: isShort && onPaper ? .topLeading : .topTrailing) {
                Image(systemName: saved != nil ? "checkmark.circle.fill" : "plus.circle.fill")
                    .appFont(.title)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(
                        saved != nil && onPaper ? AnyShapeStyle(food.paper.fill) : AnyShapeStyle(.white),
                        saved == nil ? Color.black.opacity(0.45) : onPaper ? food.paper.label : accent
                    )
                    .symbolEffect(.bounce, value: saved != nil)
                    .padding(10)
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(saved == nil && importing == nil)
        .accessibilityLabel(saved != nil ? "\(source.title), added" : "Import \(source.title) from \(source.site)")
    }

    @ViewBuilder
    private func sourceImage(_ source: OnboardingSource, saved: Recipe?) -> some View {
        if let saved {
            RecipeImageView(recipe: saved)
        } else {
            ZStack {
                if let cover = covers[source.id] {
                    Image(decorative: cover, scale: 1).resizable().scaledToFill().transition(.opacity)
                } else if isLoading(source) {
                    Rectangle().fill(.background)
                    Rectangle().fill(.well).loadingPlaceholder()
                } else {
                    PaperPicture(food: FoodMatcher.food(named: source.title) ?? .bowl)
                }
                if source.kind == .video, covers[source.id] != nil {
                    Image(systemName: "play.circle.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.9)).shadow(radius: 4)
                }
            }
            .animation(.easeOut, value: covers[source.id] != nil)
        }
    }

    private func isLoading(_ source: OnboardingSource) -> Bool { isLoadingPreviews && previews[source.id] == nil }

    private func loadPreviews() async {
        guard loadsPreviews else { return }
        isLoadingPreviews = true
        defer { isLoadingPreviews = false }
        let pending = OnboardingSources.all.filter { previews[$0.id] == nil }
        await withTaskGroup(of: (OnboardingSource.ID, ImportResult?).self) { group in
            for source in pending {
                group.addTask { (source.id, try? await RecipeImporter.importResult(from: source.url)) }
            }
            for await (id, result) in group {
                guard let result else { continue }
                previews[id] = result
                covers[id] = result.imageData.flatMap { RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: 900) }
            }
        }
    }

    private func importCard(_ source: OnboardingSource) -> some View {
        ScrollView {
            if let play {
                ImportLoadingView(title: "Importing recipe…", subtitle: source.title, play: play, cancel: cancelImport)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themedCanvas()
        .background(.background)
        .transition(.opacity)
    }

    private func cancelImport() {
        importTask?.cancel()
        importTask = nil
        importing = nil
    }

    private func startImport(_ source: OnboardingSource) {
        guard importing == nil else { return }
        if let result = previews[source.id] {
            reviewing = draft(from: result)
            return
        }
        importing = source
        failures[source.id] = nil
        let play = ImportPlay(ImportProgressModel(), source: source.kind == .video ? .video : .page)
        self.play = play
        importTask = Task {
            do {
                let result = try await RecipeImporter.importResult(from: source.url, progress: play.progress.report)
                play.reads()
                try await play.uncovers(after: ImportMoment.passing)
                reviewing = draft(from: result)
            } catch {
                if !Task.isCancelled { failures[source.id] = error.localizedDescription }
            }
            if !Task.isCancelled { importing = nil }
        }
    }

    private func draft(from result: ImportResult) -> ScanDraft {
        ScanDraft(
            recipe: result.recipe, text: result.sourceText, textTitle: result.sourceTitle,
            notice: result.message, imageData: result.imageData, stepImages: result.stepImageData
        )
    }

    private var footer: some View {
        let layout = isShort ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))
        return layout {
            HStack(spacing: 8) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item == step ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.secondary.opacity(0.3)))
                        .frame(width: item == step ? 22 : 8, height: 8)
                }
            }
            .accessibilityHidden(true)
            if isShort {
                Spacer()
                skip
            }
            Button(action: advance) {
                Text(primaryTitle).appFont(.headline).frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .frame(maxWidth: isShort ? 260 : 400)
        }
        .frame(maxWidth: isShort ? 820 : nil)
        .padding(.horizontal, 24)
        .padding(.vertical, isShort ? 8 : 16)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: step)
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get Started"
        case .add: library.recipes.isEmpty ? "Not Now" : "Start Cooking"
        }
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) { step = next } else { onFinish() }
    }
}

/// Shows the tour once, on the first launch with an empty library.
private struct OnboardingGate: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.onboardingCompleted) private var completed = false
    @AppStorage(AppSettings.Key.recentlyViewedStartsOff) private var recentStartsOff = false
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onChange(of: library.isLoaded, initial: true) { _, loaded in
                guard loaded, !completed else { return }
                if library.recipes.isEmpty { (isPresented, recentStartsOff) = (true, true) } else { completed = true }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $isPresented) { tour }
            #else
            .sheet(isPresented: $isPresented) { tour }
            #endif
    }

    private var tour: some View {
        OnboardingView { completed = true; isPresented = false }
            .interactiveDismissDisabled()
    }
}

extension View {
    func onboardingTour() -> some View { modifier(OnboardingGate()) }
}
