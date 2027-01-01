import Foundation

/// The recipes opened last on this device, newest first, as they're kept in settings.
enum RecentlyViewed {
    static let limit = 10

    static func ids(_ raw: String) -> [UUID] { raw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }

    static func adding(_ id: UUID, to raw: String) -> String {
        ([id] + ids(raw).filter { $0 != id }).prefix(limit).map(\.uuidString).joined(separator: ",")
    }
}
