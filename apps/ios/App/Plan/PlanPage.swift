import RecipeKit
import SwiftUI

/// What's coming up: today and the days after it as a list of dishes, with Up Next under it, or beside it where there's room.
struct PlanPage: View {
    private let finds = Finds()
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    @EnvironmentObject private var router: AppRouter
    @Environment(\.referenceDate) private var fixedNow
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A Mac window's search lists its results where Up Next sits, so Up Next steps aside while there are any.
    @Environment(\.windowSearchIsShowing) private var windowSearchIsShowing
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenMeals = ""
    @AppStorage(AppSettings.Key.mealtimes) private var mealtimes = ""
    @AppStorage(AppSettings.Key.weekStart) private var weekStart = AppSettings.WeekStart.system.rawValue
    @AppStorage("comingUpShowsMonth") private var showsMonth = false
    let open: (UUID) -> Void

    @State private var clock = Date()
    @State private var adding: PlanDestination?
    @State private var smartPlanning: Bool
    @State private var creatingPlan = false
    @State private var openNote: UpNextNote?
    @State private var typedMeal: MealPlanEntry?
    @State private var showsEarlier = false
    /// Free days shown one by one.
    @State private var unfolded: Set<String> = []
    /// The month's picked day; its month is the one shown.
    @State private var pickedDay: Date?
    /// What a drag is over: a day, a meal or a place in Up Next.
    @State private var target: String?
    @State private var dragging: BoardCard?
    @State private var titleIsAway = false
    #if os(macOS)
    /// The meal the arrow keys are on.
    @State private var pickedMeal: UUID?
    @FocusState private var isFocused: Bool
    /// A page opened over this one doesn't take its keys, and Delete mustn't remove a meal nobody can see.
    @State private var isCovered = false
    #endif

    init(open: @escaping (UUID) -> Void, showsSmartPlan: Bool = false) {
        self.open = open
        _smartPlanning = State(initialValue: showsSmartPlan)
    }

    // MARK: Days

    private var now: Date { fixedNow ?? clock }
    private var calendar: Calendar { AppSettings.calendar(weekStart: weekStart) }
    private var today: Date { calendar.startOfDay(for: now) }
    private var chosenDay: Date { pickedDay ?? today }
    private func key(_ day: Date) -> String { DayKey.string(from: day, calendar: calendar) }
    private func date(_ key: String) -> Date { DayKey.date(from: key, calendar: calendar) ?? today }
    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }

    private var meal: Meal { [Meal.dinner, .lunch, .breakfast].first { !AppSettings.hiddenMeals(hiddenMeals).contains($0) } ?? .dinner }
    private var editor: PlanEditor { PlanEditor(library: library, cook: cook, finds: finds, calendar: calendar, meal: meal) }

    /// Too late to put anything on today's table.
    private var todayIsOver: Bool {
        calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now) > Mealtimes(rawValue: mealtimes)[meal]
    }

    /// The first night there's still time to plan, which gets the inviting card when it's free.
    private var offered: Date { todayIsOver ? day(1) : today }

    private func agenda(from first: Date, through last: Date) -> [PlanAgenda.Row] {
        PlanAgenda(library.mealPlan, from: first, through: last, leading: meal, apart: unfolded.union([key(today), key(offered)]), calendar: calendar) {
            library.recipe(id: $0.recipeID)?.totalMinutes
        }.rows
    }

    /// The next seven days, and on to the last one planned.
    private var coming: [PlanAgenda.Row] {
        let last = library.mealPlan.map(\.day).max().map(date) ?? today
        return agenda(from: today, through: min(max(day(6), last), day(60)))
    }

    private var earlier: [PlanAgenda.Row] { agenda(from: day(-14), through: day(-1)).filter { !$0.isFree } }

    private var title: String {
        let shown = showsMonth ? chosenDay : today
        return shown.formatted(calendar.isDate(shown, equalTo: today, toGranularity: .year) ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
    }

    private func name(_ day: Date) -> String {
        if calendar.isDate(day, inSameDayAs: today) { return meal == .dinner ? "Tonight" : "Today" }
        return day < self.day(7) ? day.formatted(.dateTime.weekday(.abbreviated)) : day.formatted(.dateTime.weekday(.abbreviated).day())
    }

    private var choices: [(day: Date, name: String)] {
        (0..<7).map { offset in (day(offset), offset == 0 ? "Today" : offset == 1 ? "Tomorrow" : day(offset).formatted(.dateTime.weekday(.wide))) }
    }

    // MARK: Page

    private var isCompact: Bool {
        #if os(iOS)
        sizeClass != .regular
        #else
        false
        #endif
    }

    private var isShort: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    private var isLoading: Bool { !library.isLoaded && library.mealPlan.isEmpty }
    private var section: CGFloat { isShort ? KitchenSpace.shortSection : KitchenSpace.section }

    var body: some View {
        GeometryReader { space in
            let fold = space.verticalFold
            if fold != nil || (space.size.width >= 600 && !typeSize.isAccessibilitySize), !windowSearchIsShowing {
                let side = min(max(space.size.width * 0.38, 270), 400)
                HStack(spacing: 0) {
                    scroll(movesTitle: true) { days(margin: 20) }.frame(width: fold?.minX ?? space.size.width - side)
                    if let fold { Color.clear.frame(width: fold.width) }
                    scroll { upNext(isColumn: true, margin: 20, isNarrow: !isShort && (fold.map { space.size.width - $0.maxX } ?? side) < 300).padding(.trailing, isShort ? 0 : 8) }
                        .frame(maxWidth: .infinity)
                }
            } else {
                scroll(movesTitle: true) {
                    VStack(alignment: .leading, spacing: section) {
                        days(margin: 20)
                        upNext(isColumn: false, margin: 20)
                    }
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .themedCanvas()
        .calmsMotion()
        .haptic(.tick, trigger: target) { _, new in new != nil }
        .onChange(of: router.add) { _, wanted in
            guard wanted == .plan else { return }
            router.add = nil
            adding = .day(today)
        }
        .onChange(of: scenePhase) { if scenePhase == .active { clock = Date() } }
        .toolbar { toolbar }
        #if os(iOS)
        .fullScreenCover(item: isCompact ? $adding : .constant(nil)) { AddToPlanSheet(destination: $0) }
        #endif
        .panel(item: isCompact ? .constant(nil) : $adding) { AddToPlanSheet(destination: $0) }
        .panel(item: $openNote) { FreeTextSheet(item: .note($0), open: openRecipe) }
        .panel(item: $typedMeal) { FreeTextSheet(item: .entry($0), open: openRecipe) }
        .panel(isPresented: $smartPlanning) { SmartPlanSheet(weekStart: firstPlanned) }
        .panel(isPresented: $creatingPlan) {
            PlanCreatorSheet(weekStart: firstPlanned) {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    smartPlanning = true
                }
            }
        }
        #if os(macOS)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isCovered = false }
        .onKeyPress(.upArrow) { step(-1) }
        .onKeyPress(.downArrow) { step(1) }
        .onKeyPress(.return) { onPicked { openMeal($0) } }
        // A Mac's Delete key types U+007F, which `.delete` doesn't match.
        .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7F}")]) { _ in onPicked { removePicked($0) } }
        #endif
    }

    /// The planners fill seven days from here.
    private var firstPlanned: Date { showsMonth ? max(chosenDay, today) : today }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .principal) {
            let shows = titleIsAway || (isShort && !showsMonth)
            Text(title).appFont(.headline).opacity(shows ? 1 : 0).animation(Motion.turn, value: titleIsAway)
                .accessibilityHidden(!shows)
        }
        #endif
        if isShort, !showsMonth, !earlier.isEmpty {
            ToolbarItem(placement: .primaryAction) { earlierButton.labelStyle(.iconOnly) }
        }
        ToolbarItem(placement: .primaryAction) {
            Toggle(isOn: $showsMonth.animation(Motion.turn)) { Label("Month", systemImage: "calendar") }
                .help(showsMonth ? "Show Coming Up" : "Show Month")
                .accessibilityIdentifier("board.month")
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Create a Plan", systemImage: "checklist") { creatingPlan = true }
                Button("Smart Plan", systemImage: "sparkles") { smartPlanning = true }.disabled(library.recipes.isEmpty)
            } label: { Label("Plan My Week", systemImage: "sparkles") }
        }
    }

    private func scroll(movesTitle: Bool = false, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                content()
                    .padding(.top, isShort ? 8 : 12)
                    .padding(.bottom, 24)
                    .id("plan.top")
            }
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 44 } action: { _, away in if movesTitle { titleIsAway = away } }
            .onChange(of: showsMonth) { if movesTitle { withAnimation(Motion.turn) { reader.scrollTo("plan.top", anchor: .top) } } }
            .onChange(of: showsEarlier) {
                guard showsEarlier, let last = earlier.last else { return }
                Task { withAnimation(Motion.turn) { reader.scrollTo(last.id, anchor: .top) } }
            }
        }
    }

    private func upNext(isColumn: Bool, margin: CGFloat, isNarrow: Bool = false) -> some View {
        let next = PlanAgenda.nextOpen(for: meal, in: library.mealPlan, from: offered, calendar: calendar)
        return PlanUpNext(isColumn: isColumn, isNarrow: isNarrow, margin: margin, next: (next, name(next)), choices: choices, editor: editor, open: openRecipe,
                          openNote: { openNote = $0 }, add: { adding = .upNext }, dragging: $dragging, target: $target)
            .padding(.top, isColumn && !isShort ? 8 : 0)
    }

    private var earlierButton: some View {
        Button { withAnimation(Motion.turn) { showsEarlier.toggle() } } label: {
            Label(showsEarlier ? "Hide Earlier" : "Earlier", systemImage: "clock.arrow.circlepath")
                .appFont(.subheadline, weight: .semibold)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("board.earlier")
    }

    private func days(margin: CGFloat) -> some View {
        let runs = PlanRuns(library.mealPlan, calendar: calendar)
        return VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 28 : 16) {
            if !isShort || showsMonth {
                let arrangement = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 4))
                arrangement {
                    Text(title).displayTitle().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).accessibilityAddTraits(.isHeader)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    if showsMonth { HStack(spacing: 4) { monthButtons } } else if !earlier.isEmpty { earlierButton.buttonStyle(.plain).foregroundStyle(.secondary) }
                }
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : 8)
                .rises(once: "plan.title")
            }
            if isLoading {
                placeholder
            } else if showsMonth {
                PlanMonth(chosen: chosenDay, today: today, calendar: calendar, meal: meal, target: target, summary: summary, choose: choose,
                          drop: { editor.drop($0, on: $1) }, aim: aim)
                    .padding(.horizontal, -8)
                    .padding(.bottom, 8)
                    .rises(once: "plan.month")
                ForEach(agenda(from: chosenDay, through: chosenDay)) { row($0, runs) }
            } else {
                if showsEarlier { ForEach(earlier) { row($0, runs) } }
                ForEach(coming) { row($0, runs) }
            }
        }
        .padding(.leading, typeSize.isAccessibilitySize ? margin : margin - 8)
        .padding(.trailing, margin)
        .animation(Motion.place, value: library.mealPlan)
        .animation(Motion.turn, value: unfolded)
    }

    private var placeholder: some View {
        ForEach(0..<4, id: \.self) { index in
            PlanDayRow(id: "loading.\(index)", days: [day(index)], isFolded: false, isToday: false) {
                RoundedRectangle(cornerRadius: Radius.large, style: .continuous).fill(.well).frame(height: index == 0 ? 200 : 120)
            }
        }
        .loadingPlaceholder()
    }

    // MARK: Rows

    private func aim(_ id: String, _ isOn: Bool) { target = isOn ? id : target == id ? nil : target }

    private func row(_ row: PlanAgenda.Row, _ runs: PlanRuns) -> some View {
        let dates = row.days.map(date), isToday = row.days[0] == key(today), isPast = dates[0] < today
        return PlanDayRow(id: row.id, days: dates, isFolded: row.isFolded, isToday: isToday, isTargeted: target == row.id,
                          add: row.isFree || row.days.count > 1 ? nil : { adding = .day(dates[0]) }) {
            if row.isFree { free(row, dates, isToday: isToday) } else { planned(row, runs, isToday: isToday, isPast: isPast) }
        }
        .modifier(DayDrop(days: dates, isJoined: !row.isFree && dates.count > 1, drop: { cards, day in
            editor.drop(cards, on: day, leading: row.dishes.first { $0.day == key(day) })
        }) { aim(row.id, $0) })
        .task(id: target == row.id && row.isFolded) {
            guard target == row.id, row.isFolded, (try? await Task.sleep(for: .milliseconds(650))) != nil else { return }
            unfolded.formUnion(row.days)
        }
        .transition(.planPiece)
        .accessibilityIdentifier("board.day.\(row.id)")
        .id(row.id)
    }

    private var openTitle: String {
        guard offered == today else { return "Nothing for \(offered.formatted(.dateTime.weekday(.wide)))" }
        return meal == .dinner ? "Nothing for tonight" : "Nothing for \(meal.rawValue)"
    }

    @ViewBuilder
    private func free(_ row: PlanAgenda.Row, _ dates: [Date], isToday: Bool) -> some View {
        let isOffered = dates == [offered]
        Button {
            if row.isFolded { unfolded.formUnion(row.days) } else { adding = .day(dates[0], meal) }
        } label: {
            if isOffered {
                PlanOpenCard(title: openTitle, hint: library.upNext.isEmpty ? "Find something to cook." : "Pick something from Up Next.", height: isShort ? 170 : 220)
            } else {
                PlanFreeLine(title: isToday ? "Nothing planned" : PlanFreeLine.title(row.days.count, meal), isFolded: row.isFolded)
            }
        }
        .buttonStyle(.plain)
        .modifier(FreeEntrance(name: "plan.free.\(row.id)", isCard: isOffered))
        .accessibilityHint(row.isFolded ? "Shows each day" : "Adds a meal")
        .accessibilityIdentifier(row.isFolded ? "board.free.\(row.id)" : "board.add.\(row.id)")
    }

    private func planned(_ row: PlanAgenda.Row, _ runs: PlanRuns, isToday: Bool, isPast: Bool) -> some View {
        let entry = row.dishes[0], recipe = library.recipe(id: entry.recipeID)
        return VStack(alignment: .leading, spacing: 0) {
            mealButton(entry, leftovers: Array(row.dishes.dropFirst())) {
                PlanDishCard(entry: entry, recipe: recipe, hasMark: canBeMade(entry), detail: detail(row, runs), height: isShort ? 160 : isToday ? 216 : isPast ? 120 : 172)
                    .zoomSource(recipe, cornerRadius: Radius.large)
            }
            .overlay(alignment: .topTrailing) { made(entry, isOnPhoto: true).padding(6) }
            .overlay { picked(entry, Radius.large) }
            .lands(once: "plan.\(entry.id)", tilt: -3)
            ForEach(row.others) { other in
                HStack(spacing: 4) {
                    mealButton(other) { PlanMealLine(meal: other.meal.title, title: title(other)) }
                    made(other, isOnPhoto: false).padding(.trailing, 6)
                }
                .overlay(alignment: .top) { if target == other.id.uuidString { Capsule().fill(accent).frame(height: 3) } }
                .overlay { picked(other, Radius.small) }
                .dropDestination(for: BoardCard.self) { cards, _ in editor.drop(cards, on: date(other.day), before: other) } isTargeted: { aim(other.id.uuidString, $0) }
                .padding(.leading, 6)
                .slidesIn(once: "plan.\(other.id)")
            }
            if row.lacks(meal), !isPast, !(isToday && todayIsOver) {
                Button { adding = .day(date(row.days[0]), meal) } label: {
                    Label(meal.title, systemImage: "plus").appFont(.subheadline, weight: .semibold)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .padding(.leading, 6)
                .slidesIn(once: "plan.add.\(row.id)")
                .accessibilityLabel("Add \(meal.title)")
                .accessibilityIdentifier("board.add.\(row.id).\(meal.rawValue)")
            }
        }
    }

    private func canBeMade(_ entry: MealPlanEntry) -> Bool { date(entry.day) <= today && library.recipe(id: entry.recipeID) != nil }

    @ViewBuilder
    private func made(_ entry: MealPlanEntry, isOnPhoto: Bool) -> some View {
        if canBeMade(entry) {
            MadeItButton(title: title(entry), isMade: editor.isMade(entry), isOnPhoto: isOnPhoto) { editor.toggleMade(entry) }
                .opacity(dragging == .meal(entry.id) ? 0 : 1)
        }
    }

    @ViewBuilder
    private func picked(_ entry: MealPlanEntry, _ radius: CGFloat) -> some View {
        #if os(macOS)
        if pickedMeal == entry.id, isFocused { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(accent, lineWidth: 3).padding(-3) }
        #endif
    }

    private func title(_ entry: MealPlanEntry) -> String { library.recipe(id: entry.recipeID)?.title ?? entry.title }

    private func detail(_ row: PlanAgenda.Row, _ runs: PlanRuns) -> String {
        let entry = row.dishes[0]
        guard row.days.count == 1 else {
            let names = row.days.map { date($0).formatted(.dateTime.weekday(.wide)) }
            return names.count == 2 ? "\(names[0]), then leftovers on \(names[1])" : "\(names[0]), then leftovers through \(names[names.count - 1])"
        }
        return "\(entry.meal.title)\(note(entry, runs).map { " · \($0)" } ?? "")"
    }

    /// Where it's left from, when to start, or how long it takes.
    private func note(_ entry: MealPlanEntry, _ runs: PlanRuns) -> String? {
        let recipe = library.recipe(id: entry.recipeID), minutes = recipe?.totalMinutes
        if let leftover = runs.note(for: entry, minutes: minutes, calendar: calendar) { return leftover }
        guard let recipe, let minutes else { return nil }
        if entry.day == key(today), !recipe.steps.isEmpty, !editor.isMade(entry) {
            let start = NextMeal.start(cooking: minutes, for: entry.meal, on: today, mealtimes: Mealtimes(rawValue: mealtimes), calendar: calendar)
            if start > now { return "Start around \(NextMeal.clock(start, calendar: calendar))" }
        }
        return NextMeal.duration(minutes)
    }

    private func summary(_ day: Date) -> String {
        let name = day.formatted(.dateTime.weekday(.wide).month().day()) + (calendar.isDate(day, inSameDayAs: today) ? ", today" : "")
        let meals = library.mealPlan.filter { $0.day == key(day) }.sorted(by: MealPlanEntry.dayOrder)
        return meals.isEmpty ? "\(name). Nothing planned" : ([name] + meals.map { "\($0.meal.title), \(title($0))" }).joined(separator: ". ")
    }

    /// Whatever a meal looks like, it opens, drags and offers the same menu.
    private func mealButton(_ entry: MealPlanEntry, leftovers: [MealPlanEntry] = [], @ViewBuilder label: () -> some View) -> some View {
        let recipe = library.recipe(id: entry.recipeID)
        return Button {
            #if os(macOS)
            pickedMeal = entry.id
            #endif
            openMeal(entry)
        } label: { label() }
            .buttonStyle(.plain)
            .accessibilityIdentifier("board.card.\(entry.title)")
            .accessibilityAction(named: "Remove") { Task { await library.removeWithUndo(entry) } }
            .movable(.meal(entry.id), dragging: $dragging) { PlanDragPreview(title: entry.title, recipe: recipe).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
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
                Menu("Move to", systemImage: "calendar") {
                    ForEach(choices.filter { key($0.day) != entry.day }, id: \.day) { choice in
                        Button(choice.name) { KitchenPlanner(library: library, cook: cook).move(entry, to: choice.day, named: choice.name) }
                    }
                }
                if recipe != nil, !library.hasLeftovers(of: entry, calendar: calendar) {
                    Button("Plan Leftovers Tomorrow", systemImage: "takeoutbag.and.cup.and.straw") { Task { await library.planLeftovers(of: entry, calendar: calendar) } }
                }
                Button("Add Another Meal", systemImage: "plus") { adding = .day(date(entry.day)) }
                Button("Back to Up Next", systemImage: "text.line.first.and.arrowtriangle.forward") { KitchenPlanner(library: library, cook: cook).skip(entry) }
                Divider()
                if !leftovers.isEmpty { Button("Remove Leftovers", systemImage: "takeoutbag.and.cup.and.straw", role: .destructive) { editor.remove(leftovers) } }
                Button("Remove", systemImage: "trash", role: .destructive) { Task { await library.removeWithUndo(entry) } }
            }
    }

    // MARK: Month

    private func choose(_ day: Date) {
        Haptic.tick.play()
        withAnimation(Motion.turn) { pickedDay = day }
    }

    @ViewBuilder
    private var monthButtons: some View {
        if !calendar.isDate(chosenDay, equalTo: today, toGranularity: .month) {
            Button("Today") { choose(today) }.appFont(.subheadline, weight: .semibold).buttonStyle(.plain).foregroundStyle(.tint).frame(minHeight: 44)
        }
        ForEach([(-1, "chevron.left", "Previous Month"), (1, "chevron.right", "Next Month")], id: \.0) { step, symbol, label in
            Button { turnMonth(step) } label: {
                Image(systemName: symbol).appFont(.headline).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .accessibilityLabel(label)
        }
    }

    private func turnMonth(_ step: Int) {
        guard let start = calendar.dateInterval(of: .month, for: chosenDay)?.start, let month = calendar.date(byAdding: .month, value: step, to: start) else { return }
        choose(calendar.isDate(month, equalTo: today, toGranularity: .month) ? today : month)
    }

    // MARK: Opening

    private func openRecipe(_ id: UUID) {
        #if os(macOS)
        isCovered = true
        isFocused = false
        #endif
        open(id)
    }

    private func openMeal(_ entry: MealPlanEntry) {
        if let id = entry.recipeID, library.recipe(id: id) != nil { openRecipe(id) } else { typedMeal = entry }
    }

    #if os(macOS)
    private var shownMeals: [MealPlanEntry] {
        let rows = showsMonth ? agenda(from: chosenDay, through: chosenDay) : (showsEarlier ? earlier : []) + coming
        return rows.flatMap { $0.dishes.prefix(1) + $0.others }
    }

    private func step(_ step: Int) -> KeyPress.Result {
        let meals = shownMeals
        guard !isCovered, !meals.isEmpty else { return .ignored }
        let here = meals.firstIndex { $0.id == pickedMeal }
        pickedMeal = meals[min(max(here.map { $0 + step } ?? 0, 0), meals.count - 1)].id
        return .handled
    }

    private func removePicked(_ entry: MealPlanEntry) {
        let meals = shownMeals, index = meals.firstIndex { $0.id == entry.id } ?? 0
        pickedMeal = (meals.dropFirst(index + 1).first ?? meals.prefix(index).last)?.id
        Task { await library.removeWithUndo(entry) }
    }

    private func onPicked(_ act: (MealPlanEntry) -> Void) -> KeyPress.Result {
        guard !isCovered, let entry = shownMeals.first(where: { $0.id == pickedMeal }) else { return .ignored }
        act(entry)
        return .handled
    }
    #endif
}

/// Tonight's card lands like the dishes around it; a line slides in.
private struct FreeEntrance: ViewModifier {
    let name: String
    let isCard: Bool

    func body(content: Content) -> some View {
        if isCard { content.lands(once: name, tilt: -3) } else { content.slidesIn(once: name) }
    }
}

/// Takes a card on a row of days. Joined days share the row, so where the card lands picks the day.
private struct DayDrop: ViewModifier {
    let days: [Date]
    let isJoined: Bool
    let drop: ([BoardCard], Date) -> Bool
    let aim: (Bool) -> Void
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .dropDestination(for: BoardCard.self) { cards, place in
                let index = isJoined ? Int(place.y / max(height, 1) * CGFloat(days.count)) : 0
                return drop(cards, days[min(max(index, 0), days.count - 1)])
            } isTargeted: { aim($0) }
    }
}
