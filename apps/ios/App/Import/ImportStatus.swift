import RecipeKit
import SwiftUI

/// What the reading is doing now, and how many of its parts are done. Only ever what really happened.
struct ImportStatus: View {
    let play: ImportPlay
    /// What to do about a slow one, such as opening the site.
    var wayOut: (title: String, action: () -> Void)?
    /// What to know while it goes on for long.
    var note: String?
    /// On a dish's color, under white words.
    var isOnColor = false
    @Environment(\.appAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize

    private var progress: ImportProgressModel { play.progress }

    private var words: String {
        if play.isSlow, !progress.isWriting { return play.source == .video ? "This video is slow." : "This site is slow." }
        return progress.writingText ?? (progress.steps.first { $0.state == .running } ?? progress.steps.last { $0.state == .done })?.title ?? (play.source == .video ? "Opening the video" : "Opening the page")
    }

    /// The words without their count, which ticks over in place.
    private var stage: String { words.filter { !$0.isNumber }.replacingOccurrences(of: "ingredients", with: "ingredient") }

    var body: some View {
        let done = isOnColor ? AnyShapeStyle(.white) : AnyShapeStyle(accent), rest = isOnColor ? AnyShapeStyle(.white.opacity(0.3)) : AnyShapeStyle(Color.primary.opacity(0.14))
        VStack(alignment: .leading, spacing: 8) {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            layout {
                Text(words).appFont(.subheadline, weight: .semibold).accessibilityAddTraits(.updatesFrequently)
                    .contentTransition(.numericText()).id(stage).transition(.swap)
                if let wayOut, play.isSlow, !progress.isWriting {
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    Button(action: wayOut.action) {
                        Text(wayOut.title).appFont(.subheadline, weight: .bold).underline()
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, typeSize.isAccessibilitySize ? 0 : -12)
                }
            }
            if progress.steps.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<progress.steps.count, id: \.self) { index in
                        Capsule().fill(index < progress.doneCount ? done : rest).frame(height: 4)
                    }
                }
                .accessibilityHidden(true)
            }
            if let note, progress.isWriting { Text(note).appFont(.subheadline).transition(.opacity) }
        }
        .frame(maxWidth: 420, alignment: .leading)
        .animation(Motion.settle, value: progress.doneCount)
        .animation(Motion.reduced, value: words)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import.status")
    }
}

/// The paper over the place a recipe will be: strips, then the tape when the on-device model has to read.
private struct ImportCover: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let play: ImportPlay
    let height: CGFloat
    let columns: ImportColumns?
    let showsTape: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if showsTape, play.hasTape {
                CaptionTape(source: play.progress.sourceLines, ingredients: play.progress.ingredients, steps: play.progress.written, isDone: play.phase.isOpen, columns: columns)
            }
            ImportPaper(play: play)
                .frame(maxWidth: columns == nil ? 640 : .infinity)
                .frame(height: height)
        }
    }
}

/// The strips by themselves, at the play's own pace.
struct ImportPaper: View {
    let play: ImportPlay

    var body: some View {
        let isCut = play.phase == .tape || play.phase == .recipe
        ImportStrips(source: play.source, paper: Paper.oat.fill, isLaid: play.phase == .paper || isCut, cut: isCut ? 3 : 0, isGone: play.phase == .nothing)
    }
}

extension EnvironmentValues {
    /// Something still lies over the recipe.
    @Entry var isUnderPaper = false
}

extension View {
    /// Lies the import's paper over this until the recipe is read. What's underneath is there already, out of sight.
    func underPaper(_ play: ImportPlay?, height: CGFloat = 270, columns: ImportColumns? = nil, showsTape: Bool = true) -> some View {
        modifier(UnderPaper(play: play, height: height, columns: columns, showsTape: showsTape))
    }

    /// Comes into view as the paper over it falls away, a little after what's above it.
    func uncovered(_ order: Int = 0) -> some View { modifier(Uncovered(order: order)) }
}

extension View {
    /// Moves the play along as the reading reports what it has done. `isWanted` is false for a recipe that won't be shown, such as one you have.
    func follows(_ play: ImportPlay?, isWanted: @escaping (Recipe) -> Bool = { _ in true }) -> some View {
        modifier(FollowsReading(play: play, isWanted: isWanted))
    }
}

private struct FollowsReading: ViewModifier {
    let play: ImportPlay?
    let isWanted: (Recipe) -> Bool

    func body(content: Content) -> some View {
        content
            .animation(Motion.settle, value: play?.phase)
            .onChange(of: play?.progress.isWriting, initial: true) { _, writing in if writing == true { play?.writes() } }
            .onChange(of: play?.isSlow) { _, slow in
                guard slow == true, let play, !play.progress.isWriting else { return }
                AccessibilityNotification.Announcement(play.source == .video ? "This video is slow." : "This site is slow.").post()
            }
            .onChange(of: play?.progress.doneCount) { play?.moved() }
            .onChange(of: play?.progress.written.count) { play?.moved() }
            .onChange(of: play?.progress.ingredients.count) { _, count in
                play?.moved()
                if let count, count > 0, count.isMultiple(of: 3) { AccessibilityNotification.Announcement("\(count) ingredients so far").post() }
            }
            .onChange(of: play?.progress.recipe?.title, initial: true) {
                if let recipe = play?.progress.recipe, isWanted(recipe) { play?.reads() }
            }
            .onChange(of: play?.phase) { _, phase in
                guard phase == .recipe, let count = play?.progress.recipe?.ingredients.count else { return }
                AccessibilityNotification.Announcement("Recipe ready. \(count) \(count == 1 ? "ingredient" : "ingredients").").post()
            }
    }
}

private struct UnderPaper: ViewModifier {
    let play: ImportPlay?
    let height: CGFloat
    let columns: ImportColumns?
    let showsTape: Bool
    @Environment(\.isUnderPaper) private var isUnderPaper
    @State private var coverHeight: CGFloat = 0

    func body(content: Content) -> some View {
        let isCovered = play.map { !$0.phase.isOpen } ?? isUnderPaper
        content
            .environment(\.isUnderPaper, isCovered)
            .accessibilityHidden(isCovered)
            .allowsHitTesting(!isCovered)
            .frame(minHeight: isCovered ? coverHeight : nil, alignment: .top)
            .overlay(alignment: .topLeading) {
                if let play, play.phase != .settled {
                    ImportCover(play: play, height: height, columns: columns, showsTape: showsTape)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { coverHeight = $0 }
                }
            }
    }
}

private struct Uncovered: ViewModifier {
    @Environment(\.isUnderPaper) private var isUnderPaper
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let order: Int

    func body(content: Content) -> some View {
        content
            .opacity(isUnderPaper ? 0 : 1)
            .offset(y: isUnderPaper && !reduceMotion ? -8 : 0)
            .animation(isUnderPaper ? nil : reduceMotion ? Motion.reduced.delay(0.2) : Motion.settle.delay(0.2 + 0.045 * Double(min(order, 8))), value: isUnderPaper)
    }
}
