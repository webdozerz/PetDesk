import Foundation

/// Holidays the pet dresses up for, by the local date.
enum Season: Equatable {
    /// Dec 10 – Jan 14: a Santa hat and falling snow.
    case winter
    /// Jan 1, 00:00–00:15: fireworks on top of the winter look.
    case newYearNight
    /// Oct 25 – Nov 1: a witch hat and bats.
    case halloween
    /// Feb 13 – 15: hearts drifting up.
    case valentine
    /// The day the pet first appeared on this Mac, every year after: a party hat and confetti.
    case birthday(years: Int)

    enum Hat { case santa, witch, party }
    enum Ambient { case snow, bats, hearts }

    var hat: Hat? {
        switch self {
        case .winter, .newYearNight: .santa
        case .halloween: .witch
        case .birthday: .party
        case .valentine: nil
        }
    }

    var ambient: Ambient? {
        switch self {
        case .winter, .newYearNight: .snow
        case .halloween: .bats
        case .valentine: .hearts
        case .birthday: nil
        }
    }

    var title: String {
        switch self {
        case .winter: String(localized: "Зима и Новый год")
        case .newYearNight: String(localized: "Новогодняя ночь")
        case .halloween: String(localized: "Хэллоуин")
        case .valentine: String(localized: "День святого Валентина")
        case .birthday(let years): String(localized: "День рождения питомца (\(years))")
        }
    }

    static func current(at date: Date, birthday: Date?, calendar: Calendar = .current) -> Season? {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        guard let month = c.month, let day = c.day else { return nil }
        if let birthday {
            let b = calendar.dateComponents([.year, .month, .day], from: birthday)
            if b.month == month && b.day == day, let y0 = b.year, let y = c.year, y > y0 { return .birthday(years: y - y0) }
        }
        if month == 1 && day == 1 && (c.hour ?? 0) == 0 && (c.minute ?? 0) < 15 { return .newYearNight }
        if (month == 12 && day >= 10) || (month == 1 && day <= 14) { return .winter }
        if (month == 10 && day >= 25) || (month == 11 && day == 1) { return .halloween }
        if month == 2 && (13...15).contains(day) { return .valentine }
        return nil
    }

    /// A once-a-day greeting for the season, said the first time you are back at the keyboard.
    func greeting(at date: Date, calendar: Calendar = .current) -> String? {
        switch self {
        case .winter:
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            if c.month == 12, let year = c.year,
               let newYear = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) {
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: newYear).day ?? 0
                return days == 1 ? String(localized: "Завтра Новый год!") : String(localized: "До Нового года \(days) дней")
            }
            return c.month == 1 && c.day == 1 ? String(localized: "С Новым годом!") : String(localized: "Зимние каникулы ❄")
        case .newYearNight: return String(localized: "С Новым годом!")
        case .halloween: return String(localized: "Сладость или гадость?")
        case .valentine: return String(localized: "Ты мой любимый человек ♥")
        case .birthday(let years): return years == 1 ? String(localized: "Мне сегодня год!") : String(localized: "Мне сегодня \(years) лет!")
        }
    }
}

/// A small gift once a day: it appears in the afternoon, a click opens it.
enum Surprise: CaseIterable {
    case compliment, dance, glow, hearts

    static let compliments = [
        String(localized: "Ты сегодня отлично работаешь!"),
        String(localized: "Не забывай пить воду 💧"),
        String(localized: "Я горжусь тобой"),
        String(localized: "Самое сложное уже позади"),
        String(localized: "Ты справишься, я в тебя верю"),
        String(localized: "Хороший день для хорошего кода"),
        String(localized: "Сделай паузу и потянись — я тоже потянусь"),
        String(localized: "Мне повезло с человеком"),
        String(localized: "Ты печатаешь как профи"),
        String(localized: "Улыбнись, ты молодец"),
        String(localized: "Маленький шаг — тоже шаг"),
        String(localized: "Сегодня всё получится"),
    ]

    /// When today's gift shows up: a fixed time between 11:00 and 17:00 that differs from day to day.
    static func time(on date: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: date)
        let seed = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        var x = UInt64(truncatingIfNeeded: seed) &* 6364136223846793005 &+ 1442695040888963407
        x ^= x >> 33
        let minutes = 11 * 60 + Int(x % (6 * 60))
        return start.addingTimeInterval(TimeInterval(minutes * 60))
    }
}
