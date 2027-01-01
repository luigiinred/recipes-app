import RecipeKit
import SwiftUI

/// One day's part of a month bar. A run's parts meet at the cells' edges, so they read as one long piece of paper.
struct MonthBarPiece: View {
    static let height: CGFloat = 30
    static func top(_ slot: Int) -> CGFloat { 36 + CGFloat(slot) * (height + 3) }

    let paper: Paper
    let starts: Bool
    let ends: Bool

    private var shape: UnevenRoundedRectangle {
        let lead = starts ? Self.height / 2 : 0, trail = ends ? Self.height / 2 : 0
        return UnevenRoundedRectangle(topLeadingRadius: lead, bottomLeadingRadius: lead, bottomTrailingRadius: trail, topTrailingRadius: trail)
    }

    var body: some View {
        shape.fill(paper.fill)
            .frame(height: Self.height)
            .padding(.leading, starts ? 3 : 0)
            .padding(.trailing, ends ? 3 : -1.5)
            .contentShape(Rectangle())
    }
}

/// The food and title over a month bar, as long as the bar is. A narrow one keeps only its food.
struct MonthBarLabel: View {
    let look: MealLook

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                mark
                Text(look.title).appFont(.caption, weight: .bold).lineLimit(1)
                    .frame(minWidth: 44, idealWidth: 44, maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            mark.frame(maxWidth: .infinity)
        }
        .foregroundStyle(look.paper.label)
        .frame(height: MonthBarPiece.height)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var mark: some View {
        if let food = look.food {
            FoodArt(food, size: 25)
        } else {
            Text(look.initial).appFont(.footnote, weight: .bold).frame(width: 25, height: 25)
        }
    }
}

/// The weeks of a month, ruled apart, filling its space; `row` gets each week and how many meals fit in a day of it.
struct MonthGrid<Row: View>: View {
    let month: Date
    let calendar: Calendar
    @ViewBuilder let row: ([Date], Int) -> Row
    @State private var rowHeight: CGFloat = 0

    private var weeks: [[Date]] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let first = calendar.dateInterval(of: .weekOfYear, for: interval.start)?.start else { return [] }
        return (0..<6).compactMap { week in
            guard let start = calendar.date(byAdding: .day, value: week * 7, to: first), start < interval.end else { return nil }
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        }
    }

    private var capacity: Int { max(1, Int((rowHeight - MonthBarPiece.top(0)) / (MonthBarPiece.height + 3))) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(weeks.first ?? [], id: \.self) { day in
                    Text(day, format: .dateTime.weekday(.abbreviated))
                        .eyebrow()
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            .accessibilityHidden(true)
            ForEach(weeks, id: \.first) { week in
                Divider()
                row(week, capacity)
                .frame(minHeight: 0, maxHeight: .infinity)
                .clipped()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
            }
        }
    }
}
