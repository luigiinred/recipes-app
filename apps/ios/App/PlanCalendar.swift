import RecipeKit
import SwiftUI

extension Meal {
    /// Each meal keeps its own color, whatever accent is chosen, so a full calendar can be read by color.
    var color: Color {
        switch self {
        case .breakfast: .orange
        case .lunch: .green
        case .dinner: .blue
        case .snack: .purple
        }
    }

    // The system orange and green are too light for small text on white.
    var textColor: Color { color.mix(with: .primary, by: 0.25) }
}

/// A meal on one line: its name in a fixed column, a bar in its color, and the title.
struct MealAgendaRow: View {
    let entry: MealPlanEntry
    @ScaledMetric(relativeTo: .footnote) private var mealColumnWidth = 68

    var body: some View {
        HStack(spacing: 10) {
            Text(entry.meal.title)
                .appFont(.footnote, weight: .medium)
                .foregroundStyle(entry.meal.textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: mealColumnWidth, alignment: .trailing)
            Capsule().fill(entry.meal.color).frame(width: 3)
            Text(entry.title).appFont(.body).lineLimit(2)
                .padding(.vertical, 2)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// A meal in a month's day: its title on a tint of its color.
struct MealChip: View {
    static let height: CGFloat = 20
    let entry: MealPlanEntry

    var body: some View {
        HStack(spacing: 4) {
            Rectangle().fill(entry.meal.color).frame(width: 3)
            Text(entry.title).appFont(.caption2, weight: .medium).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(height: Self.height)
        .background(entry.meal.color.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.title), \(entry.meal.title)")
    }
}

/// The month's name with arrows either side, and a way back to today.
struct MonthBar: View {
    @Binding var selectedDay: Date
    let calendar: Calendar
    let today: Date

    private var isThisMonth: Bool { calendar.isDate(selectedDay, equalTo: today, toGranularity: .month) }

    var body: some View {
        HStack(spacing: 12) {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous month")
            Text(selectedDay, format: .dateTime.month(.wide).year()).appFont(.headline).frame(maxWidth: .infinity)
                .contentTransition(.numericText())
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Next month")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 20).padding(.vertical, 6)
        .overlay(alignment: .trailing) {
            if !isThisMonth {
                Button("Today") { withAnimation(.snappy) { selectedDay = today } }
                    .buttonStyle(.plain)
                    .appFont(.footnote, weight: .semibold).foregroundStyle(Theme.accent)
                    .padding(.trailing, 48)
            }
        }
    }

    private func shift(_ months: Int) {
        guard let start = calendar.dateInterval(of: .month, for: selectedDay)?.start,
              let month = calendar.date(byAdding: .month, value: months, to: start) else { return }
        withAnimation(.snappy) { selectedDay = calendar.isDate(month, equalTo: today, toGranularity: .month) ? today : month }
    }
}

/// The weeks of a month as a ruled grid that fills its space; `cell` gets each day and how many meals fit in it.
struct MonthGrid<Cell: View>: View {
    let month: Date
    let calendar: Calendar
    @ViewBuilder let cell: (Date, Int) -> Cell
    @State private var rowHeight: CGFloat = 0

    private var weeks: [[Date]] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let first = calendar.dateInterval(of: .weekOfYear, for: interval.start)?.start else { return [] }
        return (0..<6).compactMap { week in
            guard let start = calendar.date(byAdding: .day, value: week * 7, to: first), start < interval.end else { return nil }
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        }
    }

    private var capacity: Int { max(1, Int((rowHeight - 34) / (MealChip.height + 2))) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(weeks.first ?? [], id: \.self) { day in
                    Text(day, format: .dateTime.weekday(.abbreviated))
                        .appFont(.caption2, weight: .semibold).textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            .accessibilityHidden(true)
            ForEach(weeks, id: \.first) { week in
                Divider()
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { day in
                        cell(day, capacity)
                            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                            .clipped()
                            .overlay(alignment: .trailing) { if day != week.last { Rectangle().fill(.separator).frame(width: 0.5) } }
                    }
                }
                .frame(minHeight: 0, maxHeight: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
            }
        }
    }
}
