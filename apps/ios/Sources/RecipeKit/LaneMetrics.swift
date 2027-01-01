import Foundation

/// How tall a planned meal is drawn. Its length is its cooking time.
public struct PieceSize: Hashable, Sendable {
    /// A meal of 15 minutes, of unknown time, or with nothing to cook.
    public let shortest: CGFloat
    /// How much an hour and a half or more adds.
    public let stretch: CGFloat
    /// The height of an empty week's lanes.
    public let emptyLane: CGFloat
    /// Where a run's strip meets a piece, down from its top.
    public let joint: CGFloat
    /// The circle that stands for the meals that don't fit.
    public let overflow: CGFloat

    /// A food alone, as in the phone's week. `width` is also the height of the shortest, which makes it a disc.
    public static func capsule(width: CGFloat = 44, emptyLane: CGFloat = 62) -> PieceSize {
        PieceSize(shortest: width, stretch: width * 56 / 44, emptyLane: max(emptyLane, width), joint: width / 2, overflow: width)
    }

    /// A food over its words, `text` tall. Cards that say their time in words can all be one height instead.
    public static func card(text: CGFloat, growsWithTime: Bool = true) -> PieceSize {
        PieceSize(shortest: 58 + text, stretch: growsWithTime ? 45 : 0, emptyLane: 58 + text, joint: 28, overflow: 32)
    }

    public func height(minutes: Int?) -> CGFloat {
        shortest + stretch * min(max(CGFloat(minutes ?? 0) - 15, 0) / 75, 1)
    }
}

/// Where everything in a few days of the plan goes: a lane for each meal, a column for each day.
public struct LaneMetrics: Hashable, Sendable {
    public struct Lane: Hashable, Sendable {
        public let meal: Meal
        /// The top of the lane's label, or of its pieces when it has none.
        public let top: CGFloat
        /// The top of its pieces.
        public let y: CGFloat
        public let height: CGFloat

        public var bottom: CGFloat { y + height }
    }

    public struct Piece: Hashable, Identifiable, Sendable {
        public let entry: MealPlanEntry
        public let column: Int
        public let y: CGFloat
        public let height: CGFloat
        public let isLeftover: Bool

        public var id: UUID { entry.id }
    }

    /// The meals that don't fit in one space, counted.
    public struct Overflow: Hashable, Sendable {
        public let column: Int
        public let meal: Meal
        public let y: CGFloat
        public let height: CGFloat
        public let count: Int
    }

    /// A strip of one paper joining a meal to the next day's. Column -1, or one past the last, is off the side.
    public struct Strip: Hashable, Sendable {
        public let entry: MealPlanEntry
        public let from: Int
        public let to: Int
        public let fromY: CGFloat
        public let toY: CGFloat
    }

    public private(set) var lanes: [Lane] = []
    public private(set) var pieces: [Piece] = []
    public private(set) var overflows: [Overflow] = []
    public private(set) var strips: [Strip] = []
    public private(set) var height: CGFloat = 0

    public static let stackGap: CGFloat = 4

    /// A hidden meal, or a snack, gets a lane only on days that already have one planned.
    public init(
        days: [String], entries: [MealPlanEntry], runs: PlanRuns, meals: [Meal] = Meal.allCases, hidden: Set<Meal> = [],
        size: PieceSize, label: CGFloat = 0, gap: CGFloat = 10, margin: CGFloat = 8, minutes: (MealPlanEntry) -> Int?
    ) {
        let columns = Dictionary(days.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        var spaces: [Meal: [Int: [MealPlanEntry]]] = [:]
        for entry in entries.sorted(by: MealPlanEntry.dayOrder) {
            if let column = columns[entry.day] { spaces[entry.meal, default: [:]][column, default: []].append(entry) }
        }
        let isEmpty = spaces.isEmpty
        var placed: [UUID: Piece] = [:]
        var top = margin
        for meal in meals {
            let space = spaces[meal] ?? [:]
            guard !space.isEmpty || !(hidden.contains(meal) || meal == .snack) else { continue }
            let y = top + label
            var tallest = isEmpty ? size.emptyLane : size.shortest
            for column in space.keys.sorted() {
                let meals = space[column] ?? []
                var bottom = y
                for entry in meals.prefix(meals.count > 2 ? 1 : 2) {
                    let isLeftover = runs.isLeftover(entry)
                    let piece = Piece(entry: entry, column: column, y: bottom, height: isLeftover ? size.shortest : size.height(minutes: minutes(entry)), isLeftover: isLeftover)
                    pieces.append(piece)
                    placed[entry.id] = piece
                    bottom += piece.height + Self.stackGap
                }
                if meals.count > 2 {
                    overflows.append(Overflow(column: column, meal: meal, y: bottom, height: size.overflow, count: meals.count - 1))
                    bottom += size.overflow + Self.stackGap
                }
                tallest = max(tallest, bottom - Self.stackGap - y)
            }
            lanes.append(Lane(meal: meal, top: top, y: y, height: tallest))
            top = y + tallest + gap
        }
        height = max(0, top - gap + margin)

        for piece in pieces {
            guard let link = runs[piece.entry] else { continue }
            let y = piece.y + size.joint
            if let next = link.next {
                if let other = placed[next] {
                    strips.append(Strip(entry: piece.entry, from: piece.column, to: other.column, fromY: y, toY: other.y + size.joint))
                } else if piece.column == days.count - 1 {
                    strips.append(Strip(entry: piece.entry, from: piece.column, to: days.count, fromY: y, toY: y))
                }
            }
            if link.previous != nil, piece.column == 0 {
                strips.append(Strip(entry: piece.entry, from: -1, to: 0, fromY: y, toY: y))
            }
        }
    }
}

/// One week of a month: each meal a bar, a run of them one long bar, stacked as few high as they'll go.
public struct MonthRow: Hashable, Sendable {
    public struct Bar: Hashable, Identifiable, Sendable {
        /// One entry a day, from `column` on.
        public let entries: [MealPlanEntry]
        public let column: Int
        public let slot: Int
        public let startsHere: Bool
        public let endsHere: Bool

        public var id: UUID { entries[0].id }
    }

    public private(set) var bars: [Bar] = []
    /// How many meals each day has no room for.
    public private(set) var hidden: [Int]

    public init(days: [String], entries: [MealPlanEntry], runs: PlanRuns, capacity: Int) {
        hidden = Array(repeating: 0, count: days.count)
        let columns = Dictionary(days.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let week = entries.filter { columns[$0.day] != nil }
        let byID = Dictionary(week.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var groups: [(column: Int, entries: [MealPlanEntry])] = []
        for entry in week {
            if let previous = runs[entry]?.previous, byID[previous] != nil { continue }
            var group = [entry]
            while let next = group.last.flatMap({ runs[$0]?.next }), let entry = byID[next] { group.append(entry) }
            groups.append((columns[entry.day] ?? 0, group))
        }
        groups.sort { a, b in
            if a.column != b.column { return a.column < b.column }
            if a.entries.count != b.entries.count { return a.entries.count > b.entries.count }
            return MealPlanEntry.dayOrder(a.entries[0], b.entries[0])
        }
        var taken = Array(repeating: Set<Int>(), count: days.count)
        for group in groups {
            let span = group.column..<(group.column + group.entries.count)
            guard let slot = (0..<capacity).first(where: { slot in span.allSatisfy { !taken[$0].contains(slot) } }) else {
                for column in span { hidden[column] += 1 }
                continue
            }
            for column in span { taken[column].insert(slot) }
            bars.append(Bar(entries: group.entries, column: group.column, slot: slot,
                            startsHere: group.entries.first.flatMap { runs[$0]?.previous } == nil,
                            endsHere: group.entries.last.flatMap { runs[$0]?.next } == nil))
        }
    }
}
