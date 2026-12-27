"""Build the real app UI with synthetic local stores in an isolated project."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from picker_test_project import generate as generate_picker
from recovery_warning_fixture import instrument as instrument_recovery_warning_fixture
from ui_test_manifest import CHECK_SOURCES, FIXTURE_SOURCES, PERFORMANCE_PROBE_GROUPS

WEEK_MOTION_INSERTIONS = (
    ('            if let scroll, let week { progress?.motion.register(scroll, week: week, probe: self) }',
     '\n            if let week { FixtureWeekMotionRecorder.shared.register(week: week.iso8601, body: self) }'),
    ('                inputGeneration = motion.inputGeneration',
     '\n                FixtureWeekMotionRecorder.shared.began(body: self)'
     '\n                FixtureWeekSequenceRecorder.shared.observe("contact", week: week, phase: motion.reservedHeight == nil ? "settled" : "height")'),
    ('                let distance = pull?.distance(for: translation) ?? 0',
     '\n                FixtureWeekMotionRecorder.shared.released(body: self)'
     '\n                FixtureWeekSequenceRecorder.shared.observe("release", week: week, phase: motion.reservedHeight == nil ? "settled" : "height")'),
    ('        deferredReleases.append(release)',
     '\n        FixtureWeekSequenceRecorder.shared.observe("release", week: release.week, phase: transition == nil ? "pending" : "slide")'),
    ('            case .failed, .cancelled:', '\n                FixtureWeekMotionRecorder.shared.cancelBadgeCapture()'),
    ('            let windowVisible = scroll.convert(visible.offsetBy(dx: scroll.bounds.minX, dy: scroll.bounds.minY), to: window)',
     '\n            FixtureWeekMotionRecorder.shared.visible = windowVisible'),
    ('        let minimum = -scroll.adjustedContentInset.left',
     '\n        FixtureWeekMotionRecorder.shared.begin(source: week.iso8601, target: destination.iso8601)'),
    ('        case .pending(let build):', '\n            FixtureWeekMotionRecorder.shared.recordWeekContentBuild()'),
    ('    private func settle(id: UUID) {', '\n        FixtureWeekMotionRecorder.shared.arrived()'),
    ('    private func promote(_ value: Transition) {',
     '\n        FixtureWeekMotionRecorder.shared.checkpoint("promotion-begin")'),
    ('            arrive?(value.source, value.destination)',
     '\n            FixtureWeekMotionRecorder.shared.checkpoint("arrival-callback-returned")'),
    ('            releaseHeldScroll()',
     '\n            FixtureWeekMotionRecorder.shared.checkpoint("scroll-restored")'
     '\n            if heightAdjustment != nil { FixtureWeekSequenceRecorder.shared.signalHeightWindow() }'),
    ('    private func configure(_ revisions: [SchoolDate: [String]]) {',
     '\n        FixtureWeekMotionRecorder.shared.checkpoint("configuration-begin")'),
    ('        motion.resetNeighborScrolls(selected: selection.date)\n        motion.scheduleQueuedMove()',
     '\n        FixtureWeekMotionRecorder.shared.checkpoint("configuration-end")'),
    ('            selection = value.destination',
     '\n            FixtureWeekSequenceRecorder.shared.observe("arrival", week: value.source, target: value.destination)'),
    ('            motion.setTransitionTouch(active: true, week: week)',
     '\n            FixtureWeekSequenceRecorder.shared.observe("contact", week: week, phase: motion.transition == nil ? "pending" : "slide", deferred: start == nil)'),
    ('    private func finishHeight(reserving height: CGFloat? = nil) {',
     '\n        FixtureWeekMotionRecorder.shared.finished()'
     '\n        FixtureWeekSequenceRecorder.shared.observe("settled", week: selection)'),
    ('        .clipped()', '\n        .background {\n            if ProcessInfo.processInfo.arguments.contains("--week-motion-probe") {\n                FixtureWeekRowBounds()\n            }\n        }'),
    ('        .glassEffect(.regular, in: .rect(cornerRadius: 14))',
     '\n        .modifier(FixtureWeekBadgeCapture(ready: ready))'),
)


def instrument_week_motion(text):
    for marker, insertion in WEEK_MOTION_INSERTIONS:
        assert text.count(marker) == 1, 'Week motion observation insertion point missing: ' + marker
        text = text.replace(marker, marker + insertion)
    return text


def add_swift_sources(project, target, paths, prefix):
    objects = project['objects']
    phases = [objects[key] for key in objects[target]['buildPhases']
              if objects[key]['isa'] == 'PBXSourcesBuildPhase']
    if len(phases) != 1:
        raise ValueError('Expected one Swift sources phase for the selected target')
    group = objects[objects[project['rootObject']]['mainGroup']]
    for index, path in enumerate(paths, start=1):
        reference = f'{prefix}0{index:021X}'
        build_file = f'{prefix}1{index:021X}'
        if reference in objects or build_file in objects:
            raise ValueError('Duplicate generated Swift source identifier')
        objects[reference] = dict(isa='PBXFileReference', lastKnownFileType='sourcecode.swift',
                                  path=str(path), sourceTree='<absolute>')
        objects[build_file] = dict(isa='PBXBuildFile', fileRef=reference)
        phases[0]['files'].append(build_file)
        group['children'].append(reference)

RETENTION_RECOVERY_TRACE = '''        .onChange(of: application.recoveredRetention) { _, result in
            if result != nil { SimulatorRetentionObservation.shared.capture() }
        }
'''


def instrument_retention_recovery(text):
    observer = '        .onChange(of: dataReady) { ready in'
    assert text.count(observer) == 1, 'Retention observation insertion point missing'
    return text.replace(observer, RETENTION_RECOVERY_TRACE + observer)


def instrument_widget_snapshot(filename, text):
    """The UI-test app has no App Group. With --widget-snapshot a private folder stands in for it,
    so the production capture, background build and file write run; other tests are unchanged."""
    replacements = {
        'WidgetSnapshot.swift': (
            '    static var url: URL? {\n',
            '    static var url: URL? {\n        if let fixture = FixtureWidgetSnapshot.url { return fixture }\n        return '),
        'WidgetSnapshotBuilder.swift': (
            '                return input.build()\n',
            '                return FixtureWidgetSnapshot.observe { input.build() }\n'),
    }
    if filename not in replacements:
        return text
    marker, replacement = replacements[filename]
    assert text.count(marker) == 1, 'Widget snapshot fixture insertion point missing: ' + filename
    if filename == 'WidgetSnapshot.swift':
        body = marker + '        FileManager.default.containerURL('
        assert text.count(body) == 1, 'Widget snapshot container insertion point missing'
        return text.replace(body, replacement + 'FileManager.default.containerURL(')
    return text.replace(marker, replacement)


def instrument_events_cache(text):
    marker = '    func refreshAtStartup() {'
    assert text.count(marker) == 1, 'Events cache fixture insertion point missing'
    return text.replace(marker, marker + '''
        if ProcessInfo.processInfo.arguments.contains("--events-cache-corrupt") ||
            ProcessInfo.processInfo.arguments.contains("--events-cache-probe") ||
            SimulatorEventsYearFixture.enabled {
            loadIfNeeded()
            return
        }
''')

def rewrite_network_urls(text):
    # These are XML identifiers, never network destinations. Keep the real XLSX
    # namespace checks while the fixture URLProtocol still denies all network I/O.
    namespaces = {
        'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
        'http://schemas.openxmlformats.org/package/2006/relationships',
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
    }
    # A scheme named in a sentence (「https://」で始まる…) has no host and stays as it is.
    return re.sub(r'https?://(?=[\w\[$\\%])[^"\s)]+',
                  lambda match: match[0] if match[0] in namespaces else 'https://fixture.example.test', text)

# Read the exact pre-index sources for the opt-in comparison. The runner
# still builds the current app, selected views and fixture around those rules.
MAPPING_BASELINE = "b4dbd647a037effebcfb253c6423bc0ed92ada9e"
MAPPING_BASELINE_FILES = {"MappingRules.swift", "MappingRules+Changes.swift", "MappingPackage.swift"}


def instrument_performance_probe(filename, text, probe_case):
    if probe_case not in PERFORMANCE_PROBE_GROUPS:
        return text
    replacements = {
        "ChangeWorkbookEditorView.swift": (
            (
                """            let worker = Task.detached(priority: .userInitiated) {
                try ChangeWorkbookVerification.evaluate(snapshot, edits: requested.edits, year: year,
                                                        check: { try Task.checkCancellation() })
            }""",
                """            let worker = Task.detached(priority: .userInitiated) {
                guard FixtureWorkbookPerformance.enabled else {
                    return try ChangeWorkbookVerification.evaluate(snapshot, edits: requested.edits, year: year,
                                                                   check: { try Task.checkCancellation() })
                }
                let probe = FixtureWorkbookPerformance(rowCount: snapshot.table.rows.count,
                                                       headers: requested.headers, edits: requested.edits)
                return try ChangeWorkbookVerification.evaluate(snapshot, edits: requested.edits, year: year, check: {
                    try Task.checkCancellation()
                    try probe.checkpoint()
                })
            }""",
            ),
            (
                ".interactiveDismissDisabled(model.busy)",
                """.interactiveDismissDisabled(model.busy)
        .overlay(alignment: .topLeading) {
            if FixtureWorkbookPerformance.enabled { FixturePerformanceLabels(scope: "editor-") }
        }""",
            ),
            (
                "verifiedInput = requested",
                """verifiedInput = requested
            FixtureWorkbookPerformance.applied(rows: snapshot.table.rows.count, headers: requested.headers,
                                               edits: requested.edits,
                                               viable: result.viable, issues: result.issues.count)""",
            ),
            (
                """text: headerText(column))
                                .textFieldStyle(.roundedBorder)""",
                r"""text: headerText(column))
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("fixture-workbook-header-\(column)")""",
            ),
            (
                "edits[row, default: ChangeRowEdit()].values[column] = value",
                """FixtureWorkbookPerformance.changed(column: column, value: value)
                            edits[row, default: ChangeRowEdit()].values[column] = value""",
            ),
            (
                'Button("閉じる") { dismiss() }',
                'Button("閉じる") { FixtureWorkbookPerformance.dismissed(); dismiss() }',
            ),
        ),
        "ServiceStatus.swift": (
            (
                "static func decode(_ data: Data) throws -> Self {",
                """static func decode(_ data: Data, probeAtEntry: () -> Void = {}) throws -> Self {
        probeAtEntry()""",
            ),
        ),
        "ServiceStatusModel.swift": (
            (
                "try ServiceStatusSnapshot.decode(bytes)",
                "try FixtureServiceStatusPerformance.decode(bytes, using: ServiceStatusSnapshot.decode(_:probeAtEntry:))",
            ),
            (
                "self.cache.accept(snapshot, etag: etag, at: Date())",
                """self.cache.accept(snapshot, etag: etag, at: Date())
                    FixtureServiceStatusPerformance.applied(snapshot)""",
            ),
            (
                "if self.requestID == id { self.request = nil; self.requestID = nil; self.checking = false }",
                """if self.requestID == id { self.request = nil; self.requestID = nil; self.checking = false }
                FixtureServiceStatusPerformance.finished()""",
            ),
        ),
        "MappingModel.swift": (
            ("current = try store.load()", "current = try FixtureMappingPerformance.load { try store.load() }"),
        ),
        "TimetableView+Grid.swift": (
            (
                "private func weekPage(on week: SchoolDate) -> some View {",
                """private func weekPage(on week: SchoolDate) -> some View {
        let fixtureStart = FixtureMappingPerformance.weekStarted()""",
            ),
            (
                "let rowHeights = gridRowHeights(columns, days: days)",
                """let rowHeights = gridRowHeights(columns, days: days)
        FixtureMappingPerformance.weekPrepared(fixtureStart, selected: week == weekStart, days: days.count)""",
            ),
            (
                ".modifier(WeekGridAccessibility(week: week, selection: weekSelection,",
                """.onGeometryChange(for: CGSize?.self) { proxy in
            FixtureMappingPerformance.enabled ? proxy.size : nil
        } action: { size in
            if let size { FixtureMappingPerformance.weekLaidOut(size, selected: week == weekStart) }
        }
        .modifier(WeekGridAccessibility(week: week, selection: weekSelection,""",
            ),
        ),
    }
    for marker, replacement in replacements.get(filename, ()):
        assert text.count(marker) == 1, f"Performance probe boundary missing: {filename}: {marker}"
        text = text.replace(marker, replacement)
    return text


def instrument_service_status_endpoint(text):
    marker = 'nonisolated static let endpoint = URL(string: "https://fixture.example.test")!'
    functional = 'URL(string: service == .api ? "https://fixture.example.test" : "https://fixture.example.test")!'
    assert text.count(marker) == 1, 'Service status fixture endpoint insertion point missing or duplicated'
    assert text.count(functional) == 1, 'Functional status fixture endpoints missing or duplicated'
    return text.replace(marker, marker + '.appendingPathComponent("service-status")').replace(
        functional, 'URL(string: service == .api ? "https://fixture.example.test/api-functional-status" : '
        '"https://fixture.example.test/auth-functional-status")!')


# #260: iOS 26 in English closes one day's details without opening the next. These marks show which path ran.
STATUS_DAY_TRACES = (
    ('        if let day = history.first(where: { $0.id == id }) { toggle(day) } else { select(nil) }\n',
     '        FixtureCITrace.mark("status-day-tap-\\(id ?? "none")-x-\\(max(0, Int(point.x)))-y-\\(max(0, Int(point.y)))")\n', 'before'),
    ('.onTapGesture { ', 'FixtureCITrace.mark("status-day-row-tapped"); ', 'after'),
    ('        .onHover { inside in\n',
     '            FixtureCITrace.mark("status-day-hover-\\(day.id)-\\(inside)")\n', 'after'),
    ('set: { ', 'FixtureCITrace.mark("status-day-binding-\\(day.id)-\\($0)"); ', 'after'),
    ('        .onDisappear { ', 'FixtureCITrace.mark("status-day-screen-gone"); ', 'after'),
    ('            if let day = nextDay, !ids.contains(day.id) { nextDay = nil }\n',
     '            FixtureCITrace.mark("status-day-history-\\(ids.count)-keeps-next-\\(nextDay.map { ids.contains($0.id) } ?? true)")\n', 'before'),
    ('        guard let day = nextDay else { return }\n',
     '        FixtureCITrace.mark("status-day-wait-\\(day.id)-shown-\\(historyRow.showsPopover)")\n', 'after'),
    ('50_000_000) } catch { ', 'FixtureCITrace.mark("status-day-wait-cancelled-\\(day.id)"); ', 'after'),
    ('        nextDay = day\n        selectedDay = nil\n',
     '        FixtureCITrace.mark("status-day-queued-\\(day?.id ?? "none")-open-\\(selectedDay?.id ?? "none")")\n', 'before'),
    ('        selectedDay = day\n', '        FixtureCITrace.mark("status-day-opened-\\(day.id)")\n', 'after'),
    ('            guard let controller, controller.presentingViewController != nil else { return }\n',
     '            FixtureCITrace.mark("status-day-popover-cell-\\(cell != nil)-cell-window-\\(cell?.window != nil)-presented-\\(controller?.presentingViewController != nil)")\n',
     'before'),
)

def instrument_status_days(text):
    for marker, trace, place in STATUS_DAY_TRACES:
        assert text.count(marker) == 1, 'Status day trace insertion point missing: ' + marker.strip()
        text = text.replace(marker, trace + marker if place == 'before' else marker + trace)
    return text


TIMETABLE_DATE_SITES = {
    'TimetableView.swift': (
        '    @State private var selectedWeek = TimetableWeekSelection(date: SchoolDate.today().displayWeekStart)\n',
        '    @State var navigationHalfAnchor = SchoolDate.today()\n',
        '    @State var today = SchoolDate.today()\n',
    ),
    'TimetableView+Navigation.swift': (
        '        let current = SchoolDate.today()\n',
        '        today = SchoolDate.today()\n',
    ),
}


def instrument_timetable_date(text, filename):
    fixture = (
        '((SimulatorWeekLayoutFixture.enabled || SimulatorWeekLayoutFixture.multiSourceEvidence) ? SimulatorWeekLayoutFixture.monday : '
        'SimulatorChangeRowSkipFixture.targetUpgradeEnabled ? SimulatorChangeRowSkipFixture.targetUpgradeDay : '
        'SimulatorAuxiliaryStoreFixture.fixedDayEnabled ? SimulatorAuxiliaryStoreFixture.day : '
        'SimulatorEventsYearFixture.enabled ? SimulatorEventsYearFixture.day : '
        '((ProcessInfo.processInfo.arguments.contains("--selection-snapshot") || '
        'ProcessInfo.processInfo.arguments.contains("--comparison")) ? SimulatorSelectionFixture.day : SchoolDate.today()))'
    )
    call = 'SchoolDate.today()'
    sites = TIMETABLE_DATE_SITES[filename]
    assert text.count(call) == len(sites), f'Unexpected timetable date sites in {filename}'
    lines = text.splitlines(keepends=True)
    for site in sites:
        assert lines.count(site) == 1, f'Timetable date insertion point missing in {filename}: {site.strip()}'
        lines[lines.index(site)] = site.replace(call, fixture)
    return ''.join(lines)


BROWSER_COVER = '''                SafariLinkView(url: page.url) { safariPage = nil }
                    .ignoresSafeArea()
'''
BROWSER_COVER_TRACE = '''                    .onAppear {
                        if ProcessInfo.processInfo.arguments.contains("--loopback-browser-fixture") {
                            FixtureCITrace.mark("browser-cover-appeared")
                        }
                    }
                    .onDisappear {
                        if ProcessInfo.processInfo.arguments.contains("--loopback-browser-fixture") {
                            FixtureCITrace.mark("browser-cover-disappeared")
                        }
                    }
'''

def instrument_browser_cover(text):
    assert text.count(BROWSER_COVER) == 1, 'Native Safari cover insertion point missing'
    return text.replace(BROWSER_COVER, BROWSER_COVER + BROWSER_COVER_TRACE)

BROWSER_WINDOW_OBSERVATION = '''    @MainActor
    private static func observeFixtureBrowserWindow(_ controller: SFSafariViewController) {
        Task { @MainActor [weak controller] in
            for _ in 0..<60 {
                if controller == nil {
                    FixtureCITrace.mark("browser-controller-released-before-attachment")
                    return
                }
                if controller?.viewIfLoaded?.window != nil {
                    FixtureCITrace.mark("browser-controller-window-attached")
                    return
                }
                do { try await Task.sleep(for:.milliseconds(500)) } catch { return }
            }
            FixtureCITrace.mark("browser-controller-window-unconfirmed")
        }
    }
'''

def instrument_browser_fixture(text):
    marker = '        let controller = SFSafariViewController(url: url)'
    assert text.count(marker) == 1, 'Native Safari network boundary insertion point missing'
    factory = '    func makeUIViewController(context: Context) -> SFSafariViewController {'
    assert text.count(factory) == 1, 'Browser fixture factory insertion point missing'
    text = text.replace(factory, '''    @MainActor
    static func fixtureBrowserURL() -> URL? {
        guard ProcessInfo.processInfo.arguments.contains("--loopback-browser-fixture") else { return nil }
        guard let raw = ProcessInfo.processInfo.environment["TKPK_BROWSER_FIXTURE_URL"],
              let local = URL(string: raw), local.scheme == "http", local.host == "127.0.0.1",
              local.port.map({ (1...65535).contains($0) }) == true,
              local.user == nil, local.password == nil, local.path == "/fictional-link",
              local.query == nil, local.fragment == nil else {
            preconditionFailure("The browser fixture requires its owned loopback input")
        }
        return local
    }

''' + BROWSER_WINDOW_OBSERVATION + '\n' + factory)
    text = text.replace(marker, '''        let local = Self.fixtureBrowserURL()
        if local != nil {
            let syllabusList = ProcessInfo.processInfo.arguments.contains("--syllabus-browser-fixture") &&
                url.scheme == "https" && url.host == "syllabus.kosen-k.go.jp" && url.path == "/Pages/PublicSubjects"
            precondition(url.absoluteString == "https://fixture.example.test" || syllabusList,
                         "The browser fixture requires its original fictional input")
        }
        let controller = SFSafariViewController(url: local ?? url)
        FixtureLaunchDiagnostics.record("browser-controller-created")
        if local != nil { Self.observeFixtureBrowserWindow(controller) }''')
    delegate = '    final class Coordinator: NSObject, SFSafariViewControllerDelegate {\n'
    assert text.count(delegate) == 1, 'Native Safari delegate observation insertion point missing'
    finished = '        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {\n'
    assert text.count(finished) == 1, 'Native Safari finish delegate insertion point missing'
    text = text.replace(finished, finished + '            FixtureLaunchDiagnostics.record("browser-finish-received")\n')
    return text.replace(delegate, delegate + '''        func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad success: Bool) {
            FixtureLaunchDiagnostics.record(success ? "browser-load-success" : "browser-load-failure")
        }
''')

NATIVE_OCR_DIAGNOSTIC = r'''
                    if ProcessInfo.processInfo.arguments.contains("--recovery-ocr-probe") {
                        let captured = lines.last?.candidates.first
                        let detail = captured.map {
                            let text = $0.text
                            let confidence = String($0.confidence)
                            let candidateBox = String(describing: $0.lineRange)
                            let observationBox = String(describing: $0.observationRange)
                            return "\(text) confidence=\(confidence) candidateBox=\(candidateBox) observationBox=\(observationBox)"
                        } ?? "no-top1"
                        let previous = UserDefaults.standard.stringArray(forKey: "fixture.nativeOCRCandidates") ?? []
                        UserDefaults.standard.set(previous + [detail], forKey: "fixture.nativeOCRCandidates")
                        if let probe = captured {
                            UserDefaults.standard.set(probe.text, forKey: "fixture.nativeOCRText")
                            UserDefaults.standard.set(probe.confidence, forKey: "fixture.nativeOCRConfidence")
                        }
                        print("SYNTHETIC_NATIVE_OCR " + detail)
                    }
'''

def instrument_native_ocr(text):
    # Record only the captured page-level top1 after unchanged top-five capture.
    # Hierarchy cell lines are separate observations and never duplicate this log.
    marker = '                lines.append(try captureLine(line, order: lines.count, hierarchy: false))'
    assert text.count(marker) == 1, 'Native OCR probe insertion point missing'
    return text.replace(marker, marker + NATIVE_OCR_DIAGNOSTIC)

AI_SWITCH_BEFORE = 'FixtureLaunchDiagnostics.recordAIChange($0, phase: "before"); '
AI_SWITCH_AFTER = '; FixtureLaunchDiagnostics.recordAIChange($0, phase: "after")'

def instrument_ai_switch(text):
    # Observe the unchanged production setter only in the disposable app copy.
    marker = 'useAiFeatures = $0; LocalAIFeaturePolicy.setEnabled($0)'
    assert text.count(marker) == 1, 'AI switch setter diagnostic insertion point missing'
    return text.replace(marker, AI_SWITCH_BEFORE + marker + AI_SWITCH_AFTER)

NOTIFICATION_BINDING_TRACE = ('FixtureLaunchDiagnostics.record(value ? '
                              '"notification-on-binding" : "notification-off-binding"); ')

def instrument_notification_switch(text):
    marker = 'set: { value in\n                    Task {'
    assert text.count(marker) == 2, 'Notification switch binding insertion points missing'
    return text.replace(marker, marker.replace('Task {', NOTIFICATION_BINDING_TRACE + 'Task {'))

NOTIFICATION_PERMISSION_BEGIN = (
    '        let fixturePermissionRead = FixtureNotificationAuthorization.shared.begin()\n')
NOTIFICATION_PERMISSION_READ = '        let settings = await readCurrentNotificationSettings()\n'
NOTIFICATION_PERMISSION_READ_ORIGINAL = '        _ = await readCurrentNotificationSettings()\n'
NOTIFICATION_PERMISSION_END = (
    '        FixtureNotificationAuthorization.shared.complete(fixturePermissionRead,\n'
    '            authorization: settings?.authorizationStatus.rawValue, cancelled: Task.isCancelled)\n')

NOTIFICATION_NATIVE_REQUEST = '            FixtureLaunchDiagnostics.record("notification-native-request")\n'
NOTIFICATION_NATIVE_CALLBACK = '                FixtureLaunchDiagnostics.record("notification-native-callback")\n'
NOTIFICATION_AUTH_REQUEST = '            FixtureLaunchDiagnostics.record("notification-auth-request")\n'
NOTIFICATION_AUTH_CALLBACK = (
    '                FixtureLaunchDiagnostics.record("notification-auth-callback")\n'
    '                FixtureLaunchDiagnostics.record(error != nil ? "notification-auth-error" :\n'
    '                    (granted ? "notification-auth-granted" : "notification-auth-denied"))\n')
NOTIFICATION_AUTH_RETURNED = '            FixtureLaunchDiagnostics.record("notification-auth-returned")\n'

NOTIFICATION_PERMISSION_SKIPPED = (
    '            FixtureNotificationAuthorization.shared.completeWithoutRead(fixturePermissionRead,\n'
    '                cancelled: Task.isCancelled)\n')

def instrument_notification_permission(text):
    # Observe actual branches and calls. Never supply an OS status or change settings.
    start = '    func checkPermission() async {\n'
    read = NOTIFICATION_PERMISSION_READ_ORIGINAL
    disabled = ('            permissionMessage = nil\n'
                '            return\n')
    end = text.index('    // Keep the actual OS response')
    permission = text[:end]
    assert permission.count(start) == 1 and permission.count(read) == 1, (
        'Notification permission read insertion point missing')
    assert permission.count(disabled) == 1, 'Disabled permission branch insertion point missing'
    permission = permission.replace(start, start + NOTIFICATION_PERMISSION_BEGIN)
    permission = permission.replace(read, NOTIFICATION_PERMISSION_READ + NOTIFICATION_PERMISSION_END)
    permission = permission.replace(disabled, disabled.replace(
        '            return\n', NOTIFICATION_PERMISSION_SKIPPED + '            return\n'))
    text = permission + text[end:]
    request = '            center.getNotificationSettings { settings in\n'
    callback = '                callback(settings)\n'
    assert text.count(request) == 1 and text.count(request.strip()) == 1, (
        'Native settings request insertion point missing')
    assert text.count(callback) == 1 and text.count(callback.strip()) == 1, (
        'Native settings callback insertion point missing')
    text = text.replace(request, NOTIFICATION_NATIVE_REQUEST + request).replace(
        callback, NOTIFICATION_NATIVE_CALLBACK + callback)
    auth = '            center.requestAuthorization(options: [.alert, .sound]) { granted, error in\n'
    assert text.count(auth) == 1 and text.count(auth.strip()) == 1, (
        'Native authorization request insertion point missing')
    end = ('                else { continuation.resume(returning: granted) }\n'
           '            }\n')
    assert text.count(end) == 1, 'Native authorization return insertion point missing'
    return text.replace(auth, NOTIFICATION_AUTH_REQUEST + auth + NOTIFICATION_AUTH_CALLBACK).replace(
        end, end + NOTIFICATION_AUTH_RETURNED)


def instrument_notification_warning_failures(text):
    insertions = {
        '            center.requestAuthorization(options: [.alert, .sound]) { granted, error in': '''
            if SimulatorNotificationWarningFixture.rejectAuthorization {
                continuation.resume(throwing: CocoaError(.featureUnsupported))
                return
            }
''',
        '        let identifiers = await readPending(from:center,timeout:timeout)?.map(\\.identifier)':
            '        if SimulatorNotificationWarningFixture.rejectStorageRead { return nil }\n',
        '            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))':
            '            try SimulatorNotificationWarningFixture.checkScheduleRegistration()\n',
    }
    for marker, stimulus in insertions.items():
        assert text.count(marker) == 1, 'Synthetic notification failure insertion point missing'
        text = text.replace(marker, stimulus.lstrip("\n") + marker)
    return text

def retention_notice_read_insertions():
    for operation, stage in (('getPendingNotificationRequests', 'pending'),
                             ('getDeliveredNotifications', 'delivered')):
        original = f'            center.{operation}(completionHandler:callback)\n'
        # The countdown storage case also needs this evidence: iOS 27.2 left its pending read
        # unanswered, and the release waiver requires the request without its callback.
        flag = ('(ProcessInfo.processInfo.arguments.contains("--retention-corrupt")'
                ' || ProcessInfo.processInfo.arguments.contains("--countdown-storage-corrupt"))')
        observed = (f'            let fixtureRetentionRead = {flag} ? UUID().uuidString.prefix(8).lowercased() : nil\n'
                    f'            if let fixtureRetentionRead {{ FixtureCITrace.mark("retention-notice-{stage}-request-\\(fixtureRetentionRead)") }}\n'
                    f'            center.{operation} {{ requests in\n'
                    f'                if let fixtureRetentionRead {{ FixtureCITrace.mark("retention-notice-{stage}-callback-\\(fixtureRetentionRead)") }}\n'
                    '                callback(requests)\n'
                    '            }\n')
        yield original, observed

def retention_notice_removal_insertions():
    for operation, stage in (('removePendingNotificationRequests', 'pending'),
                             ('removeDeliveredNotifications', 'delivered')):
        original = f'            center.{operation}(withIdentifiers: identifiers)\n'
        flag = 'ProcessInfo.processInfo.arguments.contains("--retention-corrupt")'
        start = f'            if {flag} {{ FixtureCITrace.mark("retention-update-{stage}-removal-start") }}\n'
        end = f'            if {flag} {{ FixtureCITrace.mark("retention-update-{stage}-removal-end") }}\n'
        yield original, start + original + end

def instrument_retention_notifications(text):
    # Preserve real requests and callbacks, including callbacks after a timeout.
    for original, observed in (*retention_notice_read_insertions(), *retention_notice_removal_insertions()):
        assert text.count(original) == 1, 'Retention notification insertion point missing'
        text = text.replace(original, observed)
    return text

COUNTDOWN_NATIVE_ADD = '                try await center.add(UNNotificationRequest(identifier: notice.identifier, content: content, trigger: trigger))'
COUNTDOWN_OBSERVED_ADD = ('                try await SimulatorCountdownEventsFixture.observeNativeReservation(center,\n'
                          '                    request: UNNotificationRequest(identifier: notice.identifier, content: content, trigger: trigger),\n'
                          '                    expected: notice.fireAt)')

def instrument_countdown_notification_center(text):
    # Keep the actual permission, OS reads, and pending writes unchanged.
    start = text.index('    private func reconcile(_ plan: NoticePlan) async {')
    reconcile = text[start:]
    operations = (
        ('            let settings = await ScheduleNotifications.notificationSettings(from: center)', 'settings'),
        ('        let pending = await ScheduleNotifications.readPending(from:center)', 'pending'),
        ('        let delivered = await ScheduleNotifications.readDelivered(from:center)', 'delivered'),
        ('                let latest = await ScheduleNotifications.readPending(from:center)', 'backoff-read'),
        ('            let listed = await ScheduleNotifications.readPending(from:center)', 'read-back'),
    )
    for statement, stage in operations:
        line = '\n' + statement + '\n'
        assert reconcile.count(line) == 1, 'Countdown trace insertion point missing: ' + stage
        indent = statement[:len(statement) - len(statement.lstrip())]
        def trace(phase):
            return indent + 'if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") { ' + (
                f'FixtureCITrace.mark("countdown-notice-{stage}-{phase}") }}\n')
        reconcile = reconcile.replace(line, '\n' + trace('begin') + statement + '\n' + trace('end'))
    observations = (
        ('            guard let settings else { return reportUnconfirmedNotices(plan) }',
         '            if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") { FixtureCITrace.mark("countdown-notice-authorization-\\(settings.authorizationStatus.rawValue)") }'),
        ('        center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\\.identifier))',
         '        if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") { FixtureCITrace.mark("countdown-notice-remove-pending-\\(obsolete.count)") }'),
        ('                current = latest',
         '                if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") { FixtureCITrace.mark("countdown-notice-backoff-read-total-\\(latest.count)"); FixtureCITrace.mark("countdown-notice-backoff-read-expected-\\(latest.filter { request in plan.desired.contains { matches(request, $0) } }.count)") }'),
        ('            current = listed',
         '            if ProcessInfo.processInfo.arguments.contains("--countdown-school-notices") { FixtureCITrace.mark("countdown-notice-read-back-total-\\(current.count)"); FixtureCITrace.mark("countdown-notice-read-back-expected-\\(current.filter { request in plan.desired.contains { matches(request, $0) } }.count)") }'),
    )
    for statement, observation in observations:
        line = '\n' + statement + '\n'
        assert reconcile.count(line) == 1, 'Countdown trace count insertion point missing'
        reconcile = reconcile.replace(line, line + observation + '\n')
    assert reconcile.count('\n' + COUNTDOWN_NATIVE_ADD + '\n') == 1, 'Countdown trace add insertion point missing'
    return text[:start] + reconcile.replace(COUNTDOWN_NATIVE_ADD, COUNTDOWN_OBSERVED_ADD)

COUNTDOWN_TOGGLE = '            Toggle("通知を予約", isOn: $value.notifications)\n'
COUNTDOWN_TOGGLE_TRACE = '''                .onChange(of:value.notifications) { _, enabled in
                    let arguments = ProcessInfo.processInfo.arguments
                    if arguments.contains("--countdown-school-notices") || arguments.contains("--countdown-notifications") {
                        FixtureCITrace.mark(enabled ? "countdown-notice-draft-on" : "countdown-notice-draft-off")
                    }
                }
'''

def instrument_countdown_notification_draft(text):
    assert text.count(COUNTDOWN_TOGGLE) == 1, 'Countdown notification toggle insertion point missing'
    return text.replace(COUNTDOWN_TOGGLE, COUNTDOWN_TOGGLE + COUNTDOWN_TOGGLE_TRACE)


def instrument_notification_background_workbook(text):
    head, callback = text.split('    func refreshInBackground() async -> Bool {')
    start = '        let year = automaticChangeSchoolYear\n'
    assert start in callback, 'Background workbook stimulus capture point missing'
    callback = callback.replace(start, start + '        let fixtureRevision = FixtureNotificationAcceptance.workbookRevision\n', 1)
    observation = '                    try worker.open()\n'
    assert observation in callback, 'Background workbook stimulus worker point missing'
    callback = callback.replace(observation, observation + '''                    if let fixtureRevision {
                        try FixtureNotificationAcceptance.adoptWorkbook(worker.library, revision: fixtureRevision)
                    }
''', 1)
    return head + '    func refreshInBackground() async -> Bool {' + callback

def instrument_recovery_fixture(text):
    failure = '    var failure: String? { failureReason?.message }'
    cancel = '    func cancel() {'
    start = '    func start(_ kind: RecoveryDocumentKind) {'
    for marker in (failure, cancel, start):
        assert text.count(marker) == 1, 'Recovery UI fixture insertion point missing or duplicated'
    text = text.replace(failure, '''    @Published private var fixtureFailure: String?
    var failure: String? { fixtureFailure ?? failureReason?.message }''')
    text = text.replace(cancel, cancel + '\n        fixtureFailure = nil')
    return text.replace(start, start + """
        if ProcessInfo.processInfo.arguments.contains("--recovery-preview") {
            cancel(); running = true
            let fixtureOperation = self.operation
            task = Task { @MainActor in
                do {
                    let prepared = try await SimulatorRecoveryFixture.preview(kind)
                    guard self.operation == fixtureOperation, !Task.isCancelled else { return }
                    source = prepared.source
                    preview = prepared
                    running = false
                    status = NSLocalizedString("採用前に元のPDFと内容を確認してください。", comment: "Status or next step shown while recovering a PDF on this device.")
                } catch {
                    guard self.operation == fixtureOperation else { return }
                    running = false; fixtureFailure = "架空復旧fixtureを準備できませんでした: " + String(describing: error)
                }
            }
            return
        }
""")

def instrument_timetable_day_geometry(text):
    marker = next(line for line in text.splitlines() if '.accessibilityIdentifier("timetable-event-' in line)
    text = text.replace(marker, marker + '''
            .onGeometryChange(for: CGSize?.self) { proxy in
                FixtureGridMeasurements.capturesDetailGeometry ? proxy.size : nil
            } action: { observed in
                guard let size = observed, fixtureGridMeasurements.eventSizes[title] != size else { return }
                FixtureWeekMotionRecorder.shared.recordGridGeometryWrite()
                fixtureGridMeasurements.eventSizes[title] = size
            }
''')
    # The observer must be inside offset so its frame includes the
    # ancestor's translation, rather than measuring offset's layout box.
    marker = next(line for line in text.splitlines() if '.offset(x: CGFloat(entry.startLane)' in line)
    text = text.replace(marker, '''
                    .onGeometryChange(for: CGRect?.self) { proxy in
                        FixtureGridMeasurements.capturesDetailGeometry ? proxy.frame(in: .named("fixture-grid")) : nil
                    } action: { observed in
                        guard let frame = observed else { return }
                        let key = fixtureCardKey(on: day, entry: entry)
                        if fixtureGridMeasurements.cardFrames[key] != frame {
                            FixtureWeekMotionRecorder.shared.recordGridGeometryWrite()
                            fixtureGridMeasurements.cardFrames[key] = frame
                        }
                    }
''' + marker)
    marker = next(line for line in text.splitlines() if '.offset(y: origins[period - 1])' in line)
    text = text.replace(marker, r'''
                .onGeometryChange(for: CGRect?.self) { proxy in
                    FixtureGridMeasurements.capturesRectangleGeometry ? proxy.frame(in: .named("fixture-grid")) : nil
                } action: { observed in
                    guard let frame = observed else { return }
                    let key = "\(day.iso8601)|\(period)"
                    if fixtureGridMeasurements.emptyFrames[key] != frame {
                        FixtureWeekMotionRecorder.shared.recordGridGeometryWrite()
                        fixtureGridMeasurements.emptyFrames[key] = frame
                    }
                }
''' + marker)
    return text


def instrument_timetable_card_text(text):
    marker = '            .padding(3)\n'
    assert text.count(marker) == 1, 'Lesson text geometry insertion point missing or duplicated'
    return text.replace(marker, '''
            .onGeometryChange(for: CGRect?.self) { proxy in
                FixtureGridMeasurements.capturesRectangleGeometry ? proxy.frame(in: .named("fixture-grid")) : nil
            } action: { observed in
                guard let frame = observed else { return }
                let key = fixtureTextKey(on: day, card: card)
                if fixtureGridMeasurements.cardTextFrames[key] != frame {
                    FixtureWeekMotionRecorder.shared.recordGridGeometryWrite()
                    fixtureGridMeasurements.cardTextFrames[key] = frame
                }
            }
''' + marker)


def generate_app_sources(destination, *, probe_case=None, mapping_baseline=False):
    repo = Path(__file__).resolve().parents[1]
    copied = Path(destination) / 'Takupoke'
    shutil.copytree(repo/'Takupoke', copied)
    if mapping_baseline:
        if probe_case != "mapping-performance-baseline":
            raise ValueError("Historical mapping sources require the explicit comparison case")
        print(f"Name mapping baseline: {MAPPING_BASELINE}", file=sys.stderr)
    for path in copied.glob('*.swift'):
        text = path.read_text()
        if mapping_baseline and path.name in MAPPING_BASELINE_FILES:
            text = subprocess.check_output(["git", "show", f"{MAPPING_BASELINE}:Takupoke/{path.name}"],
                                           cwd=repo, text=True)
        text = instrument_performance_probe(path.name, text, probe_case)
        text = instrument_recovery_warning_fixture(path.name, text)
        text = instrument_widget_snapshot(path.name, text)
        if path.name == 'SafariLinkView.swift':
            text = instrument_browser_fixture(text)
        if path.name == 'LinksView.swift':
            text = instrument_browser_cover(text)
        if path.name == 'ContentView.swift':
            text = instrument_retention_recovery(text)
        if path.name == 'NotificationSettingsView.swift':
            text = instrument_notification_switch(text)
        if path.name == 'ScheduleNotifications.swift':
            text = instrument_notification_warning_failures(text)
            text = instrument_notification_permission(text)
            text = instrument_retention_notifications(text)
        if path.name == 'CountdownModel.swift':
            text = instrument_countdown_notification_center(text)
        if path.name == 'MaterialsModel.swift':
            text = instrument_notification_background_workbook(text)
        if path.name == 'Countdown.swift':
            marker = '        try Self.write(bytes, to:backup)'
            assert text.count(marker) == 1, 'Synthetic countdown storage failure insertion point missing'
            text = text.replace(marker, '        try SimulatorCountdownWarningFixture.checkResetWrite()\n' + marker)
        if path.name == 'CountdownView.swift':
            text = instrument_countdown_notification_draft(text)
        # A URLProtocol below rejects every request. Rewrite URLs as a second
        # guard against any production communication from the test app.
        text = rewrite_network_urls(text)
        if path.name == 'MappingOIDC.swift':
            marker = '        let callback: URL = try await withCheckedThrowingContinuation'
            assert text.count(marker) == 1, 'Fictional authentication callback insertion point missing'
            text = text.replace(marker, '''        if SimulatorMappingWarningFixture.enabled {
            return SimulatorMappingWarningFixture.syntheticAccessToken
        }
        if ProcessInfo.processInfo.arguments.contains("--warning-authentication-failure") {
            _ = try Self.browserResult(url: nil, error: MappingError.authentication).get()
        }
''' + marker)
        if path.name == 'MappingModel.swift':
            marker = '                try store.save(package)'
            assert text.count(marker) == 1, 'Fictional mapping save insertion point missing'
            text = text.replace(marker, '                try SimulatorMappingWarningFixture.checkWrite()\n' + marker)
        if path.name in ('LegalDocumentView.swift', 'OpenSourceLicensesView.swift'):
            marker = 'guard let url = Bundle.main.url('
            assert text.count(marker) == 1, 'Bundled document lookup insertion point missing'
            text = text.replace(marker, 'guard !ProcessInfo.processInfo.arguments.contains("--warning-bundle-unreadable"),\n'
                                '              let url = Bundle.main.url(')
        if path.name == 'SavedPDFLease.swift':
            marker = '        guard url.isFileURL else { return nil }'
            assert text.count(marker) == 1, 'Fictional local original lease insertion point missing'
            text = text.replace(marker, '        if ProcessInfo.processInfo.arguments.contains("--warning-lease-unavailable") { return nil }\n'
                                + marker)
        if path.name == 'MaterialWorker+Pipeline.swift':
            before_operation = '            var failure: Error?'
            before_save = '            try library.acceptPipeline(copy, kind: kind, expected: expected, ticket: ticket)'
            assert text.count(before_operation) == 1 and text.count(before_save) == 1, 'File pipeline fixture insertion point missing'
            text = text.replace(before_operation, '''            if kind == .timetable, reason == .manual {
                try SimulatorMaterialWarningFixture.beforeFileRead(ticket)
            }
''' + before_operation)
            text = text.replace(before_save, '''            if kind == .timetable, reason == .manual {
                try SimulatorMaterialWarningFixture.checkFileWrite()
            }
''' + before_save)
        text = re.sub(r'(\b(?:let|var) (\w+) = URLSessionConfiguration\.(?:ephemeral|default))',
                      lambda match: match[1] + "\n        " + match[2] + ".protocolClasses = [FixtureNetwork.self]", text)
        if path.name == 'ServiceStatusModel.swift':
            text = instrument_service_status_endpoint(text)
        if path.name == 'ServiceStatusView.swift':
            text = instrument_status_days(text)
        if path.name == 'SchoolEventsModel.swift':
            text = instrument_events_cache(text)
            endpoint = 'URL(string: "https://fixture.example.test")!'
            assert text.count(endpoint) == 1, 'Event fixture endpoint insertion point missing'
            text = text.replace(endpoint, endpoint + '.appendingPathComponent("events")')
        if path.name == 'ApplicationData.swift':
            reachable = 'let reachable = path.status == .satisfied'
            assert text.count(reachable) == 1, 'Network path fixture insertion point missing'
            text = text.replace(reachable, 'let reachable = SimulatorServiceWarningsFixture.networkReachable(path.status == .satisfied)')
            clock = 'let homeClock = HomeScheduleClock()'
            assert text.count(clock) == 1, 'Home clock provider insertion point missing'
            text = text.replace(clock, 'let homeClock = HomeScheduleClock(now: { SimulatorHomeBoundaryFixture.enabled ? SimulatorHomeBoundaryFixture.current : Date() })')
            events = 'let schoolEvents = SchoolEventsModel(canAccessData:'
            assert text.count(events) == 1, 'Event fixture format insertion point missing'
            text = text.replace(events, 'let schoolEvents = SchoolEventsModel(preferredFormat: ProcessInfo.processInfo.arguments.contains("--events-v2") ? .v2 : .v1, canAccessData:')
        if path.name == 'ScopedMaterialSelection.swift':
            # The synthetic workbook is owned by this sandbox, not a real File
            # Provider. Substitute only the lease boundary in this disposable copy;
            # acquisition, hashing, XLSX parsing and persistence remain unchanged.
            marker = 'guard granted else { throw MaterialError.accessExpired }'
            assert text.count(marker) == 1, 'Synthetic workbook lease insertion point missing'
            text = text.replace(marker, 'guard granted || SimulatorChangeRowSkipFixture.owns(url) else { throw MaterialError.accessExpired }')
        if path.name == 'SettingsView.swift':
            text = instrument_ai_switch(text)
        if path.name in ('TimetableView.swift', 'TimetableView+Navigation.swift'):
            text = instrument_timetable_date(text, path.name)
        if path.name == 'HomeTodayView.swift':
            configure = '    private func configureClock() {'
            assert text.count(configure) == 1, 'Home clock boundary insertion point missing'
            text = text.replace(configure, configure + '\n        SimulatorHomeBoundaryFixture.crossIfArmed()')
            marker = 'private var day: SchoolDate { TimetableDaySchedule.schoolDay(at: now) }'
            assert text.count(marker) == 1, 'Home selection date probe insertion point missing'
            text = text.replace(marker, 'private var day: SchoolDate { SimulatorChangeRowSkipFixture.targetUpgradeEnabled ? SimulatorChangeRowSkipFixture.targetUpgradeDay : SimulatorAuxiliaryStoreFixture.fixedDayEnabled ? SimulatorAuxiliaryStoreFixture.day : SimulatorEventsYearFixture.enabled ? SimulatorEventsYearFixture.day : ((ProcessInfo.processInfo.arguments.contains("--selection-snapshot") || ProcessInfo.processInfo.arguments.contains("--comparison")) ? SimulatorSelectionFixture.day : TimetableDaySchedule.schoolDay(at: now)) }')
            selection_marker = '                    selectedLesson = LessonSelection(lesson: lesson, date: day,'
            assert text.count(selection_marker) == 1, 'Home detail selection diagnostic insertion point missing'
            text = text.replace(selection_marker, '''                    if ProcessInfo.processInfo.arguments.contains("--selection-snapshot") {
                        SimulatorSelectionFixture.recordTrace("SYNTHETIC_SELECTION_HOME tap " + lesson.names.subject + " revision=" + String(describing: detailRevision))
                    }
''' + selection_marker)
            revision_marker = '        .onChange(of: detailRevision) { _ in'
            assert text.count(revision_marker) == 1, 'Home detail revision diagnostic insertion point missing'
            text = text.replace(revision_marker, revision_marker + '''
            if ProcessInfo.processInfo.arguments.contains("--selection-snapshot") {
                SimulatorSelectionFixture.recordTrace("SYNTHETIC_SELECTION_HOME reset selected=" + (selectedLesson?.lesson.names.subject ?? "none") + " revision=" + String(describing: detailRevision))
            }
''')
        if path.name == 'HomeView.swift':
            sheet_marker = '                NavigationStack { presentation.lessonDetail(selection) }'
            assert text.count(sheet_marker) == 1, 'Home detail presentation diagnostic insertion point missing'
            text = text.replace(sheet_marker, sheet_marker + '''
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("--selection-snapshot") { SimulatorSelectionFixture.recordTrace("SYNTHETIC_SELECTION_HOME sheet appeared " + selection.lesson.names.subject) }
                }
''')
        if path.name == 'TimetablePresentation+Details.swift':
            marker = '.navigationBarTitleDisplayMode(.inline)'
            assert text.count(marker) == 3, 'Selection snapshot controls insertion point missing'
            text = text.replace(marker, marker + '''
        .safeAreaInset(edge: .bottom) {
            if ProcessInfo.processInfo.arguments.contains("--selection-snapshot") { FixtureSelectionMutationControls() }
        }
''')
        if path.name == 'PDFRecoveryCoordinator.swift':
            text = instrument_recovery_fixture(text)
        if path.name == 'PDFRecoveryView.swift':
            marker = '.navigationTitle(title)'
            assert marker in text, 'Recovery preview probe insertion point missing'
            text = text.replace(marker, ' .accessibilityIdentifier("fixture-recovery-list")\n' + marker + """
            .overlay(alignment: .topLeading) {
                if ProcessInfo.processInfo.arguments.contains("--recovery-preview") { FixtureRecoveryProbe() }
            }
            .overlay(alignment: .bottomTrailing) {
                if SimulatorRecoveryWarningFixture.ignoresCancellation {
                    Button("fixture") { SimulatorRecoveryWarningFixture.released.withLock { $0 = true } }
                        .font(.caption2).frame(minWidth: 60, minHeight: 44)
                        .accessibilityIdentifier("fixture-release-recovery-work")
                }
            }
""")
        if path.name == 'PDFRecoveryRecognition.swift':
            raster_marker = '            let raster = try RecoveryRasterGrid.fromRGBA(width: cg.width, height: cg.height, pixels: rgba, check: check)'
            assert raster_marker in text, 'Native raster probe insertion point missing'
            text = text.replace(raster_marker, raster_marker + '\n' + '''            if ProcessInfo.processInfo.arguments.contains("--recovery-ocr-probe") {
                if let mode = UserDefaults.standard.string(forKey: "fixture.nativeCropMode") {
                    let proof = SimulatorRecoveryOCRFixture.cropRasterProof(raster, clipped: mode == "cropped")
                    UserDefaults.standard.set(proof, forKey: "fixture.nativeCropRasterProof")
                    print("SYNTHETIC_NATIVE_CROP_RASTER " + proof)
                } else {
                    let proof = SimulatorRecoveryOCRFixture.rasterProof(raster)
                    UserDefaults.standard.set(proof, forKey: "fixture.nativeRasterProof")
                    print("SYNTHETIC_NATIVE_RASTER " + proof)
                }
            }
''')
        if path.name == 'RecoveryVisionCapture.swift':
            text = instrument_native_ocr(text)
        if path.name == 'TimetableView.swift':
            marker = 'struct TimetableView: View {'
            assert marker in text
            text = text.replace(marker, marker + '''
    @State var fixtureGridMeasurements = FixtureGridMeasurements()
''')
        if path.name == 'TimetableView+GridHeaders.swift':
            # The whole header cell, with the personal events strip (#254).
            marker = '            .frame(maxHeight: .infinity, alignment: .top)'
            assert text.count(marker) == 1, 'Timetable header geometry insertion point missing'
            text = text.replace(marker, marker + '''
            .onGeometryChange(for: CGRect?.self) { proxy in
                FixtureGridMeasurements.capturesDetailGeometry ? proxy.frame(in: .named("fixture-grid")) : nil
            } action: { observed in
                guard let frame = observed else { return }
                if fixtureGridMeasurements.headerFrames[column.day.iso8601] != frame {
                    FixtureWeekMotionRecorder.shared.recordGridGeometryWrite()
                    fixtureGridMeasurements.headerFrames[column.day.iso8601] = frame
                }
            }
''')
        if path.name == 'TimetableView+DayColumns.swift':
            text = instrument_timetable_day_geometry(text)
        if path.name == 'TimetableView+Cards.swift':
            text = instrument_timetable_card_text(text)
        if path.name == 'TimetableView+Grid.swift':
            text = instrument_week_motion(text)
            marker = next(line for line in text.splitlines() if '.modifier(WeekGridAccessibility(' in line)
            assert marker in text, 'Timetable grid probe insertion point missing'
            text = text.replace(marker, marker + '''
        .coordinateSpace(name: "fixture-grid")
        .overlay(alignment: .topLeading) {
            if ProcessInfo.processInfo.arguments.contains("--grid-probe") {
                FixtureActiveGridMetrics(week: week, selection: weekSelection, measurements: fixtureGridMeasurements) {
                    fixtureGridMetrics(columns: columns, days: days, heights: rowHeights)
                }
            }
        }
        ''')
        path.write_text(text)
    shutil.copyfile(repo/'tests/ui/ApplicationFixture.swift',copied/'TakupokeApp.swift')
    actual = {path.name for path in (repo/'tests/ui').glob('ApplicationFixture*.swift')}
    if actual != set(FIXTURE_SOURCES):
        raise ValueError('UI fixture files differ from registered sources')
    for name in FIXTURE_SOURCES[1:]:
        shutil.copyfile(repo/'tests/ui'/name, copied/name)
    return copied


def without_widget_extension(real):
    """UI checks build the app alone (#250): no widget extension, embedding or App Group entitlement.

    The app then has no App Group container and writes no widget snapshot, except where a test
    asks for a stand-in folder (instrument_widget_snapshot).
    """
    objects = real['objects']
    extensions = {key for key, value in objects.items() if value.get('productType') == 'com.apple.product-type.app-extension'}
    root = objects[real['rootObject']]
    root['targets'] = [target for target in root['targets'] if target not in extensions]
    app = objects['D00000000000000000000001']
    app['dependencies'] = [dependency for dependency in app.get('dependencies', [])
                           if objects[dependency].get('target') not in extensions]
    app['buildPhases'] = [phase for phase in app['buildPhases'] if objects[phase].get('isa') != 'PBXCopyFilesBuildPhase']
    for value in objects.values():
        if value.get('isa') == 'XCBuildConfiguration':
            value['buildSettings'].pop('CODE_SIGN_ENTITLEMENTS', None)


def app_resources_phase(real):
    """The app target's own resources phase; the widget target (#250) has one too, listed first."""
    objects = real['objects']
    return next(objects[phase] for phase in objects['D00000000000000000000001']['buildPhases']
                if objects[phase].get('isa') == 'PBXResourcesBuildPhase')


def generate(destination, check_sources=CHECK_SOURCES, check_root=None, *, probe_case=None, mapping_baseline=False):
    repo = Path(__file__).resolve().parents[1]
    check_root = repo if check_root is None else Path(check_root)
    destination = Path(destination)
    # Reuse the standard UITest target/scheme machinery, not a second app UI.
    generate_picker(destination)
    generated = json.loads(subprocess.check_output(['plutil','-convert','json','-o','-',str(destination/'PickerChecks.xcodeproj/project.pbxproj')]))
    real = json.loads(subprocess.check_output(['plutil','-convert','json','-o','-',str(repo/'Takupoke.xcodeproj/project.pbxproj')]))
    copied = generate_app_sources(destination, probe_case=probe_case, mapping_baseline=mapping_baseline)
    without_widget_extension(real)
    # The real project also uses local bridge packages and build phases.
    # Preserve those relative references in this isolated app; never rely on
    # the working tree being adjacent to the temporary project.
    shutil.copytree(repo/'Vendor', destination/'Vendor', ignore=shutil.ignore_patterns('.build', '.swiftpm'))
    (destination/'tools').mkdir(exist_ok=True)
    for script in ('prepare-llama-runtime.py', 'prepare-coreai-runtime.py'):
        shutil.copyfile(repo/'tools'/script, destination/'tools'/script)
    add_swift_sources(real, 'D00000000000000000000001',
                      (copied/name for name in FIXTURE_SOURCES[1:]), '9A')
    fixture_dir = destination/'recovery-fixtures'
    fixture_dir.mkdir()
    resources = app_resources_phase(real)
    for index, name in enumerate(('exam', 'return'), start=1):
        fixture = fixture_dir/f'recovery-{name}.json'
        shutil.copyfile(repo/'tests/fixtures'/fixture.name, fixture)
        reference = f'FA90000000000000000000{index:02X}'
        build_file = f'FB90000000000000000000{index:02X}'
        assert reference not in real['objects'] and build_file not in real['objects']
        real['objects'][reference] = dict(isa='PBXFileReference', lastKnownFileType='text.json', path=str(fixture), sourceTree='<absolute>')
        real['objects'][build_file] = dict(isa='PBXBuildFile', fileRef=reference)
        resources['files'].append(build_file)
    real['objects']['C00000000000000000000002']['sourceTree']='<absolute>'
    real['objects']['C00000000000000000000002']['path']=str(copied)
    for obj in real['objects'].values():
        if obj.get('isa')=='XCBuildConfiguration':
            settings=obj['buildSettings']
            settings['CODE_SIGNING_ALLOWED']='NO'
            if 'INFOPLIST_FILE' in settings:
                settings['INFOPLIST_FILE']=str(copied/'Info.plist')
                settings['PRODUCT_BUNDLE_IDENTIFIER']='jp.n624.takupoke.app-checks'
                settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='DEBUG'
    # The generated object's IDs are numeric; real project's IDs have A-F/9 prefixes.
    test_target=next(k for k,v in generated['objects'].items() if v.get('productType')=='com.apple.product-type.bundle.ui-testing')
    test_configs = generated['objects'][generated['objects'][test_target]['buildConfigurationList']]['buildConfigurations']
    language = os.environ.get('TKPK_UI_LANGUAGE', 'ja')
    language_conditions = {'ja': '', 'en': 'TAKUPOKE_TEST_ENGLISH', 'fr': 'TAKUPOKE_TEST_FALLBACK',
                           'pseudo': 'TAKUPOKE_TEST_PSEUDOLOCALIZATION'}
    if language not in language_conditions:
        raise ValueError('Unsupported native UI test profile')
    conditions = [language_conditions[language]]
    if os.environ.get('TKPK_VOICEOVER_AUTOMATION') == '1':
        conditions.append('TAKUPOKE_VOICEOVER_AUTOMATION')
    if os.environ.get('TKPK_UI_SMALL_SE') == '1':
        conditions.append('TAKUPOKE_TEST_SMALL_SE')
    app_target='D00000000000000000000001'
    for key,obj in generated['objects'].items():
        if obj.get('isa') in ['PBXProject','PBXNativeTarget','PBXGroup'] and key!=test_target: continue
        if obj.get('isa')=='PBXFileReference' and obj.get('path','').endswith('MaterialPickerTapChecks.swift'):
            obj['path']=str(check_root/'tests/ui'/check_sources[0])
        if obj.get('isa')=='PBXTargetDependency': obj['target']=app_target
        if obj.get('isa')=='PBXContainerItemProxy':
            obj['containerPortal']=real['rootObject']
            obj['remoteGlobalIDString']=app_target
            obj['remoteInfo']='Takupoke'
        if obj.get('isa')=='XCBuildConfiguration':
            obj['buildSettings']['TEST_TARGET_NAME']='Takupoke'
            if key in test_configs:
                obj['buildSettings']['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = ' '.join(filter(None, conditions))
        real['objects'][key]=obj
    add_swift_sources(real, test_target,
                      (check_root/'tests/ui'/name for name in check_sources[1:]), '9B')
    add_swift_sources(real, test_target, [repo/'tests/Support/ObservedScreenGeometry.swift'], '9C')
    real['objects'][real['rootObject']]['targets'].append(test_target)
    real['objects'][real['rootObject']].setdefault('attributes',{}).setdefault('TargetAttributes',{})[test_target]={'CreatedOnToolsVersion':'27.0','TestTargetID':app_target}
    def encode(v):
        if isinstance(v,dict): return '{'+''.join(f'{json.dumps(k)}={encode(x)};' for k,x in v.items())+'}'
        if isinstance(v,list): return '('+','.join(encode(x) for x in v)+')'
        return json.dumps(v)
    project=destination/'AppChecks.xcodeproj'
    project.mkdir()
    (project/'project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(real))
    package_lock=project/'project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
    package_lock.parent.mkdir(parents=True)
    shutil.copyfile(repo/'Takupoke.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved',package_lock)
    scheme=(destination/'PickerChecks.xcodeproj/xcshareddata/xcschemes/PickerChecks.xcscheme').read_text()
    old_app=next(k for k,v in generated['objects'].items() if v.get('productType')=='com.apple.product-type.application')
    scheme=scheme.replace(old_app,app_target).replace('PickerChecks.app','Takupoke.app').replace('BlueprintName="PickerChecks"','BlueprintName="Takupoke"').replace('container:PickerChecks.xcodeproj','container:AppChecks.xcodeproj')
    folder=project/'xcshareddata/xcschemes'; folder.mkdir(parents=True)
    (folder/'AppChecks.xcscheme').write_text(scheme)

if __name__ == '__main__':
    generate(sys.argv[1], probe_case=os.environ.get("TKPK_UI_PROBE_CASE"),
             mapping_baseline=os.environ.get("TKPK_MAPPING_BASELINE") == "1")
