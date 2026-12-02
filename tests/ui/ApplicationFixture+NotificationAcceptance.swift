import CryptoKit
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class FixtureNotificationAcceptance: ObservableObject {
    static let backgroundFlag = "--localized-background-notifications"
    static let countdownFlag = "--observe-localized-countdown"
    static let schoolTitle = "架空の原文行事「夜間観測」"
    private static let countdownID = UUID(uuidString: "D19FE6AA-ABE6-420E-8C1F-CB3C9B609E21")!
    private static let countdownFireKey = "fixture.notificationAcceptance.fire"
    private static let countdownIdentifierKey = "fixture.notificationAcceptance.identifier"
    private static let timetableIdentifier = "takupoke.changes"

    static private(set) var workbookRevision: Int?

    @Published private(set) var readiness = "idle"
    @Published private(set) var proof = "unobserved"
    @Published private(set) var countdownProof = "unobserved"
    @Published private(set) var countdownFire = ""
    @Published private(set) var title = ""
    @Published private(set) var body = ""
    private var armed: Int?
    private var step = 0
    private var work: Task<Void,Never>?
    private var allowance = UIBackgroundTaskIdentifier.invalid

    static func refresh() async {
        BackgroundRefresh.schedule()
        await ApplicationData.shared.refreshInBackground()
    }

    func arm() async {
        guard armed == nil, work == nil else { return }
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.timetableIdentifier])
        let previous = await center.deliveredNotifications()
        guard !previous.contains(where: { $0.request.identifier == Self.timetableIdentifier }) else {
            readiness = "previous-delivery-not-cleared"
            return
        }
        step += 1
        armed = step
        readiness = "armed=\(step)"
    }

    func didEnterBackground() {
        guard let count = armed, UIApplication.shared.applicationState == .background else { return }
        armed = nil
        readiness = "running=\(count)"
        allowance = UIApplication.shared.beginBackgroundTask(withName: "Fictional notification acceptance") { [weak self] in
            Task { @MainActor in
                self?.work?.cancel()
                self?.endAllowance()
            }
        }
        work = Task {
            defer {
                Self.workbookRevision = nil
                work = nil
                endAllowance()
            }
            let startedAt = Date()
            Self.workbookRevision = count
            await Self.refresh()
            let remainedInBackground = UIApplication.shared.applicationState == .background
            let executed = BackgroundRefresh.diagnostics().lastExecutionAt.map { $0 >= startedAt } == true
            var matches: [UNNotification] = []
            for _ in 0..<40 {
                matches = await UNUserNotificationCenter.current().deliveredNotifications().filter {
                    $0.request.identifier == Self.timetableIdentifier && $0.date >= startedAt
                }
                if !matches.isEmpty { break }
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            }
            if let notice = matches.first {
                title = notice.request.content.title
                body = notice.request.content.body
            }
            let revision = matches.first?.request.content.userInfo["revision"] as? String
            proof = "step=\(count);background=\(remainedInBackground);executed=\(executed);fresh=\(matches.count);revision="
                + "\(revision.map { !$0.isEmpty } == true)"
            readiness = "finished=\(count)"
        }
    }

    private func endAllowance() {
        guard allowance != .invalid else { return }
        UIApplication.shared.endBackgroundTask(allowance)
        allowance = .invalid
    }

    // The generator calls this at the synthetic workbook boundary of the
    // production background worker, before its normal projection and reconciliation.
    nonisolated static func adoptWorkbook(_ library: MaterialLibrary?, revision: Int) throws {
        guard let library, var analysis = library.state.changeAnalysis, analysis.records.count == 2 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        analysis.records[1].after_subject = "架空の変更原文\(revision)"
        if revision == 2 {
            analysis.records.append(ScheduleChange(change_date: analysis.records[1].change_date, class_name: "3_IT",
                period: "7", before_subject: "", after_subject: "架空の追加科目", teacher: "", room: "架空教室D",
                note: "補講", raw_text: "架空の追加科目", canonical_text: ""))
        }
        let data = Data("Fictional accepted workbook revision \(revision)".utf8)
        let staged = library.newStagingURL()
        defer { library.discardStaging(staged) }
        try data.write(to: staged)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        try library.commit(staged: staged, kind: .changes, source: .init(grant: nil, childName: nil),
            originalName: "fictional.xlsx", byteCount: data.count, digest: digest, modifiedAt: nil)
        analysis.sourceDigest = digest
        analysis.parsedAt = Date()
        try library.saveChangeAnalysis(analysis)
    }

    static func seedSchoolCountdown(in base: URL) throws {
        let minute = (Date().timeIntervalSince1970 / 60).rounded(.down)
        let fire = Date(timeIntervalSince1970: (minute + 4) * 60)
        let day = TimetableDaySchedule.schoolDay(at: fire)
        let fields = SchoolDate.japanCalendar.dateComponents([.hour, .minute], from: fire)
        guard let hour = fields.hour, let minute = fields.minute else { throw CocoaError(.fileReadCorruptFile) }
        let reminder = CountdownReminder(daysBefore: 0, hour: hour, minute: minute)
        let range = SchoolDateRange(start: day, end: day)
        let dates = CountdownDates(title: schoolTitle, ranges: [range])
        let reference = CountdownEventReference(year: day.schoolYear, eventID: "fictional-native-notice")
        let source = String(repeating: "b", count: 64)
        let version = "sha256-" + String(repeating: "c", count: 64)
        let checked = Date().addingTimeInterval(-5)
        let checkedText = ISO8601DateFormatter().string(from: checked)
        let payload = SchoolEventsPayload(schoolYear: day.schoolYear, sourcePdfSha256: source, sourcePdfETag: nil,
            identifiedEvents: [.init(eventId: reference.eventID, title: dates.title, tag: "行事（授業あり）",
                ranges: [.init(startDate: day.iso8601, endDate: day.iso8601)])])
        let saved = SavedSchoolEvents(fetchedAt: checked, payload: payload, apiETag: nil, responseDataVersion: version,
            lastEventsCheckedAt: checked)
        let events = try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI"))
        try events.save(saved)
        let status = SchoolEventsSourceStatus(version: "v1", schoolYear: day.schoolYear, dataVersion: version,
            adoptedSourcePdfSha256: source, status: .matched, lastSuccessfulStatus: .matched, lastSuccessAt: checkedText,
            lastAttemptAt: checkedText, nextAttemptAt: nil, checking: false, stale: false)
        try events.saveSourceStatus(.init(receivedAt: checked, response: status, requestedTarget: .init(saved)))
        var preferences = CountdownPreferences(notifications: true)
        preferences.reminders = [reminder]
        let registration = CountdownRegistration(id: countdownID, target: .school(reference, lastSaved: dates, alias: nil),
            preferences: preferences)
        try CountdownStore(root: base).save(CountdownLibrary(registrations: [registration]))
        let target = CountdownNoticeTarget(id: countdownID, key: reference.key)
        let identifier = CountdownNotice.identifier(for: target, isPrivate: false, reminder: reminder)
        UserDefaults.standard.set(fire, forKey: countdownFireKey)
        UserDefaults.standard.set(identifier, forKey: countdownIdentifierKey)
    }

    func observeCountdown() async {
        guard let fire = UserDefaults.standard.object(forKey: Self.countdownFireKey) as? Date,
              let identifier = UserDefaults.standard.string(forKey: Self.countdownIdentifierKey) else { return }
        countdownFire = String(fire.timeIntervalSince1970)
        if ProcessInfo.processInfo.arguments.contains("--schedule-localized-countdown") {
            await ApplicationData.shared.countdown.waitForNotificationReconciliation()
        }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(CountdownNotice.prefix) }
        let delivered = await center.deliveredNotifications().filter { $0.request.identifier.hasPrefix(CountdownNotice.prefix) }
        let reservation = pending.first
        let delivery = delivered.first
        let request = delivery?.request ?? reservation
        let trigger = reservation?.trigger as? UNCalendarNotificationTrigger
        let timeZone = trigger?.dateComponents.timeZone?.identifier
        let fireVerified = trigger?.nextTriggerDate() == fire && timeZone == SchoolDate.japanCalendar.timeZone.identifier
        let deliveredOnTime = delivery.map { $0.date >= fire && $0.date < fire.addingTimeInterval(60) } == true
        let metadata = request?.content.userInfo["fireAt"] as? Double == fire.timeIntervalSince1970
        countdownProof = "pending=\(pending.count);delivered=\(delivered.count);id=\(request?.identifier == identifier);"
            + "planned=\(fireVerified);metadata=\(metadata);on-time=\(deliveredOnTime)"
        title = request?.content.title ?? ""
        body = delivery?.request.content.body ?? ""
    }
}

struct FixtureNotificationAcceptanceControls: View {
    @ObservedObject var proof: FixtureNotificationAcceptance
    @State private var isVisible = true
    var background: Bool

    var body: some View {
        if isVisible {
            VStack {
                if background {
                    Button("Arm fictional workbook") { Task { await proof.arm() } }
                        .accessibilityIdentifier("fixture-localized-notice-arm")
                    Text(verbatim: proof.readiness).accessibilityIdentifier("fixture-localized-notice-state")
                    Text(verbatim: proof.proof).accessibilityIdentifier("fixture-localized-background-proof")
                } else {
                    Button("Read native countdown") { Task { await proof.observeCountdown() } }
                        .accessibilityIdentifier("fixture-localized-countdown-read")
                    Text(verbatim: proof.countdownProof).accessibilityIdentifier("fixture-localized-countdown-proof")
                    Text(verbatim: proof.countdownFire).accessibilityIdentifier("fixture-localized-countdown-fire")
                    Button("Hide notification diagnostics") { isVisible = false }
                        .accessibilityIdentifier("fixture-localized-countdown-hide")
                }
                Text(verbatim: proof.title).accessibilityIdentifier("fixture-localized-notice-title")
                Text(verbatim: proof.body).accessibilityIdentifier("fixture-localized-notice-body")
            }
            .font(.caption2)
            .padding(4)
            .background(.regularMaterial)
        }
    }
}
