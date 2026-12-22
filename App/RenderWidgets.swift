import SwiftUI
import WidgetKit

extension EnvironmentValues {
    /// WidgetKit's own key is read-only outside a widget.
    @Entry var probeFamily: WidgetFamily = .systemMedium
}

/// Draws the app's widget views with fictional data into PNG files, for a look before publishing.
@MainActor
enum RenderWidgets {
    private static let today = "2026-12-22"
    private static func at(_ hour: Int, _ minute: Int, day: String = today) -> Date {
        WidgetSnapshot.date(of: day)!.addingTimeInterval(Double(hour * 60 + minute) * 60)
    }

    private static let clocks = [(8, 50), (9, 35), (10, 30), (11, 15), (12, 50), (13, 35), (14, 30), (15, 15)]

    private static func lesson(_ day: String, _ periods: ClosedRange<Int>, _ subject: String, _ short: String, _ teacher: String, _ room: String,
                               changed: Bool = false, className: String = "架空1-1") -> WidgetSnapshot.Lesson {
        let first = clocks[periods.lowerBound - 1], last = clocks[periods.upperBound - 1]
        let start = at(first.0, first.1, day: day), end = at(last.0, last.1, day: day).addingTimeInterval(45 * 60)
        func text(_ date: Date) -> String {
            let parts = WidgetSnapshot.japanCalendar.dateComponents([.hour, .minute], from: date)
            return String(format: "%02d:%02d", parts.hour!, parts.minute!)
        }
        return .init(className: className, start: start, end: end, time: "\(text(start))〜\(text(end))", startPeriod: periods.lowerBound,
                     endPeriod: periods.upperBound, subject: subject, room: room, changed: changed,
                     cell: .init(subject: short, teacher: teacher, room: room))
    }

    private static func snapshot(countdowns count: Int = 2, lessonsToday: Int = 3, twoClasses: Bool = false) -> WidgetSnapshot {
        let names = ["月", "火", "水", "木", "金"]
        let days = (0..<5).map { index -> WidgetSnapshot.Day in
            let day = "2026-12-\(21 + index)"
            var lessons: [WidgetSnapshot.Lesson]
            switch index {
            case 0: lessons = [lesson(day, 1...2, "架空回路の長い科目名", "架空回路", "架空田", "架空A"), lesson(day, 3...4, "架空数学A", "架数A", "架空山", "架空B"),
                               lesson(day, 5...6, "架空計算機の長い科目名", "架空計算機論", "架空川", "架空C"), lesson(day, 7...7, "架空活動", "架空活動", "架空田", "架空B"),
                               lesson(day, 8...8, "架空演習", "架空演習", "架空山", "架空実習室")]
            case 1: lessons = Array([lesson(day, 1...2, "架空数学B", "架数B", "架空山", "架空B"), lesson(day, 3...4, "架空国語", "架国", "架空森", "架空B"),
                                     lesson(day, 5...6, "架空設計論の長い科目名", "架空設計", "架空川", "架空セキュリティ室", changed: true),
                                     lesson(day, 7...7, "架空体育", "架体", "架空林", "架空体育館"), lesson(day, 8...8, "架空演習", "架空演習", "架空山", "架空A")].prefix(lessonsToday))
            case 2: lessons = [lesson(day, 1...2, "架空英語B", "架英B", "架空岡", "架空B"), lesson(day, 3...4, "架空物理", "架物", "架空田", "架空B"),
                               lesson(day, 5...8, "架空実験の長い科目名", "架空実験", "架空川・架空森", "架空実験室")]
            case 3: lessons = [lesson(day, 1...2, "架空英語A", "架英A", "架空岡", "架空B"), lesson(day, 3...4, "架空保健・体育", "架保体", "架空林", "架空体育館")]
            default: lessons = []
            }
            if twoClasses && index < 2 {
                lessons += [lesson(day, 1...2, "架空別科目", "架別", "架空原", "架空D", className: "架空1-IT"), lesson(day, 3...3, "架空選択", "架選", "架空原", "架空E", className: "架空1-IT")]
            }
            var value = WidgetSnapshot.Day(day: day, dateText: "12月\(21 + index)日（\(names[index])）", shortDateText: "12/\(21 + index)（\(names[index])）",
                                           lessons: lessons, note: index == 4 ? "架空行事のため授業なし" : nil)
            value.countdowns = Array(0..<count)
            return value
        }
        let countdowns = [WidgetSnapshot.Countdown(title: "架空休み", start: "2026-12-26", end: "2027-01-04", dateText: "12月26日〜1月4日"),
                          .init(title: "架空授業開始", start: "2027-01-05", end: "2027-01-05", dateText: "1月5日"),
                          .init(title: "架空の長い名前の後期定期試験", start: "2027-04-01", end: "2027-04-09", dateText: "4月1日〜9日")]
        let events = [("12月25日", "架空通知"), ("12月26日", "架空閉寮"), ("12月26日〜1月4日", "架空休業"), ("1月5日", "架空授業開始"), ("1月12日", "架空の少し長い名前の学校行事")]
        return WidgetSnapshot(days: days,
            changes: [.init(day: today, dateText: "12月22日（火）", classes: "架空1-1", period: "5〜6限", summary: "架空科目A → 架空設計論の長い科目名"),
                      .init(day: "2026-12-24", dateText: "12月24日（木）", classes: "架空1-1", period: "3限", summary: "休講 架空保健"),
                      .init(day: "2026-12-24", dateText: "12月24日（木）", classes: "架空1-1", period: "7限", summary: "補講 架空数学A")],
            events: events.map { .init(start: "2026-12-25", end: "2027-01-30", dateText: $0.0, title: $0.1) },
            countdowns: Array(countdowns.prefix(count)))
    }

    private static func save(_ name: String, _ family: WidgetFamily, _ size: CGSize, scheme: ColorScheme = .light,
                             type: DynamicTypeSize = .large, _ view: some View) {
        let framed = view
            .frame(width: size.width - 32, height: size.height - 32).padding(16)
            .background(scheme == .dark ? Color(white: 0.11) : Color(white: 0.95)).clipShape(RoundedRectangle(cornerRadius: 24))
            .padding(8).background(scheme == .dark ? Color.black : Color(white: 0.6))
            .environment(\.probeFamily, family).environment(\.colorScheme, scheme).environment(\.locale, Locale(identifier: "ja_JP"))
            .dynamicTypeSize(type)
        let renderer = ImageRenderer(content: framed)
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { print("WIDGET_RENDER failed \(name)"); return }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("widgets")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do { try data.write(to: folder.appendingPathComponent(name + ".png")); print("WIDGET_RENDER ok \(name) \(data.count)") }
        catch { print("WIDGET_RENDER failed \(name) \(error)") }
    }

    private static let sizes: [(WidgetFamily, String, CGSize)] = [
        (.systemSmall, "small", CGSize(width: 170, height: 170)), (.systemMedium, "medium", CGSize(width: 364, height: 170)),
        (.systemLarge, "large", CGSize(width: 364, height: 382)), (.systemExtraLarge, "extralarge", CGSize(width: 715, height: 330)),
    ]

    /// Lock Screen families: white on a dark picture, without the Home Screen margins.
    private static func saveLock(_ name: String, _ family: WidgetFamily, _ size: CGSize, _ view: some View) {
        save(name, family, CGSize(width: size.width + 32, height: size.height + 32), scheme: .dark, view)
    }

    /// Every widget in every size it supports, light and dark.
    private static func everything(_ entry: SnapshotEntry) {
        func all(_ name: String, _ families: Set<WidgetFamily>, _ view: @autoclosure () -> some View) {
            for (family, size, points) in sizes where families.contains(family) {
                save("all-\(name)-\(size)", family, points, view())
                save("all-\(name)-\(size)-dark", family, points, scheme: .dark, view())
            }
            if families.contains(.accessoryRectangular) {
                saveLock("all-\(name)-lock-rectangular", .accessoryRectangular, CGSize(width: 172, height: 76), view())
                saveLock("all-\(name)-lock-circular", .accessoryCircular, CGSize(width: 76, height: 76), view())
                saveLock("all-\(name)-lock-inline", .accessoryInline, CGSize(width: 257, height: 26), view())
            }
        }
        let wide: Set<WidgetFamily> = [.systemMedium, .systemLarge, .systemExtraLarge]
        let lock: Set<WidgetFamily> = [.accessoryRectangular, .accessoryCircular, .accessoryInline]
        all("next", wide.union([.systemSmall]).union(lock), NextLessonView(entry: entry))
        all("today", wide, TodayTimetableView(entry: entry))
        all("week", [.systemLarge, .systemExtraLarge], WeekTimetableView(entry: entry))
        all("changes", wide, TimetableChangesView(entry: entry))
        all("events", wide.union([.systemSmall]), SchoolEventsView(entry: entry))
        all("countdown", wide.union([.systemSmall]).union(lock), CountdownView(entry: entry))
    }

    static func run() {
        let small = CGSize(width: 170, height: 170), medium = CGSize(width: 364, height: 170), large = CGSize(width: 364, height: 382)
        let mediumSE = CGSize(width: 321, height: 148), largeSE = CGSize(width: 321, height: 324)
        let morning = at(9, 0), early = at(7, 0)
        everything(SnapshotEntry(date: morning, snapshot: snapshot(countdowns: 2, lessonsToday: 5)))
        for count in 1...3 {
            let entry = SnapshotEntry(date: morning, snapshot: snapshot(countdowns: count))
            save("countdown-medium-\(count)", .systemMedium, medium, CountdownView(entry: entry))
            save("countdown-medium-\(count)-dark", .systemMedium, medium, scheme: .dark, CountdownView(entry: entry))
        }
        let three = SnapshotEntry(date: morning, snapshot: snapshot(countdowns: 3))
        save("countdown-small-3", .systemSmall, small, CountdownView(entry: three))
        save("countdown-large-3", .systemLarge, large, CountdownView(entry: three))
        save("countdown-medium-3-SE-large-text", .systemMedium, mediumSE, type: .xxxLarge, CountdownView(entry: three))
        save("countdown-medium-started", .systemMedium, medium, CountdownView(entry: .init(date: at(9, 0, day: "2026-12-25"), snapshot: snapshot(countdowns: 2))))
        let week = SnapshotEntry(date: morning, snapshot: snapshot(lessonsToday: 5))
        save("week-large", .systemLarge, large, WeekTimetableView(entry: week))
        save("week-large-dark", .systemLarge, large, scheme: .dark, WeekTimetableView(entry: week))
        save("week-large-SE", .systemLarge, largeSE, WeekTimetableView(entry: week))
        save("week-large-two-classes", .systemLarge, large, WeekTimetableView(entry: .init(date: morning, snapshot: snapshot(lessonsToday: 5, twoClasses: true))))
        for count in [2, 3, 5] {
            save("next-medium-\(count)", .systemMedium, medium, NextLessonView(entry: .init(date: morning, snapshot: snapshot(lessonsToday: count))))
        }
        save("next-medium-5-SE-large-text", .systemMedium, mediumSE, type: .xxxLarge, NextLessonView(entry: week))
        save("countdown-large-3-SE", .systemLarge, largeSE, CountdownView(entry: three))
        save("next-small", .systemSmall, small, NextLessonView(entry: week))
        save("today-medium-3", .systemMedium, medium, TodayTimetableView(entry: .init(date: early, snapshot: snapshot(lessonsToday: 3))))
        save("today-medium-5", .systemMedium, medium, TodayTimetableView(entry: week))
        save("events-medium", .systemMedium, medium, SchoolEventsView(entry: week))
        save("events-medium-SE", .systemMedium, mediumSE, SchoolEventsView(entry: week))
        save("changes-medium", .systemMedium, medium, TimetableChangesView(entry: week))
        let largest = SnapshotEntry(date: early, snapshot: snapshot(countdowns: 3, lessonsToday: 5))
        for (name, type) in [("xLarge", DynamicTypeSize.xLarge), ("accessibility2", .accessibility2)] {
            save("type-\(name)-countdown-medium", .systemMedium, medium, type: type, CountdownView(entry: largest))
            save("type-\(name)-countdown-large-SE", .systemLarge, largeSE, type: type, CountdownView(entry: largest))
            save("type-\(name)-today-large-SE", .systemLarge, largeSE, type: type, TodayTimetableView(entry: largest))
            save("type-\(name)-next-small", .systemSmall, small, type: type, NextLessonView(entry: largest))
            save("type-\(name)-events-small", .systemSmall, small, type: type, SchoolEventsView(entry: largest))
        }
        print("WIDGET_RENDER done")
    }
}
