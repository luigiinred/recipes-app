import Foundation

/// The words Kitchen and the widget share.
extension NextMeal.Sitting {
    public func when(calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch daysAway {
        case 0: meal == .dinner ? "Tonight" : meal.title
        case 1: "Tomorrow"
        default: NextMeal.weekday(eatAt, calendar: calendar, locale: locale)
        }
    }

    public func line(calendar: Calendar = .current, locale: Locale = .current) -> String {
        func clock(_ date: Date) -> String { NextMeal.clock(date, calendar: calendar, locale: locale) }
        if let readyAround, let minutes = dish?.minutes {
            return "Takes \(NextMeal.duration(minutes)). Start now and it's ready around \(clock(readyAround))."
        }
        if let start { return "Start around \(clock(start)) to eat at \(clock(eatAt))." }
        let eating = "\(meal.title) is at \(clock(eatAt))."
        guard let cookedOn else { return eating }
        return "Leftovers from \(NextMeal.weekday(cookedOn, calendar: calendar, locale: locale)). \(eating)"
    }
}

extension NextMeal.Idea {
    public func question(calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch daysAway {
        case 0: meal == .dinner ? "Cook tonight?" : "Cook for \(meal.rawValue)?"
        case 1: "Cook tomorrow?"
        default: "Cook on \(NextMeal.weekday(eatAt, calendar: calendar, locale: locale))?"
        }
    }

    public func line(for choice: Choice, calendar: Calendar = .current, locale: Locale = .current) -> String? {
        choice.start.map { "Start around \(NextMeal.clock($0, calendar: calendar, locale: locale)) to eat at \(NextMeal.clock(eatAt, calendar: calendar, locale: locale))." }
    }
}

extension NextMeal {
    /// "5:00", with no AM or PM: the meal's name says which.
    public static func clock(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits))
    }

    public static func weekday(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
    }

    public static func duration(_ minutes: Int) -> String {
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        return [hours > 0 ? "\(hours) hr" : nil, rest > 0 || hours == 0 ? "\(rest) min" : nil].compactMap(\.self).joined(separator: " ")
    }
}
