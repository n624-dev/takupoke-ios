import Foundation
import XCTest
@testable import TakupokeParsing

final class JapaneseDateDisplayTests: XCTestCase {
    func testTimestampUsesJapaneseDateAcrossMidnightWithForeignDeviceZone() throws {
        let previous = NSTimeZone.default
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        defer { NSTimeZone.default = previous }

        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-01T15:30:00Z"))
        let japanese = Locale(identifier: "ja_JP")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(instant, in: japanese), "2026年10月2日 00:30")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(instant.addingTimeInterval(5), seconds: true, in: japanese), "2026年10月2日 00:30:05")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(instant, in: Locale(identifier: "en_US")), "Oct 2, 2026 at 00:30")
        XCTAssertEqual(JapaneseDateDisplay.time(instant, in: japanese), "00:30")
    }

    func testTimestampUsesNextSchoolYearDateWithForeignDeviceZone() throws {
        let previous = NSTimeZone.default
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        defer { NSTimeZone.default = previous }

        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-31T15:05:00Z"))
        XCTAssertEqual(JapaneseDateDisplay.dateTime(instant, in: Locale(identifier: "ja_JP")), "2027年4月1日 00:05")
        XCTAssertEqual(JapaneseDateDisplay.timestamp.format(instant), JapaneseDateDisplay.dateTime(instant))
        XCTAssertEqual(JapaneseDateDisplay.timestampWithSeconds.format(instant), JapaneseDateDisplay.dateTime(instant, seconds: true))
    }

    /// The table of #262, in Japan time with the 24-hour clock.
    func testCommonFormatsFollowTheAgreedTable() throws {
        let ja = Locale(identifier: "ja_JP")
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-12-01"))
        let evening = try XCTUnwrap(day.dateInJapan(hour: 21, minute: 34)).addingTimeInterval(5)
        let morning = try XCTUnwrap(day.dateInJapan(hour: 8, minute: 50))
        func date(_ value: String) throws -> SchoolDate { try XCTUnwrap(SchoolDate(iso8601: value)) }

        XCTAssertEqual(JapaneseDateDisplay.full(day, in: ja), "2026年12月1日")
        XCTAssertEqual(JapaneseDateDisplay.fullWithWeekday(day, in: ja), "2026年12月1日（火）")
        XCTAssertEqual(JapaneseDateDisplay.monthDay(day, in: ja), "12月1日")
        XCTAssertEqual(JapaneseDateDisplay.monthDayWithWeekday(day, in: ja), "12月1日（火）")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(evening, in: ja), "2026年12月1日 21:34")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(evening, seconds: true, in: ja), "2026年12月1日 21:34:05")
        XCTAssertEqual(JapaneseDateDisplay.time(morning, in: ja), "08:50")
        XCTAssertEqual(JapaneseDateDisplay.timeRange("8:50", "09:35", in: ja), "08:50〜09:35")
        XCTAssertEqual(JapaneseDateDisplay.timeRange("08:50", "未定", in: ja), "08:50〜未定")
        XCTAssertEqual(JapaneseDateDisplay.period(day, try date("2026-12-04"), in: ja), "2026年12月1日〜4日")
        XCTAssertEqual(JapaneseDateDisplay.period(try date("2026-11-30"), try date("2026-12-04"), in: ja), "2026年11月30日〜12月4日")
        XCTAssertEqual(JapaneseDateDisplay.period(try date("2026-12-28"), try date("2027-01-05"), in: ja), "2026年12月28日〜2027年1月5日")
        XCTAssertEqual(JapaneseDateDisplay.period(day, day, in: ja), "2026年12月1日")
        // School events from the API (#262): saved ISO dates, never shown as written.
        XCTAssertEqual(JapaneseDateDisplay.period(iso8601: "2026-12-01", "2026-12-04", in: ja), "2026年12月1日〜4日")
        XCTAssertEqual(JapaneseDateDisplay.period(iso8601: "2026-12-01", "2026-12-01", in: ja), "2026年12月1日")
        XCTAssertEqual(JapaneseDateDisplay.period(iso8601: "2026-12-01", "未定", in: ja), "2026年12月1日〜未定")
        XCTAssertEqual(JapaneseDateDisplay.schoolYear(2026, in: ja), "2026年度")
        XCTAssertEqual(JapaneseDateDisplay.duration(4_307, in: ja), "1時間11分47秒")

        XCTAssertEqual(JapaneseDateDisplay.savedTimestamp("2026/12/01 21:34", in: ja), "2026年12月1日 21:34")
        XCTAssertEqual(JapaneseDateDisplay.savedTimestamp("2026/12/01 08:05:09", in: ja), "2026年12月1日 08:05:09")
        XCTAssertEqual(JapaneseDateDisplay.savedTimestamp("2026/12/01", in: ja), "2026年12月1日")
        XCTAssertEqual(JapaneseDateDisplay.savedTimestamp("架空の更新日時", in: ja), "架空の更新日時")
        XCTAssertEqual(JapaneseDateDisplay.savedTimestamp("2026/12/01 25:00", in: ja), "2026/12/01 25:00")
    }

    /// English keeps #247: the region decides the order and separators, the clock stays 24-hour.
    func testEnglishFollowsTheRegionWithTwentyFourHours() throws {
        let us = Locale(identifier: "en_US")
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-12-01"))
        let evening = try XCTUnwrap(day.dateInJapan(hour: 21, minute: 34))
        XCTAssertEqual(JapaneseDateDisplay.full(day, in: us), "Dec 1, 2026")
        XCTAssertEqual(JapaneseDateDisplay.fullWithWeekday(day, in: us), "Tue, Dec 1, 2026")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(evening, in: us), "Dec 1, 2026 at 21:34")
        XCTAssertEqual(JapaneseDateDisplay.dateTime(evening, in: Locale(identifier: "en_GB")), "1 Dec 2026 at 21:34")
        XCTAssertEqual(JapaneseDateDisplay.timeRange("08:50", "09:35", in: us), "08:50–09:35")
        XCTAssertEqual(JapaneseDateDisplay.period(day, try XCTUnwrap(SchoolDate(iso8601: "2026-12-04")), in: us), "Dec 1, 2026 – Dec 4, 2026")
        XCTAssertEqual(JapaneseDateDisplay.period(iso8601: "2026-12-01", "2026-12-04", in: us), "Dec 1, 2026 – Dec 4, 2026")
        XCTAssertEqual(JapaneseDateDisplay.savedTimestamp("2026/12/01 21:34", in: us), "Dec 1, 2026 at 21:34")
    }

    func testSchoolDatesUseAppLanguageAndRegionWithJapaneseFallback() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2027-04-01"))
        let fallback = JapaneseDateDisplay.locale(preferredLocalization: "fr", region: "US")
        let english = JapaneseDateDisplay.locale(preferredLocalization: "en", region: "US")
        let british = JapaneseDateDisplay.locale(preferredLocalization: "en", region: "GB")

        XCTAssertEqual(JapaneseDateDisplay.monthDay(day, in: fallback), "4月1日")
        XCTAssertEqual(JapaneseDateDisplay.full(day, in: fallback), "2027年4月1日")
        XCTAssertEqual(JapaneseDateDisplay.weekday(day, in: fallback), "木")
        XCTAssertEqual(JapaneseDateDisplay.monthDayWithWeekday(day, in: fallback), "4月1日（木）")
        XCTAssertEqual(JapaneseDateDisplay.fullWeekday(day, in: fallback), "木曜日")
        XCTAssertEqual(JapaneseDateDisplay.monthDay(day, in: english), "Apr 1")
        XCTAssertEqual(JapaneseDateDisplay.full(day, in: english), "Apr 1, 2027")
        XCTAssertEqual(JapaneseDateDisplay.weekday(day, in: english), "Thu")
        XCTAssertEqual(JapaneseDateDisplay.monthDayWithWeekday(day, in: english), "Thu, Apr 1")
        XCTAssertEqual(JapaneseDateDisplay.fullWeekday(day, in: english), "Thursday")
        XCTAssertEqual(JapaneseDateDisplay.monthDay(day, in: british), "1 Apr")
        let britishDate = JapaneseDateDisplay.monthDayWithWeekday(day, in: british)
        // Apple and Linux Foundation differ on the separator in en_GB.
        XCTAssertTrue(["Thu 1 Apr", "Thu, 1 Apr"].contains(britishDate), britishDate)
        XCTAssertEqual(day.schoolYear, 2027)
        XCTAssertEqual(day.iso8601, "2027-04-01")
    }

    func testParsedPDFDatesUseLocaleAndPreserveJapaneseAndUnrecognizedDates() throws {
        let previous = NSTimeZone.default
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        defer { NSTimeZone.default = previous }

        let japanese = JapaneseDateDisplay.locale(preferredLocalization: "ja", region: "FR")
        let english = JapaneseDateDisplay.locale(preferredLocalization: "en", region: "US")
        let british = JapaneseDateDisplay.locale(preferredLocalization: "en", region: "GB")
        let endOfSchoolYear = "2027-03-31"
        let startOfSchoolYear = "2027-04-01"
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: endOfSchoolYear, in: japanese), "2027年3月31日")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: startOfSchoolYear, in: japanese), "2027年4月1日")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: endOfSchoolYear, in: english), "Mar 31, 2027")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: startOfSchoolYear, in: english), "Apr 1, 2027")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: endOfSchoolYear, in: british), "31 Mar 2027")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: "2027-02-29", in: english), "2027-02-29")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: "架空の期間未確認", in: english), "架空の期間未確認")
    }

    func testWeekRangeUsesBothMonthsAcrossSchoolYearBoundary() throws {
        let start = try XCTUnwrap(SchoolDate(iso8601: "2027-03-29"))
        let end = try XCTUnwrap(start.addingDays(6))
        let japanese = Locale(identifier: "ja_JP")
        let japaneseFallback = JapaneseDateDisplay.locale(preferredLocalization: "fr", region: "FR")
        let english = Locale(identifier: "en_US")

        XCTAssertEqual(JapaneseDateDisplay.weekRange(start, ending: end, compact: true, in: japanese), "3/29〜4/4")
        XCTAssertEqual(JapaneseDateDisplay.weekRange(start, ending: end, compact: true, in: japaneseFallback), "3/29〜4/4")
        XCTAssertEqual(JapaneseDateDisplay.weekRange(start, ending: end, compact: false, in: english), "Mar 29–Apr 4")
        XCTAssertEqual(JapaneseDateDisplay.weekRange(start, ending: end, compact: true, in: english), "3/29–4/4")
        XCTAssertEqual(start.schoolYear, 2026)
        XCTAssertEqual(end.schoolYear, 2027)
        XCTAssertEqual(end.monday, start)
    }

    func testClocksUseTwentyFourHoursInJapaneseAndEnglish() {
        for identifier in ["ja_JP", "en_US", "en_GB"] {
            let locale = Locale(identifier: identifier)
            XCTAssertEqual(JapaneseDateDisplay.clock(hour: 0, minute: 5, in: locale), "00:05")
            XCTAssertEqual(JapaneseDateDisplay.clock(hour: 12, minute: 5, in: locale), "12:05")
            XCTAssertEqual(JapaneseDateDisplay.clock(hour: 20, minute: 5, in: locale), "20:05")
        }
    }

    func testDurationsLeaveOutZeroUnits() {
        let japanese = Locale(identifier: "ja_JP")
        let english = Locale(identifier: "en_US")
        let examples: [(TimeInterval, String, String)] = [
            (0, "0秒", "0s"), (30, "30秒", "30s"), (60, "1分", "1m"), (65, "1分5秒", "1m 5s"),
            (2_009, "33分29秒", "33m 29s"), (3_600, "1時間", "1h"), (4_307, "1時間11分47秒", "1h 11m 47s"),
            (86_400, "1日", "1d"), (90_000, "1日1時間", "1d 1h"), (-5, "0秒", "0s"), (29.6, "30秒", "30s"),
        ]
        for (seconds, ja, en) in examples {
            XCTAssertEqual(JapaneseDateDisplay.duration(seconds, in: japanese), ja)
            XCTAssertEqual(JapaneseDateDisplay.duration(seconds, in: english), en)
        }
    }

    func testFullDateWithWeekday() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-02"))
        XCTAssertEqual(JapaneseDateDisplay.fullWithWeekday(day, in: Locale(identifier: "ja_JP")), "2032年4月2日（金）")
        XCTAssertEqual(JapaneseDateDisplay.fullWithWeekday(day, in: Locale(identifier: "en_US")), "Fri, Apr 2, 2032")
    }
}
