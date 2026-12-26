import Foundation

/// A day of the Gregorian calendar as a number, so that repetitions need no `Calendar`.
struct CalendarDay: Hashable, Comparable, Sendable {
    /// Days since 1970-01-01.
    let number: Int

    init(number: Int) { self.number = number }

    init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month), (1...Self.length(year: year, month: month)).contains(day) else { return nil }
        self.init(validYear: year, month: month, day: day)
    }

    /// Also takes years outside the range of `SchoolDate`; the month and the day must be valid.
    init(validYear year: Int, month: Int, day: Int) {
        let shifted = month <= 2 ? year - 1 : year
        let era = (shifted >= 0 ? shifted : shifted - 399) / 400
        let ofEra = shifted - era * 400
        let ofYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        number = era * 146_097 + ofEra * 365 + ofEra / 4 - ofEra / 100 + ofYear - 719_468
    }

    var parts: (year: Int, month: Int, day: Int) {
        let shifted = number + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let ofEra = shifted - era * 146_097
        let yearOfEra = (ofEra - ofEra / 1460 + ofEra / 36_524 - ofEra / 146_096) / 365
        let ofYear = ofEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let part = (5 * ofYear + 2) / 153
        let month = part < 10 ? part + 3 : part - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, ofYear - (153 * part + 2) / 5 + 1)
    }

    /// 0 is Sunday.
    var weekday: Int { ((number + 4) % 7 + 7) % 7 }

    func adding(_ days: Int) -> Self { Self(number: number + days) }

    var schoolDate: SchoolDate? {
        let parts = parts
        return SchoolDate(year: parts.year, month: parts.month, day: parts.day)
    }

    static func isLeap(_ year: Int) -> Bool { year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400)) }
    static func length(year: Int, month: Int) -> Int { [31, isLeap(year) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1] }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.number < rhs.number }
}

/// A clock time without a zone, in seconds since 1970-01-01 00:00 on the same clock.
struct CalendarLocalTime: Hashable, Comparable, Sendable {
    let seconds: Int

    init(seconds: Int) { self.seconds = seconds }
    init(day: CalendarDay, secondOfDay: Int = 0) { seconds = day.number * 86_400 + secondOfDay }

    var day: CalendarDay { CalendarDay(number: (seconds - secondOfDay) / 86_400) }
    var secondOfDay: Int { (seconds % 86_400 + 86_400) % 86_400 }

    func adding(seconds count: Int) -> Self { Self(seconds: seconds + count) }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.seconds < rhs.seconds }
}

/// Turns the clock times of a calendar file into moments, given as seconds since 1970 in UTC.
enum CalendarZone: Sendable {
    /// One change of the clock in a zone which the file describes itself.
    struct Change: Sendable {
        let local: CalendarLocalTime
        let from: Int
        let to: Int
    }

    case fixed(Int)
    case installed(TimeZone)
    case described([Change])

    static let utc = CalendarZone.fixed(0)
    /// Times without a zone are read as Japan's, like the rest of the app.
    static let japan = CalendarZone.fixed(9 * 3600)

    static func known(_ id: String) -> Self? {
        if ["Asia/Tokyo", "Japan", "Tokyo Standard Time", "JST"].contains(id) { return .japan }
        if ["UTC", "GMT", "Etc/UTC", "Etc/GMT"].contains(id) { return .utc }
        // Abbreviations and offsets are accepted by Foundation too, but only names of places are certain.
        guard id.contains("/"), let zone = TimeZone(identifier: id) else { return nil }
        return .installed(zone)
    }

    /// The clock time at a moment.
    func local(at moment: Int) -> CalendarLocalTime {
        switch self {
        case .fixed(let offset): return CalendarLocalTime(seconds: moment + offset)
        case .installed(let zone): return CalendarLocalTime(seconds: moment + zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(moment))))
        case .described(let changes):
            let offsets = Set(changes.flatMap { [$0.from, $0.to] }).sorted()
            let known = offsets.lazy.map { CalendarLocalTime(seconds: moment + $0) }.first { self.moment($0) == moment }
            return known ?? CalendarLocalTime(seconds: moment + (changes.first?.from ?? 0))
        }
    }

    func moment(_ local: CalendarLocalTime) -> Int {
        switch self {
        case .fixed(let offset): return local.seconds - offset
        case .installed(let zone):
            func offset(_ moment: Int) -> Int { zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(moment))) }
            // The first of two equal clock times, and the offset before a gap, as RFC 5545 defines.
            let before = offset(local.seconds - 86_400 - 9 * 3600)
            let first = local.seconds - before
            if offset(first) == before { return first }
            let after = offset(first)
            let second = local.seconds - after
            return offset(second) == after ? second : first
        case .described(let changes):
            var low = 0, high = changes.count
            while low < high {
                let middle = (low + high) / 2
                if changes[middle].local <= local { low = middle + 1 } else { high = middle }
            }
            guard low > 0 else { return local.seconds - (changes.first?.from ?? 0) }
            let change = changes[low - 1]
            // Times in the gap keep the offset before it.
            return local.seconds - (local.seconds - change.local.seconds < change.to - change.from ? change.from : change.to)
        }
    }
}

/// A repetition of an iCalendar event (RFC 5545), evaluated in the event's own clock time.
/// Rules which repeat within a day are not supported. The rules and their limits are those of the Windows app.
struct CalendarRecurrence: Sendable {
    enum Failure: Error { case unsupported, tooLong }
    private enum Frequency { case daily, weekly, monthly, yearly }
    private struct WeekdayRule { let ordinal: Int; let day: Int }

    /// The most periods one evaluation may visit, so that a broken file cannot stop the app.
    static let maximumPeriods = 200_000

    private var frequency = Frequency.daily
    private var interval = 1
    private var count: Int?
    private var weekStart = 1
    private var months: [Int] = [], weeks: [Int] = [], yearDays: [Int] = [], monthDays: [Int] = [], positions: [Int] = []
    private var days: [WeekdayRule] = []
    /// The raw end of the repetition. Its meaning depends on the event's time zone.
    private(set) var until: String?

    init(_ value: String, start: CalendarLocalTime) throws {
        var seen = Set<String>(), hasFrequency = false
        for part in value.split(separator: ";") {
            guard let split = part.firstIndex(of: "="), split > part.startIndex else { throw Failure.unsupported }
            let name = part[..<split].uppercased(), text = part[part.index(after: split)...].trimmingCharacters(in: .whitespaces)
            guard seen.insert(name).inserted else { throw Failure.unsupported }
            switch name {
            case "FREQ":
                switch text.uppercased() {
                case "DAILY": frequency = .daily
                case "WEEKLY": frequency = .weekly
                case "MONTHLY": frequency = .monthly
                case "YEARLY": frequency = .yearly
                default: throw Failure.unsupported
                }
                hasFrequency = true
            case "INTERVAL": interval = try Self.number(text, 1...100_000)
            case "COUNT": count = try Self.number(text, 1...Int(Int32.max))
            case "UNTIL": until = text
            case "WKST": weekStart = try Self.weekday(text)
            case "BYMONTH": months = try Self.numbers(text, 1...12)
            case "BYWEEKNO": weeks = try Self.numbers(text, -53...53)
            case "BYYEARDAY": yearDays = try Self.numbers(text, -366...366)
            case "BYMONTHDAY": monthDays = try Self.numbers(text, -31...31)
            case "BYSETPOS": positions = try Self.numbers(text, -366...366)
            case "BYDAY":
                days = try text.components(separatedBy: ",").map { item in
                    let item = item.trimmingCharacters(in: .whitespaces)
                    guard item.count >= 2 else { throw Failure.unsupported }
                    return WeekdayRule(ordinal: item.count == 2 ? 0 : try Self.nonzero(String(item.dropLast(2)), -53...53),
                                       day: try Self.weekday(String(item.suffix(2))))
                }
            // The time always comes from the start, so other times of day cannot be shown.
            case "BYHOUR": guard try Self.number(text, 0...60) == start.secondOfDay / 3600 else { throw Failure.unsupported }
            case "BYMINUTE": guard try Self.number(text, 0...60) == start.secondOfDay / 60 % 60 else { throw Failure.unsupported }
            case "BYSECOND": guard try Self.number(text, 0...60) == start.secondOfDay % 60 else { throw Failure.unsupported }
            case "RSCALE": guard text.uppercased() == "GREGORIAN" else { throw Failure.unsupported }
            case "SKIP": guard text.uppercased() == "OMIT" else { throw Failure.unsupported }
            default: throw Failure.unsupported
            }
        }
        guard hasFrequency, count == nil || until == nil,
              weeks.isEmpty || frequency == .yearly,
              yearDays.isEmpty || (frequency != .weekly && frequency != .monthly),
              monthDays.isEmpty || frequency != .weekly,
              !days.contains(where: { $0.ordinal != 0 }) || !(frequency == .daily || frequency == .weekly || !weeks.isEmpty)
        else { throw Failure.unsupported }
    }

    /// The starts from `from` to `to` in order. The event's own start always belongs to them, also when the rule
    /// would not include it. `ended` tells whether a start is after the end of the repetition.
    func starts(_ start: CalendarLocalTime, from: CalendarLocalTime, to: CalendarLocalTime,
                ended: (CalendarLocalTime) -> Bool, check: () throws -> Void = {}) throws -> [CalendarLocalTime] {
        guard start <= to, !ended(start) else { return [] }
        var result = start >= from ? [start] : []
        var made = 1
        if let count, made >= count { return result }
        let first = count == nil && from > start ? max(0, period(of: from.day, start: start.day) - 1) : 0
        var period = first
        while true {
            if period - first > Self.maximumPeriods { throw Failure.tooLong }
            if period % 1024 == 0 { try check() }
            let opening = self.opening(period, start: start.day)
            guard CalendarLocalTime(day: opening) <= to else { return result }
            for day in candidates(opening, start: start.day) {
                let value = CalendarLocalTime(day: day, secondOfDay: start.secondOfDay)
                guard value > start else { continue }
                guard value <= to, !ended(value) else { return result }
                if value >= from { result.append(value) }
                made += 1
                if let count, made >= count { return result }
            }
            period += 1
        }
    }

    private func period(of day: CalendarDay, start: CalendarDay) -> Int {
        let a = start.parts, b = day.parts
        switch frequency {
        case .daily: return (day.number - start.number) / interval
        case .weekly: return Int((Double(day.number - weekOpening(start).number) / 7).rounded(.down)) / interval
        case .monthly: return ((b.year - a.year) * 12 + b.month - a.month) / interval
        case .yearly: return (b.year - a.year) / interval
        }
    }

    private func weekOpening(_ day: CalendarDay) -> CalendarDay { day.adding(-((day.weekday - weekStart + 7) % 7)) }

    /// The first day of a period.
    private func opening(_ period: Int, start: CalendarDay) -> CalendarDay {
        let steps = period * interval, parts = start.parts
        switch frequency {
        case .daily: return start.adding(steps)
        case .weekly: return weekOpening(start).adding(steps * 7)
        case .monthly:
            let month = parts.year * 12 + parts.month - 1 + steps
            return CalendarDay(validYear: month / 12, month: month % 12 + 1, day: 1)
        case .yearly: return CalendarDay(validYear: parts.year + steps, month: 1, day: 1)
        }
    }

    private func candidates(_ opening: CalendarDay, start: CalendarDay) -> [CalendarDay] {
        let first = opening.parts, own = start.parts, length: Int
        switch frequency {
        case .daily: length = 1
        case .weekly: length = 7
        case .monthly:
            if !months.isEmpty && !months.contains(first.month) { return [] }
            length = CalendarDay.length(year: first.year, month: first.month)
        case .yearly: length = CalendarDay.isLeap(first.year) ? 366 : 365
        }
        // What the rule leaves out comes from the start.
        let plain = weeks.isEmpty && yearDays.isEmpty && monthDays.isEmpty && days.isEmpty
        let months = frequency == .yearly && plain && self.months.isEmpty ? [own.month] : self.months
        let monthDays = (frequency == .monthly || frequency == .yearly) && plain ? [own.day] : self.monthDays
        let weekdays = days.isEmpty && (frequency == .weekly || (!weeks.isEmpty && self.monthDays.isEmpty && yearDays.isEmpty))
            ? [WeekdayRule(ordinal: 0, day: start.weekday)] : days
        let inYear = frequency == .yearly && self.months.isEmpty
        var result: [CalendarDay] = []
        for offset in 0..<length {
            let day = opening.adding(offset), parts = day.parts
            if !months.isEmpty && !months.contains(parts.month) { continue }
            let monthLength = CalendarDay.length(year: parts.year, month: parts.month)
            if !monthDays.isEmpty && !monthDays.contains(parts.day) && !monthDays.contains(parts.day - monthLength - 1) { continue }
            if !yearDays.isEmpty || inYear {
                let ofYear = day.number - CalendarDay(validYear: parts.year, month: 1, day: 1).number + 1
                let yearLength = CalendarDay.isLeap(parts.year) ? 366 : 365
                if !yearDays.isEmpty && !yearDays.contains(ofYear) && !yearDays.contains(ofYear - yearLength - 1) { continue }
                if inYear {
                    if !weekdays.isEmpty && !weekdays.contains(where: { Self.matches($0, day, ofYear, yearLength) }) { continue }
                }
            }
            if !inYear && !weekdays.isEmpty && !weekdays.contains(where: { Self.matches($0, day, parts.day, monthLength) }) { continue }
            if !weeks.isEmpty && !inWeek(day, year: parts.year) { continue }
            result.append(day)
        }
        guard !positions.isEmpty else { return result }
        return Set(positions.map { $0 > 0 ? $0 - 1 : result.count + $0 }.filter(result.indices.contains)).sorted().map { result[$0] }
    }

    private static func matches(_ rule: WeekdayRule, _ day: CalendarDay, _ index: Int, _ size: Int) -> Bool {
        rule.day == day.weekday && (rule.ordinal == 0 || rule.ordinal == (index - 1) / 7 + 1 || rule.ordinal == -((size - index) / 7 + 1))
    }

    /// Week 1 is the first with at least four days in the year.
    private func inWeek(_ day: CalendarDay, year: Int) -> Bool {
        func firstWeek(_ year: Int) -> CalendarDay { weekOpening(CalendarDay(validYear: year, month: 1, day: 4)) }
        let year = day >= firstWeek(year + 1) ? year + 1 : day < firstWeek(year) ? year - 1 : year
        let opening = firstWeek(year), week = (day.number - opening.number) / 7 + 1
        return weeks.contains(week) || weeks.contains(week - (firstWeek(year + 1).number - opening.number) / 7 - 1)
    }

    private static func number(_ text: String, _ range: ClosedRange<Int>) throws -> Int {
        guard let value = Int(text), range.contains(value) else { throw Failure.unsupported }
        return value
    }
    private static func nonzero(_ text: String, _ range: ClosedRange<Int>) throws -> Int {
        let value = try number(text, range)
        guard value != 0 else { throw Failure.unsupported }
        return value
    }
    private static func numbers(_ text: String, _ range: ClosedRange<Int>) throws -> [Int] {
        try text.components(separatedBy: ",").map { try nonzero($0.trimmingCharacters(in: .whitespaces), range) }
    }
    private static func weekday(_ text: String) throws -> Int {
        guard let index = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"].firstIndex(of: text.uppercased()) else { throw Failure.unsupported }
        return index
    }
}
