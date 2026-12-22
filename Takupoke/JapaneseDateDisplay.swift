import Foundation

/// School dates are Gregorian dates in Japan. Format them in the app's
/// negotiated language and the user's region.
enum JapaneseDateDisplay {
    static let timeZone = SchoolDate.japanCalendar.timeZone

    static let locale: Locale = {
        let bundle = Bundle.main
        // Shared parsing tests have no app localization resources. Foundation
        // may still report an English preference in that executable's bundle.
        guard bundle.localizations.contains("ja") else {
            return locale(preferredLocalization: nil, region: nil)
        }
        return locale(preferredLocalization: bundle.preferredLocalizations.first, region: Locale.current.regionCode)
    }()

    static func locale(preferredLocalization: String?, region: String?) -> Locale {
        if preferredLocalization == "en" {
            return Locale(identifier: "en_\(region ?? "US")")
        }
        return Locale(identifier: "ja_\(region ?? "JP")")
    }

    static func isEnglish(_ locale: Locale) -> Bool { locale.languageCode == "en" }

    /// 日時「2026年12月1日 21:34」for `Text(_:format:)`; `withSeconds` adds 「:05」 (#262).
    static var timestamp: Timestamp { Timestamp() }
    static var timestampWithSeconds: Timestamp { Timestamp(seconds: true) }

    struct Timestamp: FormatStyle {
        var seconds = false
        func format(_ value: Date) -> String { JapaneseDateDisplay.dateTime(value, seconds: seconds) }
    }

    /// 日時 in Japan, 24-hour, zero-padded time: 「2026年12月1日 21:34」. English follows the region
    /// for the date and keeps the 24-hour clock.
    static func dateTime(_ value: Date, seconds: Bool = false, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            let base = style(in: twentyFourHour(locale)).year().month(.abbreviated).day()
                .hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
            return value.formatted(seconds ? base.second(.twoDigits) : base)
        }
        let parts = japanCalendar.dateComponents([.year, .month, .day], from: value)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return "" }
        return "\(year)年\(month)月\(day)日 " + time(value, seconds: seconds, in: locale)
    }

    /// A saved 「2032/04/02 08:05」 or 「2032/04/02」 (already in Japan time) in the common 日時 or 日付 format.
    /// Any other text is shown as written; the saved text itself does not change.
    static func savedTimestamp(_ value: String, in locale: Locale = locale) -> String {
        let token = value.prefix(10).replacingOccurrences(of: "/", with: "-")
        guard token.count == 10, let day = SchoolDate(iso8601: token) else { return value }
        let rest = value.dropFirst(10).trimmingCharacters(in: .whitespacesAndNewlines)
        if rest.isEmpty { return full(day, in: locale) }
        let clock = rest.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(clock.count), clock.allSatisfy({ $0.count == 2 }) else { return value }
        let numbers = clock.compactMap { Int($0) }
        guard numbers.count == clock.count, (0...23).contains(numbers[0]), (0...59).contains(numbers[1]),
              numbers.count == 2 || (0...59).contains(numbers[2]),
              let instant = day.dateInJapan(hour: numbers[0], minute: numbers[1]) else { return value }
        return dateTime(instant.addingTimeInterval(TimeInterval(numbers.count == 3 ? numbers[2] : 0)),
                        seconds: numbers.count == 3, in: locale)
    }

    /// 時刻「08:50」, 24-hour in every language.
    static func time(_ value: Date, seconds: Bool = false, in locale: Locale = locale) -> String {
        let format = seconds
            ? Date.VerbatimFormatStyle(format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
                                       locale: locale, timeZone: timeZone, calendar: japanCalendar)
            : Date.VerbatimFormatStyle(format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
                                       locale: locale, timeZone: timeZone, calendar: japanCalendar)
        return value.formatted(format)
    }

    /// 時刻の範囲「08:50〜09:35」 from the saved 「H:MM」 texts; anything else is shown as written.
    static func timeRange(_ start: String, _ end: String, in locale: Locale = locale) -> String {
        func padded(_ value: String) -> String {
            let parts = value.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
                  (0...23).contains(hour), (0...59).contains(minute), parts[1].count == 2 else { return value }
            return clock(hour: hour, minute: minute, in: locale)
        }
        return padded(start) + (isEnglish(locale) ? "–" : "〜") + padded(end)
    }

    static func numeric(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return formatted(day, using: style(in: locale).month(.defaultDigits).day())
        }
        let format = Date.VerbatimFormatStyle(format: "\(month: .defaultDigits)/\(day: .defaultDigits)", locale: locale,
                                              timeZone: timeZone, calendar: SchoolDate.japanCalendar)
        return day.dateInJapan()?.formatted(format) ?? day.iso8601
    }

    /// 月日「12月1日」.
    static func monthDay(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) { return formatted(day, using: style(in: locale).month(.abbreviated).day()) }
        return "\(day.month)月\(day.day)日"
    }

    static func monthDayWithWeekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return formatted(day, using: style(in: locale).weekday(.abbreviated).month(.abbreviated).day())
        }
        return "\(monthDay(day, in: locale))（\(weekday(day, in: locale))）"
    }

    /// 「12/22（火）」 for narrow columns, in English "Tue 12/22".
    static func numericWithWeekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        isEnglish(locale) ? "\(weekday(day, in: locale)) \(numeric(day, in: locale))"
            : "\(numeric(day, in: locale))（\(weekday(day, in: locale))）"
    }

    /// 日付「2026年12月1日」, in English the region's order: "Dec 1, 2026", "1 Dec 2026".
    static func full(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) { return formatted(day, using: style(in: locale).year().month(.abbreviated).day()) }
        return "\(day.year)年\(day.month)月\(day.day)日"
    }

    /// A saved date text (「2026-12-01」) for the screen. A text that is not a date is shown as written.
    static func full(iso8601 value: String, in locale: Locale = locale) -> String {
        guard let day = SchoolDate(iso8601: value) else { return value }
        return full(day, in: locale)
    }

    /// 曜日付き日付「2026年12月1日（火）」, in English "Tue, Dec 1, 2026".
    static func fullWithWeekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return formatted(day, using: style(in: locale).weekday(.abbreviated).year().month(.abbreviated).day())
        }
        return "\(full(day, in: locale))（\(weekday(day, in: locale))）"
    }

    /// 期間: 「2026年12月1日〜4日」, 「2026年11月30日〜12月4日」, 「2026年12月28日〜2027年1月5日」.
    /// English shows both dates in the region's order: "Dec 1, 2026 – Dec 4, 2026".
    static func period(_ start: SchoolDate, _ end: SchoolDate, in locale: Locale = locale) -> String {
        guard start != end else { return full(start, in: locale) }
        if isEnglish(locale) { return full(start, in: locale) + " – " + full(end, in: locale) }
        let last = start.year != end.year ? full(end, in: locale)
            : start.month != end.month ? "\(end.month)月\(end.day)日" : "\(end.day)日"
        return full(start, in: locale) + "〜" + last
    }

    /// A period from saved date texts (「2026-12-01」, #262); one day when both ends are the same.
    /// A text that is not a date is shown as written.
    static func period(iso8601 start: String, _ end: String, in locale: Locale = locale) -> String {
        if let first = SchoolDate(iso8601: start), let last = SchoolDate(iso8601: end) {
            return period(first, last, in: locale)
        }
        let first = full(iso8601: start, in: locale)
        return start == end ? first : first + (isEnglish(locale) ? " – " : "〜") + full(iso8601: end, in: locale)
    }

    /// A coming period without its years where the month and day are enough: 「12月25日」, 「12月1日〜4日」,
    /// 「12月26日〜1月4日」. A period that does not lie within about 11 months around `today` keeps the years.
    static func nearPeriod(iso8601 start: String, _ end: String, today: SchoolDate, in locale: Locale = locale) -> String {
        guard let first = SchoolDate(iso8601: start), let last = SchoolDate(iso8601: end), first <= last,
              abs(today.days(until: first)) < 335, abs(today.days(until: last)) < 335, first.days(until: last) < 335 else {
            return period(iso8601: start, end, in: locale)
        }
        guard first != last else { return monthDay(first, in: locale) }
        if isEnglish(locale) { return monthDay(first, in: locale) + " – " + monthDay(last, in: locale) }
        return monthDay(first, in: locale) + "〜" + (first.month == last.month ? "\(last.day)日" : monthDay(last, in: locale))
    }

    /// 学校年度「2026年度」.
    static func schoolYear(_ year: Int, in locale: Locale = locale) -> String {
        String(format: NSLocalizedString("%@年度", comment: "Academic year that begins in April in Japan."), String(year))
    }

    static func weekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        formatted(day, using: style(in: locale).weekday(isEnglish(locale) ? .abbreviated : .short))
    }

    static func fullWeekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        formatted(day, using: style(in: locale).weekday(.wide))
    }

    static func dayNumber(_ day: SchoolDate, in locale: Locale = locale) -> String {
        let format = Date.VerbatimFormatStyle(format: "\(day: .defaultDigits)", locale: locale,
                                             timeZone: timeZone, calendar: SchoolDate.japanCalendar)
        return day.dateInJapan()?.formatted(format) ?? String(day.day)
    }

    static func weekRange(_ start: SchoolDate, ending end: SchoolDate, compact: Bool, in locale: Locale = locale) -> String {
        let first = isEnglish(locale) && !compact ? monthDay(start, in: locale) : numeric(start, in: locale)
        let last: String
        if compact && start.year == end.year && start.month == end.month {
            last = dayNumber(end, in: locale)
        } else if isEnglish(locale) && !compact {
            last = monthDay(end, in: locale)
        } else {
            last = numeric(end, in: locale)
        }
        return first + (isEnglish(locale) ? "–" : "〜") + last
    }

    static func dateList(_ days: [SchoolDate], in locale: Locale = locale) -> String {
        days.map { monthDay($0, in: locale) }.joined(separator: isEnglish(locale) ? ", " : "、")
    }

    static func clock(hour: Int, minute: Int, in locale: Locale = locale) -> String {
        let date = SchoolDate(year: 2000, month: 1, day: 1)?.dateInJapan(hour: hour, minute: minute)
        let format = Date.VerbatimFormatStyle(
            format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            locale: locale, timeZone: timeZone, calendar: SchoolDate.japanCalendar)
        return date?.formatted(format) ?? ""
    }

    /// Elapsed time in days, hours, minutes and seconds, leaving out zero units (#260, #262):
    /// 「1時間11分47秒」, in English "1h 11m 47s". The stored value stays in seconds.
    static func duration(_ seconds: TimeInterval, in locale: Locale = locale) -> String {
        let total = max(0, Int(seconds.rounded()))
        let parts = [(total / 86_400, "日", "d"), (total % 86_400 / 3_600, "時間", "h"),
                     (total % 3_600 / 60, "分", "m"), (total % 60, "秒", "s")]
        let english = isEnglish(locale)
        let shown = parts.filter { $0.0 > 0 }
        guard !shown.isEmpty else { return english ? "0s" : "0秒" }
        return shown.map { "\($0.0)\(english ? $0.2 : $0.1)" }.joined(separator: english ? " " : "")
    }

    private static var japanCalendar: Calendar { SchoolDate.japanCalendar }

    /// The region's date order with the 24-hour clock.
    private static func twentyFourHour(_ locale: Locale) -> Locale {
        Locale(identifier: locale.identifier.split(separator: "@").first.map(String.init).map { $0 + "@hours=h23" } ?? locale.identifier)
    }

    private static func style(in locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: SchoolDate.japanCalendar, timeZone: timeZone)
    }

    private static func formatted(_ day: SchoolDate, using style: Date.FormatStyle) -> String {
        day.dateInJapan()?.formatted(style) ?? day.iso8601
    }
}
