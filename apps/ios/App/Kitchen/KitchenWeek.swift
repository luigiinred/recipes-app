import RecipeKit
import SwiftUI

/// Seven days of one meal. The pieces are the plan's own; tapping one is what differs.
struct KitchenWeek: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @Environment(HomeBrowsing.self) private var browsing
    @Environment(\.kitchenActions) private var actions
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var cardText: CGFloat = 108
    @State private var width: CGFloat = 0

    let week: MealWeek
    let now: Date
    let isWide: Bool
    /// With the next meal above, the line under the strip starts on what comes after it.
    let startsAfterToday: Bool
    var margin: CGFloat = 20
    var linkBesideTitle = false

    private var calendar: Calendar { .current }

    private var chosen: MealWeek.Day? {
        let after = startsAfterToday ? Array(week.days.dropFirst()) : week.days
        return week.days.first { $0.key == browsing.kitchenDay } ?? (startsAfterToday ? after.first { $0.entry != nil } : nil) ?? after.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            if week.isUnused {
                SectionHeader(title: week.title).padding(.horizontal, margin)
                Button { router.destination = .plan } label: {
                    WellRow(title: "Plan", detail: "Give each \(week.meal.rawValue) a day", icon: .plan, showsChevron: true)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, margin)
            } else {
                SectionHeader(title: week.title, accessory: .init(title: "Plan", accessibilityLabel: "Open Plan") { router.destination = .plan }, linkBesideTitle: linkBesideTitle)
                    .padding(.horizontal, margin)
                if typeSize.isAccessibilitySize {
                    rows
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        strip
                        if !isWide, let chosen { line(chosen).rises(once: "week.line") }
                    }
                }
            }
        }
        .haptic(.tick, trigger: browsing.kitchenDay)
    }

    // MARK: Strip

    private var look: WeekGridLook {
        var look = WeekGridLook.fitting(width, isWide: isWide)
        look.margin = margin
        look.isCards = isWide
        look.gap = isWide ? 10 : 6
        let column = PlanColumns.columnWidth(in: width, gap: look.gap, margin: margin)
        look.pieceWidth = isWide ? max(column - 12, 0) : min(max(column, 32), 44)
        look.trackRadius = isWide ? Radius.large : min(22, column / 2)
        return look
    }

    private var metrics: LaneMetrics {
        let entries = week.days.compactMap(\.entry)
        return LaneMetrics(days: week.days.map(\.key), entries: entries, runs: PlanRuns(library.mealPlan), meals: [week.meal],
                           size: isWide ? .card(text: cardText, growsWithTime: false) : .capsule(width: max(look.pieceWidth, 1)), margin: 4) { recipe($0)?.totalMinutes }
    }

    private func recipe(_ entry: MealPlanEntry) -> Recipe? { entry.recipeID.flatMap(library.recipe(id:)) }

    private var strip: some View {
        let look = look, metrics = metrics
        return WeekGrid(days: week.days.map(\.date), metrics: metrics, look: look, calendar: calendar, today: now,
                        chosen: isWide ? nil : chosen?.key, offersEverySpace: true,
                        dotted: Set(week.days.filter { !$0.otherMeals.isEmpty }.map(\.key)),
                        summary: { date in week.days.first { $0.date == date }.map(summary) ?? "" },
                        choose: { date in if let day = week.days.first(where: { $0.date == date }) { tap(day) } },
                        fill: { MealLook($0, recipe: recipe($0)).paper.fill }) { piece in
            Button { if week.days.indices.contains(piece.column) { tap(week.days[piece.column]) } } label: {
                let look = MealLook(piece.entry, recipe: recipe(piece.entry))
                if isWide {
                    NamedDay(look: look, detail: week.days[piece.column].isLeftover ? "Leftovers" : look.minutes.map(NextMeal.duration))
                } else {
                    MealCapsule(look: look, width: self.look.pieceWidth, height: piece.height)
                }
            }
            .buttonStyle(.plain)
            .lands(order: piece.column, once: "week.\(piece.id)")
        }
        .accessibilityHidden(true)
        .overlay(alignment: .bottom) { spaces(look, height: metrics.height) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(reduceMotion ? Motion.reduced : Motion.place, value: week)
        .animation(Motion.turn, value: browsing.kitchenDay)
        .rises(once: "week.strip")
    }

    /// The menus an empty day opens, laid over the grid's own spaces, and one element per day for VoiceOver.
    private func spaces(_ look: WeekGridLook, height: CGFloat) -> some View {
        PlanColumns(count: week.days.count, gap: look.gap, margin: look.margin, height: height) {
            ForEach(Array(week.days.enumerated()), id: \.element.id) { column, day in
                Group {
                    if day.entry == nil {
                        PlanMenu(target: .fill(day: day.date, meal: week.meal)) { Color.clear.contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(summary(day))
                            .accessibilityHint("Shows recipes to add")
                    } else {
                        Color.clear
                            .allowsHitTesting(false)
                            .accessibilityElement()
                            .accessibilityLabel(summary(day))
                            .accessibilityAddTraits(!isWide && chosen?.key == day.key ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { tap(day) }
                    }
                }
                .frame(height: height)
                .planColumns(column...column)
            }
        }
        .frame(height: height)
    }

    private func summary(_ day: MealWeek.Day) -> String {
        guard let entry = day.entry else {
            let line = week.line(for: day, now: now)
            return "\(line.prefix { $0 != "." }), no \(week.meal.rawValue)\(line.drop { $0 != "." })"
        }
        return "\(recipe(entry)?.title ?? entry.title), \(week.line(for: day, now: now))"
    }

    private func tap(_ day: MealWeek.Day) {
        if !isWide { browsing.kitchenDay = day.key } else if let entry = day.entry { actions.openEntry(entry) } else { router.destination = .plan }
    }

    // MARK: Line

    @ViewBuilder
    private func line(_ day: MealWeek.Day) -> some View {
        Group {
            if let entry = day.entry {
                Button { actions.openEntry(entry) } label: { lineLabel(recipe(entry)?.title ?? entry.title, week.line(for: day, now: now), "chevron.right") }
            } else {
                PlanMenu(target: .fill(day: day.date, meal: week.meal)) { lineLabel("Nothing planned", week.line(for: day, now: now), "plus") }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, margin)
        .contentTransition(.opacity)
    }

    private func lineLabel(_ title: String, _ detail: String, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                // One line each, so choosing another day never moves what's under it.
                Text(title).appFont(.body, weight: .semibold).lineLimit(1).minimumScaleFactor(0.75)
                ViewThatFits(in: .horizontal) {
                    Text(detail)
                    Text(detail.prefix { $0 != "." } + ".")
                }
                .appFont(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: symbol).appFont(.footnote, weight: .semibold).foregroundStyle(.secondary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(week.days) { day in
                Group {
                    if let entry = day.entry {
                        Button { actions.openEntry(entry) } label: {
                            row(recipe(entry)?.title ?? entry.title, day) { MealCapsule(look: MealLook(entry, recipe: recipe(entry))) }
                        }
                    } else {
                        PlanMenu(target: .fill(day: day.date, meal: week.meal)) {
                            row("Add \(week.meal.title)", day) {
                                Image(systemName: "plus").appFont(.headline).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                    .frame(width: 44, height: 44).background(.well, in: Circle())
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .slidesIn(once: "week.\(day.key)")
                if day.id != week.days.last?.id { Divider() }
            }
        }
        .padding(.vertical, -12)
        .padding(.horizontal, margin)
    }

    private func row(_ title: String, _ day: MealWeek.Day, @ViewBuilder mark: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 14) {
            mark()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(.body, weight: .semibold)
                Text(week.line(for: day, now: now)).appFont(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A day with room for its name: the food on its disc, and the name on the day's own quiet track rather than more solid paper.
private struct NamedDay: View {
    let look: MealLook
    var detail: String?

    var body: some View {
        VStack(spacing: 6) {
            MealCapsule(look: look).padding(.top, 6)
            Text(look.title)
                .appFont(.subheadline, weight: .bold)
                .lineLimit(4)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if let detail { Text(detail).appFont(.footnote).foregroundStyle(.secondary).lineLimit(1).padding(.bottom, 6) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }
}
