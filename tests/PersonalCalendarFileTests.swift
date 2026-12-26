import XCTest
@testable import TakupokeParsing

/// #265: the calendar file reader. `calendar-recurrence.json` holds fictional events with the results of an
/// independent library; the Windows app is checked with the same file.
final class PersonalCalendarFileTests: XCTestCase {
    private struct Reference: Decodable {
        struct Rule: Decodable { let start, rule, from, to: String; let starts: [String] }
        let rules: [Rule]
        let calendar: String
        let events: [[String]]
    }

    private func reference() throws -> Reference {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "calendar-recurrence", withExtension: "json", subdirectory: "fixtures"))
        return try JSONDecoder().decode(Reference.self, from: Data(contentsOf: url))
    }

    private func calendar(_ events: String...) throws -> CalendarFile { try calendar(events) }
    private func calendar(_ events: [String]) throws -> CalendarFile {
        let body = events.map { "BEGIN:VEVENT\r\n" + $0.replacingOccurrences(of: "\n", with: "\r\n") + "\r\nEND:VEVENT\r\n" }.joined()
        return try CalendarFile(Data(("BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + body + "END:VCALENDAR\r\n").utf8))
    }

    private func events(_ file: CalendarFile, _ from: String = "2032-01-01", _ to: String = "2033-01-01") throws -> (events: [PersonalEvent], complete: Bool) {
        try file.events(calendar: "fictional", title: "架空カレンダー", color: nil, from: XCTUnwrap(SchoolDate(iso8601: from)), to: XCTUnwrap(SchoolDate(iso8601: to)))
    }

    private func formatted(_ date: Date, _ format: String, _ offset: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: offset)
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private func text(_ event: PersonalEvent) -> String {
        switch event.span {
        case .allDay(let first, let last): return first.iso8601.dropFirst(5) + "/" + last.iso8601.dropFirst(5)
        case .timed(let start, let end): return formatted(start, "MM-dd HH:mm", 32_400) + "/" + formatted(end, "MM-dd HH:mm", 32_400)
        }
    }

    func testRepetitionsMatchAnIndependentLibrary() throws {
        let rules = try reference().rules
        XCTAssertGreaterThan(rules.count, 400)
        var filled = 0, failures: [String] = []
        for rule in rules {
            let file = try calendar("UID:a\nDTSTART:\(rule.start)\nRRULE:\(rule.rule)")
            XCTAssertEqual(file.unreadable, 0, rule.rule)
            let found = try events(file, rule.from, rule.to)
            XCTAssertTrue(found.complete, rule.rule)
            let actual = found.events.compactMap { event -> String? in
                guard case .timed(let start, _) = event.span else { return nil }
                return formatted(start, "yyyyMMdd'T'HHmm", 32_400)
            }
            if !rule.starts.isEmpty { filled += 1 }
            if actual != rule.starts { failures.append("\(rule) => \(actual)") }
        }
        XCTAssertGreaterThan(filled, 200)
        XCTAssertTrue(failures.isEmpty, "\(failures.count)\n" + failures.prefix(5).joined(separator: "\n"))
    }

    func testZonesExceptionsAndMovedEventsMatchAnIndependentLibrary() throws {
        let reference = try reference()
        let file = try CalendarFile(Data(reference.calendar.utf8))
        XCTAssertEqual(file.unreadable, 0)
        let actual = try events(file).events.map { event -> String in
            switch event.span {
            case .allDay(let first, let last): return "\(event.title) \(first.iso8601)/\(last.iso8601)"
            case .timed(let start, let end):
                return "\(event.title) \(formatted(start, "yyyy-MM-dd'T'HH:mm", 0))Z/\(formatted(end, "yyyy-MM-dd'T'HH:mm", 0))Z"
            }
        }
        XCTAssertGreaterThan(reference.events.count, 50)
        XCTAssertEqual(actual.sorted(), reference.events.map { "\($0[0]) \($0[1])/\($0[2])" }.sorted())
    }

    func testTextIsUnfoldedUnescapedAndCleaned() throws {
        var bytes: [UInt8] = [0xEF, 0xBB, 0xBF]
        bytes += Array("BEGIN:VCALENDAR\r\nX-WR-CALNAME:架空の\\,予定表\r\nX-APPLE-CALENDAR-COLOR:#336699FF\r\nBEGIN:VEVENT\r\nUID:a\r\nDTSTART:20320401T090000\r\nSUMMARY;X-NOTE=\"a:b;c\":面".utf8)
        // The folded line cuts one character in the middle.
        let tail = Array("談\r\nLOCATION:架空室\\n２階\\; 奥\\\\ \u{202E}\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n".utf8)
        bytes += [tail[0]] + Array("\r\n ".utf8) + tail.dropFirst()
        let file = try CalendarFile(Data(bytes))
        XCTAssertEqual(file.name, "架空の,予定表")
        XCTAssertEqual(file.color, PersonalEventColor(red: 0x33 / 255.0, green: 0x66 / 255.0, blue: 0x99 / 255.0))
        let event = try XCTUnwrap(events(file).events.first)
        XCTAssertEqual([event.title, event.location, event.calendarTitle], ["面談", "架空室 ２階; 奥\\", "架空カレンダー"])
        XCTAssertEqual(text(event), "04-01 09:00/04-01 09:00")
        let untitled = try XCTUnwrap(events(calendar("DTSTART;VALUE=DATE:20320401\nSUMMARY:  \nLOCATION:")).events.first)
        XCTAssertEqual(untitled.title, "（タイトルなし）")
        XCTAssertNil(untitled.location)
        XCTAssertEqual(try events(calendar("DTSTART:20320401T090000\nSUMMARY:" + String(repeating: "架", count: 5000))).events.first?.title.count, 4_000)
    }

    func testDatesAndLengths() throws {
        for (lines, expected) in [
            ("DTSTART;VALUE=DATE:20320401\nDTEND;VALUE=DATE:20320401", "04-01/04-01"),
            ("DTSTART;VALUE=DATE:20320401\nDURATION:P2D", "04-01/04-02"),
            ("DTSTART;TZID=Tokyo Standard Time:20320401T000000\nDTEND;TZID=Tokyo Standard Time:20320403T000000\nX-MICROSOFT-CDO-ALLDAYEVENT:TRUE", "04-01/04-02"),
            ("DTSTART:20320401T000000Z\nDURATION:P1DT1H", "04-01 09:00/04-02 10:00"),
            // In a gap, twice on the clock, and a day of 23 hours.
            ("DTSTART;TZID=America/New_York:20320314T023000\nDURATION:PT1H", "03-14 16:30/03-14 17:30"),
            ("DTSTART;TZID=America/New_York:20321107T013000\nDURATION:PT1H", "11-07 14:30/11-07 15:30"),
            ("DTSTART;TZID=America/New_York:20320313T120000\nDURATION:P1D", "03-14 02:00/03-15 01:00")
        ] {
            let file = try calendar("UID:a\n" + lines)
            XCTAssertEqual(file.unreadable, 0, lines)
            XCTAssertEqual(try events(file).events.map(text), [expected], lines)
        }
    }

    func testAnUnreadableEventIsCountedAndTheOthersStay() throws {
        for lines in ["SUMMARY:開始なし", "DTSTART:20321301T000000", "DTSTART;TZID=Fictional/Nowhere:20320401T090000",
                      "DTSTART:20320401T090000\nDTEND:20320401T080000", "DTSTART:20320401T090000\nDTEND;VALUE=DATE:20320402",
                      "DTSTART:20320401T090000\nDURATION:1H", "DTSTART:20320401T090000\nEXDATE:broken"] {
            let file = try calendar("UID:broken\n" + lines, "UID:b\nSUMMARY:残る予定\nDTSTART:20320401T100000")
            XCTAssertEqual(file.unreadable, 1, lines)
            XCTAssertEqual(try events(file).events.map(\.title), ["残る予定"], lines)
        }
    }

    func testAnUnreadableRepetitionKeepsOnlyTheCertainStart() throws {
        for line in ["RRULE:FREQ=HOURLY", "RRULE:FREQ=DAILY;BYHOUR=9,15", "RRULE:FREQ=DAILY;COUNT=2;UNTIL=20320501", "RRULE:FREQ=WEEKLY;BYDAY=2MO",
                     "RRULE:INTERVAL=2", "RRULE:FREQ=DAILY;UNTIL=soon", "RRULE:FREQ=DAILY\nRRULE:FREQ=WEEKLY", "EXRULE:FREQ=DAILY",
                     "RRULE:FREQ=HOURLY;COUNT=3\nRDATE:20320408T090000"] {
            let file = try calendar("UID:a\nDTSTART:20320401T090000\n" + line)
            XCTAssertEqual(file.unreadable, 1, line)
            XCTAssertEqual(try events(file).events.map(text), ["04-01 09:00/04-01 09:00"], line)
        }
    }

    /// What an unreadable exception removes or moves is not shown at its old time.
    func testUnknownExceptionsEndWhatIsCertain() throws {
        var file = try calendar("UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=3\nRDATE:20320410T090000\nEXRULE:FREQ=DAILY;COUNT=2")
        XCTAssertEqual(file.unreadable, 1)
        XCTAssertEqual(try events(file).events.map(text), ["04-01 09:00/04-01 09:00"])
        file = try calendar("UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=5", "UID:a\nRECURRENCE-ID;RANGE=THISANDFUTURE:20320403T090000\nDTSTART:20320403T130000")
        XCTAssertEqual(file.unreadable, 1)
        XCTAssertEqual(try events(file).events.map(text), ["04-01 09:00/04-01 09:00", "04-02 09:00/04-02 09:00", "04-03 13:00/04-03 13:00"])
    }

    /// Outlook writes whole days as midnights of the calendar's zone, and their exceptions in UTC.
    func testExceptionsOfWholeDaysFollowTheCalendarsZone() throws {
        let day = "UID:a\nDTSTART;TZID=Tokyo Standard Time:20320401T000000\nDTEND;TZID=Tokyo Standard Time:20320402T000000\nX-MICROSOFT-CDO-ALLDAYEVENT:TRUE\n"
        for (lines, expected) in [("RRULE:FREQ=DAILY;COUNT=3\nEXDATE:20320401T150000Z", ["04-01/04-01", "04-03/04-03"]),
                                  ("RRULE:FREQ=DAILY;UNTIL=20320402T150000Z", ["04-01/04-01", "04-02/04-02", "04-03/04-03"]),
                                  ("RDATE:20320404T150000Z", ["04-01/04-01", "04-05/04-05"])] {
            let file = try calendar(day + lines)
            XCTAssertEqual(file.unreadable, 0, lines)
            XCTAssertEqual(try events(file).events.map(text), expected, lines)
        }
        let moved = try calendar(day + "RRULE:FREQ=DAILY;COUNT=3", "UID:a\nRECURRENCE-ID:20320401T150000Z\nDTSTART;TZID=Tokyo Standard Time:20320402T100000")
        XCTAssertEqual(try events(moved).events.map(text), ["04-01/04-01", "04-03/04-03", "04-02 10:00/04-02 10:00"])
        for zone in [CalendarZone.fixed(-18_000), try XCTUnwrap(.known("America/New_York")),
                     .described([.init(local: .init(seconds: 0), from: -18_000, to: -14_400), .init(local: .init(seconds: 40_000_000), from: -14_400, to: -18_000)])] {
            for moment in [10_000_000, 30_000_000, 50_000_000] { XCTAssertEqual(zone.moment(zone.local(at: moment)), moment) }
        }
    }

    func testAnUnreadableChangeStillEndsTheStartItReplaces() throws {
        let master = "UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=3"
        for (lines, unreadable) in [("STATUS:CANCELLED", 0), ("DTSTART:broken", 1)] {
            let file = try calendar(master, "UID:a\nRECURRENCE-ID:20320402T090000\n" + lines)
            XCTAssertEqual(file.unreadable, unreadable, lines)
            XCTAssertEqual(try events(file).events.map(text), ["04-01 09:00/04-01 09:00", "04-03 09:00/04-03 09:00"], lines)
        }
    }

    func testACancelledRepetitionEndsItsEarlierChanges() throws {
        let master = "UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=3\nSTATUS:CANCELLED\nSEQUENCE:"
        let change = "UID:a\nRECURRENCE-ID:20320402T090000\nDTSTART:20320402T100000\nSEQUENCE:2"
        XCTAssertEqual(try events(calendar(master + "3", change)).events.map(text), [])
        XCTAssertEqual(try events(calendar(change, master + "3")).events.map(text), [])
        XCTAssertEqual(try events(calendar(master + "1", change)).events.map(text), ["04-02 10:00/04-02 10:00"])
        // The cancellation can leave out the start.
        let repetition = "UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=3"
        XCTAssertEqual(try events(calendar(repetition, change, "UID:a\nSTATUS:CANCELLED\nSEQUENCE:3")).events.map(text), [])
        // A cancellation can name the start of an event with a time by its day.
        let cancelled = "UID:a\nSEQUENCE:3\nRECURRENCE-ID;VALUE=DATE:20320402\nSTATUS:CANCELLED"
        for parts in [[repetition, change, cancelled], [cancelled, change, repetition]] {
            let days = try events(calendar(parts[0], parts[1], parts[2])).events.map(text)
            XCTAssertEqual(days, ["04-01 09:00/04-01 09:00", "04-03 09:00/04-03 09:00"])
        }
        // One start of a whole-day repetition, named in two ways.
        let days = try calendar("UID:a\nDTSTART;VALUE=DATE:20320401\nRRULE:FREQ=DAILY;COUNT=3", "UID:a\nRECURRENCE-ID:20320401T150000Z\nDTSTART:20320402T100000",
                                "UID:a\nSEQUENCE:1\nRECURRENCE-ID;VALUE=DATE:20320402\nSTATUS:CANCELLED")
        XCTAssertEqual(try events(days).events.map(text), ["04-01/04-01", "04-03/04-03"])
    }

    /// The address does not touch the times, and the limit counts the events of all calendars in the file.
    func testTheAddressLeavesZonesAndTheLimitCountsAllCalendars() throws {
        let zone = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:a\r\nSUMMARY:架空面談\r\nDTSTART;TZID=America/New_York:20320401T090000\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        let address = try XCTUnwrap(OwnCalendarAddress(XCTUnwrap(URL(string: "https://calendar.example.invalid/feed?tz=America%2FNew_York"))))
        XCTAssertEqual(try events(CalendarFile(Data(zone.utf8), without: address)).events.map(text), ["04-01 22:00/04-01 22:00"])
        func block(_ events: [String]) -> String {
            "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + events.map { "BEGIN:VEVENT\r\n" + $0 + "\r\nEND:VEVENT\r\n" }.joined() + "END:VCALENDAR\r\n"
        }
        let broken = block(["UID:broken\r\nDTSTART:broken"]), full = block((0..<CalendarFile.maximumEvents).map { "UID:\($0)\r\nDTSTART:20320401T090000" })
        for file in [broken + full, full + broken] {
            XCTAssertThrowsError(try CalendarFile(Data(file.utf8))) { XCTAssertEqual($0 as? CalendarFile.Failure, .tooManyEvents) }
        }
    }

    func testAMessageThatCancelsShowsNoEvent() throws {
        for event in ["UID:a\r\nRECURRENCE-ID:20320408T000000Z\r\nDTSTART:20320408T000000Z", "UID:a\r\nSTATUS:CONFIRMED\r\nDTSTART:20320408T000000Z"] {
            for (method, count) in [("CANCEL", 0), ("REQUEST", 1)] {
                let text = "BEGIN:VCALENDAR\r\nMETHOD:\(method)\r\nBEGIN:VEVENT\r\n\(event)\r\nSUMMARY:架空面談\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
                var saved = Data()
                XCTAssertEqual(try events(CalendarFile(Data(text.utf8)) { saved = $0 }).events.count, count, method)
                XCTAssertEqual(try events(CalendarFile(saved)).events.count, count, "\(method) saved")
            }
        }
    }

    /// A cancellation from one start on leaves the earlier ones and is no unreadable event.
    func testACancellationFromOneStartOnIsComplete() throws {
        let cancelled = "UID:a\nSEQUENCE:2\nRECURRENCE-ID;RANGE=THISANDFUTURE:20320402T090000\nDTSTART:20320402T090000\nSTATUS:CANCELLED"
        let file = try calendar("UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=3", cancelled)
        XCTAssertEqual(file.unreadable, 0)
        XCTAssertEqual(try events(file).events.map(text), ["04-01 09:00/04-01 09:00"])
        XCTAssertEqual(try events(calendar(cancelled)).events.map(text), [])
        // The first of them can be moved afterwards; the later ones stay cancelled, in whatever order the file has them.
        let master = "UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=4"
        let moved = "UID:a\nSEQUENCE:3\nRECURRENCE-ID:20320402T090000\nDTSTART:20320402T150000"
        for parts in [[master, cancelled, moved], [moved, cancelled, master]] {
            let file = try CalendarFile(Data(("BEGIN:VCALENDAR\n" + parts.map { "BEGIN:VEVENT\n\($0)\nEND:VEVENT\n" }.joined() + "END:VCALENDAR\n").utf8))
            XCTAssertEqual(try events(file).events.map { String(text($0).prefix(11)) }.sorted(), ["04-01 09:00", "04-02 15:00"])
        }
    }

    func testAnotherStartKeepsItsOwnLength() throws {
        let file = try calendar("UID:a\nDTSTART:20320401T090000\nDURATION:PT1H\nRDATE;VALUE=PERIOD:20320405T090000/20320416T090000")
        XCTAssertEqual(try events(file, "2032-04-12", "2032-04-19").events.map(text), ["04-05 09:00/04-16 09:00"])
        XCTAssertTrue(try events(file, "2032-04-17", "2032-04-19").events.isEmpty)
        let same = try calendar("UID:a\nDTSTART:20320401T090000\nDURATION:PT1H\nRRULE:FREQ=DAILY;COUNT=2\nRDATE;VALUE=PERIOD:20320402T090000/20320416T110000")
        XCTAssertEqual(try events(same, "2032-03-29", "2032-04-05").events.map(text), ["04-01 09:00/04-01 10:00", "04-02 09:00/04-16 11:00"])
        XCTAssertEqual(try events(same, "2032-04-05", "2032-04-12").events.map(text), ["04-02 09:00/04-16 11:00"])
        // Also when the shorter one ends before the days asked for.
        let shorter = try calendar("UID:a\nDTSTART:20320325T090000\nDURATION:P5D\nRRULE:FREQ=WEEKLY;COUNT=2\nRDATE;VALUE=PERIOD:20320401T090000/PT1H")
        XCTAssertEqual(try events(shorter, "2032-03-29", "2032-04-05").events.map(text), ["03-25 09:00/03-30 09:00", "04-01 09:00/04-01 10:00"])
        XCTAssertTrue(try events(shorter, "2032-04-05", "2032-04-12").events.isEmpty)
    }

    func testOnlyTheUsedLinesAreKeptAndWithoutTheAddress() throws {
        var kept = Data()
        let token = String(repeating: "a", count: 600)
        let source = "BEGIN:VCALENDAR\r\nX-WR-CALNAME:https://calendar.example.invalid/sec\r\n ret.ics\r\nSOURCE;VALUE=URI:https://calendar.example.invalid/secret.ics\r\n"
            + "BEGIN:VEVENT\r\nUID:a\r\nDTSTART:20320401T090000\r\nSUMMARY:架空\r\n 面談 https://meeting.example.invalid/j/1?pwd=\(token)\r\n"
            + "LOCATION;ALTREP=\"https://calendar.example.invalid/secret.ics\":架空室 https://meeting.example.invalid/j/1?pwd=\(token)&room=42\r\nDESCRIPTION:架空説明\r\nBEGIN:VALARM\r\nACTION:DISPLAY\r\nEND:VALARM\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        let file = try CalendarFile(Data(source.utf8), without: OwnCalendarAddress(XCTUnwrap(URL(string: "https://calendar.example.invalid/secret.ics"))), kept: { kept = $0 })
        XCTAssertEqual(file.name, "calendar.example.invalid")
        let text = String(decoding: kept, as: UTF8.self)
        XCTAssertFalse(text.contains("secret") || text.contains("架空説明"), text)
        XCTAssertEqual(try events(CalendarFile(kept)).events, try events(file).events)
        XCTAssertEqual(try events(file).events.map(\.title), ["架空面談 https://meeting.example.invalid/j/1?pwd=\(token)"])
        XCTAssertEqual(try events(file).events.map(\.location), ["架空室 https://meeting.example.invalid/j/1?pwd=\(token)&room=42"])
    }

    func testTheStartBelongsToTheEventAndDaysNameExceptions() throws {
        let file = try calendar("UID:a\nDTSTART:20320401T090000\nRRULE:FREQ=WEEKLY;BYDAY=MO;UNTIL=20320419\nEXDATE;VALUE=DATE:20320412",
                                "UID:b\nDTSTART:20320401T100000\nRDATE:20320401T100000,20320403T100000")
        XCTAssertEqual(try events(file).events.map(text), ["04-01 09:00/04-01 09:00", "04-05 09:00/04-05 09:00", "04-19 09:00/04-19 09:00",
                                                          "04-01 10:00/04-01 10:00", "04-03 10:00/04-03 10:00"])
    }

    func testTheNewestVersionAndMovedEventsReplaceOlderOnes() throws {
        let file = try calendar("UID:a\nSEQUENCE:2\nSUMMARY:新しい\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY;COUNT=3", "UID:a\nSEQUENCE:1\nSUMMARY:古い\nDTSTART:20320401T080000",
            "UID:a\nRECURRENCE-ID:20320402T090000\nSUMMARY:移動\nDTSTART:20320601T090000", "UID:gone\nSTATUS:CANCELLED\nDTSTART:20320401T090000\nRRULE:FREQ=DAILY",
            "UID:alone\nRECURRENCE-ID:20320401T090000\nSUMMARY:単独\nDTSTART:20320401T110000")
        XCTAssertEqual(try events(file, "2032-04-01", "2032-05-01").events.map { $0.title + " " + text($0) },
                       ["新しい 04-01 09:00/04-01 09:00", "新しい 04-03 09:00/04-03 09:00", "単独 04-01 11:00/04-01 11:00"])
        XCTAssertEqual(try events(file, "2032-06-01", "2032-06-02").events.map(\.title), ["移動"])
        XCTAssertEqual(Set(try events(file).events.map(\.id)).count, 4)
    }

    func testAnEventThatStartedBeforeTheShownDaysStays() throws {
        let file = try calendar("UID:a\nDTSTART;VALUE=DATE:20200101\nDTEND;VALUE=DATE:20200111\nRRULE:FREQ=YEARLY", "UID:b\nDTSTART:20320104T230000\nDTEND:20320105T010000")
        XCTAssertEqual(try events(file, "2032-01-05", "2032-01-06").events.map(text), ["01-01/01-10", "01-04 23:00/01-05 01:00"])
        XCTAssertTrue(try events(file, "2032-01-11", "2032-01-12").events.isEmpty)
    }

    func testOtherContentIsRejected() throws {
        func failure(_ data: Data) -> CalendarFile.Failure? {
            do { _ = try CalendarFile(data, kept: { _ in }); return nil } catch { return error as? CalendarFile.Failure }
        }
        for text in ["", "<html>サインイン</html>", "BEGIN:VCARD\r\nEND:VCARD\r\n", "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nEND:VCALENDAR\r\n"] {
            XCTAssertEqual(failure(Data(text.utf8)), .notCalendar, text)
        }
        XCTAssertEqual(failure(Data("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20320401T090000\r\n".utf8)), .cutOff)
        XCTAssertEqual(failure(Data("BEGIN:VCALENDAR\nSUMMARY:".utf8) + Data([0x97, 0x5C, 0x92, 0xE8]) + Data("\nEND:VCALENDAR\n".utf8)), .encoding)
        XCTAssertEqual(failure(Data("BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART:broken\nEND:VEVENT\nEND:VCALENDAR\n".utf8)), .unreadable)
        XCTAssertNil(failure(Data("BEGIN:VCALENDAR\nEND:VCALENDAR\n".utf8)), "A calendar without events is one")
        XCTAssertEqual(failure(Data(count: CalendarFile.maximumBytes + 1)), .tooLarge)
        // Saved with longer line ends it would not be readable again.
        let start = "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:a\nDTSTART:20320401T090000\nSUMMARY:", end = "\nEND:VEVENT\nEND:VCALENDAR\n"
        let full = Data((start + String(repeating: "a", count: CalendarFile.maximumBytes - start.utf8.count - end.utf8.count) + end).utf8)
        XCTAssertEqual(full.count, CalendarFile.maximumBytes)
        XCTAssertEqual(failure(full), .tooLarge)
        XCTAssertThrowsError(try calendar((0...CalendarFile.maximumEvents).map { "UID:\($0)\nDTSTART:20320401T090000" })) {
            XCTAssertEqual($0 as? CalendarFile.Failure, .tooManyEvents)
        }
        let readable = (0..<CalendarFile.maximumEvents).map { "UID:\($0)\nDTSTART:20320401T090000" }, broken = ["UID:broken\nDTSTART:broken"]
        for events in [broken + readable, readable + broken] {
            XCTAssertThrowsError(try calendar(events)) { XCTAssertEqual($0 as? CalendarFile.Failure, .tooManyEvents) }
        }
    }

    func testTooManyOrEndlessEventsAreReportedAsIncomplete() throws {
        var found = try events(calendar((0..<40).map { "UID:\($0)\nDTSTART:20320101T090000\nRRULE:FREQ=DAILY" }))
        XCTAssertFalse(found.complete)
        XCTAssertEqual(found.events.count, CalendarFile.maximumListed)
        found = try events(calendar("UID:a\nDTSTART:00010101T090000\nRRULE:FREQ=DAILY;COUNT=2000000000", "UID:b\nDTSTART:20320401T090000"))
        XCTAssertFalse(found.complete)
        XCTAssertEqual(found.events.count, 1)
    }
}
