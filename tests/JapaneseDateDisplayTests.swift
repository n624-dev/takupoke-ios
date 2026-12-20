import Foundation
import XCTest
@testable import TakupokeParsing

final class JapaneseDateDisplayTests: XCTestCase {
    func testTimestampUsesJapaneseDateAcrossMidnightWithForeignDeviceZone() throws {
        let previous = NSTimeZone.default
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        defer { NSTimeZone.default = previous }

        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-01T15:30:00Z"))
        let rendered = instant.formatted(JapaneseDateDisplay.timestamp
            .locale(Locale(identifier: "en_GB"))
            .month(.twoDigits).day(.twoDigits).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        XCTAssertTrue(rendered.contains("02/10/2026"), rendered)
        XCTAssertTrue(rendered.contains("00:30"), rendered)
        XCTAssertEqual(JapaneseDateDisplay.timestamp.timeZone.identifier, "Asia/Tokyo")
    }

    func testTimestampUsesNextSchoolYearDateWithForeignDeviceZone() throws {
        let previous = NSTimeZone.default
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        defer { NSTimeZone.default = previous }

        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-31T15:05:00Z"))
        let rendered = instant.formatted(JapaneseDateDisplay.timestamp
            .locale(Locale(identifier: "en_GB"))
            .month(.twoDigits).day(.twoDigits).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        XCTAssertTrue(rendered.contains("01/04/2027"), rendered)
        XCTAssertTrue(rendered.contains("00:05"), rendered)
    }

    func testSchoolDatesUseAppLanguageAndRegionWithJapaneseFallback() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2027-04-01"))
        let fallback = JapaneseDateDisplay.locale(preferredLocalization: "fr", region: "US")
        let english = JapaneseDateDisplay.locale(preferredLocalization: "en", region: "US")
        let british = JapaneseDateDisplay.locale(preferredLocalization: "en", region: "GB")

        XCTAssertEqual(JapaneseDateDisplay.monthDay(day, in: fallback), "4月1日")
        XCTAssertEqual(JapaneseDateDisplay.full(day, in: fallback), "2027-04-01")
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
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: endOfSchoolYear, in: japanese), "2027-03-31")
        XCTAssertEqual(JapaneseDateDisplay.full(iso8601: startOfSchoolYear, in: japanese), "2027-04-01")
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
        XCTAssertEqual(JapaneseDateDisplay.fullWithWeekday(day, in: Locale(identifier: "ja_JP")), "2032-04-02（金）")
        XCTAssertEqual(JapaneseDateDisplay.fullWithWeekday(day, in: Locale(identifier: "en_US")), "Fri, Apr 2, 2032")
    }
}
