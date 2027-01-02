import RecipeKit
import SwiftUI

/// Who made it, on every recipe that isn't yours: a mark, the name, and how old it is or how long it takes.
struct CreditLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let credit: FoundCredit
    var detail: String?
    /// An arrow, when the line opens the maker's page.
    var opens = false

    var body: some View {
        let stacks = typeSize.isAccessibilitySize
        HStack(alignment: stacks ? .firstTextBaseline : .center, spacing: 7) {
            CreditMark(credit: credit)
            let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 7))
            layout {
                HStack(spacing: 4) {
                    Text(credit.name).fontWeight(.semibold).lineLimit(1)
                    if opens { Image(systemName: "arrow.up.right").imageScale(.small).fontWeight(.semibold) }
                }
                if let detail { Text(detail).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1) }
            }
        }
        .appFont(.subheadline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["By \(credit.name)", detail].compactMap { $0 }.joined(separator: ", "))
    }
}

struct CreditMark: View {
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 20
    let credit: FoundCredit
    var scale: CGFloat = 1

    var body: some View {
        Group {
            switch credit.kind {
            case .site: Text(initial).font(.system(size: size * scale * 0.55, weight: .bold, design: .serif))
            case .channel: Image(systemName: "play.fill").font(.system(size: size * scale * 0.42))
            case .cookbook: Image(systemName: "book.fill").font(.system(size: size * scale * 0.45))
            case .web: Image(systemName: "globe").font(.system(size: size * scale * 0.55))
            }
        }
        .frame(width: size * scale, height: size * scale)
        .background(Color.primary.opacity(scheme == .dark ? 0.18 : 0.09), in: Circle())
        .accessibilityHidden(true)
    }

    private var initial: String {
        let name = credit.name.lowercased().hasPrefix("the ") ? String(credit.name.dropFirst(4)) : credit.name
        return name.first(where: \.isLetter).map { String($0).uppercased() } ?? "#"
    }
}

/// The plus on a found recipe. Once it's yours it's a check, and opens your copy.
struct SaveButton: View {
    private let finds = Finds()
    @Environment(\.dynamicTypeSize) private var typeSize
    let found: FoundRecipe
    var onPhoto = false
    @State private var planning = false

    var body: some View {
        let state = finds.state(of: found)
        Group {
            if case .saved = state {
                NavigationLink { FoundRecipePage(found: found) } label: { label(isSaved: true) }
                    .accessibilityLabel("In My Recipes")
                    .accessibilityHint("Opens your copy")
            } else {
                Menu { FoundActions(found: found, planning: $planning) } label: { label(isSaved: state == .saving) } primaryAction: { finds.save(found) }
                    .menuIndicator(.hidden)
                    .accessibilityLabel("Save to My Recipes")
                    .disabled(state == .saving)
            }
        }
        .buttonStyle(.plain)
        .haptic(.done, trigger: state) { $0 == .idle && $1 == .saving }
        .animation(Motion.place, value: state)
        .panel(isPresented: $planning) { PlanFoundSheet(found: found) }
        .accessibilityIdentifier("found.save.\(found.title)")
    }

    @ViewBuilder
    private func label(isSaved: Bool) -> some View {
        let symbol = Image(systemName: isSaved ? "checkmark" : "plus")
            .contentTransition(.symbolEffect(.replace))
            .fontWeight(.semibold)
            .foregroundStyle(isSaved && !onPhoto ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        if typeSize.isAccessibilitySize, !onPhoto {
            HStack(spacing: 8) {
                symbol
                Text(isSaved ? "Saved" : "Save").fontWeight(.semibold)
            }
            .appFont(.body)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.well, in: Capsule())
            .contentShape(Capsule())
        } else if onPhoto {
            symbol.font(.system(size: 17)).frame(width: 44, height: 44).glassEffect(.regular.interactive(), in: Circle()).contentShape(Circle())
        } else {
            symbol
                .font(.system(size: 17))
                .frame(width: 44, height: 44)
                .background { if !isSaved { Circle().fill(.well) } }
                .contentShape(Circle())
        }
    }
}

/// What a found recipe's menu offers. Up Next and the plan save it too.
struct FoundActions: View {
    private let finds = Finds()
    @EnvironmentObject private var loader: FeedLoader
    let found: FoundRecipe
    @Binding var planning: Bool

    var body: some View {
        if finds.state(of: found) == .idle {
            Button("Save to My Recipes", systemImage: "plus") { finds.save(found) }
        }
        Button("Add to Up Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
            Haptic.snap.play()
            finds.queue(found)
        }
        Button("Add to Plan", systemImage: "calendar.badge.plus") { planning = true }
        if let address = found.address {
            Divider()
            Link(destination: address) { Label("Open on \(found.credit.kind == .cookbook ? FoundCredit.host(of: address) : found.credit.name)", systemImage: "arrow.up.right") }
            ShareLink(item: address) { Label("Share", systemImage: "square.and.arrow.up") }
        }
        if case .post(let entry) = found.origin {
            if loader.isViewed(entry) {
                Button("Mark as New", systemImage: "circle") { loader.markNew([entry.id]) }
            } else {
                Button("Mark as Viewed", systemImage: "checkmark.circle") { loader.markViewed([entry.id]) }
            }
        }
    }
}

struct PlanFoundSheet: View {
    private let finds = Finds()
    let found: FoundRecipe

    var body: some View {
        AddToCalendarSheet(title: "Add to Plan") { [finds] day, meal in await finds.plan(found, on: day, meal: meal) }
    }
}

/// A found recipe's photo, or its food on paper when it has none.
struct FoundPhoto: View {
    @EnvironmentObject private var discover: DiscoverController
    let found: FoundRecipe
    @State private var preview: URL?

    var body: some View {
        Group {
            if case .cookbook(let source, let id) = found.origin {
                if let catalog = discover.catalog(for: source), catalog.library.hasImage(id), let recipe = catalog.library.recipe(id: id) {
                    RecipeImageView(recipe: recipe).environmentObject(catalog.library)
                } else {
                    paper
                }
            } else if let url = found.imageURL ?? preview {
                FeedPhoto(url: url) { paper }
            } else {
                paper
            }
        }
        .task(id: found.id) {
            guard case .web(let url) = found.origin, found.imageURL == nil, !found.isVideo else { return }
            preview = await OnlineResultPreviews.shared.preview(for: url)?.imageURL
        }
    }

    private var paper: some View {
        let food = FoodMatcher.match(Recipe(id: found.zoomID, title: found.title))
        return PaperPicture(food: food, angle: Food.tilt(for: found.zoomID))
    }
}

extension FoundRecipe {
    /// Beside the maker's name: how old a post is, or how long a recipe takes.
    func detail(now: Date = Date(), long: Bool = false) -> String? {
        if let published {
            guard now.timeIntervalSince(published) >= 60 else { return long ? "Just now" : "now" }
            let text = now.formatted(Date.AnchoredRelativeFormatStyle(anchor: published, presentation: .numeric, unitsStyle: long ? .wide : .narrow))
            return long ? text : text.replacingOccurrences(of: " ago", with: "")
        }
        return minutes.map(RecipeDetailView.duration)
    }

    func spoken(isSaved: Bool) -> String {
        [title, "by \(credit.name)", detail(long: true), isSaved ? "saved" : "not saved"].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The newest recipe on the page: its photo first and large.
struct FoundLead: View {
    @Environment(\.referenceDate) private var referenceDate
    @EnvironmentObject private var loader: FeedLoader
    let found: FoundRecipe
    var ratio: CGFloat = 3 / 2
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FoundLink(found: found) {
                Color.clear.aspectRatio(ratio, contentMode: .fit)
                    .overlay { FoundPhoto(found: found) }
                    .overlay(alignment: .bottomTrailing) { DurationBadge(duration: found.duration).padding(10) }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                    .recipeZoomSource(found.zoomID, in: "foundLead", cornerRadius: Radius.large)
            }
            .accessibilityHidden(true)
            let stacks = typeSize.isAccessibilitySize
            let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                FoundLink(found: found) {
                    VStack(alignment: .leading, spacing: 4) {
                        CreditLine(credit: found.credit, detail: found.detail(now: referenceDate ?? Date(), long: stacks))
                        Text(found.title)
                            .appFont(.title2, weight: loader.isViewed(found) ? .regular : .heavy)
                            .lineLimit(stacks ? 4 : 2)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                SaveButton(found: found)
            }
        }
        .foundActions(found, swipes: true)
        .lands(once: "found.\(found.id)", tilt: -2)
    }
}

/// A found recipe filling the screen, its words under the photo.
struct FoundPoster: View {
    @Environment(\.referenceDate) private var referenceDate
    let found: FoundRecipe

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FoundLink(found: found) {
                Color.clear
                    .overlay { FoundPhoto(found: found) }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                    .recipeZoomSource(found.zoomID, in: "foundPoster", cornerRadius: Radius.large)
            }
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 12) {
                FoundLink(found: found) {
                    VStack(alignment: .leading, spacing: 4) {
                        CreditLine(credit: found.credit, detail: found.detail(now: referenceDate ?? Date()))
                        Text(found.title).appFont(.title2, weight: .heavy).lineLimit(3).multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                SaveButton(found: found)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .foundActions(found, swipes: false)
    }
}

/// A found recipe in a list: a square photo, who made it, its whole title and the plus.
struct FoundRow: View {
    @Environment(\.referenceDate) private var referenceDate
    @EnvironmentObject private var loader: FeedLoader
    @Environment(\.dynamicTypeSize) private var typeSize
    let found: FoundRecipe
    /// Off under a heading that already names the maker.
    var showsCredit = true
    var swipes = true

    var body: some View {
        let stacks = typeSize.isAccessibilitySize
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            FoundLink(found: found) {
                HStack(spacing: 12) {
                    FoundPhoto(found: found)
                        .frame(width: 76, height: 76)
                        .overlay(alignment: .bottomTrailing) { DurationBadge(duration: found.duration).padding(4) }
                        .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                        .recipeZoomSource(found.zoomID, in: "foundRow", cornerRadius: Radius.small)
                    VStack(alignment: .leading, spacing: 3) {
                        if showsCredit { CreditLine(credit: found.credit, detail: found.detail(now: referenceDate ?? Date(), long: stacks)) }
                        Text(found.title)
                            .appFont(.body, weight: loader.isViewed(found) ? .regular : .bold)
                            .lineLimit(stacks ? 5 : 3)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if !showsCredit, let detail = found.detail(now: referenceDate ?? Date(), long: stacks) {
                            Text(detail).appFont(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            SaveButton(found: found)
        }
        .padding(.vertical, 8)
        .foundActions(found, swipes: swipes)
        .slidesIn(once: "found.\(found.id)")
    }
}

/// An earlier post in the grid.
struct FoundCell: View {
    @EnvironmentObject private var loader: FeedLoader
    let found: FoundRecipe

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FoundLink(found: found) {
                Color.clear.aspectRatio(4 / 3, contentMode: .fit)
                    .overlay { FoundPhoto(found: found) }
                    .overlay(alignment: .topTrailing) { DurationBadge(duration: found.duration).padding(8) }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    .recipeZoomSource(found.zoomID, in: "foundCell", cornerRadius: Radius.medium)
            }
            .accessibilityHidden(true)
            .overlay(alignment: .bottomTrailing) { SaveButton(found: found, onPhoto: true).padding(8) }
            FoundLink(found: found) {
                VStack(alignment: .leading, spacing: 3) {
                    CreditLine(credit: found.credit)
                    Text(found.title)
                        .appFont(.body, weight: loader.isViewed(found) ? .regular : .bold)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foundActions(found, swipes: false)
        .lands(once: "found.\(found.id)", tilt: -3)
    }
}

/// Opens a found recipe; read out as one item, apart from the plus beside it.
private struct FoundLink<Label: View>: View {
    private let finds = Finds()
    let found: FoundRecipe
    @ViewBuilder let label: () -> Label

    init(found: FoundRecipe, @ViewBuilder label: @escaping () -> Label) {
        self.found = found
        self.label = label
    }

    var body: some View {
        NavigationLink { FoundRecipePage(found: found) } label: { label().contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(found.spoken(isSaved: finds.recipe(for: found) != nil))
            .accessibilityAddTraits(.isButton)
    }
}

private struct DurationBadge: View {
    let duration: String?

    var body: some View {
        if let duration {
            Text(duration)
                .appFont(.caption, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }
}

extension FeedLoader {
    func isViewed(_ found: FoundRecipe) -> Bool {
        if case .post(let entry) = found.origin { isViewed(entry) } else { false }
    }
}

extension FeedEntry {
    /// Stand-in post whose title gives a loading row its shape.
    static func placeholder(_ index: Int) -> FeedEntry {
        FeedEntry(title: index.isMultiple(of: 2) ? "A recipe title that wraps onto two lines" : "A shorter recipe title",
                  link: URL(string: "https://example.com/\(index)")!, published: .now)
    }
}

/// Rows that are still loading, the height of the real ones.
struct FoundRowsSkeleton: View {
    var count = 3

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous).fill(.well).frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(.well).frame(width: 120, height: 12)
                        Capsule().fill(.well).frame(maxWidth: index.isMultiple(of: 2) ? .infinity : 190).frame(height: 16)
                    }
                    Spacer(minLength: 44)
                }
                .padding(.vertical, 8)
            }
        }
        .loadingPlaceholder()
        .allowsHitTesting(false)
    }
}

extension FeedPhoto where Blank == BlankPhoto {
    init(url: URL?) { self.init(url: url) { BlankPhoto() } }
}

struct BlankPhoto: View {
    var body: some View { Rectangle().fill(.well) }
}
