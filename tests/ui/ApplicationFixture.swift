import SwiftUI
import Combine
import UIKit
import ObjectiveC
import CryptoKit
import UserNotifications
import PDFKit
import ZIPFoundation
import SafariServices
import GRDB

@MainActor
private enum FixtureBrowserPrewarming {
    private static var token: SFSafariViewController.PrewarmingToken?

    static func startIfNeeded() {
        guard token == nil, let local = SafariLinkView.fixtureBrowserURL() else { return }
        token = SFSafariViewController.prewarmConnections(to: [local])
        FixtureLaunchDiagnostics.record("browser-prewarm-requested")
    }
}

// Apply the same UIKit trait that feeds SwiftUI's contrast environment.
private struct FixtureIncreasedContrast: UIViewRepresentable {
    final class WindowProbe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.traitOverrides.accessibilityContrast = .high
        }
    }

    func makeUIView(context: Context) -> WindowProbe { WindowProbe() }
    func updateUIView(_ uiView: WindowProbe, context: Context) {}
}

private struct FixtureThemeContrastStatus: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(contrast == .increased ? "increased" : "standard")
            .accessibilityIdentifier("fixture-theme-contrast")
            .allowsHitTesting(false)
    }
}

final class FixtureNetwork: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        // Synthetic revision responses exercise saved/empty/update UI states.
        // Every other request is rejected; nothing reaches a production service.
        let arguments = ProcessInfo.processInfo.arguments
        let revisionPaths = ["/mapping-revision", "/links-revision", "/timetable-times-revision", "/syllabus-revision"]
        if arguments.contains("--warning-network-failure"),
           let url = request.url, url.host == "fixture.example.test",
           revisionPaths.contains(url.path) || url.path == "/service-status" {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        if SimulatorServiceWarningsFixture.reply(to: self) { return }
        if let url = request.url, url.host == "fixture.example.test", url.path == "/service-status", request.httpMethod == "GET" {
            if FixtureServiceStatusPerformance.reply(to: self, url: url) { return }
            let tag = "\"fictional-service-status\""
            let unchanged = request.value(forHTTPHeaderField: "If-None-Match") == tag
            let bytes = Data("""
            {"data":{"id":"267223","type":"status_page","attributes":{"aggregate_state":"downtime"},"relationships":{"resources":{"data":[{"id":"9028864","type":"status_page_resource"},{"id":"9028865","type":"status_page_resource"}]}}},"included":[
              {"id":"9028864","type":"status_page_resource","attributes":{"resource_type":"Monitor","public_name":"架空API","status":"operational","availability":0.999,"status_history":[{"day":"2032-04-01","status":"not_monitored"},{"day":"2032-04-02","status":"operational","downtime_duration":0}]}},
              {"id":"9028865","type":"status_page_resource","attributes":{"resource_type":"Monitor","public_name":"架空認証","status":"operational","availability":0.998,"status_history":[]}},
              {"id":"unrelated","type":"status_page_resource","attributes":{"resource_type":"Monitor","status":"downtime"}}
            ]}
            """.utf8)
            let response = HTTPURLResponse(url: url, statusCode: unchanged ? 304 : 200, httpVersion: "HTTP/1.1",
                headerFields: ["ETag": tag, "Content-Type": "application/json", "Content-Length": String(unchanged ? 0 : bytes.count)])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !unchanged { client?.urlProtocol(self, didLoad: bytes) }
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if SimulatorCountdownEventsFixture.reply(to: self) { return }
        if SimulatorMappingWarningFixture.reply(to: self) { return }
        if ProcessInfo.processInfo.arguments.contains("--events-cache-corrupt") ||
            ProcessInfo.processInfo.arguments.contains("--events-cache-probe"),
           let url = request.url, url.host == "fixture.example.test", request.httpMethod == "GET",
           let yearText = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "schoolYear" })?.value,
           let year = Int(yearText), [2032, 2033].contains(year) {
            let payload = SimulatorEventsCacheFixture.payload(year: year, title: "架空行事更新\(year)")
            do {
                let bytes = try JSONEncoder().encode(payload)
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                    headerFields: ["ETag": "\"fictional-events-\(year)\"", "Content-Type": "application/json", "Content-Length": String(bytes.count)])!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: bytes)
                client?.urlProtocolDidFinishLoading(self)
            } catch { client?.urlProtocol(self, didFailWithError: error) }
            return
        }
        if let url = request.url, url.host == "fixture.example.test", revisionPaths.contains(url.path), request.httpMethod == "GET" {
            let installed = request.value(forHTTPHeaderField: "If-None-Match")
            let changed = arguments.contains("--updated-revisions") || arguments.contains("--warning-authentication-failure")
                || (SimulatorMappingWarningFixture.enabled && url.path == "/mapping-revision")
            let status = installed != nil && !changed ? 304 : 200
            if ProcessInfo.processInfo.arguments.contains("--only-distributed-data") {
                print("TAKUPOKE_STATUS_FIXTURE revision=\(url.path) response=\(status)")
            }
            let etag = status == 304 ? installed! : "\"" + String(repeating: "Z", count: 43) + "\""
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: ["ETag": etag, "Cache-Control": "no-store"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

@main
struct SimulatorApplication: App {
    private static let countdownNoticeID = UUID(uuidString: "64626223-d57f-4fb5-889b-ccb2596b6d45")!
    private static let secondCountdownNoticeID = UUID(uuidString: "bbff9741-f38f-4336-893f-623753ffd9ac")!
    @AppStorage(MainColor.storageKey) private var storedMainColor = MainColor.systemDefault.rawValue
    @State private var notificationProbe = "待機中"
    @State private var notificationTitle = ""
    @State private var notificationDeliveryProof = "待機中"
    @StateObject private var notificationAcceptance = FixtureNotificationAcceptance()
    @State private var recoveryOCRProbe = "OCR実行中"
    @State private var recoveryTableProbe = ""
    @State private var recoveryTimingProbe = "計測中"
    @State private var recoveryOffProbe = "未実行"
    @State private var countdownNoticeProbe = "未照合"
    @State private var countdownProbeID = UUID()
    @State private var applicationReady = false
    @State private var fixtureTypeSize: DynamicTypeSize = .large
    private var showsTypeSizeControl: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--grid-probe") || arguments.contains("--failed-refresh") ||
            arguments.contains("--countdown-reminder-layout") || arguments.contains("--type-size-control")
    }
    @AppStorage(LocalAIFeaturePolicy.storageKey) private var useAiFeatures = false
    private var localeReceipt: String {
        let locale = Locale.current
        let preferred = UserDefaults.standard.stringArray(forKey: "AppleLanguages")?.first
            ?? Locale.preferredLanguages.first
        let preference = preferred.flatMap { Locale.Language(identifier: $0).languageCode?.identifier } ?? ""
        return [Bundle.main.preferredLocalizations.first ?? "", locale.identifier,
                locale.region?.identifier ?? "", preference].joined(separator: "|")
    }
    init() {
        FixtureCITrace.install()
        FixtureInputDelivery.install()
        FixtureYearInputObservation.shared.install()
        _ = FixtureNotificationDelivery.startedAt
        FixtureLaunchDiagnostics.record("init-enter")
        PersonalEventsModel.makeSource = { FixturePersonalEventSource() }
        RegisteredCalendarsModel.makeLibrary = { FixtureCalendarFeed.makeLibrary() }
        URLProtocol.registerClass(FixtureNetwork.self)
        FixtureLaunchDiagnostics.record("seed-enter")
        do { try autoreleasepool { try Self.seed() } } catch { fatalError("Synthetic fixture initialization failed: \(error)") }
        FixtureMaterialLock.waitUntilReleased()
        do { try SimulatorRetentionFixture.prepare() } catch { fatalError("Synthetic retention setup failed") }
        FixtureLaunchDiagnostics.record("seed-complete")
    }
    var body: some Scene {
        let _ = FixtureLaunchDiagnostics.record("scene-construction")
        WindowGroup {
            ContentView().environment(\.timeZone, JapaneseDateDisplay.timeZone).modifier(MainColorScope())
                .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("--light-theme-probe") ? .light : nil)
                .overlay(alignment: .topTrailing) {
                    if FixtureWorkbookPerformance.enabled || FixtureServiceStatusPerformance.enabled || FixtureMappingPerformance.enabled {
                        FixturePerformanceLabels()
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if FixtureWidgetSnapshot.enabled { FixtureWidgetSnapshotLabel() }
                }
                .background {
                    if ProcessInfo.processInfo.arguments.contains("--increased-theme-contrast") {
                        FixtureIncreasedContrast().allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .onAppear { FixtureLaunchDiagnostics.record("content-appeared") }
                .overlay(alignment: .bottomLeading) {
                    if ProcessInfo.processInfo.arguments.contains("--countdown-notifications") {
                        VStack(alignment: .leading) {
                            Button("対照通知を予約") {
                                let date = SchoolDate.today().addingDays(15)!
                                let target = CountdownDates(title: "架空のもう一つの通知予定", ranges: [.init(start: date, end: date)])
                                let control = CountdownRegistration(id: Self.secondCountdownNoticeID, target: .personal(target),
                                    preferences: CountdownPreferences(notifications: true))
                                guard ApplicationData.shared.countdown.save(control) else { return }
                                Task {
                                    let content = UNMutableNotificationContent()
                                    content.title = "架空の別通知"
                                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 86_400, repeats: false)
                                    try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
                                        identifier: "fictional-separate-notification", content: content, trigger: trigger))
                                    countdownNoticeProbe = "対照予約を確認できます"
                                }
                            }
                            Button("予約を照合") {
                                let id = UUID()
                                countdownProbeID = id
                                countdownNoticeProbe = "保留予約を取得中"
                                Task {
                                    let center = UNUserNotificationCenter.current()
                                    let requests: [UNNotificationRequest] = await withCheckedContinuation { continuation in
                                        center.getPendingNotificationRequests { continuation.resume(returning: $0) }
                                    }
                                    guard countdownProbeID == id else { return }
                                    let prefix = CountdownNotice.prefix + "personal." + Self.countdownNoticeID.uuidString + "."
                                    let actual = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
                                    let expected = Set(CountdownReminder.defaults.map { prefix + $0.key })
                                    let secondPrefix = CountdownNotice.prefix + "personal." + Self.secondCountdownNoticeID.uuidString + "."
                                    let second = requests.map(\.identifier).filter { $0.hasPrefix(secondPrefix) }
                                    let secondExpected = Set(CountdownReminder.defaults.map { secondPrefix + $0.key })
                                    let other = requests.filter { $0.identifier == "fictional-separate-notification" }.count
                                    guard actual.allSatisfy(expected.contains), Set(actual).count == actual.count,
                                          second.allSatisfy(secondExpected.contains), Set(second).count == second.count else {
                                        countdownNoticeProbe = "予約の識別子が一致しません"
                                        return
                                    }
                                    let observed = "実予約\(actual.count)件／別登録\(second.count)件／対照\(other)件"
                                    countdownNoticeProbe = observed
                                    let settings: UNNotificationSettings = await withCheckedContinuation { continuation in
                                        center.getNotificationSettings { continuation.resume(returning: $0) }
                                    }
                                    guard countdownProbeID == id else { return }
                                    let allowed = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
                                    countdownNoticeProbe = observed + "／許可\(allowed)"
                                }
                            }
                            Text(countdownNoticeProbe).accessibilityIdentifier("fixture-countdown-pending").allowsHitTesting(false)
                            FixtureCountdownReservationStatus(id: Self.countdownNoticeID)
                            FixtureCountdownReservationStatus(id: Self.secondCountdownNoticeID, control: true)
                        }
                        .buttonStyle(.bordered)
                        .offset(y: -100)
                    } else if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") {
                        VStack(alignment: .leading) {
                            Button("学校全体の予約を照合") {
                                countdownNoticeProbe = "保留予約を取得中"
                                Task {
                                    let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
                                    let prefix = CountdownNotice.prefix + "personal." + CountdownAutomatic.identity.uuidString + "."
                                    let automatic = requests.filter { $0.identifier.hasPrefix(prefix) }
                                    let expected = SimulatorCountdownEventsFixture.expectedSchoolNotices()
                                    FixtureCITrace.mark("countdown-notice-fixture-total-\(requests.count)")
                                    FixtureCITrace.mark("countdown-notice-fixture-matching-\(automatic.count)")
                                    let exact = Set(automatic.map(\.identifier)) == Set(expected.keys) && automatic.allSatisfy { request in
                                        let trigger = request.trigger as? UNCalendarNotificationTrigger
                                        return trigger?.nextTriggerDate() == expected[request.identifier]
                                    }
                                    countdownNoticeProbe = "実予約\(automatic.count)件／日時と対象\(exact)"
                                }
                            }
                            Text(countdownNoticeProbe).accessibilityIdentifier("fixture-school-countdown-pending").allowsHitTesting(false)
                            FixtureCountdownReservationStatus(id: CountdownAutomatic.identity)
                        }
                        .buttonStyle(.bordered)
                        .offset(y: -100)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if ProcessInfo.processInfo.arguments.contains("--countdown-notification-route") {
                        VStack(alignment:.trailing) {
                            Button("架空通知を開く") {
                                let id = Self.countdownNoticeID
                                FixtureCITrace.mark("countdown-route-selected-existing")
                                ApplicationData.shared.notifications.openedCountdown = .init(target:.init(id:id,key:id.uuidString))
                            }
                            .accessibilityIdentifier("fixture-countdown-route-existing")
                            Button("対象のない架空通知を開く") {
                                // This fixed target is deliberately never registered.
                                let id = UUID(uuidString:"4ccfacb8-6ce2-4cc2-a414-b67490b3975c")!
                                FixtureCITrace.mark("countdown-route-selected-missing")
                                ApplicationData.shared.notifications.openedCountdown = .init(target:.init(id:id,key:id.uuidString))
                            }
                            .accessibilityIdentifier("fixture-countdown-route-missing")
                        }.buttonStyle(.bordered).background(.regularMaterial)
                            .padding(.top,96)
                    } else if SimulatorHomeBoundaryFixture.enabled {
                        VStack {
                            Button("開始境界で設定変更") { SimulatorHomeBoundaryFixture.changeSettingAcrossBoundary(ending: false) }
                            Button("終了境界で設定変更") { SimulatorHomeBoundaryFixture.changeSettingAcrossBoundary(ending: true) }
                        }.buttonStyle(.bordered).background(.regularMaterial)
                    }
                }
                .modifier(FixtureTypeSize(enabled: showsTypeSizeControl && !ProcessInfo.processInfo.arguments.contains("--system-text-size"),
                                          size: fixtureTypeSize))
                .overlay(alignment: .topTrailing) {
                    if showsTypeSizeControl {
                        Menu("文字サイズ") {
                            if ProcessInfo.processInfo.arguments.contains("--failed-refresh") ||
                               ProcessInfo.processInfo.arguments.contains("--countdown-reminder-layout") ||
                               ProcessInfo.processInfo.arguments.contains("--type-size-control") {
                                Button("アクセシビリティ・大") { fixtureTypeSize = .accessibility2 }
                            }
                            ForEach(["標準", "小", "大", "最大"], id: \.self) { title in
                                Button(title) {
                                    fixtureTypeSize = ["小": .xSmall, "標準": .large,
                                                       "大": .xxxLarge, "最大": .accessibility5][title]!
                                }
                            }
                        }
                        .font(.system(size: 12)).accessibilityIdentifier("fixture-type-size")
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if ProcessInfo.processInfo.arguments.contains("--retention-corrupt") {
                        SimulatorRetentionProofView()
                    }
                    if applicationReady {
                        let arguments = ProcessInfo.processInfo.arguments
                        let background = arguments.contains(FixtureNotificationAcceptance.backgroundFlag)
                        if background || arguments.contains(FixtureNotificationAcceptance.countdownFlag) {
                            FixtureNotificationAcceptanceControls(proof: notificationAcceptance, background: background)
                                .padding(.bottom, 60)
                        }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    notificationAcceptance.didEnterBackground()
                }
                .overlay(alignment: .topLeading) {
                    if ProcessInfo.processInfo.arguments.contains("--warning-retention-unreadable") {
                        Text(verbatim: "Fixture locale").font(.caption2).foregroundStyle(.clear)
                            .accessibilityIdentifier("fixture-blocked-retention-locale")
                            .accessibilityValue(localeReceipt)
                            .allowsHitTesting(false)
                    }
                    if applicationReady {
                        VStack {
                            Text(verbatim: "Fixture ready").font(.caption2).foregroundStyle(.clear)
                                .accessibilityIdentifier("fixture-ready")
                                .accessibilityValue(localeReceipt)
                                .allowsHitTesting(false)
                            if ProcessInfo.processInfo.arguments.contains("--ai-feature-probe") {
                                Text(LocalAIFeaturePolicy.enabled ? "1" : "0").id(useAiFeatures)
                                    .font(.caption2).accessibilityIdentifier("fixture-stored-ai-permission")
                                    .allowsHitTesting(false)
                                Text(recoveryOffProbe).font(.caption2)
                                    .accessibilityIdentifier("fixture-recovery-off-blocked").allowsHitTesting(false)
                            }
                            if ProcessInfo.processInfo.arguments.contains("--recovery-preview") || ProcessInfo.processInfo.arguments.contains("--recovery-probe") { FixtureRecoveryProbe() }
                            if ProcessInfo.processInfo.arguments.contains("--selection-snapshot") { FixtureSelectionProbe() }
                        }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if ProcessInfo.processInfo.arguments.contains("--recovery-ocr-probe") {
                        VStack {
                            Text(recoveryOCRProbe).accessibilityIdentifier("fixture-ocr-result")
                            if !recoveryTableProbe.isEmpty { Text(recoveryTableProbe).accessibilityIdentifier("fixture-native-table-capture") }
                        }.allowsHitTesting(false)
                    }
                    if ProcessInfo.processInfo.arguments.contains("--recovery-timing-probe") {
                        Text(recoveryTimingProbe).accessibilityIdentifier("fixture-ocr-timing").allowsHitTesting(false)
                    }
                    if ProcessInfo.processInfo.arguments.contains("--theme-probe") {
                        Text(UserDefaults.standard.string(forKey: MainColor.storageKey) ?? "未設定")
                            .foregroundStyle(.clear)
                            .id(storedMainColor)
                            .accessibilityIdentifier("fixture-stored-color")
                            .allowsHitTesting(false)
                        if ProcessInfo.processInfo.arguments.contains("--light-theme-probe") {
                            FixtureThemeContrastStatus().padding(.bottom, 22)
                        }
                    }
                }
                .overlay {
                    if ProcessInfo.processInfo.arguments.contains("--week-motion-probe") {
                        FixtureWeekMotionStatus()
                    }
                    if ProcessInfo.processInfo.arguments.contains("--week-sequence-probe") {
                        FixtureWeekSequenceStatus()
                    }
                    if ProcessInfo.processInfo.arguments.contains("--notification-permission-probe") {
                        FixtureNotificationPermissionTouch()
                    }
                    if ProcessInfo.processInfo.arguments.contains("--notification-probe") {
                        VStack {
                            Text(notificationProbe).accessibilityIdentifier("fixture-notification-result")
                            Text(verbatim: notificationTitle).foregroundStyle(.clear)
                                .accessibilityIdentifier("fixture-notification-title")
                                .allowsHitTesting(false)
                            Text(notificationDeliveryProof).accessibilityIdentifier("fixture-notification-delivery-proof")
                        }.allowsHitTesting(false)
                    }
                }
                .task {
                    FixtureLaunchDiagnostics.record("root-task-enter")
                    FixtureBrowserPrewarming.startIfNeeded()
                    let data = ApplicationData.shared
                    let retentionRecovery = ProcessInfo.processInfo.arguments.contains("--retention-corrupt")
                    if retentionRecovery && !data.ready {
                        // Recovery can require a user confirmation long after this view appears.
                        for await ready in data.$ready.values {
                            if ready { break }
                        }
                        guard !Task.isCancelled else { return }
                    }
                    var recordedApplicationReady = false
                    for _ in 0..<300 {
                        if data.ready && !recordedApplicationReady {
                            FixtureLaunchDiagnostics.record("application-ready")
                            recordedApplicationReady = true
                        }
                        let auxiliarySettled = SimulatorAuxiliaryStoreFixture.enabled
                            ? (!data.specialSchedules.ready && data.specialSchedules.failed &&
                               !data.schoolEvents.ready && data.schoolEvents.failed)
                            : (data.specialSchedules.ready && data.schoolEvents.ready)
                        let unreadableMaterials = ProcessInfo.processInfo.arguments.contains("--warning-material-store-unreadable")
                        let materialsSettled = unreadableMaterials
                            ? (!data.materials.ready && data.materials.failed) : data.materials.ready
                        if data.ready && materialsSettled && auxiliarySettled &&
                            data.links.ready && data.mappings.ready && data.times.ready &&
                            !data.materials.busy && !data.specialSchedules.busy &&
                            !data.schoolEvents.busy && !data.links.busy && !data.mappings.busy && !data.times.busy {
                            if ProcessInfo.processInfo.arguments.contains("--ai-feature-probe"), !LocalAIFeaturePolicy.enabled {
                                data.recovery.start(.timetable)
                                recoveryOffProbe = !data.recovery.running && data.recovery.preview == nil && data.recovery.manualDraft == nil ? "1" : "0"
                            }
                            applicationReady = true
                            if retentionRecovery {
                                SimulatorRetentionObservation.shared.capture()
                            }
                            FixtureLaunchDiagnostics.record("fixture-ready")
                            break
                        }
                        try? await Task.sleep(nanoseconds: 100_000_000)
                    }
                    if !applicationReady {
                        FixtureLaunchDiagnostics.record("fixture-ready-timeout")
                        if data.materials.failed && !data.materials.ready { FixtureMaterialLock.markFailedOpen() }
                    }
                    if ProcessInfo.processInfo.arguments.contains("--recovery-ocr-probe") {
                        do { recoveryOCRProbe = try await SimulatorRecoveryOCRFixture.check() }
                        catch { recoveryOCRProbe = "OCR検証失敗: \(error)" }
                        recoveryTableProbe=UserDefaults.standard.string(forKey:"fixture.nativeTableCapture") ?? "未取得"
                    }
                    if ProcessInfo.processInfo.arguments.contains("--recovery-timing-probe") {
                        do { recoveryTimingProbe = try await SimulatorRecoveryOCRFixture.measure() }
                        catch { recoveryTimingProbe = "計測失敗: \(error)" }
                    }
                    guard ProcessInfo.processInfo.arguments.contains("--notification-probe") else { return }
                    for _ in 0..<40 {
                        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
                        let changes = delivered.filter { $0.request.identifier == "takupoke.changes" }
                        let fresh = changes.filter { $0.date >= FixtureNotificationDelivery.startedAt }
                        if let received = fresh.first {
                            let revision = received.request.content.userInfo["revision"] as? String ?? ""
                            notificationDeliveryProof = "delivered=\(delivered.count);fresh=\(fresh.count);revision=\(!revision.isEmpty)"
                            notificationTitle = received.request.content.title
                            notificationProbe = received.request.content.body
                            return
                        }
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                    notificationProbe = "通知なし"
                }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await BackgroundRefresh.schedule()
            await ApplicationData.shared.refreshInBackground()
        }
    }
    private static func seed() throws {
        let defaults = UserDefaults.standard
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let day = SchoolDate.today()
        let period = SchoolDataPeriod.current()
        let schoolMaterials = base.appendingPathComponent("SchoolMaterialsSQLite")
        let ownedMaterialsBackup = base.appendingPathComponent("fixture-warning-materials-backup")
        let files = FileManager.default
        if ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            if files.fileExists(atPath: ownedMaterialsBackup.path) { try files.removeItem(at: ownedMaterialsBackup) }
            try SimulatorAuxiliaryStoreFixture.restoreOwnedObstructions(base)
            try SimulatorServiceWarningsFixture.removeOwnedEventObstructions(base)
            try SimulatorCountdownDeletionFixture.removeStaleOriginal(base)
            try SimulatorMaterialWarningFixture.removeOwnedRetentionObstruction(base)
            try SchoolDataRetention(root: base).replace(with: period)
            let countdown = base.appendingPathComponent("Countdown.json")
            if FileManager.default.fileExists(atPath: countdown.path) { try FileManager.default.removeItem(at: countdown) }
            if ProcessInfo.processInfo.arguments.contains("--countdown-storage-corrupt") {
                try Data("{".utf8).write(to:countdown,options:.atomic)
            }
            if let domain = Bundle.main.bundleIdentifier { defaults.removePersistentDomain(forName: domain) }
        }
        let clearedEvents = try SimulatorEventsCacheFixture.resetForIsolatedLaunch(base, arguments: ProcessInfo.processInfo.arguments)
        if ProcessInfo.processInfo.arguments.contains("--only-distributed-data") {
            FixtureCITrace.mark(clearedEvents ? "status-fixture-prior-cache-cleared" : "status-fixture-no-prior-cache")
        }
        defaults.set(!ProcessInfo.processInfo.arguments.contains("--setup"), forKey: "setupPresented")
        if ProcessInfo.processInfo.arguments.contains("--empty-fixture") { return }
        if !FileManager.default.fileExists(atPath: base.appendingPathComponent("fixture-seeded").path) || ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            try SchoolDataRetention(root: base).replace(with: period)
            let onlyDistributedData = ProcessInfo.processInfo.arguments.contains("--only-distributed-data")
            let firstTimetableFailure = ProcessInfo.processInfo.arguments.contains("--warning-first-timetable-acquisition")
            if !onlyDistributedData { defaults.set("3_IT", forKey: "timetableSelectedClasses") }
            let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
            let staged = library.newStagingURL()
            let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0,y: 0,width: 200,height: 200))
            let raw = ProcessInfo.processInfo.arguments.contains("--warning-corrupt-original")
                ? Data("架空の壊れたPDF".utf8)
                : renderer.pdfData { context in context.beginPage(); ("架空の資料" as NSString).draw(at: CGPoint(x: 20,y: 20), withAttributes: nil) }
            let digest = SHA256.hash(data: raw).map { String(format: "%02x", $0) }.joined()
            if !onlyDistributedData && !firstTimetableFailure {
                try raw.write(to: staged)
                try library.commit(staged: staged, kind: .timetable, source: .init(grant: nil, childName: nil),
                                   originalName: "fictional.pdf", byteCount: raw.count, digest: digest, modifiedAt: nil)
            }
            // A stored analysis edition is immutable. Choose the week data before saving it.
            let analysis = PDFAnalysis(kind: .timetable, sourceDigest: digest, sourceName: "fictional.pdf", parsedAt: Date(),
                schoolYear: period.schoolYear, term: period.half == 1 ? "前期" : "後期",
                lessons: SimulatorWeekLayoutFixture.timetableLessons ?? (1...5).flatMap { weekday in (1...8).map { number in
                    PDFLesson(className: "3_IT", weekday: weekday, period: number,
                        names: .init(subject: "架空科目\(number <= 2 ? "A" : "B")", teacher: "架空教員A", room: "架空教室A"), sourceText: "", page: 1)
                } }, events: [], notices: [])
            if firstTimetableFailure {
                let problem = AcquisitionProblem(MaterialError.accessExpired)
                try library.recordFailure(.timetable, message: problem.message, problem: problem)
            } else if !onlyDistributedData {
                try library.savePDFAnalysis(analysis)
            }
            let multiSourceEvidence = SimulatorWeekLayoutFixture.multiSourceEvidence
            let monday = multiSourceEvidence ? SimulatorWeekLayoutFixture.monday : day.displayWeekStart
            let changeDay = monday.addingDays(3)!
            let changeStaged = library.newStagingURL()
            if !onlyDistributedData {
                try raw.write(to: changeStaged)
                try library.commit(staged: changeStaged, kind: .changes, source: .init(grant: nil, childName: nil),
                    originalName: "fictional.xlsx", byteCount: raw.count, digest: digest, modifiedAt: nil)
            }
            let change = ScheduleChange(change_date: changeDay.iso8601, class_name: "3_IT", period: "4,5",
                before_subject: "", after_subject: "架空変更A", teacher: "架空教員B", room: "架空教室B", note: "補講", raw_text: "", canonical_text: "")
            var changeRecords = [change,
                    ScheduleChange(change_date: day.iso8601, class_name: "3_IT", period: "6", before_subject: "",
                        after_subject: "架空変更通知A", teacher: "", room: "", note: "変更", raw_text: "", canonical_text: "")]
            if multiSourceEvidence {
                changeRecords.append(ScheduleChange(change_date: monday.iso8601, class_name: "3_IT", period: "3",
                    before_subject: "架空科目B", after_subject: "架空月曜変更", teacher: "架空教員B", room: "架空教室B",
                    note: "変更", raw_text: "架空月曜変更", canonical_text: ""))
                let saturday = monday.addingDays(5)!.iso8601
                changeRecords.append(ScheduleChange(change_date: saturday, class_name: "3_IT", period: "1",
                    before_subject: "", after_subject: "架空土曜補講", teacher: "架空教員B", room: "架空教室B", note: "補講",
                    raw_text: "架空土曜補講", canonical_text: ""))
            }
            if ProcessInfo.processInfo.arguments.contains("--warning-unresolved-change-time") {
                changeRecords.append(ScheduleChange(change_date: day.iso8601, class_name: "3_IT", period: "",
                    before_subject: "", after_subject: "架空時限要確認科目", teacher: "", room: "", note: "補講",
                    raw_text: "架空の時限未記載", canonical_text: ""))
                // Selectable for changes, but outside the seeded special-document scope.
                defaults.set("1_IT", forKey: "timetableChangeClasses")
            }
            if ProcessInfo.processInfo.arguments.contains("--comparison") {
                let sample = [["学 年", "学科・クラス", "月日", "時限", "変更後", "教員", "教室", "理由", "更新日時"],
                              ["3", "IT", SimulatorSelectionFixture.day.iso8601, "1", "架空科目A", "架空教員A",
                               "架空移動先B", "架空の室内点検", "2032-04-01T23:05:00Z"]]
                changeRecords = try ChangeNormalizer.parse(sample, defaultYear: period.schoolYear)
            }
            if ProcessInfo.processInfo.arguments.contains("--late-periods") {
                // #259: make-up lessons after the 8th period, on Home's day and in the shown week.
                for date in Set([day, changeDay]) {
                    changeRecords.append(ScheduleChange(change_date: date.iso8601, class_name: "3_IT", period: "9,10",
                        before_subject: "", after_subject: "架空夜間科目", teacher: "架空教員B", room: "架空教室B", note: "補講",
                        raw_text: "", canonical_text: ""))
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--grid-probe") {
                changeRecords.append(ScheduleChange(change_date: changeDay.iso8601, class_name: "3_IT", period: "3",
                    before_subject: "架空休講A", after_subject: "", teacher: "架空教員D", room: "架空教室D",
                    note: "休講", raw_text: "", canonical_text: ""))
            }
            if !onlyDistributedData && !ProcessInfo.processInfo.arguments.contains("--normal-only") {
                try library.saveChangeAnalysis(.init(sourceDigest: digest, sourceName: "fictional.xlsx", defaultYear: period.schoolYear,
                    parsedAt: Date(), records: changeRecords))
            }
            let specialStore = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
            for (kind, offset, subject) in [(SpecialScheduleKind.exam, 1, "架空試験A"), (.examReturn, 2, "架空返却A")] {
                if onlyDistributedData || ProcessInfo.processInfo.arguments.contains("--normal-only") { continue }
                let date = monday.addingDays(offset)!.iso8601
                let staged = specialStore.newStagingURL()
                try raw.write(to: staged)
                let name = "fictional-\(kind.rawValue).pdf"
                let specialYear = SchoolDate(iso8601:date)!.schoolYear
                let dates = ([offset] + Array(8...11)).map { index -> String in
                    let candidate=monday.addingDays(index)!
                    return (candidate.schoolYear == specialYear ? candidate : candidate.addingDays(-14)!).iso8601
                }
                let classes = RecoveryValidator.specialClasses
                let lessons = (1...2).map { n in SpecialScheduleLesson(date: date, className: "3_IT", period: n,
                    spanStart: 1, spanEnd: 2, timeRange: "08:00〜09:20", lines: [subject,"架空教員C","架空教室C"], page: 1) }
                let special = SpecialScheduleAnalysis(kind: kind, sourceDigest: digest, sourceName: name, parsedAt: Date(),
                    schoolYear: specialYear,
                    // Keep Thursday ordinary. Scope must use canonical classes and
                    // dates in the declared school year, including boundary weeks.
                    coveredDates: dates, coveredClasses: classes,
                    periodTimes: Dictionary(uniqueKeysWithValues: (1...(kind == .exam ? 6 : 8)).map {
                        ($0, String(format: "%02d:00〜%02d:40", $0 + 7, $0 + 7))
                    }), lessons: lessons, dedicatedTimeDate: kind == .examReturn ? date : nil,
                    scopes: [SpecialScheduleScope(page:1,classes:classes,dates:dates)],
                    consecutiveTimes: kind == .exam && ProcessInfo.processInfo.arguments
                        .contains("--warning-material-acquisition-failures") ? [:] : nil)
                if ProcessInfo.processInfo.arguments.contains("--first-failed-special") {
                    try specialStore.saveSelection(staged: staged, kind: kind, originalName: name, byteCount: raw.count, digest: digest)
                    try specialStore.recordFailure(PDFParseError(code: .unsupported, page: 1, stage: .vectorObjects, branch: .b126), kind: kind)
                } else {
                    try specialStore.save(staged: staged, analysis: special, originalName: name, byteCount: raw.count, digest: digest)
                }
            }
            let eventDay = monday.addingDays(4)!.iso8601
            let eventRows: [SchoolEventsPayload.Event]
            if ProcessInfo.processInfo.arguments.contains("--events-only") {
                eventRows = (0..<5).map { offset in
                    let date = monday.addingDays(offset)!.iso8601
                    return .init(startDate: date, endDate: date, title: "架空行事A", tag: "行事（授業なし）")
                }
            } else {
                // The API requires at least one event. A teaching-day event
                // keeps all normal lessons and exercises unequal header text.
                let fridayEvent = SchoolEventsPayload.Event(startDate: eventDay, endDate: eventDay, title: "架空行事A",
                    tag: (ProcessInfo.processInfo.arguments.contains("--normal-only") || ProcessInfo.processInfo.arguments.contains("--first-failed-special")) ?
                        "行事（授業あり）" : "行事（授業なし）")
                if multiSourceEvidence {
                    let sunday = monday.addingDays(6)!.iso8601
                    eventRows = [fridayEvent, .init(startDate: sunday, endDate: sunday,
                        title: "架空日曜行事", tag: "行事（授業なし）")]
                } else {
                    eventRows = [fridayEvent]
                }
            }
            let events = SchoolEventsPayload(version: "v1", schoolYear: period.schoolYear, sourcePdfSha256: digest,
                sourcePdfETag: "\"fictional\"", events: eventRows)
            if !onlyDistributedData && !ProcessInfo.processInfo.arguments.contains("--countdown-calendar") {
                try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI")).save(events)
            }

            let linkURL = ProcessInfo.processInfo.arguments.contains("--warning-unhandled-link")
                ? "jrshikoku:fictional-destination"
                : "https://fixture.example.test"
            // #252: the iPad check needs several rows to observe the link columns.
            let extraLinks: [LinkItem] = ProcessInfo.processInfo.arguments.contains("--link-columns")
                ? ["B", "C", "D"].enumerated().map { index, letter in
                    .init(id: "fictional-link-" + letter.lowercased(), categoryId: "fictional", label: "架空リンク" + letter,
                          href: linkURL, color: "green", visible: true, sortOrder: index + 1, recommended: false,
                          recommendationOrder: 0, searchAliases: [], searchTerms: "架空リンク" + letter) }
                : []
            let payload = LinksPayload(version: "v1", linksVersion: "sha256-" + String(repeating: "a",count: 64), categories: [
                .init(id: "fictional", label: "架空カテゴリ", sortOrder: 0, buttons: [
                    .init(id: "fictional-link", categoryId: "fictional", label: "架空リンクA", href: linkURL,
                          color: "blue", visible: true, sortOrder: 0, recommended: true, recommendationOrder: 0, searchAliases: [], searchTerms: "架空リンクA")] + extraLinks)])
            try LinksStore(root: base.appendingPathComponent("LinksAPI")).save(.init(payload: payload, apiETag: "\"fictional\"", checkedAt: Date(), revision: String(repeating: "L", count: 43)))
            try LinkPreferencesStore().save(.init(favoriteIDs: ["fictional-link"]))
            let directory = base.appendingPathComponent("NameMappings")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Keep all three distinct full names within the returned VoiceOver utterance.
            let mappingJSON = ProcessInfo.processInfo.arguments.contains("--mapped-names") ?
                """
                {"subjects":[{"alias":"架空科目A","fullName":"架空科目甲"}],
                 "teachers":[{"alias":"架空教員A","fullName":"架空教員甲"}],
                 "rooms":[{"alias":"架空教室A","fullName":"架空教室甲"}],"teacherContexts":[]}
                """ : "{\"subjects\":[],\"teachers\":[],\"rooms\":[],\"teacherContexts\":[]}"
            let mappingBytes = try FixtureMappingPerformance.enabled ? FixtureMappingPerformance.fixtureBytes() : Data(mappingJSON.utf8)
            let rules = try JSONDecoder().decode(MappingRules.self, from: mappingBytes)
            if FixtureMappingPerformance.enabled { try MappingPackage.validate(rules, schemaVersion: 1) }
            try MappingStore(url: directory.appendingPathComponent("mappings.sqlite")).save(.init(revision: String(repeating: "M", count: 43), version: "fictional", schemaVersion: 1,
                archiveETag: "\"fictional\"", archiveSHA256: String(repeating: "a", count: 64), publishedAt: "2032-04-01T00:00:00Z", fetchedAt: Date(), rules: rules))
            let timesDate = ProcessInfo.processInfo.arguments.contains("--normal-only") ?
                monday.addingDays(7)!.iso8601 : day.iso8601
            let times = TimetableTimes(schemaVersion: 1, days: [.init(date: timesDate,
                periods: (1...8).map { .init(period: $0, start: String(format: "%02d:00", $0+7), end: String(format: "%02d:40", $0+7)) })])
            let timesDirectory = base.appendingPathComponent("TimetableTimes")
            try FileManager.default.createDirectory(at: timesDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(SavedTimetableTimes(revision: String(repeating: "T",count: 43), fetchedAt: Date(), data: times))
                .write(to: timesDirectory.appendingPathComponent("current.json"))
            // #253: the syllabus is the fourth account data set; with all four saved the action reads 「更新を確認」.
            let syllabus = SyllabusData(schemaVersion: 1, schoolId: 1, departments: [.init(departmentId: "1", openingYear: 2032, subjects: [
                .init(subjectCode: "F001", linkParameter: "subject_code", name: "架空科目A", category: "架空区分",
                      requirement: "架空必修", grades: [1], quarters: ["1Q"], linkYear: 2032)])])
            let syllabusDirectory = base.appendingPathComponent("Syllabus")
            try FileManager.default.createDirectory(at: syllabusDirectory, withIntermediateDirectories: true)
            if ProcessInfo.processInfo.arguments.contains("--syllabus-browser-fixture") {
                // A department is chosen but the syllabus was never downloaded.
                defaults.set("37", forKey: SyllabusLinkPolicy.storageKey)
            } else {
                try JSONEncoder().encode(SavedSyllabus(revision: String(repeating: "S", count: 43), fetchedAt: Date(), data: syllabus.validated()))
                    .write(to: syllabusDirectory.appendingPathComponent("current.json"))
            }
            try Data().write(to: base.appendingPathComponent("fixture-seeded"))
        }
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--schedule-localized-countdown") {
            try FixtureNotificationAcceptance.seedSchoolCountdown(in: base)
        }
        if arguments.contains("--warning-links-preferences-unreadable") {
            defaults.set(Data("{".utf8), forKey: "linkPreferences.v1")
        }
        if arguments.contains("--warning-links-preferences-recoverable") {
            defaults.set(Data(#"{"favoriteIDs":["fictional-link"]}"#.utf8), forKey: "linkPreferences.v1")
        }
        if arguments.contains("--warning-links-cache-unreadable") {
            let store = try LinksStore(root: base.appendingPathComponent("LinksAPI"))
            try Data("{".utf8).write(to: store.file, options: .atomic)
        }
        try SimulatorMappingWarningFixture.prepare(base)
        if arguments.contains("--warning-cancelled-change") {
            let library = try LocalMaterialDatabase.openLibrary(root: schoolMaterials)
            try library.recordFailure(.changes, message: MaterialError.cancelled.localizedDescription, cancelled: true)
        }
        if arguments.contains("--warning-legacy-timetable") {
            let library = try LocalMaterialDatabase.openLibrary(root: schoolMaterials)
            guard var previous = library.state.pdfAnalyses?[MaterialKind.timetable.rawValue] else {
                throw CocoaError(.fileReadUnknown)
            }
            previous.version = 2
            previous.term = nil
            try library.savePDFAnalysis(previous)
        }
        if arguments.contains("--warning-unavailable-class") {
            defaults.set("1_IT", forKey: "timetableSelectedClasses")
            defaults.set("1_IT", forKey: "timetableChangeClasses")
            defaults.set("1-IT", forKey: "changeAnalysisSelectedClass")
        }
        if arguments.contains("--warning-material-parse-failures") {
            let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
            let specials = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
            let parserError = PDFParseError(code: .unsupported, page: 1, stage: .vectorObjects, branch: .b126)
            try library.recordPDFFailure(parserError, kind: .timetable)
            try library.recordParseFailure(ChangeParseError(code: .invalidArchive), defaultYear: period.schoolYear)
            try specials.recordFailure(parserError, kind: .examReturn)
        }
        if arguments.contains("--warning-material-acquisition-failures") {
            let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
            let specials = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
            let problem = AcquisitionProblem(MaterialError.accessExpired)
            try library.recordFailure(.timetable, message: problem.message, problem: problem)
            try specials.recordAcquisitionFailure(kind: .exam, error: MaterialError.accessExpired)
            try specials.recordAcquisitionFailure(kind: .examReturn, error: MaterialError.accessExpired)
        }
        if arguments.contains("--warning-partial-special-store") {
            let specials = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
            try specials.queue.write { db in
                try db.execute(sql: "UPDATE specialSource SET payload = ? WHERE kind = ?",
                               arguments: [Data("{".utf8), SpecialScheduleKind.examReturn.rawValue])
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--updated-changes") {
            let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
            var analysis = library.state.changeAnalysis!
            analysis.records[1].after_subject = "架空変更通知B"
            let data = Data("Synthetic updated XLSX fixture".utf8)
            let staged = library.newStagingURL()
            try data.write(to: staged)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            try library.commit(staged: staged, kind: .changes, source: .init(grant: nil, childName: nil),
                originalName: "fictional.xlsx", byteCount: data.count, digest: digest, modifiedAt: nil)
            analysis.sourceDigest = digest; analysis.parsedAt = Date()
            try library.saveChangeAnalysis(analysis)
        }
        if ProcessInfo.processInfo.arguments.contains("--recovery-preview") { LocalAIFeaturePolicy.setEnabled(true); try SimulatorRecoveryFixture.seed(base) }
        if arguments.contains("--recovery-warning") {
            LocalAIFeaturePolicy.setEnabled(true)
            try SimulatorRecoveryWarningFixture.seed(base)
        }
        if ProcessInfo.processInfo.arguments.contains("--events-cache-corrupt") {
            try SimulatorEventsCacheFixture.seed(base)
        }
        if (ProcessInfo.processInfo.arguments.contains("--countdown-notifications") ||
            ProcessInfo.processInfo.arguments.contains("--countdown-notification-route")),
           ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            let date = SchoolDate.today().addingDays(12)!
            let target = CountdownDates(title: "架空の通知予定", ranges: [.init(start: date, end: date)])
            try CountdownStore(root: base).save(CountdownLibrary(registrations: [
                .init(id: countdownNoticeID, target: .personal(target))
            ]))
        }
        if ProcessInfo.processInfo.arguments.contains("--countdown-notification-route-unreadable") {
            let library = try CountdownStore(root: base).load()
            guard library.registrations.contains(where: { $0.id == countdownNoticeID }) else {
                throw CocoaError(.fileReadUnknown)
            }
            let countdown = base.appendingPathComponent("Countdown.json")
            let original = base.appendingPathComponent("fixture-countdown-before-unreadable-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: countdown, to: original)
            try Data("{".utf8).write(to: countdown, options: .atomic)
            FixtureCITrace.mark("countdown-route-store-unreadable")
        }
        if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices"),
           ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            try SimulatorCountdownEventsFixture.seedSchoolNotices(base)
        }
        if ProcessInfo.processInfo.arguments.contains("--countdown-progress") {
            try SimulatorCountdownEventsFixture.seedProgress(base)
        }
        if ProcessInfo.processInfo.arguments.contains("--countdown-delete-write-failure"),
           ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            try SimulatorCountdownDeletionFixture.seed(base)
        }
        if ProcessInfo.processInfo.arguments.contains("--countdown-reminder-layout"),
           ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            let date = SchoolDate.today().addingDays(12)!
            let target = CountdownDates(title: "架空の通知日設定", ranges: [.init(start: date, end: date)])
            try CountdownStore(root: base).save(CountdownLibrary(
                registrations: [.init(id: countdownNoticeID, target: .personal(target),
                                      preferences: CountdownPreferences(notifications: true))],
                automatic: CountdownAutomatic(enabled: true, preferences: CountdownPreferences(notifications: true))))
        }
        if SimulatorEventsYearFixture.enabled { try SimulatorEventsYearFixture.seed(base) }
        if SimulatorHomeBoundaryFixture.enabled { try SimulatorHomeBoundaryFixture.seed(base) }
        if ProcessInfo.processInfo.arguments.contains("--failed-refresh") {
            let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
            // A refresh can fail before replacing the retained workbook. The
            // exam path reaches analysis of a different download.
            let updated = Data("fictional replacement body".utf8)
            let digest = SHA256.hash(data: updated).map { String(format: "%02x", $0) }.joined()
            try library.recordFailure(.changes, message: "架空の変更ファイル取得エラー")
            let specialStore = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
            let examFile = specialStore.newStagingURL()
            try updated.write(to: examFile)
            try specialStore.saveSelection(staged: examFile, kind: .exam, originalName: "fictional-exam.pdf",
                                          byteCount: updated.count, digest: digest)
            try specialStore.recordFailure(PDFParseError(code: .unsupported, page: 1,
                stage: .vectorObjects, branch: .b126), kind: .exam)
        }
        if FixtureWorkbookPerformance.enabled, ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            try SimulatorChangeRowSkipFixture.seedLarge(base)
        }
        if ProcessInfo.processInfo.arguments.contains("--change-row-skip"),
           ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
            try SimulatorChangeRowSkipFixture.seed(base)
        }
        if SimulatorChangeRowSkipFixture.targetUpgradeEnabled {
            if ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
                try SimulatorChangeRowSkipFixture.seedStoredTargetUpgrade(base, resolving: false)
            } else if ProcessInfo.processInfo.arguments.contains("--change-target-resolved") {
                defaults.set("3_IT", forKey: "timetableSelectedClasses")
                try SimulatorChangeRowSkipFixture.seedStoredTargetUpgrade(base, resolving: true)
            } else if ProcessInfo.processInfo.arguments.contains("--change-target-unaffected") {
                defaults.set("4_IT", forKey: "timetableSelectedClasses")
            }
        }
        if arguments.contains("--change-review-warning-conflict") || arguments.contains("--change-review-warning-save") {
            try SimulatorChangeRowSkipFixture.seedReviewWarnings(base)
        }
        if ProcessInfo.processInfo.arguments.contains("--change-weekday-carryover") {
            if ProcessInfo.processInfo.arguments.contains("--reset-fixture") {
                try SimulatorChangeRowSkipFixture.seedCarryover(base, updated: false)
            } else if ProcessInfo.processInfo.arguments.contains("--change-weekday-carryover-update") {
                try SimulatorChangeRowSkipFixture.seedCarryover(base, updated: true)
            }
        }
        try SimulatorWeekLayoutFixture.seed(base)
        try SimulatorServiceWarningsFixture.seed(base)
        try SimulatorAuxiliaryStoreFixture.prepare(base)
        try SimulatorMaterialWarningFixture.prepareRetention(base, period: period)
        try SimulatorCountdownWarningFixture.prepare(base)
        if arguments.contains("--warning-material-store-unreadable") {
            guard !files.fileExists(atPath: ownedMaterialsBackup.path) else {
                throw CocoaError(.fileWriteFileExists)
            }
            try files.moveItem(at: schoolMaterials, to: ownedMaterialsBackup)
            try Data("fictional-materials-directory-obstruction".utf8).write(to: schoolMaterials)
        } else if files.fileExists(atPath: ownedMaterialsBackup.path) {
            try files.removeItem(at: schoolMaterials)
            try files.moveItem(at: ownedMaterialsBackup, to: schoolMaterials)
        }
    }
}

private struct FixtureCountdownReservationStatus: View {
    let id: UUID
    var control = false
    @ObservedObject private var model = ApplicationData.shared.countdown

    var body: some View {
        let card = model.cards.first { $0.id == id }
        Text(card.flatMap { model.notificationStatuses[$0.noticeTarget] } ?? "予約報告なし")
            .accessibilityIdentifier(control ? "fixture-countdown-control-status" : "fixture-countdown-reservation-status")
            .allowsHitTesting(false)
    }
}

enum FixtureNotificationDelivery {
    // Initialized before seed/update and retained for this process only.
    static let startedAt = Date()
}

/// The seeds and the app open the same material library, and its lock lets only one owner in.
/// Twice in 51789628060 the app could not open the library after a seed with MaterialWorker; the cause
/// is unknown. These marks tell a lock that is still held from another failure.
@MainActor
enum FixtureMaterialLock {
    private static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SchoolMaterialsSQLite", isDirectory: true)
    }
    private static var held: Bool {
        let descriptor = open(root.path + ".lock", O_RDWR)
        guard descriptor >= 0 else { return false }
        defer { _ = close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { return true }
        _ = flock(descriptor, LOCK_UN)
        return false
    }
    static func waitUntilReleased() {
        guard held else { return }
        FixtureCITrace.mark("material-lock-held-after-seed")
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        while held && ProcessInfo.processInfo.systemUptime < deadline { Thread.sleep(forTimeInterval: 0.05) }
        FixtureCITrace.mark(held ? "material-lock-never-released" : "material-lock-released")
    }
    /// Diagnosis only: the case has already failed.
    static func markFailedOpen() {
        guard !held else { FixtureCITrace.mark("material-open-failed-lock-held"); return }
        // Opening creates a missing library, so record what was there first.
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("library.sqlite").path) else {
            FixtureCITrace.mark("material-open-failed-no-database"); return
        }
        let opens = (try? LocalMaterialDatabase.openLibrary(root: root)) != nil
        FixtureCITrace.mark(opens ? "material-open-failed-once" : "material-open-failed-again")
    }
}

// Independent of AX: fixed lifecycle labels only, never school/user content.
// This file belongs to the disposable fictional simulator app container.
enum FixtureLaunchDiagnostics {
    private static let writeLock = NSLock()
    static func recordAIChange(_ requested: Bool, phase: String) {
        guard ProcessInfo.processInfo.arguments.contains("--ai-feature-probe"),
              phase == "before" || phase == "after" else { return }
        append("TAKUPOKE_AI_SWITCH pid=\(ProcessInfo.processInfo.processIdentifier) time=\(Date().timeIntervalSince1970) phase=\(phase) requested=\(requested ? 1 : 0) stored=\(LocalAIFeaturePolicy.enabled ? 1 : 0)\n")
    }
    static func record(_ stage: String) {
        let allowed: Set<String> = ["init-enter", "seed-enter", "seed-complete", "scene-construction",
            "content-appeared", "root-task-enter", "application-ready", "fixture-ready", "fixture-ready-timeout",
            "notification-settings-enter", "notification-settings-complete", "notification-settings-cancelled",
            "notification-settings-not-requested",
            "notification-on-binding", "notification-off-binding",
            "notification-native-request", "notification-native-callback",
            "notification-auth-request", "notification-auth-callback", "notification-auth-returned",
            "notification-auth-error", "notification-auth-granted", "notification-auth-denied",
            "browser-prewarm-requested", "browser-controller-created", "browser-load-success", "browser-load-failure", "browser-finish-received",
            "retention-recovery-action", "retention-dialog-on", "retention-dialog-off",
            "year-input-observer-installed", "year-edit-began", "year-edit-ended", "year-edit-changed",
            "year-keyboard-will-show", "year-keyboard-did-show", "year-keyboard-will-hide", "year-keyboard-did-hide"]
        guard allowed.contains(stage) else { return }
        FixtureCITrace.mark(stage)
        let line = "TAKUPOKE_LIFECYCLE pid=\(ProcessInfo.processInfo.processIdentifier) time=\(Date().timeIntervalSince1970) stage=\(stage)\n"
        append(line)
    }
    static func recordInput(_ phase:String,point:CGPoint,views:String,gestures:String,native:String,
                            timing:(TimeInterval,TimeInterval,String)? = nil) {
        guard ["began","ended","cancelled"].contains(phase),point.x.isFinite,point.y.isFinite else { return }
        let x=String(format:"%.2f",Double(point.x)),y=String(format:"%.2f",Double(point.y))
        append("TAKUPOKE_INPUT pid=\(ProcessInfo.processInfo.processIdentifier) time=\(Date().timeIntervalSince1970) phase=\(phase) x=\(x) y=\(y) views=\(views) gestures=\(gestures) native=\(native)\n")
        if let (touch,event,presses) = timing, touch.isFinite, event.isFinite, touch >= 0, event >= 0 {
            let touchTime=String(format:"%.6f",touch),eventTime=String(format:"%.6f",event)
            append("TAKUPOKE_PRESS pid=\(ProcessInfo.processInfo.processIdentifier) time=\(Date().timeIntervalSince1970) phase=\(phase) touchTime=\(touchTime) eventTime=\(eventTime) recognizers=\(presses)\n")
        }
    }
    private static func append(_ line: String) {
        writeLock.lock()
        defer { writeLock.unlock() }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("takupoke-fictional-launch-owned.log")
        do {
            if !FileManager.default.fileExists(atPath: url.path) {
                try Data().write(to: url, options: .withoutOverwriting)
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))
        } catch { print("TAKUPOKE_LIFECYCLE recording-unavailable") }
    }
}


enum SimulatorRetentionFixture {
    private static var base: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
    static func prepare() throws {
        guard ProcessInfo.processInfo.arguments.contains("--retention-corrupt") else { return }
        let manager = FileManager.default
        for name in ["NameMappings/fixture-retention-old", "SchoolEventsAPI/fixture-retention-public", "fixture-retention-original"] {
            let url = base.appendingPathComponent(name)
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("fictional retained bytes".utf8).write(to: url)
        }
        let staleProof = base.appendingPathComponent("school-data-period-proof.json")
        if manager.fileExists(atPath: staleProof.path) { try manager.removeItem(at: staleProof) }
        try Data("{fictional invalid period marker".utf8).write(to: base.appendingPathComponent("school-data-period.json"))
    }
    private static var archivedPrivateFile: URL? {
        let root = base.appendingPathComponent("SchoolDataUnverifiedPeriod", isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil))?.first {
            (try? Data(contentsOf: $0.appendingPathComponent("NameMappings/fixture-retention-old"))) == Data("fictional retained bytes".utf8)
        }?.appendingPathComponent("NameMappings/fixture-retention-old")
    }
    static var proof: String {
        let manager = FileManager.default
        let old = manager.fileExists(atPath: base.appendingPathComponent("NameMappings/fixture-retention-old").path)
        let current = (try? SchoolDataRetention(root: base).installedPeriod()) == SchoolDataPeriod.current()
        let prefs = UserDefaults.standard.string(forKey: "timetableSelectedClasses") == "3_IT"
        let publicOK = (try? Data(contentsOf: base.appendingPathComponent("SchoolEventsAPI/fixture-retention-public"))) == Data("fictional retained bytes".utf8)
        let originalOK = (try? Data(contentsOf: base.appendingPathComponent("fixture-retention-original"))) == Data("fictional retained bytes".utf8)
        return "marker=\(current ? 1 : 0);old=\(old ? 1 : 0);prefs=\(prefs ? 1 : 0);public=\(publicOK ? 1 : 0);original=\(originalOK ? 1 : 0);archive=\(archivedPrivateFile == nil ? 0 : 1)"
    }
    static var fingerprints: String {
        ["school-data-period.json", "NameMappings/fixture-retention-old",
         "SchoolEventsAPI/fixture-retention-public", "fixture-retention-original"].map { path in
            let file = path == "NameMappings/fixture-retention-old" ? archivedPrivateFile ?? base.appendingPathComponent(path) : base.appendingPathComponent(path)
            guard let bytes = try? Data(contentsOf: file) else { return "missing" }
            return SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
        }.joined(separator:";")
    }
}

@MainActor
final class SimulatorRetentionObservation:ObservableObject {
    struct Sample:Equatable { let proof:String;let fingerprints:String;let closes:Int }
    static let shared=SimulatorRetentionObservation()
    @Published private(set) var sample=Sample(proof:SimulatorRetentionFixture.proof,
        fingerprints:SimulatorRetentionFixture.fingerprints,closes:0)
    func capture(closed:Bool=false) {
        let fresh=Sample(proof:SimulatorRetentionFixture.proof,fingerprints:SimulatorRetentionFixture.fingerprints,
            closes:sample.closes+(closed ? 1:0))
        if fresh != sample { sample=fresh }
    }
}

struct SimulatorRetentionProofView:View {
    @ObservedObject private var observation=SimulatorRetentionObservation.shared
    var body:some View {
        VStack {
            Text(observation.sample.proof).accessibilityIdentifier("fixture-retention-proof")
            Text(observation.sample.fingerprints).accessibilityIdentifier("fixture-retention-bytes")
            Text(String(observation.sample.closes)).accessibilityIdentifier("fixture-retention-closes")
        }.font(.system(size:1)).allowsHitTesting(false)
    }
}


// QA-only fixed notifications; never edits text, focus, or keyboard state.
@MainActor
private final class FixtureYearInputObservation: NSObject {
    static let shared = FixtureYearInputObservation()
    private var installed = false
    private var records = 0
    private let stages: [Notification.Name: String] = [
        UITextField.textDidBeginEditingNotification: "year-edit-began",
        UITextField.textDidEndEditingNotification: "year-edit-ended",
        UITextField.textDidChangeNotification: "year-edit-changed",
        UITextView.textDidBeginEditingNotification: "year-edit-began",
        UITextView.textDidEndEditingNotification: "year-edit-ended",
        UITextView.textDidChangeNotification: "year-edit-changed",
        UIResponder.keyboardWillShowNotification: "year-keyboard-will-show",
        UIResponder.keyboardDidShowNotification: "year-keyboard-did-show",
        UIResponder.keyboardWillHideNotification: "year-keyboard-will-hide",
        UIResponder.keyboardDidHideNotification: "year-keyboard-did-hide",
    ]
    func install() {
        guard ProcessInfo.processInfo.arguments.contains("--fixture-year-input-trace"), !installed else { return }
        installed = true
        for name in stages.keys {
            NotificationCenter.default.addObserver(self, selector: #selector(observed(_:)), name: name, object: nil)
        }
        FixtureLaunchDiagnostics.record("year-input-observer-installed")
    }
    @objc private func observed(_ notification: Notification) {
        guard records < 32, let stage = stages[notification.name] else { return }
        records += 1
        // Fixed labels only: never read text, userInfo, focus or keyboard frames.
        FixtureLaunchDiagnostics.record(stage)
    }
}

// QA-only observer: preserves the original event path and never adds a gesture.
@MainActor
private enum FixtureInputDelivery {
    private static var installed=false,records=0
    static func install() {
        guard ProcessInfo.processInfo.arguments.contains("--fixture-input-trace"),!installed,
              let original=class_getInstanceMethod(UIWindow.self,#selector(UIWindow.sendEvent(_:))),
              let observer=class_getInstanceMethod(UIWindow.self,#selector(UIWindow.fixtureObservedSendEvent(_:))) else { return }
        method_exchangeImplementations(original,observer)
        installed=true
    }
    private static func state(_ control:UISwitch) -> String {
        "\(control.isOn ? 1:0):\(control.isTracking ? 1:0):\(control.isTouchInside ? 1:0)"
    }
    static func observe(_ event:UIEvent,deliver:()->Void) {
        guard records<128,event.type == .touches else { deliver();return }
        var pending:[(String,CGPoint,String,String,UISwitch?,String,(TimeInterval,TimeInterval,String)?)]=[]
        for touch in event.allTouches ?? [] {
            guard records<128,let window=touch.window else { continue }
            let phase:String
            switch touch.phase {
            case .began:phase="began"
            case .ended:phase="ended"
            case .cancelled:phase="cancelled"
            default:continue
            }
            var view=touch.view,names:[String]=[],control:UISwitch?
            let allowed="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_."
            while let current=view,names.count<4 {
                let name=String(reflecting:type(of:current)).filter { allowed.contains($0) }
                names.append(String(name.prefix(40)))
                if let actual=current as? UISwitch { control=actual }
                view=current.superview
            }
            guard !names.isEmpty else { continue }
            // Read-only recognizer metadata: no labels, targets or user content.
            // Observe before UIKit's original path; never change recognizer state.
            let gestures:String=(touch.gestureRecognizers ?? []).prefix(6).map { recognizer -> String in
                let name=String(reflecting:type(of:recognizer)).filter { allowed.contains($0) }
                let kind=String(name.split(separator:".").last ?? "Unknown")
                    .replacingOccurrences(of:"GestureRecognizer",with:"")
                return "\(String(kind.prefix(16))):\(recognizer.state.rawValue):\(recognizer.cancelsTouchesInView ? 1:0):\(recognizer.delaysTouchesBegan ? 1:0):\(recognizer.delaysTouchesEnded ? 1:0)"
            }.joined(separator:",")
            var timing:(TimeInterval,TimeInterval,String)?
            if ProcessInfo.processInfo.arguments.contains("--fixture-link-press-trace") {
                let presses=(touch.gestureRecognizers ?? []).prefix(6).compactMap { recognizer -> String? in
                    guard let press=recognizer as? UILongPressGestureRecognizer else { return nil }
                    let duration=press.minimumPressDuration,movement=Double(press.allowableMovement)
                    guard duration.isFinite,movement.isFinite,(0...60).contains(duration),
                          (0...1000).contains(movement),(0...10).contains(press.numberOfTapsRequired),
                          (0...10).contains(press.numberOfTouchesRequired) else { return nil }
                    return "\(press.state.rawValue):\(Int(duration*1000)):\(Int(movement*1000)):\(press.numberOfTapsRequired):\(press.numberOfTouchesRequired)"
                }.joined(separator:",")
                timing=(touch.timestamp,event.timestamp,presses.isEmpty ? "none":presses)
            }
            records+=1
            pending.append((phase,touch.location(in:window),names.joined(separator:","),
                gestures.isEmpty ? "none":gestures,control,control.map(state) ?? "none",timing))
        }
        deliver()
        for (phase,point,views,gestures,control,before,timing) in pending {
            let native=control.map { before + "/" + state($0) } ?? "none"
            FixtureLaunchDiagnostics.recordInput(phase,point:point,views:views,gestures:gestures,native:native,timing:timing)
        }
    }
}

private extension UIWindow {
    @objc func fixtureObservedSendEvent(_ event:UIEvent) {
        FixtureInputDelivery.observe(event) {
            // Exchanged implementation: invokes UIKit's original sendEvent once.
            fixtureObservedSendEvent(event)
        }
    }
}
