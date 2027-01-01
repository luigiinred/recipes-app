import Foundation
import RecipeKit

/// One day's new recipes, newest first.
struct FoundDay: Identifiable, Equatable {
    let id: String
    let title: String
    var finds: [FoundRecipe]

    /// The newest with a photo worth showing large.
    var lead: FoundRecipe? { finds.first { Self.isLarge($0.imageURL) } }

    static func days(_ finds: [FoundRecipe], now: Date = Date(), calendar: Calendar = .current) -> [FoundDay] {
        var days: [FoundDay] = []
        for found in finds {
            let id = found.published.map { DayKey.string(from: $0, calendar: calendar) } ?? "undated"
            if let index = days.firstIndex(where: { $0.id == id }) {
                days[index].finds.append(found)
            } else {
                days.append(FoundDay(id: id, title: title(found.published, now: now, calendar: calendar), finds: [found]))
            }
        }
        return days
    }

    private static func title(_ date: Date?, now: Date, calendar: Calendar) -> String {
        guard let date else { return "Earlier" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ...0: return "Today"
        case 1: return "Yesterday"
        case 2...6: return date.formatted(.dateTime.weekday(.wide))
        default:
            let isThisYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
            return date.formatted(isThisYear ? .dateTime.month(.wide).day() : .dateTime.month(.wide).day().year())
        }
    }

    /// Feeds don't give a photo's size, but a thumbnail's address usually does, such as `soup-150x150.jpg` or `?w=300`.
    static func isLarge(_ url: URL?) -> Bool {
        guard let url else { return false }
        let name = url.deletingPathExtension().lastPathComponent
        if let size = name.firstMatch(of: /-(\d{2,4})x(\d{2,4})$/), let width = Int(size.1) { return width >= 600 }
        let widths = URLComponents(url: url, resolvingAgainstBaseURL: true)?.queryItems?.filter { ["w", "width", "resize"].contains($0.name.lowercased()) } ?? []
        if let width = widths.compactMap({ $0.value.flatMap { Int($0.prefix(while: \.isNumber)) } }).first { return width >= 600 }
        return true
    }
}
