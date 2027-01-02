import ImagePlayground
import PhotosUI
import RecipeKit
import SwiftUI

struct RecipeDetailView: View {
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appearance) private var appearance
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    #if os(macOS)
    @EnvironmentObject private var router: AppRouter
    #endif
    let recipe: Recipe
    var previewSave: (() -> Void)?
    var previewImage: Data?
    var previewSaveTitle = "Save Recipe"
    var previewSaveSymbol = "plus.circle.fill"
    var previewSavedTitle = "Added"
    var previewSavedSymbol = "checkmark.circle.fill"
    var previewSaved = false
    /// Off when the page sits inside a frame that has its own Save.
    var previewSaveInToolbar = true
    var reservesArtwork = false
    /// Starts the video here, so one already playing on the loading page carries on.
    var resumesVideoAt: Int?
    /// The page card rises from the bottom of the screen, over whatever was showing while the recipe loaded.
    var risesFromBelow = false
    /// Set on a recipe that isn't yours: who made it, and the one button that keeps it.
    var found: FoundSlot?
    /// The page or video this recipe is being read from, while that plays.
    var play: ImportPlay?

    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var shareThumbnail: CGImage?
    @State private var mealieURL: URL?
    /// Reading your own saved video again.
    @State private var finding: ImportPlay?
    @StateObject private var player = VideoPlayerController()
    @State private var findingTimestamps = false
    @State private var timestampMessage: String?
    @State private var generatingImage = false
    @State private var choosingPhoto = false
    @State private var pickingPhoto = false
    @State private var takingPhoto = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var viewportHeight: CGFloat = 0
    @State private var scrolled: CGFloat = 0
    @State private var videoScroll = ScrollPosition()
    /// The held player, popped out into a corner.
    @State private var videoIsPopped = false
    @State private var topInset: CGFloat = 0
    @Environment(\.recipeZoom) private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// False for a moment after zooming out of a card, while the page's card rises into place under the photo.
    @State private var settled = false
    /// Until a rising card is in place, the page is see-through so what's under it shows around the card.
    @State private var risen = false
    @State private var sideInsets = EdgeInsets()
    @Environment(\.sidebarVisibility) private var sidebar
    @State private var sidePaneScrolled = false
    @State private var recipeColor: RecipeColor?
    private var palette = RecipePalette()
    @State private var heroHeight: CGFloat = 0
    @State private var directionsHeight: CGFloat = 0
    @State private var scrollHeight: CGFloat = 0
    @State private var titleScrolledAway = false
    @State private var heroScrolledAway = false
    @State private var isEditorial = false
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @State private var stepPhoto: StepPhotoRequest?
    @State private var addingToGroceries = false
    @State private var addingToCalendar = false
    @State private var showingTimeline = false
    @State private var editingTags = false
    @State private var scale = 1.0
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyleRaw = RatingStyle.favorites.rawValue
    @AppStorage(AppSettings.Key.recentlyViewed) private var recentlyViewedRaw = ""
    @AppStorage(AppSettings.Key.suggestCleanups) private var suggestsCleanups = true
    private var ratingStyle: RatingStyle { RatingStyle(rawValue: ratingStyleRaw) ?? .favorites }
    private var scaled: Recipe { recipe.scaled(by: scale) }
    private var pdfStyle: RecipePDF.Style { RecipePDF.Style(accent: accent) }

    var body: some View {
        #if os(macOS)
        if editing {
            RecipeEditorView(recipe: recipe, onDelete: { dismiss() }, closeInline: { editing = false }) { saved, image, steps in
                Task { await library.save(saved, image: image, steps: steps) }
            }
            .id(recipe.id)
        } else {
            page
                .onChange(of: router.editRecipeID, initial: true) { _, id in
                    guard id == recipe.id, previewSave == nil else { return }
                    router.editRecipeID = nil
                    editing = true
                }
        }
        #else
        page
        #endif
    }

    private var page: some View {
        GeometryReader { geometry in
            let fold = geometry.verticalFold
            if let fold, !recipe.isIdea {
                twoColumns(width: geometry.size.width, fold: fold, trailingInset: geometry.safeAreaInsets.trailing)
            } else if Self.isEditorial(geometry) {
                editorial(EditorialGrid(size: geometry.size, insets: geometry.safeAreaInsets))
            } else {
                oneColumn
            }
        }
        .recipeTinted(pageTint)
        // The page shows the library's copy, which is saved only once its photo is in.
        .follows(finding, isWanted: { _ in false })
        .collapsesSidebarWhenUnfolded()
        .task { if let resumesVideoAt, recipe.video != nil { player.play(from: resumesVideoAt) } }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { sideInsets = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        .onGeometryChange(for: Bool.self) { $0.verticalFold == nil && Self.isEditorial($0) } action: { isEditorial = $0 }
        .background(risesFromBelow && !risen ? AnyShapeStyle(Color.clear) : pageStyle)
        .themedCanvas(!risesFromBelow || risen)
        .onChange(of: cook.isPresented) { _, presented in
            if presented { player.pause() }
        }
        .recipeZoomDestination(recipe.id)
        .onAppear(perform: settle)
        .navigationTitle(titleScrolledAway ? recipe.title : "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let previewSave {
                if previewSaveInToolbar {
                    ToolbarItem {
                        Button(previewSaved ? previewSavedTitle : previewSaveTitle, systemImage: previewSaved ? previewSavedSymbol : previewSaveSymbol, action: previewSave)
                            .disabled(previewSaved)
                    }
                }
            } else {
                ToolbarItem {
                    Menu {
                        Button(recipe.isFavorite ? "Remove Favorite" : "Favorite", systemImage: recipe.isFavorite ? "heart.slash" : "heart") {
                            Haptic.snap.play()
                            Task { await library.setFavorite(recipe, !recipe.isFavorite) }
                        }
                        RatingMenu(recipe: recipe)
                        Button(recipe.wantToCook ? "Remove from Up Next" : "Add to Up Next", systemImage: recipe.wantToCook ? "minus.circle" : "text.line.first.and.arrowtriangle.forward") {
                            Haptic.snap.play()
                            Task { await library.setQueued(recipe, !recipe.wantToCook) }
                        }
                        Button("Timeline", systemImage: "clock.arrow.circlepath") { showingTimeline = true }
                        Divider()
                        if supportsImagePlayground, !library.hasImage(recipe.id) {
                            Button("Create a Photo…", systemImage: "apple.image.playground") { generatingImage = true }
                        }
                        Button("Print…", systemImage: "printer") { RecipePrinter.print(scaled, photo: shareThumbnail, style: pdfStyle) }
                        Menu {
                            ShareLink(item: RecipePDFDocument(recipe: scaled, photo: shareThumbnail, accent: accent),
                                      preview: SharePreview(recipe.title)) { Label("As a PDF", systemImage: "doc.richtext") }
                            ShareLink(item: scaled.markdown, preview: SharePreview(recipe.title)) { Label("As Text", systemImage: "text.alignleft") }
                            if let source = recipe.sourceURL.flatMap(URL.init(string:)), source.scheme?.hasPrefix("http") == true {
                                ShareLink(item: source) { Label("Original Recipe Link", systemImage: "link") }
                            }
                            if let mealieURL {
                                ShareLink(item: mealieURL) { Label("Link in My Mealie", image: "MealieLogo") }
                            }
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        if recipe.video != nil, !recipe.steps.isEmpty {
                            Button(findingTimestamps ? "Finding Timestamps…" : "Find Step Timestamps", systemImage: "clock.badge.checkmark") {
                                findTimestamps()
                            }
                            .disabled(findingTimestamps)
                        }
                        if !recipe.isIdea {
                            Button("Clean Up", systemImage: "sparkles") { Task { await CleanupAdvisor.shared.checkNow(recipe) } }
                        }
                        Divider()
                        Button("Edit", systemImage: "pencil") { editing = true }
                    } label: {
                        if menuIsOnBand {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(.white.opacity(0.18), in: Circle())
                                .contentShape(Circle())
                                .accessibilityLabel("More")
                        } else {
                            Label("More", systemImage: "ellipsis")
                        }
                    }
                    .tint(.primary)
                }
                .sharedBackgroundVisibility(menuIsOnBand ? .hidden : .automatic)
            }
        }
        #if os(iOS)
        .panel(isPresented: $editing) {
            RecipeEditorView(recipe: recipe, onDelete: { dismiss() }) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
        }
        #endif
        .panel(isPresented: $showingTimeline) { RecipeTimelineSheet(recipeID: recipe.id) }
        .panel(isPresented: $editingTags) { FileRecipeSheet(recipe: recipe) }
        .alert("Step Timestamps", isPresented: Binding(get: { timestampMessage != nil }, set: { if !$0 { timestampMessage = nil } })) {
            Button("OK") { timestampMessage = nil }
        } message: {
            Text(timestampMessage ?? "")
        }
        .confirmationDialog("Add a Photo", isPresented: $choosingPhoto, titleVisibility: .visible) {
            #if os(iOS)
            if MealCamera.isAvailable { Button("Take Photo", systemImage: "camera") { takingPhoto = true } }
            #endif
            Button("Choose from Library", systemImage: "photo.on.rectangle") { pickingPhoto = true }
            if supportsImagePlayground { Button("Create a Photo…", systemImage: "apple.image.playground") { generatingImage = true } }
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { savePhoto(data) }
                pickedPhoto = nil
            }
        }
        #if os(macOS)
        .importsItemProviders(needsPhoto ? [.image] : []) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadDataRepresentation(for: .image) { data, _ in
                if let data { Task { @MainActor in savePhoto(data) } }
            }
            return true
        }
        #endif
        #if os(iOS)
        .fullScreenCover(isPresented: $takingPhoto) {
            MealCamera { data in
                takingPhoto = false
                savePhoto(data)
            } onCancel: { takingPhoto = false }
            .ignoresSafeArea()
        }
        #endif
        .stepPhotoPickers($stepPhoto)
        .recipeImageGenerator(isPresented: $generatingImage, recipe: recipe) { data in
            Task { await library.save(recipe, image: .set(data)) }
        }
        .panel(isPresented: $addingToGroceries) { AddToGroceriesSheet(recipe: scaled) }
        .panel(isPresented: $addingToCalendar) { AddToCalendarSheet(recipe: recipe) }
        .overlay(alignment: .bottom) {
            if previewSave == nil, ToastCenter.shared.current == nil, let cleanup = CleanupAdvisor.shared.suggestion(for: recipe) {
                CleanupSuggestionCard(recipe: recipe, cleanup: cleanup)
            }
        }
        .pageToastHost()
        .task(id: RecipeColorCache.key(for: recipe, preview: previewImage, in: library)) { await sampleHeroTints() }
        .task(id: recipe.id) {
            guard previewSave == nil else { return }
            var opened = RecentlyOpened(rawValue: recentlyViewedRaw)
            opened.open(recipe.id)
            recentlyViewedRaw = opened.rawValue
            shareThumbnail = await library.loadThumbnail(for: recipe.id)
            mealieURL = await MealieRecipeLink.url(for: recipe)
        }
        .task(id: recipe.cleanupFingerprint) {
            guard previewSave == nil, suggestsCleanups else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await CleanupAdvisor.shared.check(recipe)
        }
    }

    nonisolated private static func isEditorial(_ geometry: GeometryProxy) -> Bool {
        geometry.size.width >= 760 || EditorialGrid.isShort(geometry.size)
    }

    /// The menu button sits on the band beside the photo, where glass would turn a pale shade of it.
    private var menuIsOnBand: Bool {
        #if os(iOS)
        isEditorial && tintedHero && !heroScrolledAway
        #else
        false
        #endif
    }

    @ViewBuilder
    private var oneColumn: some View {
        if fixesVideo {
            // As in the YouTube app: the player holds at the top, or in a corner once it's popped out, and the page scrolls under it.
            VStack(spacing: 0) {
                heldVideo
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: videoIsPopped ? max(0, topInset - statusBarHeight) : nil, alignment: .top)
                    .padding(.top, statusBarHeight)
                    .background(videoIsPopped ? tint : .black)
                    .zIndex(1)
                scrollingColumn
            }
            .ignoresSafeArea(edges: .top)
        } else {
            scrollingColumn
        }
    }

    private var scrollingColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if heroPhoto {
                    header(onPhoto: true)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24 + Self.cardRadius)
                        .frame(maxWidth: 900, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(.leading, sideInsets.leading)
                        .padding(.trailing, sideInsets.trailing)
                        .environment(\.colorScheme, .dark)
                        .offset(y: risingOffset)
                        .padding(.top, oneColumnWords)
                        .background { PhotoBand(band: tint, reflection: reflection, axis: .vertical, words: oneColumnWords, leading: underSidebar, refreshes: false) { artwork } }
                        .padding(.bottom, -Self.cardRadius)
                } else if hasArtwork {
                    PhotoBanner(height: Self.bannerHeight + topInset) { artwork.padding(.leading, underSidebar) }
                        .padding(.bottom, -Self.cardRadius)
                }
                VStack(spacing: 0) {
                if recipe.video != nil {
                    VStack(alignment: .leading, spacing: 24) {
                        if !fixesVideo { video }
                        header(onPhoto: true)
                    }
                    .padding([.horizontal, .top], 24)
                    .padding(.bottom, 24 + Self.cardRadius)
                    .frame(maxWidth: 900, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .environment(\.colorScheme, .dark)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heroHeight = $0 }
                    .padding(.bottom, -Self.cardRadius)
                    .zIndex(1)
                }
                VStack(alignment: .leading, spacing: 24) {
                    if !tintedHero { header() }
                    VStack(alignment: .leading, spacing: 24) {
                        lead
                        if recipe.isIdea {
                            ideaNote
                        } else {
                            TwoPaneLayout(stackedSpacing: 32) {
                                ingredientList
                                if !recipe.steps.isEmpty { steps }
                            }
                        }
                        footer
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .underPaper(importing)
                }
                .padding(24)
                .frame(maxWidth: 900, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.leading, hasArtwork ? sideInsets.leading : 0)
                .padding(.trailing, hasArtwork ? sideInsets.trailing : 0)
                .background(pageStyle, in: UnevenRoundedRectangle(topLeadingRadius: hasArtwork || tintedHero ? Self.cardRadius : 0, topTrailingRadius: hasArtwork || tintedHero ? Self.cardRadius : 0, style: .continuous))
                .overlay(alignment: .top) { if tintedHero { PageEdge() } }
                }
                .background(alignment: .top) { videoBackdrop }
                .offset(y: risingOffset)
            }
            .textSelection(.enabled)
        }
        // The photo and the card's corners reach the screen edges; the text keeps to the safe area above.
        .ignoresSafeArea(edges: hasArtwork ? [.top, .horizontal] : [])
        #if os(iOS)
        .toolbarColorScheme(hasArtwork ? barScheme : nil, for: .navigationBar)
        #endif
        .scrollEdgeEffectHidden(hasArtwork && !titleScrolledAway, for: .top)
        .trackingVideoScroll($scrolled, position: $videoScroll, active: recipe.video != nil && !fixesVideo)
        .onScrollGeometryChange(for: Bool.self) { [bannerHeight = heroPhoto ? Self.heroBannerHeight : hasArtwork ? Self.bannerHeight : 0] in $0.contentOffset.y + $0.contentInsets.top > bannerHeight + 60 } action: { _, scrolledAway in
            titleScrolledAway = scrolledAway && recipe.video == nil
        }
    }

    /// How far under its place the page's card still is.
    private var risingOffset: CGFloat { settled ? 0 : risesFromBelow ? max(viewportHeight, 600) : 32 }

    private func settle() {
        guard !settled else { return }
        guard (zoom?.source(for: recipe.id) != nil && previewSave == nil) || risesFromBelow, !reduceMotion else { settled = true; return }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.86).delay(risesFromBelow ? 0.05 : 0.12)) { settled = true } completion: { risen = true }
    }

    static let bannerHeight: CGFloat = 240
    #if os(iOS)
    private var statusBarHeight: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.statusBarManager?.statusBarFrame.height ?? 0
    }

    static let fixesVideoAtTop = true
    #else
    private var statusBarHeight: CGFloat { 0 }

    static let fixesVideoAtTop = false
    #endif

    /// Portrait Facebook reels would fill the screen held at the top, so they scroll with the page.
    private var fixesVideo: Bool {
        guard Self.fixesVideoAtTop, case .youTube = recipe.video else { return false }
        return true
    }
    static let heroBannerHeight: CGFloat = 340
    static let heroOverlap: CGFloat = 72
    static let cardRadius = Radius.page

    /// The page runs beneath the sidebar, which would hide part of the photo.
    private var underSidebar: CGFloat { sidebar == nil ? 0 : sideInsets.leading }

    /// Where the title starts, from the top of the screen.
    private var oneColumnWords: CGFloat { Self.heroBannerHeight - Self.heroOverlap + topInset }

    private var tintedHero: Bool { heroPhoto || recipe.video != nil }

    /// Drawn behind the page rather than the video's hero, so the video can sit above the card while it pins on scroll.
    /// It runs on up past the top, under the bars and any overscroll.
    @ViewBuilder
    private var videoBackdrop: some View {
        if recipe.video != nil {
            ReflectedPhoto(band: tint, reflection: reflection, placement: videoPlacement)
                .frame(height: heroHeight + 1000)
                .offset(y: -1000)
        }
    }

    /// As if the video ended at the page's top, 1000 points into the backdrop.
    private func videoPlacement(_ space: CGSize) -> ReflectedPhoto.Placement {
        let video = CGSize(width: space.width, height: space.width * 9 / 16)
        return .init(photo: CGRect(origin: CGPoint(x: 0, y: 1000 - video.height), size: video), line: 1000)
    }

    /// A real photo (or one on its way) gets the hero, with the page's header on a colour taken from it.
    private var heroPhoto: Bool {
        guard recipe.video == nil else { return false }
        if reservesArtwork { return true }
        return previewSave != nil ? previewImage != nil : library.hasImage(recipe.id)
    }

    private var tint: Color { palette.band(pageColor) }

    private var reflection: PhotoReflection? {
        tintedHero && found?.paper == nil ? palette.reflection(of: recipe, preview: previewImage, isVideo: recipe.video != nil, color: photoColor, in: library) : nil
    }

    private var photoColor: RecipeColor? { recipeColor ?? RecipeColorCache.color(for: recipe, preview: previewImage, in: library) }

    private var pageColor: RecipeColor { found?.paper.map(\.color.recipeColor) ?? (showsPaper ? food.paper.recipeColor : photoColor ?? .cocoa) }

    /// The photo's or the paper's color for everything under it; nil where there's neither.
    private var pageTint: Color? { tintedHero || showsPaper ? palette.tint(pageColor) : nil }

    private var food: Food { FoodMatcher.match(recipe) }

    private func sampleHeroTints() async {
        guard tintedHero else { return }
        let shown = pageColor
        guard let color = await RecipeColorCache.load(for: recipe, preview: previewImage, in: library), color != recipeColor else { return }
        guard color != shown else { recipeColor = color; return }
        withAnimation(reduceMotion ? .linear(duration: 0.2) : Motion.settle) { recipeColor = color }
    }

    /// The photo and header run across the top; below, the ingredients stay in view beside the directions until the directions end.
    private func editorial(_ grid: EditorialGrid) -> some View {
        // Beside the steps, the largest text would leave room for only a word or two a line.
        let stacks = typeSize.isAccessibilitySize && grid.sideWidth < 360
        let columns = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 32))
            : AnyLayout(HStackLayout(alignment: .top, spacing: grid.gutter))
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                wideHero(grid)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heroHeight = $0 }
                    .zIndex(recipe.video != nil ? 1 : 0)
                VStack(alignment: .leading, spacing: 28) {
                    lead
                    columns {
                        if !recipe.isIdea {
                            ingredientList
                                .frame(width: stacks ? nil : grid.sideWidth)
                                .visualEffect { [directionsHeight, scrollHeight, topInset] content, proxy in
                                    content.offset(y: stacks ? 0 : Self.pinnedOffset(
                                        top: proxy.frame(in: .scrollView(axis: .vertical)).minY,
                                        height: proxy.size.height,
                                        travel: directionsHeight - proxy.size.height,
                                        visible: scrollHeight,
                                        pin: topInset + 16
                                    ))
                                }
                        }
                        VStack(alignment: .leading, spacing: 28) {
                            if recipe.isIdea { ideaNote } else if !recipe.steps.isEmpty { steps }
                            footer
                        }
                        .frame(maxWidth: 720, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { directionsHeight = $0 }
                    }
                }
                .frame(width: grid.contentWidth, alignment: .leading)
                .underPaper(importing, height: grid.isShort ? 220 : 300, columns: stacks ? nil : ImportColumns(side: grid.sideWidth, gutter: grid.gutter))
                .environment(\.spine, grid.isShort ? .short : .wide)
                .padding(.vertical, grid.isShort ? 24 : 32)
                .frame(maxWidth: .infinity)
                .padding(.leading, grid.insets.leading)
                .padding(.trailing, grid.insets.trailing)
                .background(pageStyle, in: UnevenRoundedRectangle(topLeadingRadius: tintedHero ? Self.cardRadius : 0, topTrailingRadius: tintedHero ? Self.cardRadius : 0, style: .continuous))
                .overlay(alignment: .top) { if tintedHero { PageEdge() } }
                .padding(.top, tintedHero ? -Self.cardRadius : 0)
                .offset(y: risingOffset)
            }
            .frame(width: grid.pageWidth)
            .background(alignment: .top) { videoBackdrop }
            .textSelection(.enabled)
        }
        .ignoresSafeArea(edges: heroPhoto ? [.top, .horizontal] : .horizontal)
        .scrollEdgeEffectHidden(heroPhoto && !titleScrolledAway, for: .top)
        .trackingVideoScroll($scrolled, position: $videoScroll, active: recipe.video != nil)
        .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in scrollHeight = height }
        .onScrollGeometryChange(for: Bool.self) { [heroHeight] in $0.contentOffset.y + $0.contentInsets.top > heroHeight - 40 } action: { _, scrolledAway in
            heroScrolledAway = scrolledAway
            titleScrolledAway = scrolledAway && recipe.video == nil
        }
    }

    /// Like CSS `position: sticky`: a column taller than the screen scrolls until its end is in view, then holds there.
    nonisolated static func pinnedOffset(top: CGFloat, height: CGFloat, travel: CGFloat, visible: CGFloat, pin: CGFloat) -> CGFloat {
        let overflow = max(0, height - (visible - pin - 16))
        return min(max(0, pin - overflow - top), max(0, travel))
    }

    /// The photo or video over the ingredients' column, and the title and buttons over the directions'.
    @ViewBuilder
    private func wideHero(_ grid: EditorialGrid) -> some View {
        if heroPhoto {
            let photoWidth = grid.insets.leading + grid.headerLeading
            header(onPhoto: true, isShort: grid.isShort)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, photoWidth)
                .padding(.trailing, grid.margin + grid.insets.trailing)
                // The short source link fits beside the menu button; a title might not.
                .padding(.top, topInset + (grid.isShort ? (creditLink == nil ? 4 : -24) : 32))
                .padding(.bottom, (grid.isShort ? 16 : 40) + Self.cardRadius)
                .frame(minHeight: grid.isShort ? scrollHeight : min(max(440, scrollHeight * 0.55), 640))
                .environment(\.colorScheme, .dark)
                .background { PhotoBand(band: tint, reflection: reflection, axis: .horizontal, words: photoWidth, leading: underSidebar, refreshes: false) { artwork } }
                .overlay(alignment: .leading) {
                    if grid.isShort, let importing, importing.phase != .settled {
                        // The page starts at the screen's bottom edge here, so its paper lies over the picture.
                        ImportPaper(play: importing).frame(width: photoWidth - grid.insets.leading - 40, height: 200).padding(.leading, grid.insets.leading + 16)
                    }
                }
        } else if recipe.video != nil {
            let half = (grid.contentWidth - grid.gutter) / 2
            HStack(alignment: .top, spacing: grid.gutter) {
                video(trailingReach: half + grid.gutter)
                    .frame(width: half)
                    .frame(maxHeight: grid.isShort ? max(200, scrollHeight - topInset - 32) : nil)
                    .fixedSize(horizontal: false, vertical: !grid.isShort)
                    .zIndex(1)
                header(onPhoto: true, isShort: grid.isShort).frame(width: half, alignment: .leading)
            }
            .padding(.top, grid.isShort ? 8 : 24)
            .padding(.bottom, (grid.isShort ? 16 : 40) + Self.cardRadius)
            .frame(maxWidth: .infinity)
            .padding(.leading, grid.insets.leading)
            .padding(.trailing, grid.insets.trailing)
            .environment(\.colorScheme, .dark)
        } else {
            HStack(alignment: .top, spacing: grid.gutter) {
                artwork(isBoxed: true)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .frame(width: grid.sideWidth)
                header(isShort: grid.isShort).frame(maxWidth: 720, alignment: .leading)
            }
            .frame(width: grid.contentWidth, alignment: .leading)
            .padding(.top, grid.isShort ? 8 : 24)
            .frame(maxWidth: .infinity)
            .padding(.leading, grid.insets.leading)
            .padding(.trailing, grid.insets.trailing)
        }
    }

    private var pageStyle: AnyShapeStyle {
        appearance.canvas.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.background)
    }

    /// With room to spare the recipe and its ingredients scroll on their own, so both stay in view while cooking.
    /// On an unfolded Duo the fold divides them, and the ingredients and photo run under the trailing bars.
    private func twoColumns(width: CGFloat, fold: CGRect?, trailingInset: CGFloat) -> some View {
        let sideWidth = fold.map { width - $0.maxX } ?? min(420, max(320, width * 0.36))
        return HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    if tintedHero {
                        VStack(alignment: .leading, spacing: 24) {
                            if recipe.video != nil { video }
                            header(onPhoto: true)
                        }
                        .padding(24)
                        .padding(.top, topInset)
                        .padding(.bottom, Self.cardRadius)
                        .frame(maxWidth: 720, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .environment(\.colorScheme, .dark)
                        .background { twoColumnBackdrop(photoStart: fold?.maxX ?? width - sideWidth, photoWidth: sideWidth + trailingInset).padding(.top, -1000) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heroHeight = $0 }
                        .zIndex(recipe.video != nil ? 1 : 0)
                    }
                    VStack(alignment: .leading, spacing: 28) {
                        if !tintedHero { header() }
                        VStack(alignment: .leading, spacing: 28) {
                            lead
                            if !recipe.steps.isEmpty { steps }
                            footer
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .underPaper(importing)
                    }
                    .padding(24)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .background(pageStyle, in: UnevenRoundedRectangle(topLeadingRadius: tintedHero ? Self.cardRadius : 0, topTrailingRadius: tintedHero ? Self.cardRadius : 0, style: .continuous))
                    .overlay(alignment: .top) { if tintedHero { PageEdge() } }
                    .padding(.top, tintedHero ? -Self.cardRadius : 0)
                }
            }
            .ignoresSafeArea(edges: tintedHero ? .top : [])
            .scrollEdgeEffectHidden(tintedHero && !heroScrolledAway, for: .top)
            .onScrollGeometryChange(for: Bool.self) { [heroHeight] in $0.contentOffset.y + $0.contentInsets.top > heroHeight - 40 } action: { _, scrolledAway in
                heroScrolledAway = scrolledAway
            }
            .trackingVideoScroll($scrolled, position: $videoScroll, active: recipe.video != nil)
            .frame(width: fold?.minX)
            if let fold {
                Color.clear.frame(width: fold.width)
            } else {
                Divider()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if hasArtwork {
                        Color.clear
                            .frame(height: sideBannerHeight)
                            .frame(maxWidth: .infinity)
                            .overlay { artwork }
                            .clipped()
                            .growsWhenPulled(from: .bottom, refreshes: false)
                    }
                    ingredientList.underPaper(importing, showsTape: false).padding(24).padding(.trailing, trailingInset)
                }
            }
            .ignoresSafeArea(edges: .top)
            .scrollEdgeEffectHidden(!sidePaneScrolled, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, scrolled in
                sidePaneScrolled = scrolled
            }
            .frame(width: sideWidth + trailingInset)
            .background(.quaternary.opacity(0.25))
        }
        .ignoresSafeArea(edges: .trailing)
        .textSelection(.enabled)
    }

    private var sideBannerHeight: CGFloat { 280 + topInset }

    /// The photo is across the fold, so it turns back at its leading edge.
    private func twoColumnBackdrop(photoStart: CGFloat, photoWidth: CGFloat) -> some View {
        ReflectedPhoto(band: tint, reflection: reflection) { space in
            guard recipe.video == nil else { return videoPlacement(space) }
            return .init(photo: CGRect(x: photoStart, y: 1000, width: photoWidth, height: sideBannerHeight), edge: .leading, line: photoStart)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if isSummaryCovered, play?.hasTape == true, !recipe.summary.isEmpty { coveredSummary.uncovered(8) }
        if !recipe.notes.isEmpty, found == nil {
            section("Notes") { Text(recipe.notes).foregroundStyle(.secondary).uncovered(8) }.padding(.top, 8)
        }
        if let credit, !recipe.isIdea, found?.isReading != true {
            VStack(alignment: .leading, spacing: 4) {
                Text("Recipe by \(credit.name)").appFont(.subheadline, weight: .semibold)
                if let link = credit.link {
                    Link(destination: link) { Text(FoundCredit.host(of: link) + link.path()).lineLimit(1).truncationMode(.middle) }
                        .appFont(.subheadline)
                        .foregroundStyle(.tint)
                }
            }
            .uncovered(8)
        }
    }

    /// Appearing in the header would push the page down just as its paper falls.
    private var isSummaryCovered: Bool { found != nil && play != nil }

    private var coveredSummary: some View { Text(recipe.summary).appFont(.callout).foregroundStyle(.secondary) }

    /// Lines cut from a tape are already where the ingredients go, so nothing comes above them then.
    @ViewBuilder
    private var lead: some View {
        if isSummaryCovered, play?.hasTape == false, !recipe.summary.isEmpty { coveredSummary.uncovered() }
    }

    private var importing: ImportPlay? { play ?? finding }

    private var isFindingRecipe: Bool { finding.map { !$0.phase.isOpen } ?? false }

    /// The reading still has to say what's in it, so its progress shows where the facts will be.
    private var isUnread: Bool { isFindingRecipe || found != nil && play.map { !$0.phase.isOpen } ?? false }

    private var credit: FoundCredit? { found?.credit ?? FoundCredit(saved: recipe) }

    /// The maker's page, or the video at the moment it's playing.
    private var creditLink: URL? { recipe.video.flatMap { URL(string: $0.link(at: player.startSeconds)) } ?? credit?.link }

    @ViewBuilder
    private var video: some View { video(trailingReach: 0) }

    @ViewBuilder
    private func video(trailingReach: CGFloat) -> some View {
        if let video = recipe.video {
            VideoEmbed(recipe: recipe, video: video, controller: player, scrolled: scrolled, viewportHeight: viewportHeight, trailingReach: trailingReach, showsOpenLink: false) {
                withAnimation(.smooth) { videoScroll.scrollTo(edge: .top) }
            }
            .zIndex(1)
        }
    }

    @ViewBuilder
    private var heldVideo: some View {
        if let video = recipe.video {
            VideoEmbed(
                recipe: recipe, video: video, controller: player, isEdgeToEdge: true, showsOpenLink: false,
                popOut: .init(isPopped: $videoIsPopped, top: topInset - statusBarHeight + 8, bottom: topInset + viewportHeight - statusBarHeight - 8)
            )
        }
    }

    private var hasArtwork: Bool {
        guard recipe.video == nil else { return false }
        if reservesArtwork { return true }
        // A recipe of yours always has the photo space; without a photo it asks for one.
        return previewSave != nil ? previewImage != nil : true
    }

    private var needsPhoto: Bool { previewSave == nil && library.isLoaded && !reservesArtwork && !library.hasImage(recipe.id) }

    private var showsPaper: Bool { needsPhoto && recipe.video == nil }

    private var artwork: some View { artwork() }

    /// `isBoxed` is a photo in a frame of its own, clear of the bars and the sidebar.
    @ViewBuilder
    private func artwork(isBoxed: Bool = false) -> some View {
        if previewSave != nil, let data = previewImage,
           let image = RecipeImageProcessing.thumbnail(from: data, maxPixelSize: RecipeLibrary.thumbnailSize) {
            Image(decorative: image, scale: 1).resizable().scaledToFill()
        } else if let paper = found?.paper {
            Rectangle().fill(paper.color.fill).overlay {
                FoodArt(paper.food, size: 190, angle: .degrees(-8)).lands().id(paper.food)
                    .padding(.top, isBoxed ? 0 : topInset)
                    .padding(.bottom, isBoxed ? 0 : Self.heroOverlap)
            }
        } else if reservesArtwork {
            Color.secondary.opacity(0.12).background(pageStyle)
        } else {
            RecipeImageView(recipe: recipe, heroFoodSize: 238, heroInsets: foodInsets(isBoxed: isBoxed))
                .overlay(alignment: .bottomTrailing) {
                    if needsPhoto {
                        addPhotoButton
                            .padding(.trailing, isBoxed ? 16 : 20 + sideInsets.trailing)
                            .padding(.bottom, isBoxed ? 16 : Self.cardRadius + 16)
                    }
                }
        }
    }

    private func foodInsets(isBoxed: Bool) -> EdgeInsets {
        EdgeInsets(top: 0, leading: isBoxed ? 0 : sideInsets.leading - underSidebar, bottom: needsPhoto ? 52 : 0, trailing: isBoxed ? 0 : sideInsets.trailing)
    }

    /// In dark mode the bar's white marks would vanish against a light paper.
    private var barScheme: ColorScheme? {
        colorScheme == .dark && showsPaper && !titleScrolledAway && !food.paper.isDark ? .light : nil
    }

    private var addPhotoButton: some View {
        Button { choosingPhoto = true } label: {
            Label("Add Photo", systemImage: "camera")
                .appFont(.subheadline, weight: .semibold)
                .foregroundStyle(colorScheme == .dark ? food.paper.label : .primary)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .glassEffect(.regular.interactive(), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recipe.addPhoto")
    }

    private func savePhoto(_ data: Data) {
        guard let jpeg = RecipeImageProcessing.jpegData(from: data) else { return }
        Task { await library.save(recipe, image: .set(jpeg)) }
    }

    private func header(onPhoto: Bool = false, isShort: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: isShort ? 12 : 18) {
            VStack(alignment: .leading, spacing: isShort ? 8 : 12) {
                if let credit {
                    Group {
                        if let creditLink {
                            Link(destination: creditLink) { CreditLine(credit: credit, opens: true).contentShape(Rectangle()) }
                                .accessibilityHint("Opens the original")
                        } else {
                            CreditLine(credit: credit)
                        }
                    }
                    .foregroundStyle(.primary)
                    .padding(.bottom, -4)
                }
                Text(recipe.title)
                    .appFont(isShort ? .title : .largeTitle, weight: .heavy)
                    .tracking(-0.4)
                    .accessibilityAddTraits(.isHeader)
                    .reading(found?.isTitled == false)
                    .id(recipe.title)
                    .transition(.swap)
                if found == nil { tagChips(onPhoto: onPhoto) }
            }
            if isUnread, let importing {
                ImportStatus(play: importing, wayOut: found?.openSite.map { ("Open Site", $0) }, note: found?.canLeave == true ? "You can leave. This keeps going." : nil, isOnColor: onPhoto)
                    .transition(.swap)
            } else {
                statsRow(onPhoto: onPhoto).reading(found?.isReading == true)
                    .transition(.swap)
            }
            if previewSave == nil, ratingStyle == .stars || recipe.rating != nil {
                StarRatingView(rating: recipe.rating, emptyColor: onPhoto ? .white.opacity(0.6) : .secondary.opacity(0.5)) { value in
                    Haptic.tick.play()
                    Task { await library.setRating(recipe, value) }
                }
                    .environment(\.appAccent, onPhoto ? .white : pageAccent)
            }
            if let found {
                FoundSaveButton(slot: found, band: onPhoto ? pageColor : nil)
            } else if previewSave == nil {
                actionTiles(onPhoto: onPhoto)
            }
            if !recipe.summary.isEmpty, !isSummaryCovered {
                Text(recipe.summary).appFont(.callout).foregroundStyle(onPhoto ? AnyShapeStyle(Self.bandDetail) : AnyShapeStyle(.secondary)).reading(found?.isReading == true)
            }
        }
    }

    /// The softest white that still reads at small sizes on every band.
    static let bandDetail = Color.white.opacity(0.86)
    static let bandTile = Color.white.opacity(0.13)

    @ViewBuilder
    private func tagChips(onPhoto: Bool) -> some View {
        if previewSave != nil {
            if !recipe.tags.isEmpty {
                ChipFlow { ForEach(recipe.tags, id: \.self) { tagChip($0, onPhoto: onPhoto) } }
            }
        } else {
            ChipFlow {
                ForEach(recipe.tags, id: \.self) { tag in
                    NavigationLink { TagRecipesPage(tag: tag) } label: { tagChip(tag, onPhoto: onPhoto) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Shows recipes with this tag")
                        .contextMenu { Button("File Recipe…", systemImage: "tag") { editingTags = true } }
                }
                FileChips(recipe: recipe, onPhoto: onPhoto) { editingTags = true }
            }
        }
    }

    @ViewBuilder
    private func tagChip(_ tag: String, onPhoto: Bool) -> some View {
        let name = Text(CategoryTree.displayName(tag)).appFont(.footnote, weight: .medium)
        if onPhoto {
            name
                .padding(.horizontal, 12).padding(.vertical, 6)
                .overlay { Capsule().strokeBorder(.white.opacity(0.55)) }
                .contentShape(Capsule())
                .foregroundStyle(.white)
        } else {
            name.tagChip()
        }
    }

    @ViewBuilder
    private func statsRow(onPhoto: Bool) -> some View {
        let stats: [(String, String)] = [
            recipe.totalMinutes.map { ("Total Time", Self.duration($0)) },
            recipe.cookMinutes.map { ("Cook Time", Self.duration($0)) },
            scaled.servings.map { ("Servings", "\($0)") },
        ].compactMap { $0 }
        if !stats.isEmpty {
            let stacks = typeSize.isAccessibilitySize
            let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 0))
            layout {
                ForEach(stats.indices, id: \.self) { index in
                    if index > 0, !stacks { Divider().overlay(onPhoto ? .white.opacity(0.3) : .clear).frame(height: 34).padding(.horizontal, 14) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stats[index].0).appFont(.caption).foregroundStyle(onPhoto ? AnyShapeStyle(Self.bandDetail) : AnyShapeStyle(.secondary))
                        Text(stats[index].1).appFont(.title3, weight: .medium)
                    }
                    .accessibilityElement(children: .combine)
                }
                if !stacks { Spacer(minLength: 0) }
            }
        }
    }

    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    private func actionTiles(onPhoto: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return GlassEffectContainer(spacing: 10) {
            layout {
                if !recipe.isIdea {
                    tile("Cook", systemImage: "frying.pan", prominent: true, onPhoto: onPhoto) { cook.start(recipe, scale: scale, overItsPage: tintedHero && !reduceMotion) }
                        .disabled(recipe.steps.isEmpty)
                    tile("Groceries", systemImage: "checklist", onPhoto: onPhoto) { addingToGroceries = true }
                        .disabled(recipe.ingredients.isEmpty)
                }
                tile(recipe.wantToCook ? "Queued" : "Up Next", systemImage: recipe.wantToCook ? "checkmark.circle.fill" : "text.line.first.and.arrowtriangle.forward", onPhoto: onPhoto) {
                    Haptic.snap.play()
                    Task { await library.setQueued(recipe, !recipe.wantToCook) }
                }
                tile("Plan", systemImage: "calendar.badge.plus", onPhoto: onPhoto) { addingToCalendar = true }
            }
        }
    }

    private func tile(_ title: String, systemImage: String, prominent: Bool = false, onPhoto: Bool, action: @escaping () -> Void) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
        return Button(action: action) {
            layout {
                Image(systemName: systemImage).appFont(.title3)
                Text(title).appFont(.caption, weight: .medium)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .modifier(ActionTileSurface(prominent: prominent, band: onPhoto ? pageColor : nil))
        }
        .buttonStyle(.plain)
    }

    private var pageAccent: Color { pageTint ?? accent }

    private var ideaNote: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(found == nil ? "Just an idea so far" : "No written recipe yet", systemImage: found == nil ? "lightbulb" : "text.page.slash").appFont(.headline)
            Text(found == nil ? "Add ingredients and steps when you have a recipe for it, and this becomes a full recipe."
                 : "Save it, and we'll keep looking for the recipe in the video.")
                .foregroundStyle(.secondary)
            if previewSave == nil {
                if recipe.video != nil {
                    Button("Find the Recipe in This Video", systemImage: "sparkles") {
                        let play = ImportPlay(ImportProgressModel(), source: .video)
                        finding = play
                        Task { await VideoRecipeFinder.findRecipe(for: recipe, in: library, progress: play.progress.report) ? play.reads() : play.ends() }
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Theme.onAccent)
                    .disabled(isFindingRecipe)
                }
                Button("Add Ingredients and Steps", systemImage: "pencil") { editing = true }
                    .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.medium))
        .uncovered()
        // Fading out, it would show through the recipe that takes its place.
        .transition(.identity)
    }

    private var ingredientList: some View {
        section("Ingredients", trailing: { if previewSave == nil, !recipe.ingredients.isEmpty { ScaleMenu(scale: $scale, servings: scaled.servings) } }) {
            IngredientPage(recipe: scaled).reading(found?.isReading == true)
        }
    }

    private var steps: some View {
        section("Steps") {
            StepList(recipe: recipe, ingredients: scaled.ingredients, player: player, photoRequest: canAddStepPhotos ? $stepPhoto : nil)
                .padding(.top, 6)
                .reading(found?.isReading == true)
        }
    }

    private var canAddStepPhotos: Bool { previewSave == nil && library.isLoaded && !reservesArtwork }

    private func findTimestamps() {
        findingTimestamps = true
        Task {
            let count = await library.findTimestamps(for: recipe)
            findingTimestamps = false
            timestampMessage = count == 0
                ? "Couldn't match the steps to this video's captions."
                : "Found a timestamp for \(count) of \(recipe.steps.count) steps. Tap one to jump to that moment."
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        section(title, trailing: { EmptyView() }, content: content)
    }

    private func section<Trailing: View, Content: View>(
        _ title: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                SectionHeader(title: title)
                trailing()
            }
            .uncovered()
            content()
        }
    }
}

/// The steps, each with the ingredients it uses, its place in the video and its photo.
private struct StepList: View {
    @Environment(\.accentInk) private var ink
    @Environment(\.spine) private var spine
    @Environment(\.dynamicTypeSize) private var typeSize
    let recipe: Recipe
    /// At the size being made, where the recipe's own are as written.
    let ingredients: [String]
    let player: VideoPlayerController
    /// Nil for a recipe that isn't yours to change.
    let photoRequest: Binding<StepPhotoRequest?>?

    var body: some View {
        let line = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        VStack(alignment: .leading, spacing: spine.stepSpacing) {
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, text in
                StepLine(number: index + 1, text: text) {
                    line {
                        StepIngredients(step: text, ingredients: ingredients)
                        if recipe.video != nil, let seconds = recipe.timestamp(forStep: index) {
                            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                            playButton(from: seconds)
                        }
                    }
                    if let imageID = recipe.stepImage(forStep: index) { StepImageView(id: imageID).frame(maxHeight: spine.photoHeight).padding(.top, 8) }
                }
                .stepPhotoActions(recipe, step: index, request: photoRequest)
            }
        }
    }

    private func playButton(from seconds: Int) -> some View {
        Button { player.play(from: seconds) } label: {
            Label(Recipe.clock(seconds), systemImage: "play.fill")
                .appFont(.subheadline, weight: .semibold).monospacedDigit()
                .foregroundStyle(ink)
                .padding(.vertical, 13)
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -13)
        .fixedSize()
        .accessibilityLabel("Play from \(Recipe.clock(seconds))")
    }
}

struct AddToCalendarSheet: View {
    @EnvironmentObject private var library: RecipeLibrary
    @SheetDismiss private var dismiss
    private let title: String
    private let add: @MainActor (RecipeLibrary, Date, Meal) async -> Void

    init(title: String, add: @escaping @MainActor (Date, Meal) async -> Void) {
        self.title = title
        self.add = { await add($1, $2) }
    }

    init(recipe: Recipe) {
        title = "Add to Plan"
        add = { await $0.plan(recipe, on: $1, meal: $2) }
    }

    init(text: String) {
        title = "Plan “\(text)”"
        add = { await $0.plan(text: text, on: $1, meal: $2) }
    }

    init(note: UpNextNote) {
        title = "Plan “\(note.title)”"
        add = { await $0.plan(note, on: $1, meal: $2) }
    }

    @State private var day = Date()
    @State private var meal = AppSettings.defaultMeal()

    var body: some View {
        NavigationStack {
            ThemedForm {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                Picker("Meal", selection: $meal) {
                    ForEach(Meal.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
            }
            .formStyle(.grouped)
            .panelTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmButton(title: "Add") {
                        Haptic.drop.play()
                        Task { await add(library, day, meal) }
                        dismiss()
                    }
                }
            }
        }
        #if os(macOS)
        .sheetFrame(minWidth: 380, minHeight: 240)
        #endif
    }
}

/// Flat on a photo or a band of color, which glass turns muddy, and glass on a plain page.
private struct ActionTileSurface: ViewModifier {
    @Environment(\.appAccent) private var accent
    @Environment(\.onAccent) private var onAccent
    let prominent: Bool
    let band: RecipeColor?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
        if let band {
            content
                .foregroundStyle(prominent ? band.onBright.color : .white)
                .background(prominent ? band.bright.color : RecipeDetailView.bandTile, in: shape)
                .contentShape(shape)
        } else if prominent {
            content
                .foregroundStyle(onAccent)
                .glassEffect(.regular.tint(accent).interactive(), in: shape)
        } else {
            content
                .background(.well, in: shape)
                .contentShape(shape)
        }
    }
}

/// The two columns of a wide recipe page, shared by the hero and the recipe under it so their edges line up.
struct EditorialGrid {
    let isShort: Bool
    let insets: EdgeInsets
    /// Edge to edge, past the safe area.
    let pageWidth: CGFloat
    let margin: CGFloat
    let gutter: CGFloat
    let sideWidth: CGFloat
    let contentWidth: CGFloat
    /// From the safe area's leading edge.
    let headerLeading: CGFloat

    init(size: CGSize, insets: EdgeInsets) {
        self.insets = insets
        pageWidth = size.width + insets.leading + insets.trailing
        isShort = Self.isShort(size)
        margin = isShort ? 20 : 40
        gutter = isShort ? 24 : 40
        contentWidth = min(1160, size.width - 2 * margin)
        sideWidth = min(420, max(isShort ? 240 : 290, contentWidth * 0.38))
        headerLeading = (size.width - contentWidth) / 2 + sideWidth + gutter
    }

    /// A phone on its side: too short for a photo above the title.
    static func isShort(_ size: CGSize) -> Bool { size.height < 500 && size.width >= 560 }
}

private extension View {
    func trackingVideoScroll(_ scrolled: Binding<CGFloat>, position: Binding<ScrollPosition>, active: Bool) -> some View {
        scrollPosition(position)
        .onScrollGeometryChange(for: CGFloat.self) { [active] geometry in
            active ? max(0, geometry.contentOffset.y + geometry.contentInsets.top) : 0
        } action: { _, value in
            scrolled.wrappedValue = value
        }
    }
}

/// The photo at the top of the page, which runs up behind the navigation bar.
/// Scrolling moves it at half speed, so what's left in view stays centered as the page covers it;
/// pulling past the top grows it from its bottom edge, cropping the sides, so no gap opens above.
/// It reads its place in the scroll view as it's drawn, so it keeps up with a bounce frame by frame.
private struct PhotoBanner<Artwork: View>: View {
    let height: CGFloat
    @ViewBuilder let artwork: Artwork

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                artwork
                    .visualEffect { content, proxy in
                        let pulled = proxy.frame(in: .scrollView(axis: .vertical)).minY
                        return content
                            .scaleEffect(pulled > 0 ? 1 + pulled / proxy.size.height : 1, anchor: .bottom)
                            .offset(y: pulled < 0 ? -pulled / 2 : 0)
                    }
            }
            .mask(alignment: .bottom) { Rectangle().frame(height: 10_000) }
    }
}

/// Every recipe with a tag, opened from a tag on a recipe page; a recipe tapped here opens on top.
struct TagRecipesPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    let tag: String
    @State private var collection: RecipeCollection
    @State private var selection: Recipe.ID?

    init(tag: String) {
        self.tag = tag
        _collection = State(initialValue: .category(tag))
    }

    var body: some View {
        RecipeListView(collection: $collection, selection: $selection)
            .navigationDestination(item: $selection) { id in
                if let recipe = library.recipe(id: id) { RecipeDetailView(recipe: recipe).id(id) }
            }
    }
}
