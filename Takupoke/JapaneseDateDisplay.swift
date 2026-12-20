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

    static var timestamp: Date.FormatStyle {
        style(in: locale).year().month().day().hour().minute()
    }

    static func numeric(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return formatted(day, using: style(in: locale).month(.defaultDigits).day())
        }
        let format = Date.VerbatimFormatStyle(format: "\(month: .defaultDigits)/\(day: .defaultDigits)", locale: locale,
                                              timeZone: timeZone, calendar: SchoolDate.japanCalendar)
        return day.dateInJapan()?.formatted(format) ?? day.iso8601
    }

    static func monthDay(_ day: SchoolDate, in locale: Locale = locale) -> String {
        formatted(day, using: style(in: locale).month(.abbreviated).day())
    }

    static func monthDayWithWeekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return formatted(day, using: style(in: locale).weekday(.abbreviated).month(.abbreviated).day())
        }
        return "\(monthDay(day, in: locale))（\(weekday(day, in: locale))）"
    }

    static func dated(_ day: SchoolDate, in locale: Locale = locale) -> String {
        formatted(day, using: style(in: locale).year().month(.abbreviated).day())
    }

    static func full(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return dated(day, in: locale)
        }
        let format = Date.VerbatimFormatStyle(
            format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)",
            locale: locale, timeZone: timeZone, calendar: SchoolDate.japanCalendar)
        return day.dateInJapan()?.formatted(format) ?? day.iso8601
    }

    /// Render a parsed PDF date for the screen while preserving the saved spelling in Japanese.
    static func full(iso8601 value: String, in locale: Locale = locale) -> String {
        guard isEnglish(locale), let day = SchoolDate(iso8601: value) else { return value }
        return full(day, in: locale)
    }

    /// 「2032-04-02（金）」, in English "Fri, Apr 2, 2032".
    static func fullWithWeekday(_ day: SchoolDate, in locale: Locale = locale) -> String {
        if isEnglish(locale) {
            return formatted(day, using: style(in: locale).weekday(.abbreviated).year().month(.abbreviated).day())
        }
        return "\(full(day, in: locale))（\(weekday(day, in: locale))）"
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

    private static func style(in locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: SchoolDate.japanCalendar, timeZone: timeZone)
    }

    private static func formatted(_ day: SchoolDate, using style: Date.FormatStyle) -> String {
        day.dateInJapan()?.formatted(style) ?? day.iso8601
    }
}
