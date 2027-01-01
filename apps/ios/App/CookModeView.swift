import RecipeKit
import SwiftUI
#if os(iOS)
import UIKit
#endif

struct CookModeView: View {
    @Environment(\.appAccent) private var accent
    @Environment(\.appFontFamily) private var fontFamily
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var session: CookSession
    @EnvironmentObject private var timers: TimerCenter
    @Environment(\.dismiss) private var dismiss

    @State private var showingIngredients = false

    private var recipe: Recipe? { library.recipe(id: session.current)?.scaled(by: session.scale) }

    private static let margin: CGFloat = 20
    #if os(macOS)
    private static let wideWidth: CGFloat = 740
    #else
    private static let wideWidth: CGFloat = 860
    #endif
    /// Room at the bottom of a step so its last line can scroll clear of the floating buttons.
    private static let floatingControlsClearance: CGFloat = 96
    private static let timerScheme = "recipes-timer"

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let wide = geometry.size.width >= Self.wideWidth
                let phone = geometry.size.width < 500
                let short = geometry.size.height < 500
                let fold = geometry.verticalFold
                Group {
                    if let recipe {
                        if wide || fold != nil {
                            HStack(spacing: 0) {
                                IngredientChecklist(recipe: recipe)
                                    .contentMargins(.bottom, timers.timers.isEmpty ? 0 : Self.floatingControlsClearance, for: .scrollContent)
                                    .frame(width: fold?.minX ?? min(340, geometry.size.width * 0.32))
                                    #if os(iOS)
                                    .background { CookbookPaper(spine: .trailing) }
                                    #endif
                                if let fold {
                                    #if os(iOS)
                                    CookbookPaper(spine: nil).frame(width: fold.width)
                                    #else
                                    Color.clear.frame(width: fold.width)
                                    #endif
                                } else {
                                    Divider()
                                }
                                stepContent(recipe, fontSize: short ? 28 : 36)
                            }
                        } else {
                            stepContent(recipe, fontSize: phone ? 28 : 36)
                        }
                    } else {
                        EmptyStateView(symbol: "frying.pan", title: "Nothing to cook", message: "Start cooking from a recipe's page.")
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let recipe, let video = recipe.video {
                        CookVideo(recipe: recipe, video: video, step: stepIndex(recipe), width: phone ? 168 : 260)
                            .id(recipe.id)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let recipe { controls(recipe, wide: wide) }
                }
                #if os(iOS)
                .toolbar { toolbarContent }
                #endif
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            // A Mac sheet's toolbar drops the title and all but one trailing button, so these are drawn here.
            .safeAreaInset(edge: .top, spacing: 0) { titleView.frame(maxWidth: .infinity).padding(.vertical, 12) }
            .safeAreaInset(edge: .bottom, spacing: 0) { stepBar }
            #endif
        }
        .background(.background)
        .themedCanvas()
        .keepsScreenAwake()
        .sheet(isPresented: $showingIngredients) {
            if let recipe { IngredientsSheet(recipe: recipe) }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 600)
        #endif
    }

    #if os(macOS)
    private var stepBar: some View {
        HStack {
            Button("Close") { session.isPresented = false }
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close Cook Mode")
            Spacer()
            if let recipe, recipe.steps.count > 1 {
                let step = stepIndex(recipe), count = recipe.steps.count
                // A key press can run an action from an earlier render, so these read the step when pressed.
                Button("Previous Step") { move(recipe, to: stepIndex(recipe) - 1, count: count) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(step == 0)
                Button("Next Step") { move(recipe, to: stepIndex(recipe) + 1, count: count) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .buttonStyle(.borderedProminent)
                    .disabled(step == count - 1)
            }
        }
        .controlSize(.large)
        .padding(Self.margin)
        .overlay(alignment: .top) { Divider() }
    }
    #endif

    #if os(iOS)
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { session.isPresented = false }
                .accessibilityLabel("Close Cook Mode")
        }
        ToolbarItem(placement: .principal) { titleView }
    }
    #endif

    private var titleView: some View {
        VStack(spacing: 2) {
            Text(recipe?.title ?? "Cook Mode").appFont(.headline).lineLimit(1)
            if let recipe, recipe.steps.count > 1 {
                StepDots(count: recipe.steps.count, index: stepIndex(recipe)) { move(recipe, to: $0, count: recipe.steps.count) }
            }
        }
    }

    private func stepIndex(_ recipe: Recipe) -> Int {
        min(session.stepIndex[recipe.id] ?? 0, max(recipe.steps.count - 1, 0))
    }

    private func stepContent(_ recipe: Recipe, fontSize: CGFloat) -> some View {
        let steps = recipe.steps
        return Group {
            if steps.isEmpty {
                EmptyStateView(symbol: "list.number", title: "No steps")
            } else {
                #if os(iOS)
                PageCurl(count: steps.count, index: Binding(get: { stepIndex(recipe) }, set: { move(recipe, to: $0, count: steps.count) })) { index in
                    // Each page is hosted by UIKit, so it doesn't inherit this view's environment.
                    stepPage(recipe, index: index, fontSize: fontSize)
                        .overlay(alignment: .bottom) { pageNumber(index + 1) }
                        .background { CookbookPaper() }
                        .environmentObject(library)
                        .environmentObject(timers)
                        .appTheme()
                }
                .ignoresSafeArea(edges: [.top, .bottom, .trailing])
                .id(recipe.id)
                #else
                stepPage(recipe, index: stepIndex(recipe), fontSize: fontSize)
                #endif
            }
        }
    }

    private func stepPage(_ recipe: Recipe, index: Int, fontSize: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Step \(index + 1) of \(recipe.steps.count)")
                    .font(.app(.subheadline, weight: .semibold, family: fontFamily))
                    .tracking(1)
                    .textCase(.uppercase)
                    .foregroundStyle(accent)
                timerHighlighted(recipe.steps[index], ingredients: recipe.ingredients)
                    .font(fontFamily.map { .custom($0, fixedSize: fontSize) } ?? .system(size: fontSize))
                    .lineSpacing(fontSize * 0.25)
                    .fixedSize(horizontal: false, vertical: true)
                    .textRenderer(TimerPillRenderer())
                    .environment(\.openURL, OpenURLAction { url in
                        guard url.scheme == Self.timerScheme,
                              let seconds = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                                .queryItems?.first(where: { $0.name == "seconds" })?.value.flatMap(Int.init)
                        else { return .systemAction }
                        timers.start(label: "\(recipe.title) · step \(index + 1)", recipeID: recipe.id, seconds: seconds)
                        return .handled
                    })
                CookStepIngredients(recipe: recipe, step: index)
                if let imageID = recipe.stepImage(forStep: index) { StepImageView(id: imageID) }
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 12)
            .padding(.bottom, Self.floatingControlsClearance)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func pageNumber(_ number: Int) -> some View {
        Text("\(number)")
            .appFont(.footnote).monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.bottom, 12)
            .accessibilityHidden(true)
    }

    private func timerHighlighted(_ text: String, ingredients: [String]) -> Text {
        var timerSpans: [(range: Range<String.Index>, seconds: Int, label: String)] = []
        var cursor = text.startIndex
        for duration in DurationDetector.find(in: text) {
            guard let range = text.range(of: duration.text, range: cursor..<text.endIndex) else { continue }
            timerSpans.append((range, duration.seconds, duration.text))
            cursor = range.upperBound
        }
        let mentions = IngredientMatcher.mentions(in: text, ingredients: ingredients)
            .filter { mention in !timerSpans.contains { $0.range.overlaps(mention) } }

        enum Piece { case timer(seconds: Int, label: String), ingredient }
        let pieces = (timerSpans.map { ($0.range, Piece.timer(seconds: $0.seconds, label: $0.label)) } + mentions.map { ($0, Piece.ingredient) })
            .sorted { $0.0.lowerBound < $1.0.lowerBound }

        var parts: [Text] = []
        cursor = text.startIndex
        for (range, piece) in pieces {
            parts.append(Text(String(text[cursor..<range.lowerBound])))
            switch piece {
            case .timer(let seconds, let label):
                var pill = AttributedString("\u{00A0}\u{23F2}\u{FE0E}\u{00A0}\(label.replacingOccurrences(of: " ", with: "\u{00A0}"))\u{00A0}")
                pill.link = URL(string: "\(Self.timerScheme)://start?seconds=\(seconds)")
                pill.foregroundColor = accent
                parts.append(Text(pill).customAttribute(TimerPill()))
            case .ingredient:
                parts.append(Text(String(text[range])).fontWeight(.semibold).foregroundStyle(Theme.accent))
            }
            cursor = range.upperBound
        }
        parts.append(Text(String(text[cursor...])))
        return parts.dropFirst().reduce(parts[0]) { Text("\($0)\($1)") }
    }

    @ViewBuilder
    private func controls(_ recipe: Recipe, wide: Bool) -> some View {
        let showsTimers = !timers.timers.isEmpty
        if showsTimers || !wide {
            ZStack(alignment: .bottomTrailing) {
                if showsTimers {
                    TimerStrip().padding(.trailing, wide ? 0 : 72)
                }
                if !wide {
                    Button { showingIngredients = true } label: {
                        Image(systemName: "checklist.checked").appFont(.title3, weight: .semibold).frame(width: 28, height: 28)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.extraLarge)
                    .disabled(recipe.ingredients.isEmpty)
                    .accessibilityLabel("Ingredients")
                }
            }
            .frame(maxWidth: .infinity, alignment: .bottomTrailing)
            .padding(.horizontal, Self.margin)
            .padding(.bottom, 8)
        }
    }

    private func move(_ recipe: Recipe, to index: Int, count: Int) {
        session.stepIndex[recipe.id] = min(max(index, 0), count - 1)
    }
}

#if os(iOS)
/// A cookbook page: the theme's page color, or warm paper by default, shaded along the spine.
private struct CookbookPaper: View {
    var spine: HorizontalEdge? = .leading
    @Environment(\.appearance) private var appearance
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let shade = Color.black.opacity(dark ? 0.4 : 0.09)
        (appearance.canvas ?? (dark ? Color(uiColor: .systemBackground) : Color(red: 0.996, green: 0.984, blue: 0.957)))
            .overlay(alignment: spine == .trailing ? .trailing : .leading) {
                if let spine {
                    LinearGradient(colors: [shade, .clear], startPoint: spine == .leading ? .leading : .trailing, endPoint: spine == .leading ? .trailing : .leading)
                        .frame(width: 24)
                }
            }
            .ignoresSafeArea()
    }
}
#endif

private struct TimerPill: TextAttribute {}

private struct TimerPillRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            let pill = line.filter { $0[TimerPill.self] != nil }.map(\.typographicBounds.rect)
            if let first = pill.first {
                let rect = pill.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: 0, dy: -2)
                context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(context.environment.appAccent.opacity(0.14)))
            }
            for run in line { context.draw(run) }
        }
    }
}

private struct StepDots: View {
    let count: Int
    let index: Int
    let select: (Int) -> Void

    private var visible: Range<Int> {
        let window = 9
        guard count > window else { return 0..<count }
        let start = min(max(index - window / 2, 0), count - window)
        return start..<(start + window)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(visible, id: \.self) { step in
                Button { select(step) } label: {
                    Circle()
                        .fill(step == index ? Color.primary : Color.secondary.opacity(0.35))
                        .frame(width: 6, height: 6)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step \(step + 1)")
            }
        }
    }
}

/// The recipe's video as a small player in the corner. Once it is open it jumps to each step's moment as you move through them.
struct CookVideo: View {
    let recipe: Recipe
    let video: RecipeVideo
    let step: Int
    let width: CGFloat
    @StateObject private var player = VideoPlayerController()

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            VideoEmbed(recipe: recipe, video: video, controller: player, startAt: recipe.timestamp(forStep: step) ?? 0, isCompact: true)
                .frame(width: width)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .onChange(of: step) { _, new in
            if player.isShown, let seconds = recipe.timestamp(forStep: new) { player.play(from: seconds) }
        }
    }
}

struct TimerStrip: View {
    @EnvironmentObject private var timers: TimerCenter
    @Environment(\.referenceDate) private var referenceDate

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(timers.timers) { timer in
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        TimerChip(timer: timer, remaining: timer.remaining(at: referenceDate ?? context.date)) {
                            timers.cancel(timer)
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct TimerChip: View {
    @Environment(\.appAccent) private var accent
    let timer: CookTimer
    let remaining: Int
    let dismiss: () -> Void

    var body: some View {
        let done = remaining == 0
        HStack(spacing: 8) {
            Text(done ? "Done" : formatTimer(remaining))
                .appFont(.headline, weight: .semibold).monospacedDigit()
            Text(timer.label)
                .appFont(.caption).lineLimit(1)
                .foregroundStyle(done ? .white.opacity(0.85) : .secondary)
                .frame(maxWidth: 120, alignment: .leading)
            Button(action: dismiss) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .opacity(0.7)
                .accessibilityLabel(done ? "Dismiss timer" : "Cancel timer")
        }
        .foregroundStyle(done ? .white : .primary)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .glassEffect(done ? .regular.tint(accent) : .regular, in: Capsule())
    }
}

struct IngredientChecklist: View {
    let recipe: Recipe
    @State private var checked: Set<Int> = []

    var body: some View {
        List {
            ForEach(Array(recipe.ingredientGroups.enumerated()), id: \.offset) { _, group in
                TitledSection(title: group.title) {
                    ForEach(group.items, id: \.index) { index, text in
                        Button {
                            if !checked.insert(index).inserted { checked.remove(index) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: checked.contains(index) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(checked.contains(index) ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
                                IngredientLine(text: text).appFont(.title3).strikethrough(checked.contains(index))
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .conversionMenu(for: text)
                        #if os(iOS)
                        .listRowBackground(Color.clear)
                        #endif
                    }
                }
            }
        }
        .listStyle(.plain)
        #if os(iOS)
        .scrollContentBackground(.hidden)
        #endif
    }
}

/// What this step needs, in cook mode's big type, so you can read it without going back to the list.
struct CookStepIngredients: View {
    let recipe: Recipe
    let step: Int

    var body: some View {
        let used = IngredientMatcher.indices(in: recipe.steps[step], ingredients: recipe.ingredients)
        if !used.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("For This Step").eyebrow().foregroundStyle(.secondary)
                ForEach(used, id: \.self) { index in
                    AlignedIngredientLine(text: recipe.ingredients[index])
                        .conversionMenu(for: recipe.ingredients[index])
                }
            }
            .environment(\.spine, .cook)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.medium))
        }
    }
}

struct IngredientsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe

    var body: some View {
        NavigationStack {
            IngredientChecklist(recipe: recipe)
                .navigationTitle("Ingredients")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar { ToolbarItem(placement: .confirmationAction) { ConfirmButton { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }
}

private struct KeepAwake: ViewModifier {
    #if os(macOS)
    @State private var activity: NSObjectProtocol?
    #endif

    func body(content: Content) -> some View {
        content
            .onAppear {
                #if os(iOS)
                UIApplication.shared.isIdleTimerDisabled = AppSettings.keepsScreenAwake
                #else
                guard AppSettings.keepsScreenAwake else { return }
                activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Cooking")
                #endif
            }
            .onDisappear {
                #if os(iOS)
                UIApplication.shared.isIdleTimerDisabled = false
                #else
                if let activity { ProcessInfo.processInfo.endActivity(activity) }
                activity = nil
                #endif
            }
    }
}

extension View {
    func keepsScreenAwake() -> some View { modifier(KeepAwake()) }

    func cookModeCover(_ session: CookSession) -> some View {
        modifier(CookModeCover(session: session))
    }
}

private struct CookModeCover: ViewModifier {
    @ObservedObject var session: CookSession
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter

    func body(content: Content) -> some View {
        coverBody(content)
            .onChange(of: router.cookRecipeID, initial: true) { startRequestedRecipe() }
            .onChange(of: library.recipes.count) { startRequestedRecipe() }
    }

    /// A link, alarm or reminder can ask to cook before the library has loaded, so this also runs once it has.
    private func startRequestedRecipe() {
        guard let id = router.cookRecipeID, let recipe = library.recipe(id: id) else { return }
        session.start(recipe)
        router.cookRecipeID = nil
    }

    @ViewBuilder
    private func coverBody(_ content: Content) -> some View {
        #if os(iOS)
        content.fullScreenCover(isPresented: $session.isPresented) { CookModeView() }
        #else
        content.sheet(isPresented: $session.isPresented) { CookModeView() }
        #endif
    }
}
