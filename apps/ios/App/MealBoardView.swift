import CoreTransferable
import RecipeKit
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// A card on the meal board: a recipe from the library or Up Next, a note in Up Next, or a planned meal.
enum BoardCard: Codable, Hashable, Transferable {
    case recipe(UUID)
    case note(UUID)
    case meal(UUID)
    /// An online search result, planned by its name until its recipe is imported.
    case web(URL, String)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
        ProxyRepresentation(importing: { (item: RecipeDragItem) in BoardCard.recipe(item.id) })
    }
}

/// Up Next and the week as columns beside the library on wide screens, and as a strip of day pills on iPhone.
struct MealBoardView: View {
    private let finds = Finds()
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @Environment(\.referenceDate) private var referenceDate
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenMeals = ""
    @ScaledMetric(relativeTo: .caption) private var laneLabel: CGFloat = 16
    @ScaledMetric(relativeTo: .caption) private var cardLine: CGFloat = 15
    @AppStorage(AppSettings.Key.weekStart) private var weekStartSetting = AppSettings.WeekStart.system.rawValue
    @AppStorage(AppSettings.Key.boardShowsUpNext) private var keepsUpNextOpen = true
    /// Beside a narrow calendar Up Next starts put away, without changing what a wide one remembers.
    @State private var opensUpNextWhenNarrow = false
    @State private var isNarrow = false
    /// A Mac window's search lists its results where Up Next sits, so Up Next steps aside while there are any.
    @Environment(\.windowSearchIsShowing) private var windowSearchIsShowing
    let open: (UUID) -> Void

    @State private var weekStart: Date
    @State private var adding: PlanDestination?
    @AppStorage("planShowsList") private var showsList = true
    @AppStorage("planShowsMonth") private var showsMonth = true
    /// The month's picked day; its month is the one shown.
    @State private var pickedDay: Date?
    /// The day whose meals didn't all fit in its cell, listed in a popover.
    @State private var overflowDay: Date?
    @State private var wideHeight: CGFloat = 0
    @State private var smartPlanning: Bool
    @State private var creatingPlan = false
    @State private var openNote: UpNextNote?
    @State private var typedMeal: MealPlanEntry?
    @State private var targetedColumn: String?
    /// The card being dragged, hidden in place so it reads as moving rather than copied.
    @State private var dragging: BoardCard?
    /// The Up Next card a drag hovers over; the gap it lands in opens above it.
    @State private var upNextHover: Int?
    /// The meal a drag hovers over; what's dropped goes just before it.
    @State private var mealHover: UUID?
    /// -1 or 1 while a drag holds at the pager's leading or trailing edge, turning it a day at a time.
    @State private var edgeHover: Int?
    /// The iPhone strip's centered day, which is the one shown.
    @State private var centered: String?
    @State private var stripWeek: Int?
    @State private var stripIsMoving = false
    @State private var stripWidth: CGFloat = 0
    /// How far the pager has scrolled; a day's width of it is a pill's width of the strip, so the strip moves with it rather than after it.
    @State private var pagerX: CGFloat = 0
    // At rest the picked day is the truth; the offset can be left over from before a rotation.
    @State private var pagerIsMoving = false
    @State private var pagerWidth: CGFloat = 0
    /// While typing a meal on iPhone the Up Next tray steps aside for the keyboard.
    /// The iPhone's Up Next sheet: low, with a row of cards, or pulled up to show them all.
    @State private var sheetStep = SheetStep.title
    @State private var sheetHeight: CGFloat = 0
    @State private var bottomInset: CGFloat = 0
    @State private var plannerHeight: CGFloat = 0
    @State private var sheetHeaderHeight: CGFloat = 0
    @State private var dateHeight: CGFloat = 60
    /// Counts drops, so each one is felt.
    @State private var landings = 0
    #if os(macOS)
    /// The meal the arrow keys are on.
    @State private var pickedMeal: UUID?
    @FocusState private var weekFocused: Bool
    /// A page opened over the week doesn't take its keys, and Delete mustn't remove a meal nobody can see.
    @State private var weekIsCovered = false
    #endif

    init(open: @escaping (UUID) -> Void, showsSmartPlan: Bool = false) {
        self.open = open
        let calendar = AppSettings.calendar()
        _weekStart = State(initialValue: calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date())
        _smartPlanning = State(initialValue: showsSmartPlan)
    }

    private var showsUpNext: Bool { isNarrow ? opensUpNextWhenNarrow : keepsUpNextOpen }

    private var isCompact: Bool {
        #if os(iOS)
        sizeClass != .regular
        #else
        false
        #endif
    }

    /// An iPhone on its side: the plan and Up Next go side by side.
    private var isShort: Bool {
        #if os(iOS)
        isCompact && verticalSizeClass == .compact
        #else
        false
        #endif
    }

    /// The grid can't grow with the largest text, so the week is a list there.
    private var showsGrid: Bool { (!isCompact || showsList) && !typeSize.isAccessibilitySize }

    private var calendar: Calendar { AppSettings.calendar(weekStart: weekStartSetting) }
    private var today: Date { calendar.startOfDay(for: referenceDate ?? Date()) }
    private var days: [Date] { (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) } }

    private func entries(on day: Date) -> [MealPlanEntry] {
        let key = DayKey.string(from: day, calendar: calendar)
        return library.mealPlan.filter { $0.day == key }.sorted(by: MealPlanEntry.dayOrder)
    }

    var body: some View {
        Group {
            if isCompact { compactPlanner } else { wideBoard }
        }
        .themedCanvas()
        .onAppear {
            weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
            // Day by day, Up Next opens with its cards out to drag from; the week needs the room.
            if isCompact, !showsList, !typeSize.isAccessibilitySize { sheetStep = .cards }
        }
        .onChange(of: router.add) { _, target in
            guard target == .plan else { return }
            router.add = nil
            adding = .day(today)
        }
        .haptic(.tick, trigger: targetedColumn) { _, new in new != nil }
        .haptic(.drop, trigger: landings)
        .toolbar {
            #if os(iOS)
            if isCompact {
                ToolbarItem(placement: .principal) {
                    Text(monthTitle).appFont(.headline).contentTransition(.numericText())
                        .accessibilityLabel("Plan, \(monthTitle)")
                        .accessibilityAddTraits(.isHeader)
                }
            }
            #endif
            if isCompact {
                ToolbarItem(placement: .primaryAction) {
                    Button { withAnimation(.snappy) { showsList.toggle() } } label: {
                        Label(showsList ? "Show Days" : "Show Week", systemImage: showsList ? "rectangle.split.3x1" : "calendar")
                    }
                    .accessibilityIdentifier("board.layout")
                }
            }
            if !isCompact {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(.snappy) { if isNarrow { opensUpNextWhenNarrow.toggle() } else { keepsUpNextOpen.toggle() } }
                    } label: {
                        Label(showsUpNext ? "Hide Up Next" : "Show Up Next", systemImage: "sidebar.trailing")
                    }
                    .help(showsUpNext ? "Hide Up Next" : "Show Up Next")
                }
            }
            // Adding happens in each day and in Up Next; this keeps the week-at-once planners in reach.
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Create a Plan", systemImage: "checklist") { creatingPlan = true }
                    Button("Smart Plan", systemImage: "sparkles") { smartPlanning = true }
                        .disabled(library.recipes.isEmpty)
                } label: { Label("Plan My Week", systemImage: "sparkles") }
            }
        }
        .panel(item: isCompact ? .constant(nil) : $adding) { AddToPlanSheet(destination: $0) }
        .panel(item: $openNote) { FreeTextSheet(item: .note($0), open: openRecipe) }
        .panel(item: $typedMeal) { FreeTextSheet(item: .entry($0), open: openRecipe) }
        .panel(isPresented: $smartPlanning) { SmartPlanSheet(weekStart: weekStart) }
        .panel(isPresented: $creatingPlan) {
            PlanCreatorSheet(weekStart: weekStart) {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    smartPlanning = true
                }
            }
        }
    }

    /// The week fills the window, and Up Next is a column at its trailing edge that can be put away.
    private var wideBoard: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    planBar
                    Picker("Calendar", selection: calendarMode) {
                        Text("Week").tag(false)
                        Text("Month").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .padding(.trailing, 16)
                    .accessibilityIdentifier("board.calendarMode")
                }
                .padding(.vertical, 4)
                if showsMonth { monthBoard } else { weekBoard }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wideHeight = $0 }
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
            if showsUpNext, !windowSearchIsShowing {
                Divider()
                // No hard minimum width: a fixed width here outgrows the window as the sidebar opens, and AppKit aborts.
                upNextColumn
                    .frame(minWidth: 0, idealWidth: 300, maxWidth: 300)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 640 } action: { isNarrow = $0 }
    }

    private var upNextColumn: some View {
        let queue = library.upNext
        return ScrollView { upNextGrid.padding(.horizontal, 16) }
            .scrollIndicators(.never)
            .contentMargins(.bottom, 16, for: .scrollContent)
            .safeAreaBar(edge: .top, spacing: 0) {
                upNextHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
            }
            .scrollEdgeEffectStyle(.hard, for: .top)
            .frame(maxHeight: .infinity, alignment: .top)
            .background { accent.opacity(targetedColumn == "upNext" ? 0.1 : 0) }
            .background(.bar)
            .dropDestination(for: BoardCard.self) { cards, _ in
                drop(cards, inUpNextAt: nil)
            } isTargeted: { target("upNext", $0) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("board.upNext")
            .animation(.snappy, value: queue.map(\.id))
            .animation(.snappy, value: targetedColumn)
            .animation(.snappy, value: upNextHover)
    }

    private var upNextHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Up Next").appFont(.title3, weight: .bold).accessibilityAddTraits(.isHeader)
            if !library.upNext.isEmpty { Text("\(library.upNext.count)").appFont(.subheadline).foregroundStyle(.secondary) }
            Spacer(minLength: 8)
            Button { adding = .upNext } label: {
                Image(systemName: "plus").appFont(.title3, weight: .semibold)
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(accent)
            .accessibilityLabel("Add to Up Next")
            .accessibilityIdentifier("board.add.upNext")
        }
    }

    /// Every Up Next item as a row; a drop on one lands just before it, with a gap opening there.
    private var upNextGrid: some View {
        let queue = library.upNext
        return LazyVStack(spacing: 0) {
            if targetedColumn == "upNext" { DropSlot().padding(.vertical, 4) }
            ForEach(Array(queue.enumerated()), id: \.element.id) { index, item in
                VStack(spacing: 0) {
                    if upNextHover == index { DropSlot().padding(.vertical, 4) }
                    HStack(spacing: 0) {
                        upNextCard(item)
                        removeButton(item)
                    }
                    if index < queue.count - 1 { Divider().padding(.leading, 70) }
                }
                // No fade-in: a lazy row whose fade-in is interrupted can stay invisible while keeping its space.
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
                .dropDestination(for: BoardCard.self) { cards, _ in
                    drop(cards, inUpNextAt: index)
                } isTargeted: { upNextHover = $0 ? index : (upNextHover == index ? nil : upNextHover) }
            }
            if queue.isEmpty, targetedColumn != "upNext" {
                Text("Drag recipes here, or add one with +, to cook them soon.").appFont(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
        }
    }

    private func remove(_ item: UpNextItem) async {
        await library.removeFromUpNext(item)
        ToastCenter.shared.show("Removed “\(item.title)” from Up Next", symbol: "minus.circle.fill") { await library.restoreToUpNext(item) }
    }

    private func removeButton(_ item: UpNextItem) -> some View {
        Button { Task { await remove(item) } } label: {
            Image(systemName: "xmark")
                .appFont(.footnote, weight: .semibold)
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, -12)
        .help("Remove from Up Next")
        .accessibilityLabel("Remove \(item.title) from Up Next")
        .accessibilityIdentifier("board.remove.\(item.title)")
    }

    // MARK: Week

    private var runs: PlanRuns { PlanRuns(library.mealPlan, calendar: calendar) }

    private func look(of entry: MealPlanEntry) -> MealLook { MealLook(entry, recipe: library.recipe(id: entry.recipeID)) }

    private func metrics(for days: [Date], look: WeekGridLook, runs: PlanRuns) -> LaneMetrics {
        LaneMetrics(
            days: days.map { DayKey.string(from: $0, calendar: calendar) }, entries: library.mealPlan, runs: runs, hidden: AppSettings.hiddenMeals(hiddenMeals),
            size: look.isCards ? .card(text: cardLine * (look.pieceWidth > 96 ? 2 : 3)) : .capsule(width: look.pieceWidth, emptyLane: look.isShort ? 48 : 62),
            label: look.gutter > 0 ? 0 : laneLabel + 2, gap: look.isShort ? 6 : 10, margin: look.isShort ? 3 : 8
        ) { library.recipe(id: $0.recipeID)?.totalMinutes }
    }

    private func weekGrid(_ days: [Date], look: WeekGridLook) -> some View {
        let runs = runs, chosen = DayKey.string(from: chosenDay, calendar: calendar)
        let metrics = metrics(for: days, look: look, runs: runs)
        return Group {
            if library.isLoaded || !library.mealPlan.isEmpty {
                WeekGrid(
                    days: days, metrics: metrics, look: look, calendar: calendar, today: today, chosen: chosen, targeted: targetedColumn,
                    landingHeight: landingHeight(look, runs: runs), summary: { summary($0, runs: runs) }, choose: { takeKeys(); choose($0) }, add: { adding = .day($0, $1) },
                    drop: { cards, day, meal, before in
                        let lands = drop(cards, on: day, before: before, meal: meal)
                        if lands { landings += 1 }
                        return lands
                    },
                    target: { target($0, $1) }, fill: { self.look(of: $0).paper.fill }, measured: { dateHeight = $0 }
                ) { piece in
                    let isJoined = runs[piece.entry]?.previous.map { previous in metrics.pieces.contains { $0.id == previous } } ?? false
                    gridPiece(piece, look: look, runs: runs, isJoined: isJoined, isChosen: piece.entry.day == chosen)
                }
            } else {
                WeekGridPlaceholder(look: look, metrics: metrics)
            }
        }
        .animation(reduceMotion ? Motion.reduced : Motion.place, value: library.mealPlan)
    }

    private func gridPiece(_ piece: LaneMetrics.Piece, look: WeekGridLook, runs: PlanRuns, isJoined: Bool, isChosen: Bool) -> some View {
        let entry = piece.entry, meal = self.look(of: entry)
        // Beside the meal it's left from, a card needn't name it again.
        let isLeftovers = isJoined && (meal.minutes ?? .max) >= PlanRuns.quickMinutes
        let capsule = MealCapsule(look: meal, width: look.pieceWidth, height: piece.height,
                                  caption: look.isCards ? (isLeftovers ? "Leftovers" : entry.title) : nil,
                                  captionStyle: look.pieceWidth > 96 ? .footnote : .caption)
        let preview = capsule.frame(width: look.pieceWidth, height: piece.height).scaleEffect(1.06).environment(\.appAccent, accent)
        return mealButton(entry, collapses: false, preview: AnyView(preview), tap: {
            #if os(macOS)
            pickedMeal = entry.id
            #endif
            takeKeys()
            if isChosen { openMeal(entry) } else { choose(chosenDate(entry)) }
        }) { capsule }
            .overlay {
                #if os(macOS)
                if pickedMeal == entry.id, weekFocused {
                    RoundedRectangle(cornerRadius: look.isCards ? MealCapsule.cardRadius : look.pieceWidth / 2, style: .continuous).strokeBorder(accent, lineWidth: 3).padding(-3)
                }
                #endif
            }
            .lands(order: piece.column, once: "plan")
            .accessibilityLabel(describe(entry, runs: runs, withDay: true))
            .accessibilityHint(isChosen ? "" : "Shows this day")
            .accessibilityActions {
                if !isChosen { Button("Open") { openMeal(entry) } }
                Button("Remove") { Task { await library.removeWithUndo(entry) } }
            }
    }

    private func chosenDate(_ entry: MealPlanEntry) -> Date { DayKey.date(from: entry.day, calendar: calendar) ?? chosenDay }

    private func openRecipe(_ id: UUID) {
        #if os(macOS)
        weekIsCovered = true
        weekFocused = false
        #endif
        open(id)
    }

    /// A click on the week points the Mac's arrow keys at it.
    private func takeKeys() {
        #if os(macOS)
        weekIsCovered = false
        weekFocused = true
        #endif
    }

    private func openMeal(_ entry: MealPlanEntry) {
        if let id = entry.recipeID, library.recipe(id: id) != nil { openRecipe(id) } else { typedMeal = entry }
    }

    /// The day under the week: the strip's on iPhone, the calendar's elsewhere.
    private var chosenDay: Date { isCompact ? DayKey.date(from: selectedPage, calendar: calendar) ?? today : monthDay.wrappedValue }

    private func choose(_ day: Date) {
        withAnimation(reduceMotion ? Motion.reduced : Motion.turn) {
            if isCompact { centered = DayKey.string(from: day, calendar: calendar) } else { monthDay.wrappedValue = day }
        }
    }

    /// How tall the dragged card will be on the week, so the space under it can show its outline.
    private func landingHeight(_ look: WeekGridLook, runs: PlanRuns) -> CGFloat {
        let size: PieceSize = look.isCards ? .card(text: cardLine * 2) : .capsule(width: look.pieceWidth)
        switch dragging {
        case .recipe(let id): return size.height(minutes: library.recipe(id: id)?.totalMinutes)
        case .meal(let id): return size.height(minutes: library.recipe(id: library.mealPlan.first { $0.id == id }?.recipeID)?.totalMinutes)
        default: return size.shortest
        }
    }

    private func describe(_ entry: MealPlanEntry, runs: PlanRuns, withDay: Bool) -> String {
        let minutes = library.recipe(id: entry.recipeID)?.totalMinutes
        let when = withDay ? "\(chosenDate(entry).formatted(.dateTime.weekday(.wide))) \(entry.meal.title.lowercased())" : nil
        let detail = runs.note(for: entry, minutes: minutes, calendar: calendar).map { $0.prefix(1).lowercased() + $0.dropFirst() } ?? minutes.map { Duration.seconds($0 * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide)) }
        return [entry.title, when, detail].compactMap { $0 }.joined(separator: ", ")
    }

    private func summary(_ day: Date, runs: PlanRuns) -> String {
        let name = day.formatted(.dateTime.weekday(.wide).month().day()) + (calendar.isDate(day, inSameDayAs: today) ? ", today" : "")
        let meals = entries(on: day)
        guard !meals.isEmpty else { return "\(name). Nothing planned" }
        return ([name] + meals.map { "\($0.meal.title), \(describe($0, runs: runs, withDay: false))" }).joined(separator: ". ")
    }

    private func planDay(isWide: Bool = false) -> some View {
        let runs = runs, day = chosenDay
        return PlanDay(day: day, meals: entries(on: day), isWide: isWide, calendar: calendar, add: { adding = .day(day) }) { mealRow($0, on: day, runs: runs) }
    }

    private func mealRow(_ entry: MealPlanEntry, on day: Date, runs: PlanRuns) -> some View {
        let meal = look(of: entry)
        return mealButton(entry, collapses: true) {
            PlanMealRow(look: meal, meal: entry.meal, note: runs.note(for: entry, minutes: meal.minutes, calendar: calendar))
        }
        .zoomSource(library.recipe(id: entry.recipeID), cornerRadius: Radius.small)
        .overlay(alignment: .top) { if mealHover == entry.id { Capsule().fill(accent).frame(height: 2) } }
        .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day, before: entry) } isTargeted: { hoverMeal(entry.id, $0) }
    }

    /// A wide window's week: cards where the columns have room for titles, and the chosen day under them.
    private var weekBoard: some View {
        // Read in the same pass that lays out the columns, so the pieces never fit a width the sidebar or Up Next has since taken.
        GeometryReader { proxy in
            Group {
                if typeSize.isAccessibilitySize {
                    openingOnChosenDay {
                        ScrollView { VStack(spacing: 4) { ForEach(days, id: \.self) { agendaPage($0) } } }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 32) {
                            weekGrid(days, look: .fitting(proxy.size.width, isWide: true))
                            planDay(isWide: true)
                        }
                        .padding(.top, 8)
                    }
                }
            }
            .contentMargins(.bottom, 20, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize)
        }
        .animation(.snappy, value: mealHover)
        .haptic(.tick, trigger: chosenDay)
        .onChange(of: weekStart) { old, new in
            // Another week shows the same weekday in it, as the iPhone's strip does.
            guard !days.contains(where: { calendar.isDate($0, inSameDayAs: chosenDay) }) else { return }
            let offset = calendar.dateComponents([.day], from: old, to: chosenDay).day ?? 0
            pickedDay = days.first { calendar.isDate($0, inSameDayAs: today) } ?? calendar.date(byAdding: .day, value: min(max(offset, 0), 6), to: new)
        }
        #if os(macOS)
        .focusable()
        .focusEffectDisabled()
        .focused($weekFocused)
        .onAppear { weekIsCovered = false }
        .onKeyPress(.leftArrow) { stepDay(-1) }
        .onKeyPress(.rightArrow) { stepDay(1) }
        .onKeyPress(.upArrow) { stepMeal(-1) }
        .onKeyPress(.downArrow) { stepMeal(1) }
        .onKeyPress(.return) { onPickedMeal { openMeal($0) } }
        // A Mac's Delete key types U+007F, which `.delete` doesn't match.
        .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7F}")]) { _ in onPickedMeal { removePicked($0) } }
        #endif
    }

    #if os(macOS)
    private func stepDay(_ step: Int) -> KeyPress.Result {
        guard !weekIsCovered, let day = calendar.date(byAdding: .day, value: step, to: chosenDay) else { return .ignored }
        choose(day)
        pickedMeal = entries(on: day).first?.id
        return .handled
    }

    private func stepMeal(_ step: Int) -> KeyPress.Result {
        let meals = entries(on: chosenDay)
        guard !weekIsCovered, !meals.isEmpty else { return .ignored }
        let here = meals.firstIndex { $0.id == pickedMeal }
        pickedMeal = meals[min(max(here.map { $0 + step } ?? 0, 0), meals.count - 1)].id
        return .handled
    }

    private func removePicked(_ entry: MealPlanEntry) {
        let meals = entries(on: chosenDay)
        let index = meals.firstIndex { $0.id == entry.id } ?? 0
        pickedMeal = (meals.dropFirst(index + 1).first ?? meals.prefix(index).last)?.id
        Task { await library.removeWithUndo(entry) }
    }

    private func onPickedMeal(_ act: (MealPlanEntry) -> Void) -> KeyPress.Result {
        guard !weekIsCovered, let entry = entries(on: chosenDay).first(where: { $0.id == pickedMeal }) else { return .ignored }
        act(entry)
        return .handled
    }
    #endif

    private var monthTitle: String {
        let week = isCompact || !showsMonth
        guard week, let first = days.first, let last = days.last else { return monthDay.wrappedValue.formatted(.dateTime.month(.wide).year()) }
        guard !calendar.isDate(first, equalTo: last, toGranularity: .month) else {
            return calendar.isDate(first, equalTo: today, toGranularity: .year) ? first.formatted(.dateTime.month(.wide)) : first.formatted(.dateTime.month(.wide).year())
        }
        return "\(first.formatted(.dateTime.month(.abbreviated))) – \(last.formatted(.dateTime.month(.abbreviated)))"
    }

    private var planBar: some View {
        let isCurrent = showsMonth ? calendar.isDate(monthDay.wrappedValue, equalTo: today, toGranularity: .month) : days.contains { calendar.isDate($0, inSameDayAs: today) }
        return PlanBar(title: monthTitle, unit: showsMonth ? "month" : "week", isCurrent: isCurrent, today: { choose(today) }) { step in
            withAnimation(.snappy) {
                if showsMonth {
                    guard let start = calendar.dateInterval(of: .month, for: monthDay.wrappedValue)?.start,
                          let month = calendar.date(byAdding: .month, value: step, to: start) else { return }
                    monthDay.wrappedValue = calendar.isDate(month, equalTo: today, toGranularity: .month) ? today : month
                } else {
                    weekStart = calendar.date(byAdding: .weekOfYear, value: step, to: weekStart) ?? weekStart
                }
            }
        }
    }

    // MARK: Month

    private var monthDay: Binding<Date> {
        Binding { pickedDay ?? today } set: { day in
            pickedDay = day
            // Smart Plan and "Plan for" work on the picked day's week.
            weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        }
    }

    /// Switching to the month opens it on the week that was showing.
    private var calendarMode: Binding<Bool> {
        Binding { showsMonth } set: { month in
            if month, !days.contains(where: { calendar.isDate($0, inSameDayAs: monthDay.wrappedValue) }) {
                pickedDay = days.contains(today) ? today : weekStart
            }
            withAnimation(.snappy) { showsMonth = month }
        }
    }

    /// A tall window lists the picked day's meals under the month; a short one gives the month all the room.
    private var monthBoard: some View {
        GeometryReader { proxy in monthBoard(cellWidth: proxy.size.width / 7) }
            .animation(.snappy, value: library.mealPlan.map(\.id))
            .animation(.snappy, value: targetedColumn)
    }

    private func monthBoard(cellWidth: CGFloat) -> some View {
        VStack(spacing: 0) {
            let runs = runs
            MonthGrid(month: monthDay.wrappedValue, calendar: calendar) { week, capacity in
                let row = MonthRow(days: week.map { DayKey.string(from: $0, calendar: calendar) }, entries: library.mealPlan, runs: runs, capacity: capacity)
                PlanColumns(count: week.count, height: .infinity) {
                    ForEach(Array(week.enumerated()), id: \.element) { column, day in monthCell(day, at: column, in: row, runs: runs, width: cellWidth).planColumns(column...column) }
                    ForEach(row.bars) { bar in
                        // Cells end between pixels, so parts that only touch show a line; these cover where they meet.
                        ForEach(Array(zip(bar.entries, bar.entries.dropFirst()).enumerated()), id: \.element.0.id) { index, pair in
                            if dragging != .meal(pair.0.id), dragging != .meal(pair.1.id) {
                                Rectangle().fill(look(of: pair.0).paper.fill)
                                    .frame(height: MonthBarPiece.height)
                                    .padding(.top, MonthBarPiece.top(bar.slot))
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                                    .planColumns((bar.column + index)...(bar.column + index + 1), anchor: .centers)
                            }
                        }
                        MonthBarLabel(look: look(of: bar.entries[0])).padding(.top, MonthBarPiece.top(bar.slot))
                            .planColumns(bar.column...(bar.column + bar.entries.count - 1))
                    }
                }
            }
            if wideHeight > 850 {
                Divider()
                ScrollView { planDay(isWide: true).padding(.vertical, 12) }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: 220)
            }
        }
    }

    private func monthCell(_ day: Date, at column: Int, in row: MonthRow, runs: PlanRuns, width: CGFloat) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let isPicked = calendar.isDate(day, inSameDayAs: monthDay.wrappedValue)
        let isInMonth = calendar.isDate(day, equalTo: monthDay.wrappedValue, toGranularity: .month)
        let hidden = row.hidden[column]
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                Button { monthDay.wrappedValue = day } label: {
                    Text(day, format: .dateTime.day())
                        .appFont(.subheadline, weight: .bold).monospacedDigit()
                        .foregroundStyle(isToday ? AnyShapeStyle(.white) : isInMonth ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                        .frame(minWidth: 28, minHeight: 28)
                        .background { if isToday { Circle().fill(accent) } }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(summary(day, runs: runs))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
                if hidden > 0 {
                    Button { overflowDay = day } label: {
                        Text("+\(hidden)").appFont(.caption, weight: .semibold).monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .frame(minWidth: 24, minHeight: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(hidden) more")
                    .popover(isPresented: Binding { overflowDay == day } set: { if !$0 { overflowDay = nil } }) {
                        ScrollView { agendaDay(day).padding(20) }
                            .frame(width: 340, height: 320)
                    }
                }
                Spacer(minLength: 0)
                // A cell too narrow for both keeps the count, whose list has a plus of its own.
                if isPicked, hidden == 0 || width > 84 {
                    Button { adding = .day(day) } label: {
                        Image(systemName: "plus").appFont(.footnote, weight: .semibold)
                            .foregroundStyle(accent)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add to \(day.formatted(.dateTime.weekday(.wide)))")
                    .accessibilityIdentifier("board.add.\(key)")
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 4)
            ForEach(row.bars.filter { $0.column <= column && column < $0.column + $0.entries.count }) { bar in
                let entry = bar.entries[column - bar.column]
                mealButton(entry, collapses: false) {
                    MonthBarPiece(paper: look(of: entry).paper, starts: bar.startsHere && entry == bar.entries.first, ends: bar.endsHere && entry == bar.entries.last)
                }
                .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day, before: entry) } isTargeted: { target(key, $0) }
                .padding(.top, MonthBarPiece.top(bar.slot))
                .accessibilityLabel(describe(entry, runs: runs, withDay: true))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .fill(targetedColumn == key ? AnyShapeStyle(accent.opacity(0.2)) : isPicked ? AnyShapeStyle(.chosenWell) : AnyShapeStyle(.clear))
                .padding(1)
        }
        .contentShape(Rectangle())
        .onTapGesture { monthDay.wrappedValue = day }
        .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day) } isTargeted: { target(key, $0) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board.day.\(key)")
    }

    /// A day as a heading over one line per meal.
    private func agendaDay(_ day: Date) -> some View {
        let meals = entries(on: day), runs = runs
        return VStack(alignment: .leading, spacing: 0) {
            dayHeader(day)
            ForEach(meals) { entry in
                mealRow(entry, on: day, runs: runs)
                if entry.id != meals.last?.id { Divider().padding(.leading, 56) }
            }
        }
    }

    /// A day of the list, which takes a drop anywhere on it.
    private func agendaPage(_ day: Date) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        return agendaDay(day)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(accent.opacity(targetedColumn == key ? 0.12 : 0))
            .contentShape(Rectangle())
            .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day) } isTargeted: { target(key, $0) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("board.day.\(key)")
            .id(key)
    }

    // MARK: iPhone

    private var selectedPage: String { centered ?? DayKey.string(from: today, calendar: calendar) }

    /// The Up Next sheet's three heights, as in Maps: its title alone, a row of cards, or every card.
    enum SheetStep: Int {
        case title, cards, all
    }

    private var compactPlanner: some View {
        Group {
            if isShort {
                // A phone on its side is too short for a sheet over the days, so Up Next sits beside them.
                HStack(spacing: 0) {
                    if showsGrid { weekPage } else { compactDays }
                    Divider()
                    if showsGrid { dayAndUpNext.frame(width: 290) } else { upNextColumn.frame(width: 300) }
                }
            } else {
                Group { if showsGrid { weekPage } else { compactDays } }
                    .overlay(alignment: .bottom) { upNextSheet }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { plannerHeight = $0 }
        #if os(iOS)
        .fullScreenCover(item: isCompact ? $adding : .constant(nil)) { AddToPlanSheet(destination: $0) }
        #endif
    }

    /// The week at a glance, with the chosen day under it, or beside it when the phone's on its side.
    private var weekPage: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    dayStrip(width: proxy.size.width)
                    if !isShort { planDay() }
                }
            }
            .contentMargins(.bottom, sheetClearance, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
        }
        .animation(.snappy, value: mealHover)
    }

    private var compactDays: some View {
        GeometryReader { proxy in
            // The days run on under the glass sheet; their scrolling stops short of it so the last meal can still be reached.
            if showsList {
                // Above the list, not over it, so the day it scrolls to starts below the strip.
                VStack(spacing: 0) {
                    dayStrip(width: proxy.size.width)
                    openingOnChosenDay { weekList }
                }
            } else {
                dayPager.environment(\.boardBottomClearance, sheetClearance)
                    .safeAreaBar(edge: .top, spacing: 0) { dayStrip(width: proxy.size.width) }
            }
        }
    }

    /// Beside the week on a phone on its side: the chosen day, then Up Next, in one scroll so neither covers the other.
    private var dayAndUpNext: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                planDay()
                VStack(spacing: 0) {
                    upNextHeader
                    upNextGrid
                }
                .padding(.horizontal, 20)
                .background { accent.opacity(targetedColumn == "upNext" ? 0.1 : 0) }
                .contentShape(Rectangle())
                .dropDestination(for: BoardCard.self) { cards, _ in
                    drop(cards, inUpNextAt: nil)
                } isTargeted: { target("upNext", $0) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("board.upNext")
            }
        }
        .contentMargins(.bottom, sheetClearance, for: .scrollContent)
        .scrollIndicators(.never)
        .animation(.snappy, value: library.upNext.map(\.id))
        .animation(.snappy, value: targetedColumn)
        .animation(.snappy, value: upNextHover)
    }

    private var sheetClearance: CGFloat { isShort ? 8 : max(0, sheetHeight - bottomInset) + 8 }

    /// Nil lets the title step hug its title; the other steps take a share of the screen.
    private var sheetContentHeight: CGFloat? {
        switch sheetStep {
        case .title: nil
        case .cards: max(220, plannerHeight * 0.42)
        case .all: max(320, plannerHeight * 0.84)
        }
    }

    private func moveSheet(_ step: Int) {
        let next = SheetStep(rawValue: min(max(sheetStep.rawValue + step, 0), SheetStep.all.rawValue)) ?? sheetStep
        withAnimation(.snappy) { sheetStep = next }
    }

    /// A day is most of the width, centered, so the days either side peek in.
    private var pagerColumnWidth: CGFloat { max(0, pagerWidth * 0.82) }
    private var pagerStride: CGFloat { pagerColumnWidth + 12 }

    /// Whole weeks either side of today, so the strip pages a week at a time.
    private var stripDays: [Date] {
        let back = calendar.date(byAdding: .day, value: -35, to: today) ?? today
        let start = calendar.dateInterval(of: .weekOfYear, for: back)?.start ?? back
        return (0..<(16 * 7)).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private func stripIndex(of key: String) -> Int? {
        stripDays.firstIndex { DayKey.string(from: $0, calendar: calendar) == key }
    }

    /// A week of days, seven across; swiping pages to the next week, and tapping a day shows it.
    private func dayStrip(width: CGFloat) -> some View {
        let days = stripDays, look = WeekGridLook.fitting(width, isWide: false, isShort: isShort)
        let week = (stripWeek ?? stripIndex(of: selectedPage).map { $0 / 7 } ?? 0) * 7
        // A lazy stack is as tall as the first week it drew, so the shown week's height is set.
        let height = showsGrid ? metrics(for: Array(days[week..<(week + 7)]), look: look, runs: runs).height + dateHeight + (isShort ? 0 : 12) : nil
        return ZStack {
            // Laid out afresh once a new width has settled, since a strip that's resized keeps its offset and shows another week.
            if width > 0, stripWidth == width {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 0) {
                        ForEach(0..<(days.count / 7), id: \.self) { week in
                            Group {
                                if showsGrid {
                                    weekGrid(Array(days[(week * 7)..<(week * 7 + 7)]), look: look)
                                } else {
                                    HStack(spacing: 6) {
                                        ForEach((week * 7)..<(week * 7 + 7), id: \.self) { index in stripPill(days[index], index: index) }
                                    }
                                    .padding(.horizontal, 12)
                                }
                            }
                            .frame(width: width)
                            .id(week)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, isShort ? 0 : 6)
                    .frame(height: height, alignment: .top)
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: stripPosition)
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: true)
                .onScrollPhaseChange { old, new in
                    stripIsMoving = new == .interacting || new == .decelerating
                    // Paging to another week shows the same weekday in it, as Calendar does.
                    guard new == .idle, old == .interacting || old == .decelerating,
                          let week = stripWeek, let index = stripIndex(of: selectedPage), index / 7 != week else { return }
                    withAnimation(.snappy) { centered = DayKey.string(from: days[week * 7 + index % 7], calendar: calendar) }
                }
            }
        }
        .frame(maxWidth: .infinity)
        // On its side a phone has room beside the strip, where the week before would show.
        .padding(.vertical, 8).clipShape(Rectangle()).padding(.vertical, -8)
        .frame(height: height)
        .onChange(of: width, initial: true) {
            stripWidth = width
            stripWeek = stripIndex(of: selectedPage).map { $0 / 7 }
        }
        .padding(.top, isShort ? 0 : 4)
        .padding(.bottom, isShort ? 0 : 8)
        .haptic(.tick, trigger: centered)
        .onAppear {
            if centered == nil { centered = DayKey.string(from: today, calendar: calendar) }
            stripWeek = stripIndex(of: selectedPage).map { $0 / 7 }
        }
        .onChange(of: centered) { _, key in
            guard let key, let day = DayKey.date(from: key, calendar: calendar) else { return }
            weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            let week = stripIndex(of: key).map { $0 / 7 }
            if week != stripWeek { withAnimation(.snappy) { stripWeek = week } }
        }
    }

    /// Only a finger turns the week from here: a strip being resized reports weeks it merely passed over.
    private var stripPosition: Binding<Int?> {
        Binding { stripWeek } set: { if stripIsMoving { stripWeek = $0 } }
    }

    private func stripPill(_ day: Date, index: Int) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        return pill(id: key, focus: pillFocus(index), top: day.formatted(.dateTime.weekday(typeSize.isAccessibilitySize ? .narrow : .abbreviated)), count: entries(on: day).count,
                    isToday: calendar.isDate(day, inSameDayAs: today)) {
            Text(day, format: .dateTime.day()).appFont(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        } select: {
            centered = key
        }
        .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day) } isTargeted: { target(key, $0) }
        .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide).month().day())), \(entries(on: day).count) meals")
        .accessibilityIdentifier("board.pill.\(key)")
    }

    /// Starts over when the meals arrive, which would push the day down from where it opened.
    private func openingOnChosenDay(@ViewBuilder _ content: () -> some View) -> some View {
        let content = content()
        return ScrollViewReader { reader in
            content.task { reader.scrollTo(DayKey.string(from: chosenDay, calendar: calendar), anchor: .top) }
        }
        .id(library.isLoaded)
    }

    /// The picked week's days one under another, for an overview; the strip's day scrolls into view.
    private var weekList: some View {
        ScrollView {
            // Not lazy: guessed heights would scroll it past the picked day.
            VStack(spacing: 4) {
                ForEach(days, id: \.self) { agendaPage($0) }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.bottom, sheetClearance, for: .scrollContent)
        .scrollPosition(id: $centered, anchor: .top)
        .scrollDismissesKeyboard(.immediately)
        .animation(.snappy, value: library.mealPlan.map(\.id))
        .animation(.snappy, value: targetedColumn)
        .animation(.snappy, value: mealHover)
    }

    /// A short capsule with its weekday on top; the picked one fills with the accent, and one under a dragged card grows.
    private func pill(id: String, focus: CGFloat, top: String, count: Int, isToday: Bool, @ViewBuilder label: () -> some View,
                      select: @escaping () -> Void) -> some View {
        let isTargeted = targetedColumn == id
        let content = label()
        return Button {
            withAnimation(.snappy) { select() }
        } label: {
            // The plain face, with the picked face over it faded in by how near the pager is to this day,
            // so the highlight slides from day to day as the pager moves instead of jumping when it stops.
            ZStack {
                pillFace(top: top, count: count, isToday: isToday, picked: false) { content }
                pillFace(top: top, count: count, isToday: isToday, picked: true) { content }
                    .opacity(focus)
            }
            .overlay {
                Capsule(style: .continuous).strokeBorder(accent, lineWidth: isTargeted ? 2 : 0)
            }
            .scaleEffect(isTargeted ? 1.15 : 1 + 0.08 * focus)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isTargeted)
        .accessibilityAddTraits(selectedPage == id ? .isSelected : [])
    }

    /// 1 for the day the pager is on, falling to 0 a day away, read from how far the pager has scrolled.
    private func pillFocus(_ index: Int) -> CGFloat {
        guard !showsList, pagerIsMoving, pagerStride > 12 else { return selectedPage == DayKey.string(from: stripDays[index], calendar: calendar) ? 1 : 0 }
        return max(0, 1 - abs(CGFloat(index) - pagerX / pagerStride))
    }

    private func pillFace(top: String, count: Int, isToday: Bool, picked: Bool, @ViewBuilder label: () -> some View) -> some View {
        VStack(spacing: 4) {
            Text(top).appFont(.caption2, weight: .semibold).textCase(.uppercase)
                .foregroundStyle(picked ? AnyShapeStyle(.white.opacity(0.85)) : isToday ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
            label()
            HStack(spacing: 3) {
                ForEach(0..<min(count, 3), id: \.self) { _ in Circle().frame(width: 4, height: 4) }
            }
            .frame(height: 4)
        }
        // A seventh of the screen holds two digits no larger than this.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
        .foregroundStyle(picked ? AnyShapeStyle(.white) : AnyShapeStyle(accent))
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(picked ? AnyShapeStyle(accent) : AnyShapeStyle(appearance.surface ?? Color.secondary.opacity(0.12)),
                    in: Capsule(style: .continuous))
        .overlay {
            if isToday, !picked { Capsule(style: .continuous).strokeBorder(accent, lineWidth: 1) }
        }
    }

    private func target(_ id: String, _ isTargeted: Bool) {
        targetedColumn = isTargeted ? id : (targetedColumn == id ? nil : targetedColumn)
    }

    /// The day columns the Mac shows, one at a time with its neighbors peeking in; the centered one is the strip's.
    private var dayPager: some View {
        // Laid out only once its width is known, so it opens centered on the picked day rather than wherever zero-width columns put it.
        Color.clear
            .overlay { if pagerWidth > 0 { pagerScroll } }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pagerWidth = $0 }
    }

    private var pagerScroll: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(stripDays, id: \.self) { day in
                    dayColumn(day)
                        .frame(width: pagerColumnWidth)
                        .id(DayKey.string(from: day, calendar: calendar))
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 12)
        }
        .scrollPosition(id: $centered, anchor: .center)
        .scrollTargetBehavior(DayPaging(stride: pagerStride, from: pagerX))
        .contentMargins(.horizontal, (pagerWidth - pagerColumnWidth) / 2, for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .onScrollPhaseChange { _, phase in pagerIsMoving = phase != .idle }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
            pagerX = x
        }
        .overlay(alignment: .leading) { pagerEdge(-1) }
        .overlay(alignment: .trailing) { pagerEdge(1) }
        .task(id: edgeHover) {
            while let step = edgeHover, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled, edgeHover == step else { return }
                withAnimation(.snappy) { centered = neighbor(of: selectedPage, by: step) }
            }
        }
        .haptic(.tick, trigger: edgeHover) { _, new in new != nil }
        .animation(.snappy, value: library.mealPlan.map(\.id))
        .animation(.snappy, value: targetedColumn)
        .animation(.snappy, value: mealHover)
    }

    /// Holding a dragged card here turns the pager toward that side; letting go drops it on the day in the middle.
    private func pagerEdge(_ step: Int) -> some View {
        Color.clear
            .frame(width: 28)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .allowsHitTesting(dragging != nil || targetedColumn != nil || edgeHover != nil)
            .dropDestination(for: BoardCard.self) { cards, _ in
                edgeHover = nil
                guard let day = DayKey.date(from: selectedPage, calendar: calendar) else { return false }
                return drop(cards, on: day)
            } isTargeted: { on in
                edgeHover = on ? step : (edgeHover == step ? nil : edgeHover)
            }
            .accessibilityHidden(true)
    }

    private func neighbor(of key: String, by step: Int) -> String {
        guard let day = DayKey.date(from: key, calendar: calendar),
              let next = calendar.date(byAdding: .day, value: step, to: day) else { return key }
        return DayKey.string(from: next, calendar: calendar)
    }

    // MARK: Up Next

    /// Up Next on iPhone: a glass sheet over the bottom of the plan, like Find My's. Low, it shows a row of cards;
    /// pulled up, all of them. Cards drag both ways between it and the days.
    private var upNextSheet: some View {
        let queue = library.upNext
        // Down to the bottom of the screen, like Maps: the cards scroll to the sheet's edge and come to rest above the home indicator.
        // Closed with only the home indicator below, the sheet stays slim and lets the indicator overlap it, as Maps does.
        let bottomPadding = sheetStep == .title && bottomInset < 50 ? 0 : max(bottomInset, 12)
        // The header moves the sheet, so a card can still be pressed and dragged out; pulling past the top of the cards lowers it.
        return ScrollView {
            if sheetStep != .title { upNextGrid.padding(.horizontal, 20).transition(.opacity) }
        }
        .scrollIndicators(.never)
        .scrollDisabled(sheetStep == .title)
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, bottomPadding, for: .scrollContent)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < -40 } action: { _, pulled in
            if pulled { moveSheet(-1) }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Up Next").appFont(.title2, weight: .bold).lineLimit(1).minimumScaleFactor(0.7)
                    if !queue.isEmpty { Text("\(queue.count)").appFont(.headline).foregroundStyle(.secondary) }
                    Spacer(minLength: 8)
                    if sheetStep != .title {
                        Button { adding = .upNext } label: {
                            Label("Add", systemImage: "plus")
                                .appFont(.headline)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 40)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .accessibilityLabel("Add to Up Next")
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                        .transition(.scale.combined(with: .opacity))
                    } else if !typeSize.isAccessibilitySize {
                        UpNextPeek(items: queue) { peek($0) }
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                            .transition(.opacity)
                    }
                }
            }
            // The grabber floats over the top edge, so closed, the title sits in the middle of the sheet.
            .padding(.top, sheetStep == .title ? 18 : 22)
            .padding(.bottom, sheetStep == .title ? 18 : 10)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) {
                Capsule().fill(.secondary.opacity(0.5)).frame(width: 36, height: 5).padding(.top, 7)
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { sheetStep = sheetStep == .title ? .cards : .title } }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeaderHeight = $0 }
            .gesture(DragGesture(minimumDistance: 12).onEnded { value in
                withAnimation(.snappy) {
                    if value.translation.height < -30 { moveSheet(1) } else if value.translation.height > 30 { moveSheet(-1) }
                }
            })
        }
        .scrollEdgeEffectStyle(.hard, for: .top)
        // Each step has its own height, as a Maps sheet does; the cards fill whatever the step gives them.
        .frame(height: (sheetContentHeight ?? sheetHeaderHeight) + bottomPadding, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .background {
            ZStack {
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: dismissKeyboard)
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(accent.opacity(targetedColumn == "upNext" ? 0.12 : 0))
            }
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 40, style: .continuous))
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .ignoresSafeArea(edges: .bottom)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if sheetStep != .all { sheetHeight = $0 } }
        .dropDestination(for: BoardCard.self) { cards, _ in
            drop(cards, inUpNextAt: nil)
        } isTargeted: { target("upNext", $0) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board.upNext")
        .animation(.snappy, value: queue.map(\.id))
        .animation(.snappy, value: targetedColumn)
        .animation(.snappy, value: upNextHover)
    }

    @ViewBuilder
    private func peek(_ item: UpNextItem) -> some View {
        switch item {
        case .recipe(let recipe):
            RecipeImageView(recipe: recipe)
                .movable(.recipe(recipe.id), dragging: $dragging, collapses: false) { BoardCardView(recipe: recipe, title: recipe.title, subtitle: nil).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
        case .note(let note):
            PaperPicture(food: FoodMatcher.food(named: note.title) ?? .bowl)
                .movable(.note(note.id), dragging: $dragging, collapses: false) { BoardCardView(recipe: nil, title: note.title, subtitle: nil).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
        }
    }

    @ViewBuilder
    private func upNextCard(_ item: UpNextItem, tile: Bool = false) -> some View {
        switch item {
        case .recipe(let recipe):
            Button { openRecipe(recipe.id) } label: { BoardCardView(recipe: recipe, title: recipe.title, subtitle: nil, tile: tile) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("board.card.\(recipe.title)")
                .movable(.recipe(recipe.id), dragging: $dragging, collapses: !tile) { BoardCardView(recipe: recipe, title: recipe.title, subtitle: nil).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
                .contextMenu {
                    Menu("Plan for", systemImage: "calendar.badge.plus") {
                        dayButtons { day in
                            Haptic.drop.play()
                            Task { await library.plan(recipe, on: day, meal: AppSettings.defaultMeal()) }
                        }
                    }
                    Button("Made It", systemImage: "checkmark.circle") {
                        Haptic.done.play()
                        Task { await library.logMade(recipe) }
                    }
                    Divider()
                    Button("Remove from Up Next", systemImage: "minus.circle", role: .destructive) { Task { await remove(item) } }
                }
        case .note(let note):
            Button { openNote = note } label: { BoardCardView(recipe: nil, title: note.title, subtitle: "No recipe yet", tile: tile) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("board.card.\(note.title)")
                .movable(.note(note.id), dragging: $dragging, collapses: !tile) { BoardCardView(recipe: nil, title: note.title, subtitle: nil).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
                .contextMenu {
                    Menu("Plan for", systemImage: "calendar.badge.plus") {
                        dayButtons { day in
                            Haptic.drop.play()
                            Task { await library.plan(note, on: day, meal: AppSettings.defaultMeal()) }
                        }
                    }
                    Button("Make It an Idea", systemImage: "lightbulb") { Task { await library.makeIdea(from: note) } }
                    Divider()
                    Button("Remove from Up Next", systemImage: "minus.circle", role: .destructive) { Task { await remove(item) } }
                }
        }
    }

    // MARK: Days

    private func dayHeader(_ day: Date) -> some View {
        let isToday = calendar.isDate(day, inSameDayAs: today)
        return HStack(spacing: 6) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    Text(day, format: .dateTime.weekday(.wide)).appFont(.headline).lineLimit(1).minimumScaleFactor(0.6)
                    Text(isToday ? "Today" : day.formatted(.dateTime.month(.abbreviated).day())).appFont(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                Text(day, format: .dateTime.weekday(.wide)).appFont(.headline)
                Text(day, format: .dateTime.month(.abbreviated).day()).appFont(.subheadline).foregroundStyle(.secondary)
                if isToday {
                    Text("Today").appFont(.caption2, weight: .bold).textCase(.uppercase)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Theme.accent, in: Capsule()).foregroundStyle(.white)
                }
            }
            Spacer(minLength: 8)
            addToDayButton(day)
        }
        .foregroundStyle(isToday ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.primary))
    }

    private func dayColumn(_ day: Date) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        return BoardColumn(isTargeted: targetedColumn == key) {
            dayHeader(day)
        } cards: {
            ForEach(Meal.allCases, id: \.self) { meal in mealSection(meal, on: day) }
            if entries(on: day).isEmpty, targetedColumn != key, dragging == nil {
                Text("Nothing planned yet. Add a meal, or drag one in from Up Next.")
                    .appFont(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } footer: {
            EmptyView()
        }
        .dropDestination(for: BoardCard.self) { cards, _ in
            drop(cards, on: day)
        } isTargeted: { targetedColumn = $0 ? key : (targetedColumn == key ? nil : targetedColumn) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board.day.\(key)")
    }

    /// A meal's rows under its name. Empty meals only show while something is being dragged, as places to drop it.
    @ViewBuilder
    private func mealSection(_ meal: Meal, on day: Date) -> some View {
        let meals = entries(on: day).filter { $0.meal == meal }
        let sectionKey = "\(DayKey.string(from: day, calendar: calendar))/\(meal.rawValue)"
        if !meals.isEmpty || dragging != nil || targetedColumn == sectionKey {
            VStack(alignment: .leading, spacing: 0) {
                Label(meal.title, systemImage: meal.symbol)
                    .eyebrow()
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
                ForEach(Array(meals.enumerated()), id: \.element.id) { index, entry in
                    VStack(spacing: 0) {
                        if mealHover == entry.id { DropSlot().padding(.vertical, 4) }
                        mealCard(entry)
                        if index < meals.count - 1 { Divider().padding(.leading, 70) }
                    }
                    .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day, before: entry) } isTargeted: { hoverMeal(entry.id, $0) }
                }
                if targetedColumn == sectionKey || (meals.isEmpty && dragging != nil) {
                    DropSlot().padding(.vertical, 4).opacity(targetedColumn == sectionKey ? 1 : 0.5)
                }
            }
            .contentShape(Rectangle())
            .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, on: day, meal: meal) } isTargeted: { target(sectionKey, $0) }
        }
    }

    private func mealCard(_ entry: MealPlanEntry, tile: Bool = false) -> some View {
        let recipe = library.recipe(id: entry.recipeID)
        let subtitle: String? = recipe == nil ? "No recipe yet" : nil
        return mealButton(entry, collapses: !tile) {
            BoardCardView(recipe: recipe, title: entry.title, subtitle: tile ? entry.meal.title : subtitle, symbol: tile ? entry.meal.symbol : nil, tile: tile)
        }
    }

    /// Whatever a meal looks like, it opens, drags and offers the same menu.
    private func mealButton(_ entry: MealPlanEntry, collapses: Bool, preview: AnyView? = nil, tap: (() -> Void)? = nil, @ViewBuilder label: () -> some View) -> some View {
        let recipe = library.recipe(id: entry.recipeID)
        return Button {
            if let tap { tap() } else { openMeal(entry) }
        } label: { label() }
        .buttonStyle(.plain)
        .accessibilityIdentifier("board.card.\(entry.title)")
        .movable(.meal(entry.id), dragging: $dragging, collapses: collapses) {
            if let preview { preview } else { BoardCardView(recipe: recipe, title: entry.title, subtitle: nil).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
        }
        .contextMenu {
            Menu("Meal", systemImage: "fork.knife") {
                ForEach(Meal.allCases, id: \.self) { meal in
                    Button(meal.title, systemImage: meal.symbol) {
                        var changed = entry
                        changed.meal = meal
                        Task { await library.update(changed) }
                    }
                }
            }
            Menu("Move to", systemImage: "calendar") { dayButtons(week(of: entry)) { day in move(entry, to: day) } }
            if recipe != nil, !library.hasLeftovers(of: entry, calendar: calendar) {
                Button("Plan Leftovers Tomorrow", systemImage: "takeoutbag.and.cup.and.straw") { Task { await library.planLeftovers(of: entry, calendar: calendar) } }
            }
            Button("Back to Up Next", systemImage: "text.line.first.and.arrowtriangle.forward") { Task { await library.unplan(entry) } }
            Divider()
            Button("Remove", systemImage: "trash", role: .destructive) { Task { await library.removeWithUndo(entry) } }
        }
    }

    private func week(of entry: MealPlanEntry) -> [Date] {
        guard let day = DayKey.date(from: entry.day, calendar: calendar),
              let start = calendar.dateInterval(of: .weekOfYear, for: day)?.start else { return days }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private func dayButtons(_ choices: [Date]? = nil, _ action: @escaping (Date) -> Void) -> some View {
        ForEach(choices ?? days, id: \.self) { day in
            Button(day.formatted(.dateTime.weekday(.wide))) { action(day) }
        }
    }

    /// Small photo cards, as many to a row as fit.
    private static let miniColumns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    private func addToDayButton(_ day: Date) -> some View {
        Button { adding = .day(day) } label: {
            Image(systemName: "plus")
                .appFont(.headline)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(accent)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Add to \(day.formatted(.dateTime.weekday(.wide)))")
        .accessibilityIdentifier("board.add.\(DayKey.string(from: day, calendar: calendar))")
    }

    private func hoverMeal(_ id: UUID, _ isTargeted: Bool) {
        mealHover = isTargeted ? id : (mealHover == id ? nil : mealHover)
    }

    // MARK: Dropping

    private func drop(_ cards: [BoardCard], inUpNextAt index: Int?) -> Bool {
        guard !cards.isEmpty else { return false }
        Task {
            for card in cards {
                var id: UUID?
                switch card {
                case .recipe(let recipeID):
                    guard let recipe = library.recipe(id: recipeID) else { continue }
                    if !recipe.wantToCook { await library.setQueued(recipe, true) }
                    id = recipeID
                case .note(let noteID):
                    id = noteID
                case .meal(let entryID):
                    guard let entry = library.mealPlan.first(where: { $0.id == entryID }) else { continue }
                    await library.unplan(entry)
                    id = entry.recipeID ?? library.upNextNotes.first { $0.title.localizedCaseInsensitiveCompare(entry.title) == .orderedSame }?.id
                case .web(let url, let title):
                    finds.queue(FoundRecipe(link: url, title: title), at: index)
                }
                if let id, let index { await library.moveQueued(id, to: index) }
            }
        }
        return true
    }

    /// Drops on a day, just before `target` when one's under the drag, else after the rest of its kind of meal.
    private func drop(_ cards: [BoardCard], on day: Date, before target: MealPlanEntry? = nil, meal chosen: Meal? = nil) -> Bool {
        guard !cards.isEmpty else { return false }
        let meal = target?.meal ?? chosen ?? AppSettings.defaultMeal()
        Task {
            for card in cards {
                switch card {
                case .recipe(let id):
                    guard let recipe = library.recipe(id: id) else { continue }
                    await library.plan(recipe, on: day, meal: meal, before: target)
                case .note(let id):
                    guard let note = library.upNextNotes.first(where: { $0.id == id }) else { continue }
                    await library.plan(note, on: day, meal: meal, before: target)
                case .meal(let id):
                    guard let entry = library.mealPlan.first(where: { $0.id == id }) else { continue }
                    if let chosen, target == nil {
                        var retimed = entry
                        retimed.meal = chosen
                        await library.place(retimed, on: DayKey.string(from: day, calendar: calendar), before: nil)
                    } else if target == nil { move(entry, to: day) } else { await library.place(entry, on: DayKey.string(from: day, calendar: calendar), before: target) }
                case .web(let url, let title):
                    await finds.plan(FoundRecipe(link: url, title: title), on: day, meal: meal, before: target)
                }
            }
        }
        return true
    }

    private func move(_ entry: MealPlanEntry, to day: Date) {
        let key = DayKey.string(from: day, calendar: calendar)
        guard entry.day != key else { return }
        Task { await library.place(entry, on: key, before: nil) }
    }
}

/// Where a dragged card will land.
private struct DropSlot: View {
    @Environment(\.appAccent) private var accent
    var tile = false

    var body: some View {
        RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
            .fill(accent.opacity(0.1))
            .strokeBorder(accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .frame(height: tile ? nil : 60)
            .aspectRatio(tile ? 0.8 : nil, contentMode: .fit)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .accessibilityHidden(true)
    }
}

private extension View {
    /// Drags `card`, leaving no copy behind: the card hides while it's lifted, and in a column its space closes up.
    func movable(_ card: BoardCard, dragging: Binding<BoardCard?>, collapses: Bool, @ViewBuilder preview: @escaping () -> some View) -> some View {
        let lifted = dragging.wrappedValue == card
        return opacity(lifted ? 0 : 1)
            .frame(height: lifted && collapses ? 0 : nil)
            .clipped()
            .draggable(card, preview: preview)
            .modifier(DragTracking(card: card, dragging: dragging))
            .animation(.snappy, value: lifted)
    }
}

/// Older systems can't follow a drag session, so there the card stays put while its preview moves.
private struct DragTracking: ViewModifier {
    let card: BoardCard
    @Binding var dragging: BoardCard?

    func body(content: Content) -> some View {
        if #available(iOS 27.0, macOS 26.0, *) {
            content.onDragSessionUpdated { session in
                switch session.phase {
                case .initial, .active: if dragging != card { dragging = card }
                default: if dragging == card { dragging = nil }
                }
            }
        } else {
            content
        }
    }
}

extension EnvironmentValues {
    /// How much of a day column's foot the Up Next sheet covers.
    @Entry var boardBottomClearance: CGFloat = 0
}

private struct BoardColumn<Header: View, Cards: View, Footer: View>: View {
    @Environment(\.appearance) private var appearance
    @Environment(\.appAccent) private var accent
    @Environment(\.boardBottomClearance) private var bottomClearance
    let isTargeted: Bool
    @ViewBuilder let header: Header
    @ViewBuilder let cards: Cards
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            // The add field follows the meals rather than sitting at the column's foot, so a short day reads top to bottom
            // and stays in view when the Up Next sheet covers the lower half.
            ScrollView {
                VStack(spacing: 8) {
                    cards
                    footer
                }
            }
            .contentMargins(.bottom, bottomClearance, for: .scrollContent)
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, bottomClearance > 0 ? 0 : 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background { Color.clear.contentShape(Rectangle()).onTapGesture(perform: dismissKeyboard) }
        .background(appearance.surface ?? Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .background(accent.opacity(isTargeted ? 0.14 : 0), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
                .strokeBorder(accent, lineWidth: isTargeted ? 2 : 0)
        }
        .scaleEffect(isTargeted ? 1.015 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isTargeted)
        .contentShape(Rectangle())
    }
}

private struct BoardCardView: View {
    @Environment(\.appearance) private var appearance
    @Environment(\.appAccent) private var accent
    let recipe: Recipe?
    let title: String
    let subtitle: String?
    var symbol: String?
    var tile = false

    var body: some View {
        if tile { tileBody } else { rowBody }
    }

    /// A photo card: the meal as a chip on top, the title over a scrim at the bottom.
    private var tileBody: some View {
        Color.clear
            .aspectRatio(0.8, contentMode: .fit)
            .overlay {
                if let recipe {
                    RecipeImageView(recipe: recipe)
                } else {
                    accent.opacity(0.14).overlay { Image(systemName: "text.quote").appFont(.title3).foregroundStyle(accent) }
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(title)
                    .appFont(.footnote, weight: .semibold)
                    .lineLimit(2)
                    .foregroundStyle(recipe == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.white))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        if recipe != nil { LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom) }
                    }
            }
            .overlay(alignment: .topLeading) {
                if let subtitle {
                    Label {
                        Text(subtitle)
                    } icon: {
                        if let symbol { Image(systemName: symbol) }
                    }
                    .appFont(.caption2, weight: .semibold)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            .zoomSource(recipe, cornerRadius: Radius.medium)
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
    }

    /// A list row like the App Store's: picture, title, and the meal or a note under it.
    private var rowBody: some View {
        ThumbnailRow(title: title, thumbnailSize: 52) {
            Group {
                if let recipe {
                    RecipeImageView(recipe: recipe)
                } else {
                    accent.opacity(0.12).overlay { Image(systemName: "text.quote").foregroundStyle(accent) }
                }
            }
            .zoomSource(recipe, cornerRadius: 12)
        } subtitle: {
            if let subtitle {
                Label {
                    Text(subtitle)
                } icon: {
                    if let symbol { Image(systemName: symbol) }
                }
                .labelStyle(.titleAndIcon)
            }
        }
        .padding(.horizontal, 4)
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private extension View {
    @ViewBuilder
    func zoomSource(_ recipe: Recipe?, cornerRadius: CGFloat) -> some View {
        if let recipe { recipeZoomSource(recipe.id, in: "board", cornerRadius: cornerRadius) } else { self }
    }
}

extension View {
    // A drag preview is drawn outside the window's view tree, so it gets none of the app's environment.
    func dragPreviewEnvironment(_ library: RecipeLibrary, accent: Color, appearance: ThemePalette) -> some View {
        frame(width: 220)
            .background(appearance.surface ?? Color(white: 0.5, opacity: 0.15))
            .background(.background)
            .environmentObject(library)
            .environment(\.appAccent, accent)
            .environment(\.appearance, appearance)
    }
}

/// Puts the keyboard away; a tap on the board's empty space calls it, so any field closes the way it opened.
@MainActor
func dismissKeyboard() {
    #if os(iOS)
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    #endif
}

/// A page per day: a swipe always comes to rest on a day, and on the one next to where it started, never between two.
private struct DayPaging: ScrollTargetBehavior {
    let stride: CGFloat
    let from: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard stride > 0 else { return }
        var page = (target.rect.minX / stride).rounded()
        // Only a swipe is held to one day; a jump to a day, as when the pager opens on today, lands where it's aimed.
        if context.velocity != .zero {
            let here = (from / stride).rounded()
            page = min(max(page, here - 1), here + 1)
        }
        target.rect.origin.x = max(0, page * stride)
    }
}

