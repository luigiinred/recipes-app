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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appearance) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingIngredients = false
    @State private var openTimer: CookTimer?
    @State private var recipeColor: RecipeColor?
    private var palette = RecipePalette()
    @State private var risen = false
    @State private var settled = false
    @State private var videoHeight: CGFloat?
    @State private var stepPhoto: StepPhotoRequest?

    private var recipe: Recipe? { library.recipe(id: session.current)?.scaled(by: session.scale) }

    /// A recipe with a picture keeps its page's color across the top here, with the steps on a page under it.
    private var hasBand: Bool {
        guard let recipe else { return false }
        return recipe.video != nil || library.hasImage(recipe.id)
    }

    private var color: RecipeColor {
        recipeColor ?? recipe.flatMap { RecipeColorCache.color(for: $0, in: library) } ?? .cocoa
    }

    private var reflection: PhotoReflection? {
        recipe.flatMap { palette.reflection(of: $0, isVideo: $0.video != nil, color: recipeColor ?? RecipeColorCache.color(for: $0, in: library), in: library) }
    }

    private var tint: Color? { hasBand ? palette.tint(color, on: colorScheme == .dark ? .cookbookNight : .cookbookPaper) : nil }

    /// Over its own recipe's page, Cook Mode comes in itself: the color holds at the top and the steps slide up under it.
    private var isRising: Bool { session.startedOverItsPage && !risen }
    private var showsPageBeneath: Bool { session.startedOverItsPage && !settled }

    private func rise() {
        guard isRising else { return }
        withAnimation(.smooth(duration: 0.5)) { risen = true } completion: { settled = true }
    }

    #if os(iOS)
    private var canvas: Color { appearance.canvas ?? Color(uiColor: .systemBackground) }
    #endif

    private static let margin: CGFloat = 20
    #if os(macOS)
    private static let wideWidth: CGFloat = 740
    #else
    private static let wideWidth: CGFloat = 860
    #endif
    /// Room at the bottom of a step so its last line can scroll clear of the floating buttons.
    private static let floatingControlsClearance: CGFloat = 96
    private static let stepWidth: CGFloat = 820
    private static let timerScheme = "recipes-timer"

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let wide = geometry.size.width >= Self.wideWidth
                let phone = geometry.size.width < 500
                let short = geometry.size.height < 500
                let fold = geometry.verticalFold
                let beside = wide || fold != nil
                let listWidth = fold?.minX ?? min(340, geometry.size.width * 0.32)
                let videoWidth = beside ? min(listWidth - 40, short ? 200 : 300) : phone ? 168 : 260
                let videoHeight = recipe?.video == nil ? 0 : videoHeight ?? videoWidth * 9 / 16 + 12
                Group {
                    if let recipe {
                        if beside {
                            HStack(spacing: 0) {
                                IngredientChecklist(recipe: recipe)
                                    .contentMargins(.top, hasBand ? 12 : 0, for: .scrollContent)
                                    .padding(.top, videoHeight)
                                    .frame(width: listWidth)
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
                                    #if os(iOS)
                                    Divider().background { CookbookPaper(spine: nil) }
                                    #else
                                    Divider()
                                    #endif
                                }
                                stepContent(recipe, fontSize: short ? 28 : 36, fillsLeading: false)
                            }
                            .modifier(CookPageShape(hasBand: hasBand))
                        } else {
                            stepContent(recipe, fontSize: phone ? 28 : 36, fillsLeading: hasBand)
                                .modifier(CookPageShape(hasBand: hasBand))
                        }
                    } else {
                        EmptyStateView(symbol: "frying.pan", food: .pancakes, title: "Nothing to cook", message: "Start cooking from a recipe's page.")
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if !beside, recipe?.video != nil { Color.clear.frame(height: videoHeight) }
                }
                // One view for both places, so turning the phone doesn't stop the video.
                .overlay(alignment: beside ? .topLeading : .topTrailing) {
                    if let recipe, let video = recipe.video {
                        CookVideo(recipe: recipe, video: video, step: stepIndex(recipe))
                            .frame(width: videoWidth)
                            .padding(.horizontal, 20)
                            .padding(.top, beside && hasBand ? 16 : 6)
                            .padding(.bottom, 6)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { self.videoHeight = $0 }
                            .id(recipe.id)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let recipe { controls(recipe, wide: wide, stepsStart: beside ? fold?.maxX ?? listWidth : 0, short: short) }
                }
                #if os(iOS)
                .toolbar { toolbarContent }
                #endif
            }
            .visualEffect { [isRising] content, proxy in
                content.offset(y: isRising ? proxy.size.height + proxy.safeAreaInsets.bottom : 0)
            }
            // Waits for the navigation stack's first layout: until then there's no height to rise from.
            .onGeometryChange(for: Bool.self) { $0.size.height > 0 } action: { if $0 { rise() } }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            // A Mac sheet's toolbar drops the title and all but one trailing button, so these are drawn here.
            .safeAreaInset(edge: .top, spacing: 0) { titleView.frame(maxWidth: .infinity).padding(.vertical, 12) }
            .safeAreaInset(edge: .bottom, spacing: 0) { stepBar }
            #endif
            .background { if hasBand { ReflectedPhoto(band: palette.band(color), reflection: reflection).opacity(isRising ? 0 : 1).ignoresSafeArea() } }
            #if os(iOS)
            .containerBackground(showsPageBeneath ? Color.clear : canvas, for: .navigation)
            #endif
        }
        .recipeTinted(tint)
        .task(id: recipe.map { RecipeColorCache.key(for: $0, in: library) }) { await loadColor() }
        #if os(iOS)
        .background((showsPageBeneath ? Color.clear : canvas).ignoresSafeArea())
        #else
        .background(.background)
        .themedCanvas()
        #endif
        .pageToastHost(clearance: 72)
        .stepPhotoPickers($stepPhoto)
        .keepsScreenAwake()
        .sheet(isPresented: $showingIngredients) {
            if let recipe { IngredientsSheet(recipe: recipe) }
        }
        .sheet(item: $openTimer) { timer in
            TimerSheet(timer: timer, isWaiting: !timers.timers.contains { $0.id == timer.id }).recipeTinted(tint)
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
            if let recipe { CookPhotoButton(recipe: recipe, step: stepIndex(recipe), onBand: false, request: $stepPhoto) }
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
                    .foregroundStyle(Theme.onAccent)
                    .disabled(step == count - 1)
            }
        }
        .controlSize(.large)
        .padding(Self.margin)
        .overlay(alignment: .top) { Divider() }
        .background { if hasBand { CookPageFill() } }
    }
    #endif

    #if os(iOS)
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if hasBand {
                Button { session.isPresented = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.18), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Cook Mode")
            } else {
                Button(role: .close) { session.isPresented = false }
                    .tint(.primary)
                    .accessibilityLabel("Close Cook Mode")
            }
        }
        .sharedBackgroundVisibility(hasBand ? .hidden : .automatic)
        ToolbarItem(placement: .principal) { titleView }
        if let recipe, !recipe.steps.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                CookPhotoButton(recipe: recipe, step: stepIndex(recipe), onBand: hasBand, request: $stepPhoto)
            }
            .sharedBackgroundVisibility(hasBand ? .hidden : .automatic)
        }
    }
    #endif

    private var titleView: some View {
        VStack(spacing: 2) {
            Text(recipe?.title ?? "Cook Mode").appFont(.headline, weight: .bold).lineLimit(1)
            if let recipe, recipe.steps.count > 1 {
                StepProgress(count: recipe.steps.count, index: stepIndex(recipe)) { move(recipe, to: $0, count: recipe.steps.count) }
            }
        }
        .foregroundStyle(hasBand ? Color.white : .primary)
        .opacity(isRising ? 0 : 1)
    }

    private func loadColor() async {
        guard hasBand, let recipe, let loaded = await RecipeColorCache.load(for: recipe, in: library), loaded != recipeColor else { return }
        withAnimation(reduceMotion ? .linear(duration: 0.2) : Motion.settle) { recipeColor = loaded }
    }

    private func stepIndex(_ recipe: Recipe) -> Int {
        min(session.stepIndex[recipe.id] ?? 0, max(recipe.steps.count - 1, 0))
    }

    private func stepContent(_ recipe: Recipe, fontSize: CGFloat, fillsLeading: Bool) -> some View {
        let steps = recipe.steps
        return Group {
            if steps.isEmpty {
                EmptyStateView(symbol: "list.number", title: "No steps")
            } else {
                #if os(iOS)
                PageCurl(count: steps.count, index: Binding(get: { stepIndex(recipe) }, set: { move(recipe, to: $0, count: steps.count) })) { index in
                    // Each page is hosted by UIKit, so it doesn't inherit this view's environment.
                    stepPage(recipe, index: index, fontSize: fontSize)
                        .background { CookbookPaper() }
                        .environmentObject(library)
                        .environmentObject(timers)
                        .recipeTinted(tint)
                        .appTheme()
                }
                .ignoresSafeArea(edges: hasBand ? [.bottom, .trailing] : [.top, .bottom, .trailing])
                .ignoresSafeArea(edges: fillsLeading ? .leading : [])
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
                Text("\(index + 1)")
                    .font((fontFamily.map { Font.custom($0, fixedSize: 56) } ?? Font.system(size: 56)).weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Step \(index + 1) of \(recipe.steps.count)")
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, -8)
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
                        let label = "\(recipe.title) · step \(index + 1)"
                        openTimer = timers.running(label: label, recipeID: recipe.id, asked: seconds)
                            ?? CookTimer(label: label, recipeID: recipe.id, duration: seconds, endsAt: Date().addingTimeInterval(Double(seconds)), asked: seconds)
                        return .handled
                    })
                CookStepIngredients(recipe: recipe, step: index)
                if let imageID = recipe.stepImage(forStep: index) { StepImageView(id: imageID) }
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 12)
            .padding(.bottom, Self.floatingControlsClearance)
            .frame(maxWidth: Self.stepWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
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
                pill.foregroundColor = tint ?? accent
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
    private func controls(_ recipe: Recipe, wide: Bool, stepsStart: CGFloat, short: Bool) -> some View {
        let showsTimers = !timers.timers.isEmpty
        if showsTimers || !wide {
            ZStack(alignment: .bottomTrailing) {
                if showsTimers {
                    TimerStrip(recipe: recipe, alignment: short ? .trailing : .leading) { openTimer = $0 }
                        .padding(.trailing, wide ? 0 : 72)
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
            .frame(maxWidth: Self.stepWidth)
            .frame(maxWidth: .infinity)
            .padding(.leading, stepsStart)
            .padding(.bottom, 8)
        }
    }

    private func move(_ recipe: Recipe, to index: Int, count: Int) {
        let step = min(max(index, 0), count - 1)
        if step != stepIndex(recipe) { Haptic.tick.play() }
        session.stepIndex[recipe.id] = step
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
        (appearance.canvas ?? (dark ? RecipeColor.Tone.cookbookNight : .cookbookPaper).color)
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

private extension RecipeColor.Tone {
    static let cookbookPaper = Self(hex: 0xFEFBF4)
    /// Not quite black, so the shading along the spine still shows.
    static let cookbookNight = Self(hex: 0x0E0A08)
}

/// The theme's page under a band of color, where no cookbook paper is drawn.
private struct CookPageFill: View {
    @Environment(\.appearance) private var appearance

    var body: some View {
        Rectangle().fill(appearance.canvas.map(AnyShapeStyle.init) ?? AnyShapeStyle(.background))
    }
}

/// Rounds the page's top corners under a band of color. Without one it fills the screen, as it does when there's no picture.
private struct CookPageShape: ViewModifier {
    let hasBand: Bool

    func body(content: Content) -> some View {
        let radius = hasBand ? Radius.page : 0
        content
            #if os(macOS)
            .background { if hasBand { CookPageFill() } }
            #endif
            .mask {
                UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
                    .ignoresSafeArea(edges: hasBand ? [.bottom, .horizontal] : .all)
            }
            .overlay(alignment: .top) { if hasBand { PageEdge().ignoresSafeArea(edges: .horizontal) } }
    }
}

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

/// How far through the steps you are: a dash for each, or one bar when there are too many to count.
/// Tap along it to jump to a step.
private struct StepProgress: View {
    let count: Int
    let index: Int
    let select: (Int) -> Void

    private static let mostDashes = 9
    private static let longest: CGFloat = 220

    private var dash: CGFloat { min(26, (Self.longest - 4 * CGFloat(count - 1)) / CGFloat(count)) }
    private var width: CGFloat { count > Self.mostDashes ? 170 : dash * CGFloat(count) + 4 * CGFloat(count - 1) }

    var body: some View {
        HStack(spacing: 4) {
            if count > Self.mostDashes {
                Capsule().fill(.primary.opacity(0.35))
                    .overlay(alignment: .leading) {
                        Capsule().frame(width: max(4, width * CGFloat(index + 1) / CGFloat(count)))
                    }
            } else {
                ForEach(0..<count, id: \.self) { step in
                    Capsule().opacity(step <= index ? 1 : 0.35)
                }
            }
        }
        .frame(width: width, height: 4)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in select(min(max(Int(tap.location.x / width * CGFloat(count)), 0), count - 1)) })
        .animation(.snappy, value: index)
        .accessibilityElement()
        .accessibilityLabel("Step")
        .accessibilityValue("\(index + 1) of \(count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(index + 1)
            case .decrement: select(index - 1)
            @unknown default: break
            }
        }
    }
}

/// The recipe's video as a small player in the corner. Once it is open it jumps to each step's moment as you move through them.
struct CookVideo: View {
    let recipe: Recipe
    let video: RecipeVideo
    let step: Int
    @StateObject private var player = VideoPlayerController()

    var body: some View {
        VideoEmbed(recipe: recipe, video: video, controller: player, startAt: recipe.timestamp(forStep: step) ?? 0, isCompact: true)
            .onChange(of: step) { _, new in
                if player.isShown, let seconds = recipe.timestamp(forStep: new) { player.play(from: seconds) }
            }
    }
}

struct TimerStrip: View {
    @EnvironmentObject private var timers: TimerCenter
    @Environment(\.referenceDate) private var referenceDate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recipe: Recipe
    /// Trailing on a phone on its side, where chips at the leading edge would cover the start of each line.
    let alignment: UnitPoint
    let open: (CookTimer) -> Void
    private static let fade: CGFloat = 16

    /// A ringing timer leads, so it can't be the one scrolled out of sight.
    private var soonestFirst: [CookTimer] { timers.timers.sorted { $0.endsAt < $1.endsAt } }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(soonestFirst) { timer in
                    let isForThisRecipe = timer.recipeID == nil || timer.recipeID == recipe.id
                    TimelineView(.periodic(from: timer.ticksFrom, by: 1)) { context in
                        TimerChip(
                            timer: timer, detail: isForThisRecipe ? timer.step ?? timer.dish : timer.dish,
                            remaining: timer.remaining(at: referenceDate ?? context.date), isCompact: timers.timers.count > 1
                        ) {
                            open(timer)
                        } cancel: {
                            timers.cancel(timer)
                        }
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.trailing, Self.fade)
            .animation(reduceMotion ? nil : .snappy, value: soonestFirst.map(\.id))
        }
        .defaultScrollAnchor(alignment, for: .alignment)
        .mask {
            HStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Self.fade)
            }
        }
        .padding(.vertical, -8)
    }
}

private struct TimerChip: View {
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    @Environment(\.self) private var environment
    let timer: CookTimer
    let detail: String
    let remaining: Int
    /// Stacks the time over its step so more timers fit side by side.
    let isCompact: Bool
    let open: () -> Void
    let cancel: () -> Void

    /// Tints the glass, which alone lets the words behind a chip run into its own.
    private var surface: Color {
        #if os(iOS)
        appearance.surface ?? Color(uiColor: .secondarySystemGroupedBackground)
        #else
        appearance.surface ?? Color(nsColor: .windowBackgroundColor)
        #endif
    }

    var body: some View {
        let done = remaining == 0
        let label = accent.label(in: environment)
        Button(action: open) {
            HStack(spacing: isCompact ? 8 : 10) {
                if done {
                    Image(systemName: "bell.fill").appFont(.headline).frame(width: 36, height: 36)
                } else {
                    Circle().fill(.well)
                        .overlay { TimerWedge(fraction: Double(remaining) / Double(max(timer.duration, 1))).fill(accent) }
                        .frame(width: 36, height: 36)
                }
                let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: -2)) : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    Text(done ? "Done" : formatTimer(remaining))
                        .appFont(.title3, weight: .heavy).monospacedDigit()
                    Text(detail)
                        .appFont(isCompact ? .footnote : .subheadline)
                        .foregroundStyle(done ? AnyShapeStyle(label) : AnyShapeStyle(.secondary))
                        .frame(maxWidth: 140, alignment: .leading)
                }
                .lineLimit(1)
                .fixedSize()
            }
            .foregroundStyle(done ? AnyShapeStyle(label) : AnyShapeStyle(.primary))
            .padding(.leading, 8).padding(.trailing, isCompact ? 14 : 18)
            .frame(minHeight: 52)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(done ? accent : surface.opacity(0.7)).interactive(), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Timer, \(timer.stepAndDish)")
        .accessibilityValue(done ? "Done" : Duration.seconds(remaining).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))
        .accessibilityHint("Opens the dial")
        .accessibilityAction(named: done ? "Stop" : "Cancel Timer", cancel)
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
                            Haptic.snap.play()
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
                Text("For This Step").eyebrow().foregroundStyle(.quietInk)
                ForEach(used, id: \.self) { index in
                    AlignedIngredientLine(text: recipe.ingredients[index])
                        .conversionMenu(for: recipe.ingredients[index])
                }
            }
            .environment(\.spine, .cook)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        }
    }
}

struct IngredientsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe

    var body: some View {
        NavigationStack {
            IngredientChecklist(recipe: recipe)
                .themedCanvas()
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
        content.fullScreenCover(isPresented: $session.isPresented) {
            if session.startedOverItsPage {
                CookModeView().presentationBackground(.clear)
            } else {
                CookModeView()
            }
        }
        #else
        content.sheet(isPresented: $session.isPresented) { CookModeView() }
        #endif
    }
}
