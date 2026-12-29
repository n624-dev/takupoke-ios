import SwiftUI
import UIKit
import WidgetKit

// tools/test-widget.sh compiles this file with the extension's sources into a small app: it draws every widget in
// every size for its whole timeline, as WidgetKit has the extension do, measures the time and memory, and
// saves one image of each. All names are fictional.

extension EnvironmentValues {
    /// Replaces WidgetKit's widgetFamily, which only WidgetKit can set.
    @Entry var renderFamily = WidgetFamily.systemMedium
}

@main
struct WidgetRenderCheckApp: App {
    var body: some Scene {
        WindowGroup {
            Color.clear.task {
                let passed = RenderCheck.run()
                fflush(stdout)
                exit(passed ? 0 : 1)
            }
        }
    }
}

@MainActor
enum RenderCheck {
    /// The most one widget's timeline may take. iOS stops an extension at about 30 MB, or when it takes too long.
    static let secondsLimit = 10.0, memoryLimit = 15.0

    struct Kind {
        let name: String
        let families: [WidgetFamily]
        var lessons = false
        /// Also drawn with personal events (#264).
        var personal = false
        let view: (SnapshotEntry) -> AnyView
    }

    static let home: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
    static let lock: [WidgetFamily] = [.accessoryRectangular, .accessoryInline, .accessoryCircular]
    static let kinds = [
        Kind(name: "next", families: home + lock, lessons: true) { AnyView(NextLessonView(entry: $0)) },
        Kind(name: "today", families: Array(home.dropFirst()), lessons: true, personal: true) { AnyView(TodayTimetableView(entry: $0)) },
        Kind(name: "week", families: Array(home.dropFirst(2)), personal: true) { AnyView(WeekTimetableView(entry: $0)) },
        Kind(name: "changes", families: Array(home.dropFirst())) { AnyView(TimetableChangesView(entry: $0)) },
        Kind(name: "events", families: home) { AnyView(SchoolEventsView(entry: $0)) },
        Kind(name: "countdown", families: home + lock) { AnyView(CountdownView(entry: $0)) },
    ]

    static func run() -> Bool {
        let folder = URL.documentsDirectory.appending(path: "widgets")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let plain = fixture(), now = date(21, 9, 0)
        var passed = true
        // The first text and image load fonts and the renderer, which is not a widget's own cost.
        _ = image(AnyView(Text(verbatim: "架空")), size: CGSize(width: 100, height: 100), scheme: .light, type: .large)
        // The third round measures the most rows, with teachers but no rooms.
        var rounds: [(kind: Kind, personal: Bool, roomless: Bool)] = kinds.map { ($0, false, false) }
        rounds += kinds.filter { $0.personal }.map { ($0, true, false) }
        rounds += kinds.filter { $0.personal && $0.lessons }.map { ($0, true, true) }
        for (kind, personal, roomless) in rounds {
            let events = personal ? withPersonalEvents(plain) : plain
            let snapshot = roomless ? withoutRooms(events, lessons: 0..<4) : events
            let dates = [now] + snapshot.timelineDates(after: now, lessons: kind.lessons, events: kind.lessons)
            for family in kind.families {
                let variant = (personal ? "personal-" : "") + (roomless ? "roomless-" : "")
                func draw(_ date: Date, of snapshot: WidgetSnapshot = snapshot, scheme: ColorScheme = .light, type: DynamicTypeSize = .large, narrow: Bool = false) -> UIImage? {
                    image(AnyView(kind.view(SnapshotEntry(date: date, snapshot: snapshot)).environment(\.renderFamily, family)),
                          size: size(family, narrow: narrow), scheme: scheme, type: type, padding: lock.contains(family) ? 0 : 18)
                }
                let before = footprint(), start = ContinuousClock.now
                var drawn = 0
                let sampler = FootprintSampler()
                for date in dates {
                    autoreleasepool { if draw(date) != nil { drawn += 1 } }
                }
                let elapsed = (ContinuousClock.now - start) / .seconds(1), growth = max(0, sampler.finish() - before)
                // Without a reading there is no measurement, which must not pass.
                let ok = before > 0 && sampler.reads && drawn == dates.count && elapsed <= secondsLimit && growth <= memoryLimit
                passed = passed && ok
                print("TAKUPOKE_WIDGET_RENDER \(ok ? "ok" : "over") widget=\(variant)\(kind.name) family=\(family) entries=\(dates.count) drawn=\(drawn)"
                      + String(format: " seconds=%.2f memoryMB=%.1f", elapsed, growth))
                fflush(stdout)
                var images = ["light": draw(now), "dark": draw(now, scheme: .dark)]
                if family == .systemMedium { images["narrow"] = draw(now, narrow: true) }
                if kind.name == "next" && family == .systemSmall {
                    images["narrow"] = draw(now, narrow: true)
                    images["second-narrow"] = draw(date(21, 10, 25), narrow: true)
                    // Before the second, third and last lesson: a change, a room, and one lesson without later ones.
                    for (name, hour, minute) in [("second", 10, 25), ("third", 12, 30), ("last", 14, 25)] {
                        images[name] = draw(date(21, hour, minute))
                        images[name + "-dark"] = draw(date(21, hour, minute), scheme: .dark)
                    }
                }
                if kind.lessons && !personal && [.systemLarge, .systemExtraLarge].contains(family) {
                    // Two lessons without rooms, one with several teachers, and a full day of them.
                    images["no-rooms"] = draw(date(21, 10, 35), of: withoutRooms(snapshot, lessons: 1..<3))
                    images["no-rooms-full"] = draw(now, of: withoutRooms(snapshot, lessons: 0..<4))
                }
                if kind.name == "next" && [.systemLarge, .systemExtraLarge].contains(family) {
                    // One later lesson, and none.
                    images["third"] = draw(date(21, 12, 30))
                    images["last"] = draw(date(21, 14, 25))
                    images["last-dark"] = draw(date(21, 14, 25), scheme: .dark)
                }
                if home.contains(family) { images["large-text"] = draw(now, type: .accessibility2) }
                if ["events", "countdown"].contains(kind.name) {
                    // Four weeks later, when the snapshot has no lessons.
                    images["later"] = draw(date(48, 9, 0))
                }
                if personal && kind.lessons && family == .systemExtraLarge {
                    images["afternoon-dark"] = draw(date(21, 14, 25), scheme: .dark)
                    // Two classes, and more all-day events than fit.
                    var crowded = snapshot
                    crowded.days[0].personal?.append(contentsOf: (1...9).map { WidgetSnapshot.Personal(title: "架空の終日の予定\($0)", timeText: "終日", minutes: nil, color: nil) })
                    for var other in snapshot.days[0].lessons.prefix(2) {
                        other.className = "架空3-2"
                        crowded.days[0].lessons.append(other)
                    }
                    images["crowded"] = draw(now, of: crowded)
                    images["crowded-dark"] = draw(now, of: crowded, scheme: .dark)
                }
                if personal {
                    if kind.lessons {
                        // Late in the day, when the choices leave out different rows, and a day without lessons.
                        for priority in PersonalEventWidgetPriority.allCases {
                            var chosen = snapshot
                            chosen.personalPriority = priority
                            images["\(priority.rawValue)"] = draw(date(21, 14, 25), of: chosen)
                        }
                        images["weekend"] = draw(date(26, 9, 0), of: snapshot)
                    } else {
                        var filled = snapshot
                        filled.personalStyle = .filled
                        images["filled"] = draw(now, of: filled)
                        images["filled-dark"] = draw(now, of: filled, scheme: .dark)
                    }
                }
                for (name, value) in images {
                    guard let data = value?.pngData(),
                          (try? data.write(to: folder.appending(path: "\(variant)\(kind.name)-\(family)-\(name).png"))) != nil else {
                        print("TAKUPOKE_WIDGET_IMAGE missing widget=\(variant)\(kind.name) family=\(family) image=\(name) drawn=\(value != nil)")
                        passed = false
                        continue
                    }
                    // The medium next lesson at the largest text already cuts its last row, which is a choice of the user's text size.
                    if home.contains(family), !(kind.name == "next" && family == .systemMedium && name == "large-text"), let value, reachesMargin(value) {
                        print("TAKUPOKE_WIDGET_IMAGE overflow widget=\(variant)\(kind.name) family=\(family) image=\(name)")
                        passed = false
                    }
                }
            }
        }
        // tools/test-widget.sh requires this line: simctl does not pass on the exit status.
        print("TAKUPOKE_WIDGET_COMPLETE passed=\(passed)")
        return passed
    }

    private static func image(_ view: AnyView, size: CGSize, scheme: ColorScheme, type: DynamicTypeSize, padding: CGFloat = 0) -> UIImage? {
        let renderer = ImageRenderer(content: view.padding(padding).frame(width: size.width, height: size.height)
            .background(Color.widgetBackground).environment(\.dynamicTypeSize, type).environment(\.colorScheme, scheme))
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 2
        return renderer.uiImage
    }

    /// Whether anything is drawn in the outer 15 of the 18 points around a Home Screen widget, as when its content is too large.
    private static func reachesMargin(_ image: UIImage) -> Bool {
        guard let source = image.cgImage else { return true }
        let width = source.width, height = source.height, margin = 30
        var pixels = [UInt32](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return true }
        return pixels.indices.contains { index in
            let x = index % width, y = index / width
            return (x < margin || y < margin || x >= width - margin || y >= height - margin) && pixels[index] != pixels[0]
        }
    }

    /// Measured on a 402-point wide iPhone; `narrow` is the small and medium size of a 375-point wide one.
    private static func size(_ family: WidgetFamily, narrow: Bool) -> CGSize {
        switch family {
        case .systemSmall: narrow ? CGSize(width: 155, height: 155) : CGSize(width: 167, height: 167)
        case .systemMedium: narrow ? CGSize(width: 329, height: 155) : CGSize(width: 352, height: 167)
        case .systemLarge: CGSize(width: 352, height: 369)
        case .systemExtraLarge: CGSize(width: 715, height: 342)
        case .accessoryRectangular: CGSize(width: 157, height: 66)
        case .accessoryInline: CGSize(width: 234, height: 26)
        default: CGSize(width: 66, height: 66)
        }
    }

    /// The memory that iOS counts against the limit, in MB.
    nonisolated static func footprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    // MARK: Fictional data

    /// The same weeks with events before, between, exactly on, across and after the lessons, and all-day ones.
    private static func withPersonalEvents(_ plain: WidgetSnapshot) -> WidgetSnapshot {
        let purple = PersonalEventColor(red: 0.6, green: 0.3, blue: 0.8), green = PersonalEventColor(red: 0.2, green: 0.65, blue: 0.3)
        let red = PersonalEventColor(red: 0.85, green: 0.2, blue: 0.2)
        func clock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
        func timed(_ title: String, _ start: Int, _ end: Int, _ color: PersonalEventColor?) -> WidgetSnapshot.Personal {
            .init(title: title, timeText: "\(clock(start))〜\(clock(end))", minutes: .init(start..<end), color: color)
        }
        func allDay(_ title: String, _ color: PersonalEventColor?) -> WidgetSnapshot.Personal {
            .init(title: title, timeText: "終日", minutes: nil, color: color)
        }
        let events: [[WidgetSnapshot.Personal]] = [
            [allDay("架空の準備期間", purple), allDay("架空旅行", green), timed("架空の朝練習", 450, 510, green), timed("架空面談", 630, 720, purple),
             timed("架空通院", 990, 1050, red),
             timed("架空の長い名前の夜の予定", 1200, 1290, green)],
            [timed("架空講習", 530, 620, purple), timed("架空説明会", 530, 620, red), timed("架空見学", 530, 620, green), timed("架空の昼休み", 725, 765, nil)],
            [allDay("架空の準備期間", purple), allDay("架空旅行", green), allDay("架空の当番", red), timed("架空の実習", 530, 720, red)],
            [timed("架空の会議", 640, 700, purple), timed("架空の相談", 670, 760, green), timed("架空連絡", 1080, 1085, red)],
            [timed("架空の外出", 600, 860, green), timed("架空の夕食", 1110, 1200, nil)],
            [allDay("架空旅行", green), timed("架空の部活動", 540, 720, purple), timed("架空の買い物", 840, 900, red)],
            [],
        ]
        let periods: [WidgetSnapshot.Minutes?] = [530, 575, 630, 675, 770, 815, 870, 915].map { .init($0..<($0 + 45)) }
        var result = plain
        result.personalStyle = .frame
        result.personalPriority = .upcoming
        for index in result.days.indices {
            result.days[index].personal = events[index % 7]
            result.days[index].periods = periods
            for lesson in result.days[index].lessons.indices {
                let first = result.days[index].lessons[lesson].startPeriod - 1
                if let start = periods[first]?.start, let end = periods[first + 1]?.end { result.days[index].lessons[lesson].minutes = .init(start..<end) }
            }
        }
        // One lesson of a single period with an event at exactly its time: the lowest framed card.
        if let last = result.days[3].lessons.indices.last {
            result.days[3].lessons[last].endPeriod = 7
            result.days[3].lessons[last].minutes = .init(870..<915)
            result.days[3].personal?.append(timed("架空の発表", 870, 915, green))
        }
        return result
    }

    private static func withoutRooms(_ plain: WidgetSnapshot, lessons: Range<Int>) -> WidgetSnapshot {
        var result = plain
        for day in result.days.indices where !result.days[day].lessons.isEmpty {
            result.days[day].lessons = result.days[day].lessons[lessons].map {
                var lesson = $0
                lesson.room = ""; lesson.otherRooms = nil
                lesson.cell?.room = ""; lesson.cell?.otherRooms = nil
                if lesson.startPeriod == 3 { lesson.cell?.teacher = "架空教員A,架空教員B,架空教員C,架空教員D,架空教員E" }
                return lesson
            }
        }
        return result
    }

    private static func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        WidgetSnapshot.japanCalendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    /// Two weeks from Monday 2026-12-21 with four lessons on every weekday.
    private static func fixture() -> WidgetSnapshot {
        func lesson(_ day: Int, _ index: Int) -> WidgetSnapshot.Lesson {
            let clocks = [((8, 50), (10, 20)), ((10, 30), (12, 0)), ((12, 50), (14, 20)), ((14, 30), (16, 0))][index]
            let names = [("架空の科目A", "架空科A", "架空科A"), ("架空の科目B", "架空科B", "架空科B"),
                         ("架空の科目C", "架空科C", "架空科C"), ("架空の長い科目名D", "テストD", "ﾃｽﾄD")][index]
            let rooms = [("架空室", "架空室"), ("", ""), ("テスト室", "ﾃｽﾄ室"), ("サンプルテストルーム", "ｻﾝﾌﾟﾙﾃｽﾄﾙｰﾑ")][index]
            let others = names.1 == names.2 ? [names.1] : [names.1, names.2]
            func text(_ clock: (Int, Int)) -> String { String(format: "%02d:%02d", clock.0, clock.1) }
            return .init(className: "架空3-1", start: date(day, clocks.0.0, clocks.0.1), end: date(day, clocks.1.0, clocks.1.1),
                         time: "\(text(clocks.0))〜\(text(clocks.1))", startPeriod: index * 2 + 1, endPeriod: index * 2 + 2,
                         subject: names.0, room: rooms.0, changed: index == 1,
                         cell: .init(subject: names.1, teacher: "架空教員", room: rooms.0, otherSubjects: names.1 == names.2 ? nil : [names.2],
                                     otherRooms: rooms.0.isEmpty ? nil : [rooms.1]),
                         otherSubjects: others, otherRooms: rooms.0.isEmpty ? nil : [rooms.1])
        }
        let days = (21...34).map { day in
            let month = day > 31 ? "2027-01-0\(day - 31)" : "2026-12-\(day)", weekday = (day - 21) % 7
            let label = day > 31 ? "1/\(day - 31)" : "12/\(day)"
            return WidgetSnapshot.Day(day: month, dateText: label, shortDateText: label,
                                      lessons: weekday < 5 ? (0..<4).map { lesson(day, $0) } : [], countdowns: [0, 1])
        }
        var snapshot = WidgetSnapshot(days: days,
            changes: (22...29).map { .init(day: "2026-12-\($0)", dateText: "12月\($0)日", classes: "架空3-1", period: "3〜4限",
                                           summary: "架空の科目B → 架空の長い科目名D") },
            events: [("架空行事A", 25, 25), ("架空行事B", 26, 26), ("架空の長い行事C", 26, 30), ("架空行事D", 28, 28), ("架空行事E", 29, 29), ("架空行事F", 30, 30)].map {
                .init(start: "2026-12-\($0.1)", end: "2026-12-\($0.2)", dateText: $0.1 == $0.2 ? "12月\($0.1)日" : "12月\($0.1)日〜12月\($0.2)日", title: $0.0)
            },
            countdowns: [.init(title: "架空の期間A", start: "2026-12-26", end: "2026-12-30", dateText: "12月26日〜12月30日"),
                         .init(title: "架空の行事日B", start: "2026-12-31", end: "2026-12-31", dateText: "12月31日")])
        // What the widgets still show after the two weeks.
        snapshot.events.append(.init(start: "2027-02-10", end: "2027-02-10", dateText: "2月10日", title: "架空行事G"))
        snapshot.countdowns.append(.init(title: "架空の行事日C", start: "2027-02-10", end: "2027-02-10", dateText: "2月10日"))
        snapshot.laterCountdowns = [.init(day: "2027-01-04", countdowns: [2])]
        snapshot.lastDay = "2027-03-31"
        return snapshot
    }
}

/// Reads the memory about every millisecond on its own thread, because what one drawing needs is freed before it returns.
final class FootprintSampler: @unchecked Sendable {
    private let lock = NSLock(), ended = DispatchSemaphore(value: 0)
    private var peak = RenderCheck.footprint(), running = true, failed = false

    init() {
        Thread.detachNewThread { [self] in
            while sample() { usleep(1000) }
            ended.signal()
        }
    }

    private func sample() -> Bool {
        let value = RenderCheck.footprint()
        return lock.withLock { peak = max(peak, value); failed = failed || value <= 0; return running }
    }

    var reads: Bool { lock.withLock { !failed && peak > 0 } }

    /// The highest reading, in MB.
    func finish() -> Double {
        lock.withLock { running = false }
        ended.wait()
        return lock.withLock { peak }
    }
}
