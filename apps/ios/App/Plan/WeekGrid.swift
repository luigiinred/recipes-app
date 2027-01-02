import RecipeKit
import SwiftUI

/// How a grid of days is drawn at the width it has.
struct WeekGridLook: Equatable {
    /// Cards carry titles; capsules are foods alone.
    var isCards = false
    var pieceWidth: CGFloat = 44
    var gap: CGFloat = 8
    var margin: CGFloat = 12
    var trackRadius: CGFloat = 22

    /// The size the phone's columns allow, or cards once a column has room for a title.
    static func fitting(_ width: CGFloat, isWide: Bool) -> WeekGridLook {
        var look = WeekGridLook()
        guard width > 0 else { return look }
        if isWide {
            look.gap = width > 800 ? 10 : 6
            look.margin = width > 800 ? 20 : 12
            look.isCards = PlanColumns.columnWidth(in: width, gap: look.gap, margin: look.margin) >= 84
            look.gap = look.isCards ? look.gap : 8
        }
        let column = PlanColumns.columnWidth(in: width, gap: look.gap, margin: look.margin)
        look.pieceWidth = look.isCards ? column - (column > 104 ? 8 : 6) : min(max(column - 2, 32), isWide ? 60 : 44)
        look.trackRadius = look.isCards ? 30 : min(22, column / 2)
        return look
    }
}

/// Days as columns and meals as lanes, with each meal as a piece of paper and a strip joining leftovers.
/// `piece` decides what a meal does, and an empty space or a date only reports the tap.
struct WeekGrid<Piece: View>: View {
    @Environment(\.appAccent) private var accent
    let days: [Date]
    let metrics: LaneMetrics
    var look = WeekGridLook()
    let calendar: Calendar
    let today: Date
    /// The day whose column is darker and offers its empty spaces.
    var chosen: String?
    /// Offers every empty space, not just the chosen day's.
    var offersEverySpace = false
    /// Days that get a dot by their date, for meals the grid leaves out.
    var dotted: Set<String> = []
    let summary: (Date) -> String
    let choose: (Date) -> Void
    let fill: (MealPlanEntry) -> PaperColor
    @ViewBuilder let piece: (LaneMetrics.Piece) -> Piece

    private func columns(height: CGFloat? = nil) -> PlanColumns {
        PlanColumns(count: days.count, gap: look.gap, margin: look.margin, height: height)
    }

    var body: some View {
        let dates = columns(), lanes = columns(height: metrics.height)
        VStack(spacing: 8) {
            dates {
                ForEach(Array(days.enumerated()), id: \.element) { column, day in date(day).planColumns(column...column) }
            }
            lanes {
                ForEach(Array(days.enumerated()), id: \.element) { column, day in track(day).planColumns(column...column) }
                ForEach(metrics.strips, id: \.self) { strip in
                    JoinStrip(startY: strip.fromY, endY: strip.toY, thickness: look.isCards ? 26 : look.pieceWidth * 20 / 44)
                        .fill(fill(strip.entry))
                        .planColumns(strip.from...strip.to, anchor: .centers)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                ForEach(Array(days.enumerated()), id: \.element) { column, day in self.column(day, at: column).planColumns(column...column) }
                if metrics.lanes.count > 1 { ForEach(metrics.lanes, id: \.meal) { lane in label(lane) } }
            }
        }
    }

    // MARK: Dates

    private func date(_ day: Date) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        let isToday = calendar.isDate(day, inSameDayAs: today), isChosen = chosen == key
        return Button { choose(day) } label: {
            VStack(spacing: 2) {
                Text(day, format: look.isCards ? .dateTime.weekday(.abbreviated) : .dateTime.weekday(.narrow))
                    .appFont(.caption, weight: .semibold)
                    .foregroundStyle(.secondary)
                Text(day, format: .dateTime.day())
                    .appFont(.body, weight: .bold).monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .foregroundStyle(isToday ? AnyShapeStyle(.white) : isChosen ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                    .frame(width: 36, height: 36)
                    .background { if isToday { Circle().fill(accent) } else if isChosen { Circle().fill(.primary) } }
                    .overlay(alignment: .bottom) {
                        if dotted.contains(key) {
                            Circle().fill(isToday ? AnyShapeStyle(.white) : isChosen ? AnyShapeStyle(.background) : AnyShapeStyle(.secondary))
                                .frame(width: 4, height: 4).padding(.bottom, 3)
                        }
                    }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary(day))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("board.pill.\(key)")
    }

    // MARK: Columns

    private func track(_ day: Date) -> some View {
        let isChosen = chosen == DayKey.string(from: day, calendar: calendar)
        return RoundedRectangle(cornerRadius: look.trackRadius, style: .continuous)
            .fill(isChosen ? AnyShapeStyle(.chosenWell) : AnyShapeStyle(.well))
            .accessibilityHidden(true)
    }

    private func column(_ day: Date, at index: Int) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        let pieces = metrics.pieces.filter { $0.column == index }
        let overflows = metrics.overflows.filter { $0.column == index }
        return ZStack(alignment: .top) {
            ForEach(Array(metrics.lanes.enumerated()), id: \.element.meal) { index, lane in
                space(day, lane, offers: (offersEverySpace || chosen == key) && !pieces.contains { $0.entry.meal == lane.meal },
                      from: index == 0 ? 0 : lane.top, to: index + 1 < metrics.lanes.count ? metrics.lanes[index + 1].top : metrics.height)
            }
            ForEach(pieces) { piece in
                self.piece(piece)
                    .frame(width: look.pieceWidth, height: piece.height)
                    .padding(.top, piece.y)
                    .transition(.planPiece)
            }
            ForEach(overflows, id: \.self) { more in
                Button { choose(day) } label: {
                    Text("+\(more.count)").appFont(.subheadline, weight: .bold).monospacedDigit()
                        .frame(width: look.pieceWidth, height: more.height)
                        .background(.well, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, more.y)
                .accessibilityLabel("\(more.count) more for \(more.meal.title)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board.day.\(key)")
    }

    /// A meal's place on a day, whether or not something's there.
    private func space(_ day: Date, _ lane: LaneMetrics.Lane, offers: Bool, from top: CGFloat, to bottom: CGFloat) -> some View {
        Color.clear
            .overlay {
                if offers { Image(systemName: "plus").appFont(.headline).foregroundStyle(accent).dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
            }
            .padding(.top, lane.y - top)
            .padding(.bottom, max(0, bottom - lane.bottom))
            .contentShape(Rectangle())
            .onTapGesture { choose(day) }
            .frame(height: bottom - top)
            .padding(.top, top)
    }

    private func label(_ lane: LaneMetrics.Lane) -> some View {
        Text(lane.meal.title)
            .appFont(look.isCards ? .caption : .caption2, weight: .semibold)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, lane.top)
            .padding(.leading, look.isCards ? 12 : 4)
            .planColumns(0...0)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// The chosen day's track: the same quiet gray as the others, twice as strong, so it never reads as one more piece of paper.
struct ChosenWellStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { Color.primary.opacity(environment.colorScheme == .dark ? 0.22 : 0.12) }
}

extension ShapeStyle where Self == ChosenWellStyle {
    static var chosenWell: ChosenWellStyle { ChosenWellStyle() }
}

/// Equal columns that everything in the plan is placed against, so pieces and the strips between them share one set of positions.
struct PlanColumns: Layout {
    enum Anchor { case edges, centers }

    struct Place: LayoutValueKey, Equatable {
        static let defaultValue = Place()
        var columns = 0...0
        var anchor = Anchor.edges
    }

    let count: Int
    var gap: CGFloat = 0
    var margin: CGFloat = 0
    /// Nil hugs the tallest thing in it; infinity takes what it's offered.
    var height: CGFloat?

    static func columnWidth(in width: CGFloat, count: Int = 7, gap: CGFloat, margin: CGFloat) -> CGFloat {
        max(0, (width - margin * 2 - gap * CGFloat(count - 1)) / CGFloat(max(count, 1)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 390, height: 0)).width
        if let height { return CGSize(width: width, height: height.isFinite ? height : proposal.height ?? 0) }
        let column = Self.columnWidth(in: width, count: count, gap: gap, margin: margin)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = Self.columnWidth(in: bounds.width, count: count, gap: gap, margin: margin)
        func left(_ index: Int) -> CGFloat { bounds.minX + margin + CGFloat(index) * (column + gap) }
        func center(_ index: Int) -> CGFloat {
            // Off the side is the edge of the page, where the week beside it takes the strip on.
            if index < 0 { return bounds.minX }
            return index >= count ? bounds.maxX : left(index) + column / 2
        }
        for subview in subviews {
            let place = subview[Place.self]
            let span = switch place.anchor {
            case .edges: (left(place.columns.lowerBound), left(place.columns.upperBound) + column)
            case .centers: (center(place.columns.lowerBound), center(place.columns.upperBound))
            }
            subview.place(at: CGPoint(x: span.0, y: bounds.minY), proposal: ProposedViewSize(width: max(0, span.1 - span.0), height: bounds.height))
        }
    }
}

extension View {
    func planColumns(_ columns: ClosedRange<Int>, anchor: PlanColumns.Anchor = .edges) -> some View {
        layoutValue(key: PlanColumns.Place.self, value: PlanColumns.Place(columns: columns, anchor: anchor))
    }
}

extension AnyTransition {
    /// A piece set down on the plan, or picked up off it.
    static var planPiece: AnyTransition { .scale(scale: 0.9).combined(with: .opacity) }
}
