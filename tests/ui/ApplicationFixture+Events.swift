import SwiftUI
import Combine
import UIKit
import CryptoKit
import UserNotifications
import PDFKit
import ZIPFoundation

// Only the clock input crosses the boundary. The settings change, real Home
// body, onChange callback, production driver, and rendered label stay intact.
@MainActor enum SimulatorHomeBoundaryFixture {
    static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--home-clock-boundary") }
    static var current = SchoolEventsSourceStatus.date("2032-04-05T08:49:59.999+09:00")!
    static var armed: Date?
    static func crossIfArmed() {
        guard enabled, let value = armed else { return }
        armed = nil; current = value
    }
    static func changeSettingAcrossBoundary(ending: Bool) {
        armed = SchoolEventsSourceStatus.date(ending ? "2032-04-05T09:35:00.001+09:00" : "2032-04-05T08:50:00.001+09:00")!
        let defaults = UserDefaults.standard
        defaults.set(!defaults.bool(forKey: "timetableInternationalStudent"), forKey: "timetableInternationalStudent")
    }
    static func seed(_ base: URL) throws {
        let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
        guard let source = library.state.record(for: .timetable) else { throw SchoolEventsError.invalidResponse }
        try library.savePDFAnalysis(.init(kind: .timetable, sourceDigest: source.digest,
            sourceName: source.originalName, parsedAt: Date(), schoolYear: 2032, term: "前期",
            lessons: [.init(className: "3_IT", weekday: 1, period: 1,
                names: .init(subject: "架空境界確認科目A", teacher: "架空教員A", room: "架空教室A"),
                sourceText: "", page: 1)], events: [], notices: []))
    }
}

// Seed actual event files; user actions still run production fetch/decode/save.
// The separate probe launch omits this mutation to verify persisted repair.
enum SimulatorEventsCacheFixture {
    static func resetForIsolatedLaunch(_ base: URL, arguments: [String]) throws -> Bool {
        guard arguments.contains("--reset-fixture"),
              arguments.contains("--countdown-calendar") || arguments.contains("--only-distributed-data")
              || arguments.contains("--empty-fixture") else { return false }
        let directory = base.appendingPathComponent("SchoolEventsAPI", isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return false }
        try FileManager.default.removeItem(at: directory)
        return true
    }

    static func payload(year: Int, title: String) -> SchoolEventsPayload {
        SchoolEventsPayload(
            version: "v1", schoolYear: year, sourcePdfSha256: String(repeating: "c", count: 64),
            sourcePdfETag: "\"fictional-events-source\"",
            events: [
                .init(startDate: "\(year)-04-02", endDate: "\(year)-04-02", title: title, tag: "行事（授業あり）")
            ])
    }
    static func seed(_ base: URL) throws {
        let root = base.appendingPathComponent("SchoolEventsAPI", isDirectory: true)
        let store = try SchoolEventsStore(root: root)
        try store.save(payload(year: 2032, title: "架空正常行事2032"), apiETag: "\"fictional-events-old\"")
        try Data("{entirely-fictional-corrupt-event-json".utf8)
            .write(to: root.appendingPathComponent("events-2033.json"), options: .atomic)
    }
}

// An isolated date and actual saved files exercise year availability separately
// from whether this particular day has any events or lessons.
enum SimulatorEventsYearFixture {
    static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--events-year-coverage") }
    static let day = SchoolDate(year: 2033, month: 3, day: 31)!
    static func seed(_ base: URL) throws {
        let arguments = ProcessInfo.processInfo.arguments
        let noLessons = arguments.contains("--events-year-no-lessons")
        let library = try LocalMaterialDatabase.openLibrary(
            root: base.appendingPathComponent("SchoolMaterialsSQLite"))
        let state = library.state
        guard let source = state.record(for: .timetable), let changes = state.record(for: .changes) else {
            throw LocalMaterialDatabase.StoreError.invalidDatabase
        }
        let lesson = PDFLesson(
            className: "3_IT", weekday: noLessons ? 1 : day.schoolWeekday, period: 1,
            names: .init(subject: "架空年度確認科目A", teacher: "架空教員A", room: "架空教室A"), sourceText: "", page: 1)
        try library.savePDFAnalysis(
            PDFAnalysis(
                kind: .timetable, sourceDigest: source.digest,
                sourceName: source.originalName, parsedAt: Date(), schoolYear: 2032, term: "後期",
                lessons: [lesson], events: [], notices: []))
        // The no-classes guard requires a loaded change analysis. The store
        // requires a nonempty result; this other-day record cannot add a block
        // to the fixed day or its March/April boundary week.
        try library.saveChangeAnalysis(
            ChangeAnalysis(
                sourceDigest: changes.digest,
                sourceName: changes.originalName, defaultYear: 2032, parsedAt: Date(),
                records: [
                    ScheduleChange(
                        change_date: "2032-04-02", class_name: "3_IT", period: "1", before_subject: "",
                        after_subject: "架空別日変更A", teacher: "", room: "", note: "補講", raw_text: "",
                        canonical_text: "")
                ]))
        let root = base.appendingPathComponent("SchoolEventsAPI", isDirectory: true)
        let store = try SchoolEventsStore(root: root)
        // All these files belong to this reset, synthetic application fixture.
        for year in try store.loadAll().keys {
            try FileManager.default.removeItem(at: root.appendingPathComponent("events-\(year).json"))
        }
        let covered = arguments.contains("--events-year-current")
        let years = arguments.contains("--events-year-both") ? [2032, 2033] : [covered ? 2032 : 2031]
        for year in years {
            try store.save(SimulatorEventsCacheFixture.payload(year: year, title: "架空別日の年度確認行事\(year)"))
        }
    }
}

// Only the isolated test app uses these controls and metrics. Production
// sources are instrumented in the temporary project, not in the shipped app.

// Mutate only this reset fixture's real files before models open them. Keep
// complete originals for a later launch, rather than injecting ready flags.
enum SimulatorAuxiliaryStoreFixture {
    static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--auxiliary-store-failures") }
    static var fixedDayEnabled: Bool { ProcessInfo.processInfo.arguments.contains("--auxiliary-store-day") }
    static var day: SchoolDate { SchoolDate.today().displayWeekStart }
    static let roots = ["SpecialSchedulesSQLite", "SchoolEventsAPI"]
    private static func backupURL(_ base: URL, _ name: String) -> URL {
        base.appendingPathComponent("fixture-aux-backup-" + name)
    }
    // A test that stops before its recovery launch leaves its obstructions
    // behind. Every reset launch puts the owned originals back before any
    // seeding opens these stores, so the next test starts from real stores.
    static func restoreOwnedObstructions(_ base: URL) throws {
        let manager = FileManager.default
        for name in roots {
            let root = base.appendingPathComponent(name)
            let backup = backupURL(base, name)
            guard manager.fileExists(atPath: backup.path) else { continue }
            if manager.fileExists(atPath: root.path) { try manager.removeItem(at: root) }
            try manager.moveItem(at: backup, to: root)
        }
    }
    static func prepare(_ base: URL) throws {
        let manager = FileManager.default
        for name in roots {
            let root = base.appendingPathComponent(name)
            let backup = backupURL(base, name)
            if enabled {
                guard !manager.fileExists(atPath: backup.path) else { continue }
                try manager.moveItem(at: root, to: backup)
                if name == "SpecialSchedulesSQLite" {
                    try manager.copyItem(at: backup, to: root)
                    // Use a non-SQLite formal file with the original PDFs kept.
                    for suffix in ["-wal", "-shm", "-journal"] {
                        let sidecar = root.appendingPathComponent("specials.sqlite" + suffix)
                        if manager.fileExists(atPath: sidecar.path) { try manager.removeItem(at: sidecar) }
                    }
                    try Data("fictional-invalid-special-sqlite".utf8)
                        .write(to: root.appendingPathComponent("specials.sqlite"), options: .atomic)
                } else {
                    // An actual file obstructs directory enumeration/open.
                    try Data("fictional-unavailable-event-directory".utf8).write(to: root)
                }
            } else if manager.fileExists(atPath: backup.path) {
                // This is the obstruction we own, never a production data root.
                try manager.removeItem(at: root)
                try manager.moveItem(at: backup, to: root)
            }
        }
    }
}

@MainActor enum SimulatorCountdownDeletionFixture {
    private static var observation: AnyCancellable?
    nonisolated private static let originalName = "fixture-countdown-before-deletion.json"

    // A test that stops before the write failure is observed leaves the moved
    // original behind; a reset rebuilds Countdown.json, so the copy is stale.
    nonisolated static func removeStaleOriginal(_ base: URL) throws {
        let original = base.appendingPathComponent(originalName)
        if FileManager.default.fileExists(atPath: original.path) { try FileManager.default.removeItem(at: original) }
    }

    static func seed(_ base: URL) throws {
        let registrations = ["架空の削除対象", "架空の別の予定"].enumerated().map { index, title in
            let date = SchoolDate.today().addingDays(12 + index)!
            let target = CountdownDates(title: title, ranges: [.init(start: date, end: date)])
            return CountdownRegistration(id: UUID(), target: .personal(target))
        }
        try CountdownStore(root: base).save(CountdownLibrary(registrations: registrations))
        let model = ApplicationData.shared.countdown
        model.load()
        guard model.library.registrations == registrations else { throw CocoaError(.fileReadUnknown) }

        let files = FileManager.default
        let library = base.appendingPathComponent("Countdown.json")
        let original = base.appendingPathComponent(originalName)
        try files.moveItem(at: library, to: original)
        try files.createDirectory(at: library, withIntermediateDirectories: false)
        let marker = library.appendingPathComponent("fixture-write-blocker")
        try Data("fictional".utf8).write(to: marker)
        FixtureCITrace.mark("countdown-delete-write-blocked")

        // Return the untouched store only after the model observes an actual
        // write failure. The test still has to retry through the real detail.
        let writeFailure = NSLocalizedString("カウントダウンを保存できません。前の設定を保持しています。",
            comment: "Countdown storage could not save a change")
        observation = model.$feedback.first(where: { $0?.title == writeFailure }).sink { _ in
            do {
                guard files.fileExists(atPath: marker.path) else { throw CocoaError(.fileNoSuchFile) }
                try files.removeItem(at: library)
                try files.moveItem(at: original, to: library)
                FixtureCITrace.mark("countdown-delete-write-restored")
            } catch { fatalError("Could not restore the fictional countdown store: \(error)") }
        }
    }
}

@MainActor enum SimulatorCountdownWarningFixture {
    private static let arguments = ProcessInfo.processInfo.arguments
    private static let originalName = "fixture-countdown-warning-original.json"
    private static let blockerName = "fixture-write-blocker"

    nonisolated static func checkResetWrite() throws {
        if ProcessInfo.processInfo.arguments.contains("--countdown-reset-write-failure") {
            throw CocoaError(.fileWriteNoPermission)
        }
    }

    static func prepare(_ base: URL) throws {
        let countdown = base.appendingPathComponent("Countdown.json")
        let original = base.appendingPathComponent(originalName)
        let files = FileManager.default
        if arguments.contains("--countdown-warning-relaunch") {
            guard files.fileExists(atPath: countdown.appendingPathComponent(blockerName).path) else {
                throw CocoaError(.fileNoSuchFile)
            }
            try files.removeItem(at: countdown)
            try files.moveItem(at: original, to: countdown)
            FixtureCITrace.mark("countdown-warning-original-restored")
        }
        guard arguments.contains("--reset-fixture") else { return }
        if files.fileExists(atPath: original.path) { try files.removeItem(at: original) }
        let store = CountdownStore(root: base)
        let today = SchoolDate.today()
        if arguments.contains("--countdown-editor-warnings") {
            // The start and end are equal until the user moves the native start picker.
            // Use the middle of a month so the adjacent day is always available.
            let day = SchoolDate(year: 2040, month: 5, day: 15)!
            let plan = CountdownDates(title: "架空の日付編集", ranges: [.init(start: day, end: day)])
            let past = today.addingDays(-2)!
            let previous = CountdownDates(title: "架空の進捗編集", ranges: [.init(start: past, end: past)])
            try store.save(.init(registrations: [.init(id: UUID(), target: .personal(plan)),
                                                 .init(id: UUID(), target: .personal(previous))]))
            try blockWriteAfterLoad(countdown, original: original)
        }
        if arguments.contains("--countdown-migration-warning") {
            var automatic = CountdownAutomatic(enabled: true)
            automatic.preferences.progressStart = today.addingDays(-2)
            let legacy = CountdownLibrary(version: 1, automatic: automatic)
            try JSONEncoder().encode(legacy).write(to: countdown, options: .atomic)
            try blockWriteAfterLoad(countdown, original: original)
        }
        if arguments.contains("--countdown-source-warnings") {
            let year = today.schoolYear + 2
            let exam = SchoolDate(year: year, month: 4, day: 10)!
            try seedExam(exam, in: base)
            var automatic = CountdownAutomatic(enabled: true)
            automatic.preferences.progressEnabled = true
            try store.save(.init(automatic: automatic))
            // The exam year has current source evidence. The search for its
            // announcement reaches into the preceding, unreadable year.
            try Data("{fictional-countdown-year".utf8).write(
                to: base.appendingPathComponent("SchoolEventsAPI/events-\(year - 1).json"), options: .atomic)
        }
        if arguments.contains("--countdown-class-origin-warning") {
            try seedSelectedClassExam(today, in: base)
            try seedExam(today, in: base)
            let file = UUID()
            let directory = base.appendingPathComponent(SchoolDataRetention.countdownProgressDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("{fictional-countdown-origin".utf8).write(to: directory.appendingPathComponent(file.uuidString + ".json"),
                                                                 options: .atomic)
            var automatic = CountdownAutomatic(enabled: true, mode: .selectedClass)
            automatic.preferences.progressEnabled = true
            try store.save(.init(automatic: automatic, classProgressFile: file))
        }
    }

    private static func blockWriteAfterLoad(_ path: URL, original: URL) throws {
        let model = ApplicationData.shared.countdown
        model.load()
        guard model.storageState == .ready else { throw CocoaError(.fileReadUnknown) }
        let files = FileManager.default
        try files.moveItem(at: path, to: original)
        try files.createDirectory(at: path, withIntermediateDirectories: false)
        try Data("fictional".utf8).write(to: path.appendingPathComponent(blockerName))
    }

    private static func seedExam(_ day: SchoolDate, in base: URL) throws {
        let observed = Date().addingTimeInterval(-5)
        let timestamp = ISO8601DateFormatter().string(from: observed)
        let hash = String(repeating: "e", count: 64)
        let payload = SchoolEventsPayload(schoolYear: day.schoolYear, sourcePdfSha256: hash,
            sourcePdfETag: nil, identifiedEvents: [.init(eventId: "fictional-countdown-required-year", title: "架空の年度境界試験",
                tag: "テスト", ranges: [.init(startDate: day.iso8601, endDate: day.iso8601)])])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let version = "sha256-" + (try SHA256.hash(data: encoder.encode(payload))).map { String(format: "%02x", $0) }.joined()
        let saved = SavedSchoolEvents(fetchedAt: observed, payload: payload, apiETag: nil,
                                     responseDataVersion: version, lastEventsCheckedAt: observed)
        let store = try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI"))
        try store.save(saved)
        let status = SchoolEventsSourceStatus(version: "v1", schoolYear: day.schoolYear, dataVersion: version,
            adoptedSourcePdfSha256: hash, status: .matched, lastSuccessfulStatus: .matched, lastSuccessAt: timestamp,
            lastAttemptAt: timestamp, nextAttemptAt: nil, checking: false, stale: false)
        try store.saveSourceStatus(.init(receivedAt: observed, response: status, requestedTarget: .init(saved)))
    }

    private static func seedSelectedClassExam(_ day: SchoolDate, in base: URL) throws {
        let store = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
        let original = Data("fictional-countdown-class-exam".utf8)
        let digest = SHA256.hash(data: original).map { String(format: "%02x", $0) }.joined()
        let staged = store.newStagingURL()
        try original.write(to: staged)
        let days = [day.iso8601]
        let classes = RecoveryValidator.specialClasses
        let time = "08:00〜08:40"
        let analysis = SpecialScheduleAnalysis(kind: .exam, sourceDigest: digest, sourceName: "fictional-countdown-exam.pdf",
            parsedAt: Date(), schoolYear: day.schoolYear, coveredDates: days, coveredClasses: classes,
            periodTimes: Dictionary(uniqueKeysWithValues: (1...6).map {
                ($0, String(format: "%02d:00〜%02d:40", $0 + 7, $0 + 7))
            }), lessons: [.init(date: day.iso8601, className: "3_IT", period: 1,
                spanStart: 1, spanEnd: 1, timeRange: time, lines: ["架空起点科目", "架空教員A", "架空教室A"], page: 1)],
            scopes: [.init(page: 1, classes: classes, dates: days)])
        try store.save(staged: staged, analysis: analysis, originalName: analysis.sourceName,
                       byteCount: original.count, digest: digest)
    }
}

enum SimulatorCountdownEventsFixture {
    private static let schoolNoticeStart = SchoolDate.today()
    private static let schoolNoticePeriods = [
        (offset: 0, id: "fictional-active-exam", title: "架空の試験期間A"),
        (offset: 8, id: "fictional-next-exam", title: "架空の試験期間B"),
        (offset: 14, id: "fictional-later-exam", title: "架空の試験期間C"),
    ]

    static func seedProgress(_ base: URL) throws {
        let arguments = ProcessInfo.processInfo.arguments
        let today = SchoolDate.today()
        let announcement = today.addingDays(arguments.contains("--countdown-progress-announced") ? 0 : 2)!
        let exam = today.addingDays(7)!
        let store = try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI"))
        let observed = Date().addingTimeInterval(-5)
        let timestamp = ISO8601DateFormatter().string(from: observed)
        let source = String(repeating: "a", count: 64)
        let entries = [(announcement, "fictional-progress-announcement", "試験発表", "行事メモ"),
                       (exam, "fictional-progress-exam", "架空の進捗試験", "テスト")]
        for (year, events) in Dictionary(grouping: entries, by: { $0.0.schoolYear }) {
            let payload = SchoolEventsPayload(schoolYear: year, sourcePdfSha256: source,
                sourcePdfETag: nil, identifiedEvents: events.map { date, id, title, tag in
                    .init(eventId: id, title: title, tag: tag,
                          ranges: [.init(startDate: date.iso8601, endDate: date.iso8601)])
                })
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let version = "sha256-" + (try SHA256.hash(data: encoder.encode(payload))).map { String(format: "%02x", $0) }.joined()
            let saved = SavedSchoolEvents(fetchedAt: observed, payload: payload, apiETag: nil,
                                         responseDataVersion: version, lastEventsCheckedAt: observed)
            try store.save(saved)
            let status = SchoolEventsSourceStatus(version: "v1", schoolYear: year, dataVersion: version,
                adoptedSourcePdfSha256: source, status: .matched, lastSuccessfulStatus: .matched,
                lastSuccessAt: timestamp, lastAttemptAt: timestamp, nextAttemptAt: nil, checking: false, stale: false)
            try store.saveSourceStatus(.init(receivedAt: observed, response: status, requestedTarget: .init(saved)))
        }
        if arguments.contains("--reset-fixture") {
            var automatic = CountdownAutomatic(enabled: true)
            automatic.preferences.progressEnabled = true
            automatic.preferences.lookahead = .month
            try CountdownStore(root: base).save(CountdownLibrary(automatic: automatic))
        }
    }

    static func seedSchoolNotices(_ base: URL) throws {
        let store = try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI"))
        let observed = Date().addingTimeInterval(-5)
        let timestamp = ISO8601DateFormatter().string(from: observed)
        let source = String(repeating: "b", count: 64)
        let version = "sha256-" + String(repeating: "c", count: 64)
        let events = Dictionary(grouping: schoolNoticePeriods) { schoolNoticeStart.addingDays($0.offset)!.schoolYear }
        for (year, periods) in events {
            let payload = SchoolEventsPayload(schoolYear: year, sourcePdfSha256: source, sourcePdfETag: nil,
                identifiedEvents: periods.map { period in
                    let day = schoolNoticeStart.addingDays(period.offset)!.iso8601
                    return .init(eventId: period.id, title: period.title, tag: "テスト", ranges: [.init(startDate: day, endDate: day)])
                })
            let saved = SavedSchoolEvents(fetchedAt: observed, payload: payload, apiETag: nil, responseDataVersion: version,
                lastEventsCheckedAt: observed)
            try store.save(saved)
            let status = SchoolEventsSourceStatus(version: "v1", schoolYear: year, dataVersion: version,
                adoptedSourcePdfSha256: source, status: .matched, lastSuccessfulStatus: .matched,
                lastSuccessAt: timestamp, lastAttemptAt: timestamp, nextAttemptAt: nil, checking: false, stale: false)
            try store.saveSourceStatus(.init(receivedAt: observed, response: status, requestedTarget: .init(saved)))
        }
        try CountdownStore(root: base).save(CountdownLibrary(automatic: CountdownAutomatic(enabled: true)))
    }

    static func expectedSchoolNotices() -> [String: Date] {
        let prefix = CountdownNotice.prefix + "personal." + CountdownAutomatic.identity.uuidString + "."
        return Dictionary(uniqueKeysWithValues: schoolNoticePeriods.dropFirst().flatMap { period in
            let start = schoolNoticeStart.addingDays(period.offset)!
            return [7, 1].map { days in
                (prefix + "\(start.schoolYear):\(period.id).\(days)-20-0", start.addingDays(-days)!.dateInJapan(hour: 20)!)
            }
        })
    }

    @MainActor static func observeNativeReservation(_ center: UNUserNotificationCenter,
                                                    request: UNNotificationRequest, expected: Date) async throws {
        guard ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") else {
            try await center.add(request)
            return
        }
        FixtureCITrace.mark("countdown-notice-reserve-begin")
        defer { FixtureCITrace.mark("countdown-notice-reserve-end") }
        let actual = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
        if let actual {
            FixtureCITrace.mark(actual == expected ? "countdown-notice-reserve-trigger-matches" : "countdown-notice-reserve-trigger-mismatch")
        } else { FixtureCITrace.mark("countdown-notice-reserve-trigger-empty") }
        do {
            try await center.add(request)
            FixtureCITrace.mark("countdown-notice-reserve-accepted")
        } catch {
            let error = error as NSError
            let domain = error.domain == "UNErrorDomain" ? "un" : "other"
            let code = error.code < 0 ? "n\(error.code.magnitude)" : String(error.code)
            FixtureCITrace.mark("countdown-notice-reserve-error-\(domain)-\(code)")
            if [error.localizedDescription,error.localizedFailureReason ?? ""].contains(where: {
                $0.localizedCaseInsensitiveContains("source is not authorized")
            }) {
                FixtureCITrace.mark("countdown-notice-reserve-source-unauthorized")
            }
            throw error
        }
    }

    static func reply(to transport: URLProtocol) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        let today = SchoolDate.today()
        guard arguments.contains("--countdown-calendar"), let url = transport.request.url,
              url.host == "fixture.example.test", transport.request.httpMethod == "GET",
              ["/events", "/events/source-status"].contains(url.path),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              items == [.init(name: "schoolYear", value: String(today.schoolYear)), .init(name: "format", value: "v2")] else { return false }
        let updated = arguments.contains("--countdown-calendar-update")
        let yearEnd = SchoolDate(year: today.schoolYear + 1, month: 3, day: 31)!
        let first = min(today.addingDays(updated ? 15 : 14)!, yearEnd.addingDays(-5)!)
        let later = first.addingDays(3)!
        let payload = SchoolEventsPayload(schoolYear: today.schoolYear, sourcePdfSha256: String(repeating: "b", count: 64),
            sourcePdfETag: nil, identifiedEvents: [
                .init(eventId: "fictional-class-exam-202", title: updated ? "架空訂正試験B" : "架空の分割試験A", tag: "テスト",
                    ranges: [.init(startDate: first.iso8601, endDate: first.iso8601),
                             .init(startDate: later.iso8601, endDate: later.addingDays(1)!.iso8601)]),
                .init(eventId: "fictional-return", title: "架空の採点返却", tag: "テスト返却",
                    ranges: [.init(startDate: first.iso8601, endDate: first.iso8601)])
            ])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let body = try! encoder.encode(payload)
        let hash = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        let tag = "W/\"\(hash)\""
        let isEvents = url.path == "/events"
        let date = Date().addingTimeInterval(-3)
        let difference = arguments.contains("--countdown-different-source")
        let formatter = ISO8601DateFormatter()
        let checking = arguments.contains("--countdown-source-checking")
        let status = SchoolEventsSourceStatus(version: "v1", schoolYear: today.schoolYear, dataVersion: "sha256-" + hash,
            adoptedSourcePdfSha256: payload.sourcePdfSha256, status: difference ? .source_differs : .matched,
            lastSuccessfulStatus: difference ? .source_differs : .matched, lastSuccessAt: formatter.string(from: date),
            lastAttemptAt: formatter.string(from: date), nextAttemptAt: formatter.string(from: date.addingTimeInterval(86_400)),
            checking: checking, stale: false)
        let notModified = isEvents && transport.request.value(forHTTPHeaderField: "If-None-Match") == tag
        var headers = ["Content-Type": "application/json"]
        if isEvents { headers["ETag"] = tag }
        let response = HTTPURLResponse(url: url, statusCode: notModified ? 304 : 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        transport.client?.urlProtocol(transport, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !notModified { transport.client?.urlProtocol(transport, didLoad: isEvents ? body : try! encoder.encode(status)) }
        transport.client?.urlProtocolDidFinishLoading(transport)
        return true
    }
}
