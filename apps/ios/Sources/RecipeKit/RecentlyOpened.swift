import Foundation

/// The recipes opened last on this device, newest first, as one string: each ID, then when it was opened.
public struct RecentlyOpened: RawRepresentable, Equatable, Sendable {
    public static let limit = 200
    public static let latestCount = 10

    public private(set) var ids: [UUID] = []
    /// Recipes saved by a version that kept no times are missing here.
    public private(set) var dates: [UUID: Date] = [:]

    // Older versions skip anything between commas that isn't an ID, so times must stay separate items.
    public init(rawValue: String) {
        var current: UUID?, seen = Set<UUID>()
        for item in rawValue.split(separator: ",") {
            if let id = UUID(uuidString: String(item)) {
                current = ids.count < Self.limit && seen.insert(id).inserted ? id : nil
                if let current { ids.append(current) }
            } else if let id = current, let seconds = Int(item), seconds > 0 {
                dates[id] = Date(timeIntervalSince1970: Double(seconds))
                current = nil
            }
        }
    }

    public var rawValue: String {
        ids.flatMap { id in [id.uuidString] + (dates[id].map { [String(Int($0.timeIntervalSince1970))] } ?? []) }.joined(separator: ",")
    }

    public var latest: RecentlyOpened {
        var latest = self
        latest.keep(Self.latestCount)
        return latest
    }

    public mutating func open(_ id: UUID, at date: Date = Date()) {
        ids = [id] + ids.filter { $0 != id }
        dates[id] = date
        keep(Self.limit)
    }

    private mutating func keep(_ count: Int) {
        ids.removeLast(max(ids.count - count, 0))
        let kept = Set(ids)
        dates = dates.filter { kept.contains($0.key) }
    }
}
