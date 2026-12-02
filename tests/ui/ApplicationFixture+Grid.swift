import SwiftUI
import UIKit
import CryptoKit
import UserNotifications
import PDFKit
import ZIPFoundation

struct FixtureTypeSize: ViewModifier {
    let enabled: Bool
    let size: DynamicTypeSize
    func body(content: Content) -> some View {
        if enabled { content.environment(\.dynamicTypeSize, size) } else { content }
    }
}

@MainActor
final class FixtureGridMeasurements: ObservableObject {
    nonisolated static let capturesDetailGeometry = capturesDetailGeometry(arguments: ProcessInfo.processInfo.arguments)
    nonisolated static let capturesRectangleGeometry = SimulatorWeekLayoutFixture.enabled && capturesDetailGeometry

    nonisolated static func capturesDetailGeometry(arguments: [String]) -> Bool {
        arguments.contains("--grid-probe") && !arguments.contains("--week-motion-probe")
    }

    @Published var headerFrames: [String: CGRect] = [:]
    @Published var eventSizes: [String: CGSize] = [:]
    @Published var cardFrames: [String: CGRect] = [:]
    @Published var cardTextFrames: [String: CGRect] = [:]
    @Published var emptyFrames: [String: CGRect] = [:]
    @Published var warningFrames: [String: CGRect] = [:]
}

extension View {
    @MainActor func fixtureWeekWarningFrame(_ part: String, measurements: FixtureGridMeasurements) -> some View {
        onGeometryChange(for: CGRect?.self) { proxy in
            SimulatorWeekLayoutFixture.compactWarningPreview ? proxy.frame(in: .global) : nil
        } action: { frame in
            guard let frame, measurements.warningFrames[part] != frame else { return }
            measurements.warningFrames[part] = frame
        }
    }
}

struct FixtureActiveGridMetrics: View {
    let week: SchoolDate
    let selection: TimetableWeekSelection
    @ObservedObject private var motion = FixtureWeekMotionRecorder.shared
    @ObservedObject var measurements: FixtureGridMeasurements
    let read: () -> String

    var body: some View {
        // The layout assertions read this snapshot after the real frame capture.
        let isDisplayed = selection.date == week
        if isDisplayed && !motion.isRecording {
            Text("grid metrics").font(.system(size: 1)).foregroundStyle(.clear)
                .accessibilityIdentifier("fixture-grid-metrics")
                .accessibilityValue(read())
                .allowsHitTesting(false)
                .overlay(alignment: .topLeading) {
                    if SimulatorWeekLayoutFixture.compactWarningPreview {
                        FixtureWeekWarningSnapshotProbe(measurements: measurements)
                            .frame(width: 1, height: 1)
                            .allowsHitTesting(false)
                    }
                }
        }
    }
}

private struct FixtureWeekWarningSnapshotProbe: UIViewRepresentable {
    let measurements: FixtureGridMeasurements

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isAccessibilityElement = true
        probe.accessibilityTraits = .staticText
        probe.accessibilityIdentifier = "fixture-week-warning-snapshot"
        probe.accessibilityLabel = "week warning geometry"
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.measurements = measurements
    }

    final class Probe: UIView {
        weak var measurements: FixtureGridMeasurements?

        override var accessibilityValue: String? {
            get {
                guard let measurements, let window, window.isKeyWindow else { return nil }
                let screen = window.screen.coordinateSpace
                let origin = window.convert(CGPoint.zero, to: screen)
                func values(_ frame: CGRect) -> [String: Double] {
                    ["x": Double(frame.minX), "y": Double(frame.minY), "width": Double(frame.width), "height": Double(frame.height)]
                }
                let swiftUI = measurements.warningFrames.mapValues {
                    values($0.offsetBy(dx: origin.x, dy: origin.y))
                }
                var ancestor = superview
                var groups: [[[String: Double]]] = []
                while let view = ancestor, view !== window {
                    let cells: [UIView]
                    if let list = view as? UICollectionView { cells = list.visibleCells }
                    else if let table = view as? UITableView { cells = table.visibleCells }
                    else { cells = [] }
                    let rows = cells.map { $0.convert($0.bounds, to: screen) }
                        .filter { !$0.isEmpty }
                        .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
                    if !rows.isEmpty { groups.append(rows.map(values)) }
                    ancestor = view.superview
                }
                let record: [String: Any] = ["swiftUI": swiftUI, "uiKitLists": groups,
                    "uptime": ProcessInfo.processInfo.systemUptime]
                guard let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) else { return nil }
                return String(decoding: data, as: UTF8.self)
            }
            set {}
        }
    }
}

extension TimetableView {
    func fixtureCardKey(on day: SchoolDate, entry: TimetableSchedule.DayPlacement) -> String {
        "\(day.iso8601)|\(entry.lane)|\(entry.card.block.startPeriod)|\(entry.card.block.endPeriod)"
    }

    func fixtureTextKey(on day: SchoolDate, card: TimetableSchedule.DayCard) -> String {
        let block = card.block
        let subject: String
        switch block.content {
        case .normal(let lesson): subject = lesson.names.subject
        case .special(let item): subject = item.lesson.subject
        case .change(let change): subject = change.after_subject
        }
        return "\(day.iso8601)|\(card.classNames.joined(separator: ","))|\(block.startPeriod)|\(block.endPeriod)|\(subject)"
    }

    func fixtureGridMetrics(columns: [DayGridLayout], days: [SchoolDate], heights: [CGFloat]) -> String {
        FixtureWeekMotionRecorder.shared.recordGridMetricsRead()
        func frameValues(_ frame: CGRect) -> [String: CGFloat] {
            ["x": frame.minX, "y": frame.minY, "width": frame.width, "height": frame.height]
        }
        var cards: [[String: Any]] = []
        var empties: [[String: Any]] = []
        for column in columns {
            for entry in column.layout.placements {
                let block = entry.card.block
                let source: String
                let subject: String
                switch block.content {
                case .normal(let lesson):
                    source = "normal"
                    subject = lesson.names.subject
                case .change(let change):
                    source = "change"
                    subject = change.after_subject
                case .special(let item):
                    source = item.kind.rawValue
                    subject = item.lesson.subject
                }
                let actual = heights[(block.startPeriod - 1)..<block.endPeriod].reduce(0, +)
                    + CGFloat(block.span - 1) * gridSpacing
                let isCancellation: Bool = {
                    if case .change(let item) = block.content { return item.isCancellation }
                    return false
                }()
                let width = laneWidth(entry.laneSpan)
                let renderedTime = isCancellation || block.startPeriod != block.endPeriod
                    || commonPeriodTime(block.startPeriod, days: days) == nil
                var card: [String: Any] = [
                    "source": source, "subject": subject, "start": block.startPeriod, "end": block.endPeriod,
                    "cancellation": isCancellation, "classes": entry.card.classNames,
                    "lane": entry.lane, "day": column.day.iso8601, "height": actual,
                    "required": cardRequiredHeight(entry.card, on: column.day, days: days, width: width),
                    "timeFont": renderedTime ? (cardTime(entry.card, on: column.day).map {
                        cardTimeFontSize($0, width: width)
                    } ?? 0) : 0,
                ]
                if let frame = fixtureGridMeasurements.cardFrames[fixtureCardKey(on: column.day, entry: entry)] {
                    card["frame"] = frameValues(frame)
                }
                if let frame = fixtureGridMeasurements.cardTextFrames[fixtureTextKey(on: column.day, card: entry.card)] {
                    card["textFrame"] = frameValues(frame)
                }
                cards.append(card)
            }
            if FixtureGridMeasurements.capturesRectangleGeometry, column.fullDayEventTitle == nil {
                for period in column.layout.emptyPeriods {
                    let key = "\(column.day.iso8601)|\(period)"
                    var empty: [String: Any] = ["day": column.day.iso8601, "period": period]
                    if let frame = fixtureGridMeasurements.emptyFrames[key] { empty["frame"] = frameValues(frame) }
                    empties.append(empty)
                }
            }
        }
        let requestedSize =
            (try? String(
                contentsOf: FileManager.default.urls(
                    for: .documentDirectory,
                    in: .userDomainMask)[0].appendingPathComponent("expected-text-size.txt"), encoding: .utf8))
            ?? "large"
        let expectedSizes: [String: UIContentSizeCategory] = [
            "large": .large, "extra-small": .extraSmall,
            "extra-extra-extra-large": .extraExtraExtraLarge,
            "accessibility-extra-extra-extra-large": .accessibilityExtraExtraExtraLarge,
        ]
        let value: [String: Any] = [
            "week": weekStart.iso8601, "firstWeek": weekBounds.lowerBound.iso8601, "lastWeek": weekBounds.upperBound.iso8601,
            "scale": gridScale, "width": dayColumnWidth,
            "systemSize": UIApplication.shared.preferredContentSizeCategory.rawValue,
            "expectedSystemSize": expectedSizes[requestedSize]?.rawValue ?? "invalid test size",
            "baseWidth": standardDayColumnWidth, "viewport": gridViewportWidth,
            "periodWidth": periodColumnWidth, "basePeriodWidth": standardPeriodColumnWidth,
            "subjectFont": gridUIFont(11).pointSize, "metadataFont": gridUIFont(9).pointSize,
            "eventFont": gridUIFont(14).pointSize, "periodFont": gridUIFont(15).pointSize,
            "headerFrames": fixtureGridMeasurements.headerFrames.filter { key, _ in days.contains { $0.iso8601 == key } }
                .mapValues(frameValues),
            "eventSizes": fixtureGridMeasurements.eventSizes.mapValues { ["width": $0.width, "height": $0.height] },
            "heights": heights, "cards": cards, "empties": empties,
            "days": days.map(\.iso8601), "eventsOnly": columns.allSatisfy { $0.fullDayEventTitle != nil },
            "commonClocks": (1...8).compactMap { commonPeriodTime($0, days: days) },
        ]
        return String(
            data: try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), encoding: .utf8)!
    }
}

enum SimulatorWeekLayoutFixture {
    private static let homeroom = "1_1"
    private static let department = "1_IT"

    static var multiSourceEvidence: Bool {
        ProcessInfo.processInfo.arguments.contains("--multi-source-week-evidence")
    }

    static var enabled: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--week-overlap-layout") || arguments.contains("--week-warning-layout")
    }

    static var directOverlapPreview: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--week-overlap-layout") && arguments.contains("--week-direct-overlap-preview")
    }

    static var compactWarningPreview: Bool {
        ProcessInfo.processInfo.arguments.contains("--week-compact-warning-preview")
    }

    @MainActor fileprivate static func markOverlapVisible() async {
        let activeScene = { UIApplication.shared.connectedScenes.contains { $0.activationState == .foregroundActive } }
        // The generated observer is attached to the actual grid List row.
        for _ in 0..<30 {
            if Task.isCancelled { return }
            if activeScene() {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, activeScene() else { return }
                let marker = FileManager.default.temporaryDirectory.appendingPathComponent("takupoke-week-live-overlap")
                try? Data("\(ProcessInfo.processInfo.processIdentifier)\n".utf8).write(to: marker, options: .atomic)
                return
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    static var monday: SchoolDate {
        let period = SchoolDataPeriod.current()
        return SchoolDate(year: period.schoolYear, month: period.half == 1 ? 5 : 11, day: 15)!.monday
    }

    static var timetableLessons: [PDFLesson]? {
        guard enabled else { return nil }
        let classes: [(Int, [Int], String, String)]
        if ProcessInfo.processInfo.arguments.contains("--week-warning-layout") {
            classes = (1...5).map { ($0, $0 == 2 ? [2] : [1, 2], homeroom, "架空通常科目") }
                + [(2, [1], homeroom, "架空一限")]
        } else {
            classes = [
                (1, [1, 2], homeroom, "架空単独科目A"),
                (1, [3, 4], homeroom, "架空重複科目B"),
                (1, [3, 4], department, "留架空C"),
                (1, [4], department, "留学生向け架空重複科目D"),
                (1, [5], homeroom, "架空均等科目E"),
                (1, [5], department, "留学生向け架空均等科目F"),
                (1, [6], department, "留学生向け架空単独科目G"),
                (2, [1], homeroom, "架空所属科目H"),
                (2, [2], department, "架空所属科目I"),
                (5, [1, 2], homeroom, "架空変更前科目J"),
                (5, [1, 2], department, "架空変更前科目K"),
            ]
        }
        return classes.flatMap { weekday, periods, className, subject in
            periods.map { period in
                PDFLesson(className: className, weekday: weekday, period: period,
                    names: .init(subject: subject, teacher: "架空教員A", room: "架空教室A"), sourceText: subject, page: 1)
            }
        }
    }

    static func seed(_ base: URL) throws {
        let arguments = ProcessInfo.processInfo.arguments
        let recovering = arguments.contains("--week-warning-recovered")
        guard enabled, arguments.contains("--reset-fixture") || recovering else { return }
        if recovering {
            try recoverSpecials(in: base)
            return
        }
        let warning = arguments.contains("--week-warning-layout")
        let defaults = UserDefaults.standard
        defaults.set(warning ? homeroom : "\(homeroom)|\(department)", forKey: "timetableSelectedClasses")
        defaults.set(!warning, forKey: "timetableInternationalStudent")

        let materials = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
        guard let timetable = materials.state.record(for: .timetable) else { throw MaterialError.invalidState }
        let friday = monday.addingDays(4)!.iso8601
        if !warning, let source = materials.state.record(for: .changes) {
            let targets = [homeroom, department]
            let changeRows = targets.map { className in
                ScheduleChange(change_date: friday, class_name: className, period: "1,2",
                    before_subject: "", after_subject: "架空共通変更L", teacher: "架空教員B", room: "架空教室B",
                    note: "変更", raw_text: "架空元行・共通変更", canonical_text: className,
                    sourceRow: 2, explicitTargets: targets)
            }
            try materials.saveChangeAnalysis(ChangeAnalysis(sourceDigest: source.digest, sourceName: source.originalName,
                defaultYear: monday.schoolYear, parsedAt: Date(), records: changeRows))
        }
        let wednesday = monday.addingDays(2)!.iso8601
        let thursday = monday.addingDays(3)!.iso8601
        let events: [SchoolEventsPayload.Event] = warning ? [
            .init(startDate: monday.iso8601, endDate: monday.iso8601, title: "架空試験", tag: "テスト"),
            .init(startDate: wednesday, endDate: wednesday, title: "架空試験", tag: "テスト"),
            .init(startDate: wednesday, endDate: wednesday, title: "架空返却", tag: "テスト返却"),
            .init(startDate: thursday, endDate: thursday, title: "月曜日授業", tag: "曜日振替"),
            .init(startDate: thursday, endDate: thursday, title: "火曜日授業", tag: "曜日振替"),
            .init(startDate: monday.iso8601, endDate: monday.iso8601,
                  title: "架空行事の長い件名と追加のご案内", tag: "行事（授業あり）"),
        ] : [
            .init(startDate: friday, endDate: friday, title: "架空行事", tag: "行事（授業あり）")
        ]
        try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI")).save(
            SchoolEventsPayload(version: "v1", schoolYear: monday.schoolYear, sourcePdfSha256: timetable.digest,
                                sourcePdfETag: "\"fictional\"", events: events))
    }

    private static func recoverSpecials(in base: URL) throws {
        let store = try SpecialScheduleStore(root: base.appendingPathComponent("SpecialSchedulesSQLite"))
        let classes = RecoveryValidator.specialClasses
        let dates = [0, 2, 7, 8, 9].map { monday.addingDays($0)!.iso8601 }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200))
        for kind in SpecialScheduleKind.allCases {
            let data = renderer.pdfData { context in
                context.beginPage()
                ("架空の確認済み資料" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: nil)
            }
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let file = store.newStagingURL()
            try data.write(to: file)
            let name = "fictional-recovered-\(kind.rawValue).pdf"
            let count = kind == .exam ? 6 : 8
            let clocks = Dictionary(uniqueKeysWithValues: (1...count).map { ($0, TimetableSchedule.normalPeriodTimes[$0 - 1]) })
            let lesson = SpecialScheduleLesson(date: dates[1], className: homeroom, period: 1,
                spanStart: 1, spanEnd: 1, timeRange: "08:50〜09:35",
                lines: [kind == .exam ? "架空確認済み試験" : "架空確認済み返却"], page: 1)
            let analysis = SpecialScheduleAnalysis(kind: kind, sourceDigest: digest, sourceName: name, parsedAt: Date(),
                schoolYear: monday.schoolYear, coveredDates: dates, coveredClasses: classes, periodTimes: clocks, lessons: [lesson],
                dedicatedTimeDate: kind == .examReturn ? dates[1] : nil,
                scopes: [SpecialScheduleScope(page: 1, classes: classes, dates: dates)])
            try store.save(staged: file, analysis: analysis, originalName: name, byteCount: data.count, digest: digest)
        }
    }
}

extension View {
    @ViewBuilder func fixtureDirectOverlapPreview(ready: Bool) -> some View {
        if SimulatorWeekLayoutFixture.directOverlapPreview && ready {
            task { await SimulatorWeekLayoutFixture.markOverlapVisible() }
        } else {
            self
        }
    }
}
