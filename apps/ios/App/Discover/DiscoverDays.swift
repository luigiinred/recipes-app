import Foundation
import RecipeKit

/// A heading's worth of new recipes, newest first: a day while they're fresh, then a week and months.
struct FoundDay: Identifiable, Equatable {
    let id: String
    let title: String
    var finds: [FoundRecipe]

    /// The newest with a photo worth showing large.
    var lead: FoundRecipe? { finds.first { Self.isLarge($0.imageURL) } }

    static func days(_ finds: [FoundRecipe], now: Date = Date(), calendar: Calendar = .current) -> [FoundDay] {
        var days: [FoundDay] = []
        for found in finds {
            let title = title(found.published, now: now, calendar: calendar)
            if let index = days.firstIndex(where: { $0.id == title }) {
                days[index].finds.append(found)
            } else {
                days.append(FoundDay(id: title, title: title, finds: [found]))
            }
        }
        return days
    }

    /// Joins the next days to the first until it has `count`, so the space beside the lead isn't left empty.
    static func filling(_ days: [FoundDay], to count: Int) -> [FoundDay] {
        var days = days
        while days.count > 1, days[0].finds.count < count {
            let next = days.remove(at: 1)
            days[0] = FoundDay(id: "newest", title: "Newest", finds: days[0].finds + next.finds)
        }
        return days
    }

    /// Most sites post every few days, so a heading for each older day would stand over one recipe.
    private static func title(_ date: Date?, now: Date, calendar: Calendar) -> String {
        guard let date else { return "Earlier" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ...0: return "Today"
        case 1: return "Yesterday"
        case 2...6: return "Past Week"
        default: return date.formatted(days < 330 ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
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
