import Foundation

/// The recipes opened last on this device, newest first, as one string: each ID, then when it was opened.
public struct RecentlyOpened: RawRepresentable, Equatable, Sendable {
    public static let limit = 10

    public private(set) var ids: [UUID] = []
    /// Recipes saved by a version that kept no times are missing here.
    public private(set) var dates: [UUID: Date] = [:]

    // Older versions skip anything between commas that isn't an ID, so times must stay separate items.
    public init(rawValue: String) {
        var current: UUID?
        for item in rawValue.split(separator: ",") {
            if let id = UUID(uuidString: String(item)) {
                current = ids.contains(id) || ids.count == Self.limit ? nil : id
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

    public mutating func open(_ id: UUID, at date: Date = Date()) {
        ids = Array(([id] + ids.filter { $0 != id }).prefix(Self.limit))
        dates[id] = date
        dates = dates.filter { ids.contains($0.key) }
    }
}
