import XCTest
@testable import TakupokeParsing

/// #265: the calendars which the user registers in the app. Every calendar, address and event is fictional.
final class RegisteredCalendarTests: XCTestCase {
    private final class Secrets: CalendarSecrets, @unchecked Sendable {
        private let lock = NSLock()
        private var values: [UUID: String] = [:]
        private var refuses = false
        var ids: Set<UUID> { lock.withLock { Set(values.keys) } }
        func refuse(_ value: Bool) { lock.withLock { refuses = value } }
        func forget() { lock.withLock { values = [:] } }
        func address(for id: UUID) throws -> String? { lock.withLock { values[id] } }
        func save(_ address: String, for id: UUID) throws {
            try lock.withLock {
                if refuses { throw CocoaError(.fileWriteUnknown) }
                values[id] = address
            }
        }
        func keepOnly(_ ids: Set<UUID>) throws {
            try lock.withLock {
                if refuses { throw CocoaError(.fileWriteUnknown) }
                values = values.filter { ids.contains($0.key) }
            }
        }
    }

    private actor Feed: CalendarFeed {
        var result: Result<Data, any Error>
        private(set) var asked: [String?] = []
        private var hold: CheckedContinuation<Void, Never>?
        private var holds = false

        init(_ text: String) { result = .success(Data(text.utf8)) }
        func answer(_ text: String) { result = .success(Data(text.utf8)) }
        func fail(_ error: any Error) { result = .failure(error) }
        func holdNext() { holds = true }
        var waiting: Bool { hold != nil }
        func release() { hold?.resume(); hold = nil }

        func download(_ address: URL, saved: SavedCalendar?) async throws -> SavedCalendar {
            asked.append(saved?.etag)
            if holds { holds = false; await withCheckedContinuation { hold = $0 } }
            let data = try result.get()
            return SavedCalendar(fetchedAt: Date(timeIntervalSince1970: Double(asked.count)), content: data, etag: "\"\(asked.count)\"")
        }
        func read(bookmark: Data) async throws -> (content: Data, renewed: Data?) { (try result.get(), Data("renewed".utf8)) }
        nonisolated func isSameFile(_ first: Data, _ second: Data) -> Bool { first == second }
    }

    private static func calendar(_ title: String, name: String = "架空部活") -> String {
        "BEGIN:VCALENDAR\nX-WR-CALNAME:\(name)\nSOURCE;VALUE=URI:https://calendar.example.invalid/fictional-secret/basic.ics\nBEGIN:VEVENT\nUID:a\nSUMMARY:\(title)\nDTSTART:20320401T090000\nDTEND:20320401T100000\nEND:VEVENT\nEND:VCALENDAR\n"
    }

    private let address = URL(string: "https://calendar.example.invalid/fictional-secret/basic.ics")!
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("RegisteredCalendarTests-" + UUID().uuidString)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func library(_ secrets: Secrets, _ feed: Feed) -> RegisteredCalendarLibrary {
        RegisteredCalendarLibrary(store: RegisteredCalendarStore(root: root), secrets: secrets, feed: feed)
    }
    private func titles(_ library: RegisteredCalendarLibrary) async throws -> [[String]] {
        try await library.events(from: SchoolDate(year: 2032, month: 4, day: 1)!, to: SchoolDate(year: 2032, month: 4, day: 2)!).sources.map { $0.map(\.title) }
    }
    private func savedText() throws -> String {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }.joined()
    }

    /// However the address is written, only the name of its site stays. Addresses of other sites stay whole unless they hold it.
    func testAddressesOfTheCalendarsSiteAreShortenedToItsName() async throws {
        for (registered, title, short) in [
            ("https://calendar.example.invalid/?token=fictional-secret", "https://calendar.example.invalid?token=fictional-secret", "calendar.example.invalid"),
            ("https://calendar.example.invalid/?t=short", "https://calendar.example.invalid:443?t=short", "calendar.example.invalid"),
            ("https://calendar.example.invalid/ical/fictional%40group.example/basic.ics", "fictional@group.example", "（タイトルなし）"),
            ("https://calendar.example.invalid/ical/fictional@group.example/basic.ics", "https://calendar.example.invalid/ical/fictional%40group.example/basic.ics", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?token=fictional-secret-123456", "https://calendar.example.invalid/feed?token=fictional%2Dsecret%2D123456", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "参加はhttps://calendar.example.invalid/feed?t=shortから", "参加はcalendar.example.invalid"),
            ("https://school.example.invalid/calendar", "https://calendar.example.invalid/rooms/A", nil),
            ("https://school.example.invalid/calendar", "https://other.school.example.invalid/calendar/rooms/A", nil),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/rooms/A", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar.pdf", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar.", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar%202032.pdf", "school.example.invalid"),
            ("https://calendar.example.invalid/share/9Z3k7F2qPox/", "架空予定 (https://calendar.example.invalid/share/9Z3k7F2qPox/)", "架空予定 (calendar.example.invalid"),
            ("https://calendar.example.invalid/share/9Z3k7F2qPox/", "https://calendar.example.invalid/share/9Z3k7F2qPox/、架空", "calendar.example.invalid、架空"),
            ("https://calendar.example.invalid/ical/fictional%40group.example/feed?token=team:fictional-secret-123456", "Room:https://calendar.example.invalid/ical/fictional%40group.example/feed?token=team:fictional-secret-123456", "Room:calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?token=team:fictional-secret-123456", "https://calendar.example.invalid/feed?token=team:fictional-secret-123456", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?token=team:fictional-secret-123456", "calendar.example.invalid/feed?token=team:fictional-secret-123456", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?token=team:fictional-secret-123456", "team:fictional-secret-123456", "（タイトルなし）"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "https://calendar.example.invalid/部活/9Z3k7F2qPox", "calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "部活https://calendar.example.invalid/部活/9Z3k7F2qPox部活の予定", "部活calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "https://calendar.example.invalid/部活/9Z3k7F2qPox部活calendar.example.invalid/部活/9Z3k7F2qPox", "calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "https://calendar.example.invalid/部活/9Z3k7F2qPox部活https://calendar.example.invalid/部活/9Z3k7F2qPox部活https://calendar.example.invalid/部活/9Z3k7F2qPox部活https://calendar.example.invalid/部活/9Z3k7F2qPox部活", "calendar.example.invalid calendar.example.invalid calendar.example.invalid calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?name=%E9%83%A8%E6%B4%BB&t=short", "https://calendar.example.invalid/feed?name=部活&t=short部活https://calendar.example.invalid/feed?name=部活&t=short部活https://calendar.example.invalid/feed?name=部活&t=short", "calendar.example.invalid calendar.example.invalid calendar.example.invalid"),
            ("https://calendar.example.invalid/%E3%83%97%E3%83%AD/9Z3k7F2qPox", "https://calendar.example.invalid/フ\u{309A}ロ/9Z3k7F2qPox", "calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "https://calendar.example.invalid/部活/rooms/A", "calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "部活と架空学校行事", nil),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/%5B2032%5Drooms.pdf", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar%5B1%5D.pdf", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/%E3%80%902032%E3%80%91.pdf", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/[A]", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/架空資料.pdf", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/架空資料（1）.pdf", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/架空資料/A", "school.example.invalid"),
            ("https://school.example.invalid/calendar", "https://school.example.invalid/calendar/から。", "school.example.invalid。"),
            ("https://calendar.example.invalid/share/9Z3k7F2qPox/", "https://calendar.example.invalid/share/9Z3k7F2qPox/またはhttps://school.example.invalid/A", "calendar.example.invalid https://school.example.invalid/A"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "https://calendar.example.invalid/部%E6%B4%BB/9Z3k7F2qPox", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?name=%E9%83%A8%E6%B4%BB&t=short", "https://calendar.example.invalid/feed?name=部活&t=short", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?name=%E5%AD%A6%E6%A0%A1", "架空学校行事", nil),
            ("https://calendar.example.invalid/feed?t=short", "https://go.example.invalid/open?u=https://calendar.example.invalid/feed?t=short", "go.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "https://go.example.invalid/open?u=https%3A%2F%2Fcalendar.example.invalid%2Ffeed%3Ft%3Dshort", "go.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "架空室 https://go.example.invalid/open?rate=100%&u=https%253A%252F%252Fcalendar.example.invalid%252Ffeed%253Ft%253Dshort", "架空室 go.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "https%3A%2F%2Fcalendar.example.invalid%2Ffeed%3Ft%3Dshort", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "架空練習\\nhttps://calendar.example.invalid/feed?t=short\\n架空室", "架空練習 calendar.example.invalid 架空室"),
            ("https://calendar.example.invalid/feed?t=short", "https://meeting.example.invalid/j/123?pwd=abc%2Fd", nil),
            ("https://calendar.example.invalid/feed?t=short", "calendar.example.invalid の予定", nil),
            ("https://calendar.example.invalid/feed?t=short", "https://calendar.example.invalid/rooms/A\\,https://meeting.example.invalid/j/123", "calendar.example.invalid,https://meeting.example.invalid/j/123"),
            ("https://calendar.example.invalid/feed?t=short", "https://calendar.example.invalid/rooms/A\\,Zoom:https://meeting.example.invalid/j/123", "calendar.example.invalid,Zoom:https://meeting.example.invalid/j/123"),
            ("https://calendar.example.invalid/feed?t=team,short", "https://calendar.example.invalid/feed?t=team\\,short", "calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "https://go.example.invalid/open?a=1\\,2&u=https://calendar.example.invalid/feed?t=short", "https://go.example.invalid/open?a=1,2&u=calendar.example.invalid"),
            ("https://calendar.example.invalid/feed?t=short", "https://meeting.example.invalid/j/123;https://calendar.example.invalid/feed?t=short", "https://meeting.example.invalid/j/123;calendar.example.invalid"),
            ("https://calendar.example.invalid/ical/fictional%40group.example/basic.ics", "https://meeting.example.invalid/j/123?authuser=fictional%40group.example", nil),
            ("https://calendar.example.invalid/ical/fictional%40group.example/basic.ics", "https://meeting.example.invalid/架空室?authuser=fictional%40group.example", nil),
            ("https://calendar.example.invalid/ical/fictional%40group.example/private-9Z3k7F2qPox/basic.ics", "架空室 https://www.example.invalid/ical/fictional%40group.example/private-9Z3k7F2qPox/basic.ics", "架空室"),
            ("https://calendar.example.invalid/share/9Z3k7F2qPox/", "https://calendar.example.invalid/share/9Z3k7F2qPox/は4/1まで", "calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E6%B4%BB/9Z3k7F2qPox", "https://calendar.example.invalid/%E9%83%A8活/9Z3k7F2qPox", "calendar.example.invalid"),
            ("https://calendar.example.invalid/%E9%83%A8%E3%80%81A/9Z3k7F2qPox", "https://calendar.example.invalid/部、A/9Z3k7F2qPox", "calendar.example.invalid")
        ] as [(String, String, String?)] {
            let library = library(Secrets(), Feed(Self.calendar(title)))
            _ = await library.open()
            let state = try await library.add(.address(try XCTUnwrap(URL(string: registered))), name: "")
            let shown = try await titles(library).joined()
            XCTAssertEqual(Array(shown), [short ?? title], registered)
            for secret in ["9Z3k7F2qPox", "fictional-secret", "fictional%2Dsecret", "t=short", "fictional@group", "fictional%40group"] where short != nil {
                XCTAssertFalse(shown.contains { $0.contains(secret) }, registered)
                XCTAssertFalse(try savedText().contains(secret), registered)
            }
            _ = try await library.remove(XCTUnwrap(state.calendars.first?.id))
        }
    }

    /// Words before the address stay, and an identifier which holds it still tells which events belong together.
    func testTheAddressInAnIdentifierKeepsItsEventsTogether() async throws {
        let own = "https://calendar.example.invalid/ical/fictional%40group.example/basic.ics"
        for start in ["UID:lesson-", "UID:", "UID;VALUE=TEXT:"] {
            func event(_ id: String, _ more: String) -> String {
                "BEGIN:VEVENT\n\(start)\(id)-fictional@group.example\nDTSTART:2032040\(more)\nEND:VEVENT\n"
            }
            let text = "BEGIN:VCALENDAR\n" + event("42", "1T090000\nDTEND:20320401T100000\nSUMMARY:Room:\(own)\nRRULE:FREQ=DAILY;COUNT=2")
                + event("42", "2T090000\nRECURRENCE-ID:20320402T090000\nSTATUS:CANCELLED\nSEQUENCE:1")
                + event("43", "2T110000\nDTEND:20320402T120000\nSUMMARY:架空面談") + "END:VCALENDAR\n"
            let library = library(Secrets(), Feed(text))
            _ = await library.open()
            _ = try await library.add(.address(try XCTUnwrap(URL(string: own))), name: "")
            func shown(_ day: Int) async throws -> [String] {
                try await library.events(from: SchoolDate(year: 2032, month: 4, day: day)!, to: SchoolDate(year: 2032, month: 4, day: day + 1)!)
                    .sources.flatMap { $0.map(\.title) }
            }
            let first = try await shown(1), second = try await shown(2)
            XCTAssertEqual(first, ["Room:calendar.example.invalid"])
            XCTAssertEqual(second, ["架空面談"])
            XCTAssertFalse(try savedText().contains("fictional@group"))
            try FileManager.default.removeItem(at: root)
        }
    }

    func testAnAddressIsRegisteredReadAgainAndRemoved() async throws {
        let secrets = Secrets(), feed = Feed(Self.calendar("架空練習"))
        var library = library(secrets, feed)
        _ = await library.open()
        var state = try await library.add(.address(address), name: "")
        let id = try XCTUnwrap(state.calendars.first?.id)
        XCTAssertEqual(state.calendars.map(\.name), ["架空部活"])
        XCTAssertEqual(state.calendars.map(\.source), ["calendar.example.invalid"])
        XCTAssertEqual(state.calendars.map(\.color), ["teal"])
        XCTAssertEqual(state.statuses[id]?.events, 1)
        var shown = try await titles(library)
        XCTAssertEqual(shown, [["架空練習"]])
        // The address gives access to the calendar, so no file holds it.
        XCTAssertFalse(try savedText().contains("fictional-secret"))
        do { _ = try await library.add(.address(address), name: "二つ目"); XCTFail("The same calendar") } catch { XCTAssertEqual(error as? CalendarSourceFailure, .duplicate) }

        // After a restart the saved events are there without a connection.
        library = self.library(secrets, feed)
        await feed.fail(CalendarSourceFailure.connection)
        _ = await library.open()
        state = await library.update(id)
        XCTAssertEqual(state.statuses[id]?.failure, CalendarSourceFailure.connection.errorDescription)
        XCTAssertNotNil(state.statuses[id]?.updatedAt)
        shown = try await titles(library)
        XCTAssertEqual(shown, [["架空練習"]])
        for text in ["<html>", "BEGIN:VCALENDAR\nBEGIN:VEVENT\n", "BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART:broken\nEND:VEVENT\nEND:VCALENDAR\n"] {
            await feed.answer(text)
            state = await library.update(id)
            XCTAssertNotNil(state.statuses[id]?.failure)
            shown = try await titles(library)
            XCTAssertEqual(shown, [["架空練習"]], "Damaged content replaces nothing")
        }
        let content = state.contentRevision
        await feed.answer(Self.calendar("架空練習"))
        state = await library.update(id)
        XCTAssertNil(state.statuses[id]?.failure)
        XCTAssertEqual(state.contentRevision, content, "The same content changes no event")
        // A service can write the address with other capitals or with its port.
        for host in ["CALENDAR.example.invalid", "calendar.example.invalid:443"] {
            await feed.answer(Self.calendar(address.absoluteString.replacingOccurrences(of: "calendar.example.invalid", with: host)))
            state = await library.update(id)
            shown = try await titles(library)
            XCTAssertFalse(shown.joined().contains { $0.contains("fictional-secret") }, host)
            XCTAssertFalse(try savedText().contains("fictional-secret"), host)
        }
        await feed.answer(Self.calendar("架空試合"))
        state = await library.update(id)
        XCTAssertGreaterThan(state.contentRevision, content)
        shown = try await titles(library)
        XCTAssertEqual(shown, [["架空試合"]])
        let asked = await feed.asked
        XCTAssertNil(asked[0])
        XCTAssertNotNil(try XCTUnwrap(asked.last), "A later reading names the saved version")

        secrets.forget()
        state = await library.update(id)
        XCTAssertEqual(state.statuses[id]?.failure, CalendarSourceFailure.addressLost.errorDescription)
        state = try await library.remove(id)
        XCTAssertTrue(state.calendars.isEmpty && state.statuses.isEmpty && !state.cleanupFailed)
        XCTAssertFalse(try savedText().contains("架空試合"))
    }

    func testRemovalDeletesTheAddressAlsoWhenTheContentStaysForNow() async throws {
        let secrets = Secrets(), feed = Feed(Self.calendar("架空練習"))
        var library = library(secrets, feed)
        _ = await library.open()
        let added = try await library.add(.address(address), name: "")
        let id = try XCTUnwrap(added.calendars.first?.id)
        XCTAssertEqual(secrets.ids, [id])
        secrets.refuse(true)
        var state = try await library.remove(id)
        XCTAssertTrue(state.cleanupFailed && state.calendars.isEmpty)
        XCTAssertEqual(secrets.ids, [id])
        XCTAssertFalse(try savedText().contains("架空練習"), "One failure does not keep the rest")
        // It is tried again in the same process and after a restart.
        library = self.library(secrets, feed)
        state = await library.open()
        XCTAssertTrue(state.cleanupFailed)
        secrets.refuse(false)
        state = await library.open()
        XCTAssertFalse(state.cleanupFailed)
        XCTAssertTrue(secrets.ids.isEmpty)
    }

    func testRemovalDeletesTheAddressAlsoWhenAFileCannotBeDeleted() async throws {
        let secrets = Secrets(), library = library(secrets, Feed(Self.calendar("架空練習")))
        _ = await library.open()
        let added = try await library.add(.address(address), name: "")
        // Several, because the folder lists its files in any order.
        let locked = (0..<12).map { _ in root.appendingPathComponent(UUID().uuidString + ".calendar/locked") }
        func allow(_ permissions: Int) throws {
            for folder in locked { try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: folder.path) }
        }
        for folder in locked {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: folder.appendingPathComponent("file"))
        }
        try allow(0o500)
        defer { try? allow(0o700) }
        var state = try await library.remove(try XCTUnwrap(added.calendars.first?.id))
        XCTAssertTrue(state.cleanupFailed)
        XCTAssertTrue(secrets.ids.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".calendar") }.count, locked.count)
        try allow(0o700)
        state = await library.open()
        XCTAssertFalse(state.cleanupFailed)
    }

    func testAFailedBookmarkRenewalKeepsTheNewEvents() async throws {
        let feed = Feed(Self.calendar("架空試合")), library = library(Secrets(), feed)
        _ = await library.open()
        let added = try await library.add(.file(name: "架空.ics", content: Data(Self.calendar("架空練習").utf8), bookmark: Data("old".utf8)), name: "")
        let id = try XCTUnwrap(added.calendars.first?.id)
        // The registrations cannot be written while a folder has their name.
        let registrations = root.appendingPathComponent("calendars.json")
        try FileManager.default.removeItem(at: registrations)
        try FileManager.default.createDirectory(at: registrations.appendingPathComponent("folder"), withIntermediateDirectories: true)
        let state = await library.update(id)
        XCTAssertNil(state.statuses[id]?.failure)
        XCTAssertEqual(state.calendars.first?.bookmark, Data("old".utf8))
        let shown = try await titles(library)
        XCTAssertEqual(shown, [["架空試合"]])
    }

    func testACalendarIsOnlyRegisteredWhenItCouldBeReadAndSaved() async throws {
        let secrets = Secrets(), feed = Feed("<html>")
        let library = library(secrets, feed)
        _ = await library.open()
        do { _ = try await library.add(.address(address), name: ""); XCTFail("Not a calendar") } catch { XCTAssertEqual(error as? CalendarFile.Failure, .notCalendar) }
        await feed.answer(Self.calendar("架空練習"))
        secrets.refuse(true)
        do { _ = try await library.add(.address(address), name: ""); XCTFail("Not saved") } catch { XCTAssertEqual(error as? CalendarSourceFailure, .storage) }
        secrets.refuse(false)
        let state = await library.open()
        XCTAssertTrue(state.calendars.isEmpty)
        XCTAssertTrue(secrets.ids.isEmpty)
        XCTAssertTrue(RegisteredCalendarStore(root: root).isEmptyForTests)
    }

    func testARemovedCalendarStaysRemovedWhileItIsRead() async throws {
        let secrets = Secrets(), feed = Feed(Self.calendar("架空練習"))
        let library = library(secrets, feed)
        _ = await library.open()
        let added = try await library.add(.address(address), name: "")
        let id = try XCTUnwrap(added.calendars.first?.id)
        await feed.holdNext()
        let update = Task { await library.update(id) }
        while !(await feed.waiting) { await Task.yield() }
        _ = try await library.remove(id)
        await feed.release()
        let state = await update.value
        XCTAssertTrue(state.calendars.isEmpty && state.statuses.isEmpty)
        XCTAssertFalse(try savedText().contains("架空練習"))
        XCTAssertTrue(secrets.ids.isEmpty)
    }

    func testACalendarHiddenWhileItIsReadKeepsWhatItHad() async throws {
        let feed = Feed(Self.calendar("架空練習")), library = library(Secrets(), feed)
        _ = await library.open()
        let added = try await library.add(.address(address), name: "")
        let id = try XCTUnwrap(added.calendars.first?.id)
        await feed.answer(Self.calendar("架空試合"))
        await feed.holdNext()
        let update = Task { await library.update(id) }
        while !(await feed.waiting) { await Task.yield() }
        _ = try await library.edit(id, shown: false)
        await feed.release()
        _ = await update.value
        XCTAssertFalse(try savedText().contains("架空試合"))
        XCTAssertTrue(try savedText().contains("架空練習"))
        // It is read again as soon as it is shown.
        _ = try await library.edit(id, shown: true)
        _ = await library.update(id)
        XCTAssertTrue(try savedText().contains("架空試合"))
    }

    /// Hidden and shown again during one reading: what that reading brings is not used, and the calendar is read anew.
    func testACalendarHiddenAndShownWhileItIsReadIsReadAnew() async throws {
        for fails in [false, true] {
            let feed = Feed(Self.calendar("架空練習")), library = library(Secrets(), feed)
            _ = await library.open()
            let added = try await library.add(.address(address), name: "")
            let id = try XCTUnwrap(added.calendars.first?.id)
            await feed.holdNext()
            let update = Task { await library.update(id) }
            while !(await feed.waiting) { await Task.yield() }
            _ = try await library.edit(id, shown: false)
            _ = try await library.edit(id, shown: true)
            if fails { await feed.fail(CalendarSourceFailure.service) } else { await feed.answer(Self.calendar("架空試合")) }
            await feed.release()
            let state = await update.value
            let asked = await feed.asked.count
            XCTAssertEqual(asked, 3, "Registered, stopped and read anew")
            XCTAssertEqual(state.statuses[id]?.failure != nil, fails)
            XCTAssertEqual(try savedText().contains("架空試合"), !fails)
            try FileManager.default.removeItem(at: root)
        }
    }

    func testFilesNamesColorsAndHiddenCalendars() async throws {
        let secrets = Secrets(), feed = Feed(Self.calendar("架空講習"))
        let library = library(secrets, feed)
        _ = await library.open()
        let file = RegisteredCalendarLibrary.Original.file(name: "架空講習.ics", content: Data(Self.calendar("架空講習", name: "").utf8), bookmark: Data("old".utf8))
        var state = try await library.add(file, name: "")
        let id = try XCTUnwrap(state.calendars.first?.id)
        XCTAssertEqual(state.calendars.map(\.name), ["架空講習"])
        XCTAssertTrue(secrets.ids.isEmpty)
        state = try await library.add(.address(address), name: " 二つ\n目 ")
        XCTAssertEqual(state.calendars.map(\.name), ["架空講習", "二つ 目"])
        XCTAssertEqual(state.calendars.map(\.color), ["teal", "blue"])
        state = await library.update(id)
        XCTAssertEqual(state.calendars.first?.bookmark, Data("renewed".utf8))
        // The original is gone: what was read before stays.
        await feed.fail(CalendarSourceFailure.fileMissing)
        state = await library.update(id)
        XCTAssertEqual(state.statuses[id]?.failure, CalendarSourceFailure.fileMissing.errorDescription)
        state = try await library.edit(id, name: "  ", color: "red")
        XCTAssertEqual(state.calendars.first?.name, "架空講習", "A blank name changes nothing")
        let events = try await library.events(from: SchoolDate(year: 2032, month: 4, day: 1)!, to: SchoolDate(year: 2032, month: 4, day: 2)!).sources
        XCTAssertEqual(events.first?.first?.color, RegisteredCalendar.color("red"))
        state = try await library.edit(id, shown: false)
        let shown = try await titles(library)
        XCTAssertEqual(shown, [["架空講習"]], "Only the second calendar")
        let hidden = await library.update(id)
        XCTAssertEqual(hidden.revision, state.revision, "A hidden calendar is not read")
    }

    func testDamagedRegistrationsAreKeptUntilTheUserResetsThem() async throws {
        let secrets = Secrets(), id = UUID()
        try secrets.save(address.absoluteString, for: id)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("calendars.json")
        try Data("broken".utf8).write(to: file)
        let library = library(secrets, Feed(""))
        var state = await library.open()
        XCTAssertTrue(state.failed && !state.isOpen)
        XCTAssertEqual(try Data(contentsOf: file), Data("broken".utf8))
        XCTAssertEqual(secrets.ids, [id])
        state = try await library.reset()
        XCTAssertTrue(state.isOpen && !state.failed && state.calendars.isEmpty)
        XCTAssertTrue(secrets.ids.isEmpty)
    }

    /// The Keychain outlasts a deleted app; its addresses go when the new installation opens the registrations.
    func testAddressesOfAnEarlierInstallationAreDeleted() async throws {
        let secrets = Secrets()
        try secrets.save(address.absoluteString, for: UUID())
        let state = await library(secrets, Feed("")).open()
        XCTAssertTrue(state.isOpen)
        XCTAssertTrue(secrets.ids.isEmpty)
    }

    func testAddresses() throws {
        XCTAssertEqual(try CalendarAddress.read(" webcal://calendar.example.invalid/a.ics?x=1#part\n").absoluteString, "https://calendar.example.invalid/a.ics?x=1")
        XCTAssertEqual(try CalendarAddress.read("WEBCALS://calendar.example.invalid/a.ics").absoluteString, "https://calendar.example.invalid/a.ics")
        for (text, message) in [("", CalendarAddress.Failure.empty), ("架空", .invalid), ("calendar.example.invalid/a.ics", .invalid), ("https://", .invalid),
                                ("http://calendar.example.invalid/a.ics", .notSecure), ("file:///a.ics", .notSecure),
                                ("https://a:b@calendar.example.invalid/a.ics", .credentials),
                                ("https://calendar.example.invalid/" + String(repeating: "a", count: 5000), .invalid)] {
            XCTAssertThrowsError(try CalendarAddress.read(text), text) { XCTAssertEqual($0 as? CalendarAddress.Failure, message, text) }
        }
    }

    /// A name is shortened for the screen only: which event of the device is the same one depends on the whole name.
    func testAnEventWithAShortenedNameIsStillFoundOnTheDevice() async throws {
        let site = "https://calendar.example.invalid/rooms/", meeting = " https://meeting.example.invalid/j/1"
        for (title, other, same) in [(site + "A", site + "A", true), (site + "A", site + "B", false), (site + "A" + meeting, site + "A" + meeting, true),
                                     (site + "A" + meeting, site + "A", false), (site + "A\\, 架空", site + "A, 架空", true), (site + "A プロ", site + "A フ\u{309A}ロ", true)] {
            let secrets = Secrets(), feed = Feed(Self.calendar("架空面談 " + title))
            var library = library(secrets, feed)
            _ = await library.open()
            _ = try await library.add(.address(address), name: "")
            for _ in 0..<2 {
                let read = try await library.events(from: SchoolDate(year: 2032, month: 4, day: 1)!, to: SchoolDate(year: 2032, month: 4, day: 2)!).sources
                let event = try XCTUnwrap(read.first?.first)
                XCTAssertFalse(event.title.contains("rooms"), title)
                let device = PersonalEvent(id: "device", title: "架空面談 " + other, calendarTitle: "", location: nil, span: event.span)
                XCTAssertEqual(PersonalEvent.merged(device: [device], registered: read).count, same ? 1 : 2, title)
                // Also from the saved lines after a restart.
                library = self.library(secrets, feed)
                _ = await library.open()
            }
            try FileManager.default.removeItem(at: root)
        }
    }

    func testTheAddressAsANameIsShortened() async throws {
        let library = library(Secrets(), Feed(Self.calendar("架空練習")))
        _ = await library.open()
        var state = try await library.add(.address(address), name: address.absoluteString)
        XCTAssertEqual(state.calendars.map(\.name), ["calendar.example.invalid"])
        let id = try XCTUnwrap(state.calendars.first?.id)
        state = try await library.edit(id, name: "架空部活 " + address.absoluteString)
        XCTAssertEqual(state.calendars.map(\.name), ["架空部活 calendar.example.invalid"])
        state = try await library.edit(id, name: "https%3A%2F%2Fcalendar.example.invalid%2Ffictional-secret%2Fbasic.ics")
        XCTAssertEqual(state.calendars.map(\.name), ["calendar.example.invalid"])
        state = try await library.edit(id, name: "架空/部活")
        XCTAssertEqual(state.calendars.map(\.name), ["架空/部活"])
        XCTAssertFalse(try savedText().contains("fictional-secret"))
    }

    func testAReadingIsDueAfterFifteenMinutes() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(RegisteredCalendar.isDue(last: nil, now: now))
        XCTAssertFalse(RegisteredCalendar.isDue(last: now.addingTimeInterval(-899), now: now))
        XCTAssertTrue(RegisteredCalendar.isDue(last: now.addingTimeInterval(-900), now: now))
        XCTAssertTrue(RegisteredCalendar.isDue(last: now.addingTimeInterval(1), now: now), "The clock was set back")
    }

    func testTheSameEventOfTwoSourcesIsShownOnce() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        func event(_ id: String, _ title: String = "架空面談", minutes: Double = 60, location: String? = nil) -> PersonalEvent {
            PersonalEvent(id: id, title: title, calendarTitle: id, location: location, span: .timed(start: start, end: start.addingTimeInterval(minutes * 60)))
        }
        let merged = PersonalEvent.merged(device: [event("a"), event("b")], registered: [
            [event("c", location: "架空室"), event("d", minutes: 61), event("e", "架空面談 ")], [event("f", minutes: 61, location: "架空教室")]])
        // Only an event of the device stands for another one, and the place of that one is kept.
        XCTAssertEqual(merged.map(\.id), ["a", "b", "d", "e", "f"])
        XCTAssertEqual(merged.map(\.location), ["架空室", nil, nil, nil, "架空教室"])
        XCTAssertEqual(PersonalEvent.merged(device: [], registered: []), [])
        // Names which only look the same are different ones.
        var spaced = event("g")
        spaced.name = "架空  面談"
        XCTAssertEqual(PersonalEvent.merged(device: [event("a")], registered: [[spaced]]).count, 2)
    }
}

private extension RegisteredCalendarStore {
    var isEmptyForTests: Bool { (try? load().isEmpty) == true }
}
