import Network
import RecipeKit
import SwiftUI

/// The Kitchen before it has a recipe: reading them, waiting for iCloud, or nothing saved yet.
struct KitchenStart: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.addRecipe) private var addRecipe
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.appearance) private var appearance
    @State private var isOffline = false
    /// The page links someone shows, where there's no sidebar.
    let pages: [HomeSection]
    let margin: CGFloat
    let refresh: () async -> Void

    var body: some View {
        if !library.isLoaded, library.errorMessage != nil {
            EmptyLibraryView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !library.isLoaded || library.waitingCount > 0 {
            KitchenLoading(message: waitingLine, load: isOffline ? nil : library.countedLoad, pages: pages, margin: margin)
                .fruitRefreshable { await refresh() }
                .task { for await path in NWPathMonitor() { isOffline = path.status == .unsatisfied } }
        } else {
            GeometryReader { space in first(space) }.fruitRefreshable(fruit: .watermelon) { await refresh() }
        }
    }

    private var waitingLine: String? {
        let count = library.isLoaded ? library.waitingCount : library.isFirstRead ? library.loadProgress?.total ?? 0 : 0
        guard count > 0 else { return nil }
        let recipes = RecipesHomeView.countText(count)
        if isOffline { return "\(recipes) \(count == 1 ? "is" : "are") in iCloud. They’ll show up when you’re back online." }
        if let progress = library.loadProgress, progress.done > 0 { return "\(progress.done) of \(recipes) from iCloud." }
        return "\(recipes) \(count == 1 ? "is" : "are") coming from iCloud."
    }

    private func first(_ space: GeometryProxy) -> some View {
        let look = DishLook(food: .egg, scheme: scheme)
        let isShort = space.size.height + space.safeAreaInsets.top + space.safeAreaInsets.bottom < 500 && space.size.width >= 560 && !typeSize.isAccessibilitySize
        let fold = space.verticalFold
        let canvas = appearance.canvas.map(AnyShapeStyle.init) ?? AnyShapeStyle(.background)
        return Group {
            if isShort || fold != nil {
                let height = space.size.height + space.safeAreaInsets.top + space.safeAreaInsets.bottom
                let side = fold.map { $0.minX + space.safeAreaInsets.leading } ?? (space.size.width + space.safeAreaInsets.leading + space.safeAreaInsets.trailing) * 0.43
                HStack(spacing: 0) {
                    ScrollView { band(look, .side(height: height), space) }.scrollBounceBehavior(.basedOnSize).frame(width: side).background(look.band)
                    Color.clear.frame(width: fold?.width ?? 0)
                    ScrollView {
                        rest.padding(.top, max(space.safeAreaInsets.top, 20)).padding(.bottom, space.safeAreaInsets.bottom + 12).padding(.trailing, space.safeAreaInsets.trailing)
                    }
                }
                .ignoresSafeArea()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        band(look, space.size.width >= 700 ? .wide(height: 340) : .tall, space)
                        rest
                            .padding(.top, KitchenSpace.top)
                            .padding(.bottom, KitchenSpace.section)
                            .padding(.trailing, space.safeAreaInsets.trailing)
                            .background(canvas, in: UnevenRoundedRectangle(topLeadingRadius: Radius.page, topTrailingRadius: Radius.page, style: .continuous))
                            .padding(.top, -Radius.page)
                    }
                }
                .ignoresSafeArea(edges: [.top, .trailing])
            }
        }
        .scrollEdgeEffectHidden(true, for: .top)
        #if os(iOS)
        .toolbarColorScheme(isShort || fold != nil ? nil : .dark, for: .navigationBar)
        #endif
    }

    private func band(_ look: DishLook, _ style: NextMealView.Style, _ space: GeometryProxy) -> some View {
        let insets = EdgeInsets(top: space.safeAreaInsets.top, leading: space.safeAreaInsets.leading, bottom: space.safeAreaInsets.bottom, trailing: style.isSide ? 0 : space.safeAreaInsets.trailing)
        return KitchenBand(style: style, look: look, insets: insets, margin: margin) {
            VStack(alignment: .leading, spacing: 6) {
                DishTitle("Add your first recipe", isCompact: style.isShort).accessibilityAddTraits(.isHeader)
                Text("From a website, a video, or a page in a cookbook.").appFont(.body)
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    Button { addRecipe.pasteLink() } label: { BandButton(title: "Paste a Link", symbol: "link", look: look, isMain: true) }
                    Button { addRecipe.scan() } label: { BandButton(title: "Scan", look: look, isMain: false) }
                }
                .buttonStyle(PressStyle())
                .padding(.top, 10)
            }
            .foregroundStyle(look.label)
            .frame(maxWidth: style.isWide ? 520 : .infinity, alignment: .leading)
        } photo: { EmptyView() }
    }

    private var rest: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.section) {
            if !pages.isEmpty { KitchenPages(pages: pages, margin: margin) }
            SampleRecipes(margin: margin)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The Kitchen's own shape while there's nothing to put in it, with the week's real days.
private struct KitchenLoading: View {
    @Environment(\.referenceDate) private var referenceDate
    @Environment(\.dynamicTypeSize) private var typeSize
    let message: String?
    let load: LoadProgress?
    let pages: [HomeSection]
    let margin: CGFloat

    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: referenceDate ?? Date())
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        GeometryReader { space in
            let height = space.size.height + space.safeAreaInsets.top + space.safeAreaInsets.bottom
            let width = space.size.width + space.safeAreaInsets.leading + space.safeAreaInsets.trailing
            let fold = space.verticalFold
            if fold != nil || (height < 500 && space.size.width >= 560 && !typeSize.isAccessibilitySize) {
                HStack(alignment: .top, spacing: fold?.width ?? 0) {
                    top(height: height, leading: space.safeAreaInsets.leading).frame(width: fold.map { $0.minX + space.safeAreaInsets.leading } ?? width * 0.43)
                    rest.padding(.top, space.safeAreaInsets.top + 8).padding(.trailing, space.safeAreaInsets.trailing)
                }
                .ignoresSafeArea()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: KitchenSpace.top) {
                        top(height: 434, trailing: space.safeAreaInsets.trailing)
                        rest.padding(.trailing, space.safeAreaInsets.trailing)
                    }
                }
                .ignoresSafeArea(edges: [.top, .trailing])
            }
        }
        .scrollEdgeEffectHidden(true, for: .top)
        .environment(\.holdsShimmer, load != nil)
    }

    private var rest: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.section) {
            // These work before the recipes are here, and iCloud can take minutes.
            if !pages.isEmpty { KitchenPages(pages: pages, margin: margin) }
            week
        }
    }

    private func top(height: CGFloat, leading: CGFloat = 0, trailing: CGFloat = 0) -> some View {
        ZStack(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                // The carrot stands where these would.
                if load == nil {
                    ForEach([90.0, 260, 190], id: \.self) { width in
                        Capsule().fill(.well).frame(maxWidth: width, minHeight: width == 260 ? 32 : 18, maxHeight: width == 260 ? 32 : 18)
                    }
                }
                if message != nil { Color.clear.frame(height: 40) }
            }
            .padding(margin)
            .padding(.leading, leading)
            .padding(.trailing, trailing)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(.well)
            .loadingPlaceholder()
            .accessibilityHidden(message != nil)
            if let message {
                VStack(alignment: .leading, spacing: 12) {
                    if let load { CarrotCount(done: load.done, total: load.total) }
                    Text(message).appFont(.headline).monospacedDigit().contentTransition(.numericText()).fixedSize(horizontal: false, vertical: true)
                }
                .padding(margin).padding(.leading, leading).padding(.trailing, trailing)
            }
        }
        .frame(minHeight: height)
    }

    private var week: some View {
        PlanColumns(count: 7, gap: 6, margin: margin) {
            ForEach(Array(days.enumerated()), id: \.element) { column, day in
                VStack(spacing: 6) {
                    Text(day, format: .dateTime.weekday(.narrow)).appFont(.caption, weight: .semibold).foregroundStyle(.secondary)
                    Text(day, format: .dateTime.day()).appFont(.body, weight: .bold).minimumScaleFactor(0.6).lineLimit(1)
                    RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.well).frame(height: 104).loadingPlaceholder()
                }
                .planColumns(column...column)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Four recipes to try, the same ones a new person is offered at the start.
struct SampleRecipe: Identifiable {
    let name: String
    let source: String
    let minutes: Int
    let link: URL
    /// The source's own picture has words across it.
    var photo: URL?
    let food: Food

    var id: URL { link }
    var isVideo: Bool { photo != nil }

    static let all: [SampleRecipe] = [
        .init(name: "Easy Pancakes", source: "BBC Good Food", minutes: 30, link: URL(string: "https://www.bbcgoodfood.com/recipes/easy-pancakes")!, food: .pancakes),
        .init(name: "Chicken Piccata", source: "Skinnytaste", minutes: 20, link: URL(string: "https://www.skinnytaste.com/chicken-piccata/")!, food: .lemon),
        .init(name: "Spaghetti Aglio e Olio", source: "Allrecipes", minutes: 25, link: URL(string: "https://www.allrecipes.com/recipe/222000/spaghetti-aglio-e-olio/")!, food: .garlic),
        .init(name: "Banana Bread", source: "The Cooking Foodie", minutes: 70, link: URL(string: "https://www.youtube.com/watch?v=h6JnvU9qAL8")!,
              photo: URL(string: "https://i.ytimg.com/vi/h6JnvU9qAL8/maxres3.jpg")!, food: .cake),
    ]
}

private struct SampleRecipes: View {
    @Environment(\.addRecipe) private var addRecipe
    @Environment(\.referenceDate) private var referenceDate
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var photos: [URL: SamplePhotos.Photo] = SamplePhotos.loaded
    let margin: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: "Recipes to Try").padding(.horizontal, margin)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(SampleRecipe.all) { sample in
                        Button { addRecipe.importSample(sample, photos[sample.id]?.data) } label: { card(sample) }.buttonStyle(PressStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .scrollClipDisabled()
        }
        // A fixed date means a staged page, which mustn't go online.
        .task { if referenceDate == nil { await load() } }
    }

    private func load() async {
        await withTaskGroup(of: (URL, SamplePhotos.Photo).self) { group in
            for sample in SampleRecipe.all where photos[sample.id]?.image == nil { group.addTask { (sample.id, await SamplePhotos.load(sample)) } }
            for await (id, photo) in group { withAnimation(Motion.settle) { photos[id] = photo } }
        }
    }

    private func card(_ sample: SampleRecipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image = photos[sample.id]?.image {
                        Image(decorative: image, scale: 1).resizable().scaledToFill()
                    } else if photos[sample.id] == nil, referenceDate == nil {
                        Rectangle().fill(.well).loadingPlaceholder()
                    } else {
                        PaperPicture(food: sample.food)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    if sample.isVideo {
                        Image(systemName: "play.fill").font(.footnote).foregroundStyle(.white).frame(width: 28, height: 28).background(.black.opacity(0.5), in: Circle()).padding(8)
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(sample.name).appFont(.subheadline, weight: .semibold).lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                Text(sample.source).appFont(.footnote).foregroundStyle(.secondary).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                Text(NextMeal.duration(sample.minutes)).appFont(.footnote).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
        }
        .frame(width: typeSize.isAccessibilitySize ? 240 : 144)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sample.name), \(sample.isVideo ? "video from " : "")\(sample.source), \(NextMeal.duration(sample.minutes))")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Imports this recipe")
        .lands(once: "sample.\(sample.id)", tilt: -3)
    }
}

@MainActor
private enum SamplePhotos {
    struct Photo: @unchecked Sendable {
        var image: CGImage?
        var data: Data?
    }

    static var loaded: [URL: Photo] = [:]

    /// Without a photo it stays on paper, and the next visit tries again.
    static func load(_ sample: SampleRecipe) async -> Photo {
        let data: Data? = if let photo = sample.photo {
            try? await URLSession.shared.data(from: photo).0
        } else {
            try? await RecipeImporter.importResult(from: sample.link).imageData
        }
        let photo = await Task.detached { Photo(image: data.flatMap { RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: 600) }, data: data) }.value
        if photo.image != nil { loaded[sample.id] = photo }
        return photo
    }
}

/// Ways to add a recipe that a page can offer as its own buttons.
struct AddRecipeAction {
    var pasteLink: () -> Void = {}
    var scan: () -> Void = {}
    var importSample: (SampleRecipe, Data?) -> Void = { _, _ in }
}

extension EnvironmentValues {
    @Entry var addRecipe = AddRecipeAction()
}
