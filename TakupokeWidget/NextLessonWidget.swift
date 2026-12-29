import SwiftUI
import UIKit
import WidgetKit

// #251: the Home Screen and Lock Screen widgets. Every widget reads the snapshot the app writes into the
// App Group (WidgetSnapshot.swift); the app reloads all timelines whenever it writes a new one.
@main
struct TakupokeWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextLessonWidget()
        TodayTimetableWidget()
        WeekTimetableWidget()
        TimetableChangesWidget()
        SchoolEventsWidget()
        CountdownWidget()
    }
}

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct SnapshotProvider: TimelineProvider {
    /// Whether the widget changes at each lesson's start and end, not only at midnight.
    var showsCurrentLesson = false
    /// Whether the widget also changes when a personal event ends (#264).
    var showsPersonalEvents = false

    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: WidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshotStore.load()
        let dates = [now] + (snapshot?.timelineDates(after: now, lessons: showsCurrentLesson, events: showsPersonalEvents) ?? [])
        completion(Timeline(entries: dates.map { SnapshotEntry(date: $0, snapshot: snapshot) },
                            policy: .after(WidgetSnapshot.reloadDate(after: now))))
    }
}

// MARK: - Shared parts

private struct WidgetMessage: View {
    let text: String

    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WidgetHeading: View {
    let text: String

    var body: some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
    }
}

private struct ChangedBadge: View {
    var body: some View {
        Text(NextLessonWidgetText.changed).font(.caption2.weight(.semibold)).foregroundStyle(.orange).lineLimit(1)
    }
}

/// Marks a change in a one-line row: a symbol, because a tinted Home Screen removes the color.
private struct ChangedSymbol: View {
    let lesson: WidgetSnapshot.Lesson

    var body: some View {
        if lesson.changed {
            Image(systemName: "arrow.triangle.2.circlepath").font(.caption2).foregroundStyle(.orange)
                .accessibilityLabel(NextLessonWidgetText.changed)
        }
    }
}

private struct MoreRows: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(NextLessonWidgetText.moreLessons(count)).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private extension View {
    /// - Parameter alignment: a Lock Screen rectangle has no heading at the top edge and stands in the middle of its height.
    func widgetFrame(_ alignment: Alignment = .topLeading) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .containerBackground(Color.widgetBackground, for: .widget)
    }
}

extension Color {
    /// White in light, the dark gray of raised surfaces (#1C1C1E) in dark: on a black wallpaper, black would hide
    /// the widget's edge. The level is set here because which one WidgetKit draws with is not documented.
    static let widgetBackground = Color(uiColor: UIColor { traits in
        UIColor.systemBackground.resolvedColor(with: traits.modifyingTraits { $0.userInterfaceLevel = .elevated })
    })
}

private extension WidgetSnapshot.Lesson {
    var timeText: String { time ?? NextLessonWidgetText.unconfirmedTime }
    var periodText: String { NextLessonWidgetText.period(startPeriod, endPeriod) }
}

/// The small gray text before a subject: the periods and the time, each as wide as its widest usual text, so
/// the subjects line up. The small and medium sizes, with one line per lesson, set them as small as a room.
private struct LeadingLabel: View {
    @ScaledMetric(relativeTo: .caption) private var smallSize = LessonRowMetrics.smallSize
    let text: String
    let widest: String
    let small: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            Text(verbatim: widest).hidden().accessibilityHidden(true)
            Text(text)
        }
        .font((small ? Font.system(size: smallSize) : .caption).monospacedDigit())
        .foregroundStyle(.secondary).lineLimit(1).fixedSize()
    }
}

private extension EnvironmentValues {
    /// The width of the widget's content, by which a lesson row chooses its spellings.
    @Entry var rowWidth: CGFloat = 0
}

private extension View {
    func measuresRowWidth() -> some View {
        GeometryReader { proxy in
            environment(\.rowWidth, proxy.size.width).frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }
}

/// Measures a lesson row's text, so that a row is laid out once. Nested ViewThatFits rows, with every spelling of
/// the subject and room in every row count, were the likely reason that iOS stopped drawing the lesson widgets (0.1.648).
@MainActor
private struct LessonRowMetrics {
    static let smallSize: CGFloat = 11
    static let spacing: CGFloat = 6
    static let badgeSpacing: CGFloat = 4
    /// The least room for a name that ends in 「…」.
    static let cutWidth: CGFloat = 32
    static let widestTime = "00:00〜00:00"
    static var widestPeriod: String { NextLessonWidgetText.period(7, 8) }

    /// nil in the row of a personal event.
    let lesson: WidgetSnapshot.Lesson?
    let width: CGFloat
    let small: Bool
    let traits: UITraitCollection

    init(_ lesson: WidgetSnapshot.Lesson?, width: CGFloat, size: DynamicTypeSize, small: Bool) {
        self.lesson = lesson
        self.width = width
        self.small = small
        traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
    }

    func size(_ style: UIFont.TextStyle) -> CGFloat {
        UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).pointSize
    }

    private func measured(_ text: String, _ font: UIFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func leading(_ text: String, widest: String) -> CGFloat {
        let points = small ? UIFontMetrics(forTextStyle: .caption1).scaledValue(for: Self.smallSize, compatibleWith: traits) : size(.caption1)
        let font = UIFont.monospacedDigitSystemFont(ofSize: points, weight: .regular)
        return max(measured(text, font), measured(widest, font)) + Self.spacing
    }

    var period: CGFloat { leading(lesson?.periodText ?? "", widest: Self.widestPeriod) }
    var time: CGFloat { leading(lesson?.timeText ?? "", widest: Self.widestTime) }
    func subject(_ text: String, _ style: UIFont.TextStyle = .subheadline) -> CGFloat {
        measured(text, .systemFont(ofSize: size(style), weight: .medium))
    }
    /// At the scaled size itself, because small text has wider letter spacing than large text made smaller.
    func digits(_ text: String, scale: CGFloat) -> CGFloat {
        measured(text, .monospacedDigitSystemFont(ofSize: size(.subheadline) * scale, weight: .regular))
    }
    func detail(_ text: String, _ style: UIFont.TextStyle = .caption2) -> CGFloat { measured(text, .systemFont(ofSize: size(style))) }
    var badge: CGFloat {
        lesson?.changed == true ? Self.badgeSpacing + measured(NextLessonWidgetText.changed, .systemFont(ofSize: size(.caption2), weight: .semibold)) : 0
    }
    func allDayText(_ text: String) -> CGFloat { measured(text, .systemFont(ofSize: size(.caption1), weight: .semibold)) }
    /// The dot and the name of an all-day event.
    func allDayEvent(_ title: String) -> CGFloat {
        UIFontMetrics(forTextStyle: .caption1).scaledValue(for: PersonalEventDot.diameter, compatibleWith: traits) + Self.badgeSpacing + allDayText(title)
    }
    /// The symbol of a change; a little more than its width.
    var symbol: CGFloat { lesson?.changed == true ? Self.spacing + size(.caption2) * 1.5 : 0 }
}

private extension View {
    /// Larger text while everything still fits; never smaller than the user's text size.
    /// `wraps` is for text that may take more lines, where only the height counts.
    /// `teacherLines` is for lists whose lessons get a line for the teacher who does not fit beside the room, where every row still fits.
    func enlargedToFit(_ enabled: Bool = true, wraps: Bool = false, teacherLines: Bool = false) -> some View {
        modifier(EnlargedToFit(enabled: enabled, axes: wraps ? .vertical : [.horizontal, .vertical], teacherLines: teacherLines))
    }
}

private extension EnvironmentValues {
    /// Set while a larger text size is tried, so that enlarging never hides a row.
    @Entry var showsEveryRow = false
    /// Set while the lines for teachers alone are tried. Like enlarging, they never hide a row.
    @Entry var addsTeacherLines = false
}

private struct EnlargedToFit: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    let enabled: Bool
    let axes: Axis.Set
    let teacherLines: Bool

    func body(content: Content) -> some View {
        if enabled {
            // Every choice is written out: with a loop and conditions here, the largest text was drawn even where it did not fit.
            if teacherLines {
                // The larger text comes first, then the added lines, so that a teacher never makes the text smaller.
                ViewThatFits(in: axes) {
                    enlarged(content, .accessibility1).environment(\.addsTeacherLines, true)
                    enlarged(content, .accessibility1)
                    enlarged(content, .xxxLarge).environment(\.addsTeacherLines, true)
                    enlarged(content, .xxxLarge)
                    enlarged(content, .xLarge).environment(\.addsTeacherLines, true)
                    enlarged(content, .xLarge)
                    // At the user's own size names may be cut, so only the height decides.
                    ViewThatFits(in: .vertical) {
                        content.environment(\.addsTeacherLines, true)
                        content
                    }
                }
            } else {
                ViewThatFits(in: axes) {
                    enlarged(content, .accessibility1)
                    enlarged(content, .xxxLarge)
                    enlarged(content, .xLarge)
                    content
                }
            }
        } else {
            content
        }
    }

    private func enlarged(_ content: Content, _ larger: DynamicTypeSize) -> some View {
        content.dynamicTypeSize(max(size, larger)).environment(\.showsEveryRow, true)
    }
}

/// One lesson as a row of the today's and next-lesson lists.
private struct LessonRow: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    @Environment(\.showsEveryRow) private var isEnlarged
    @Environment(\.addsTeacherLines) private var addsTeacherLines
    let lesson: WidgetSnapshot.Lesson
    let showsClass: Bool
    var ended = false
    /// Adds the teacher where the line below the subject has room for it, or in a line of its own where every
    /// row still fits (#251).
    var showsTeacher = false

    var body: some View {
        let layout = layout
        HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
            LeadingLabel(text: lesson.periodText, widest: LessonRowMetrics.widestPeriod, small: small)
            if layout.timeBeside { LeadingLabel(text: lesson.timeText, widest: LessonRowMetrics.widestTime, small: small) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: LessonRowMetrics.badgeSpacing) {
                    Text(layout.subject).font(.subheadline.weight(.medium)).lineLimit(1).accessibilityLabel(lesson.subject)
                    if lesson.changed { ChangedBadge() }
                }
                if !layout.details.isEmpty {
                    // The room may take a second line at the accessibility sizes, except in the low medium size.
                    Text(layout.details).font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(typeSize.isAccessibilitySize && family != .systemMedium ? 2 : 1)
                        .accessibilityLabel(details(lesson.room, teacher: layout.teacher, timeBeside: layout.timeBeside))
                }
                if showsTeacher, addsTeacherLines, layout.teacher.isEmpty, let teacher = lesson.cell?.teacher, !teacher.isEmpty {
                    // Several teachers are cut at the end of the line instead of keeping the whole list from fitting.
                    let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: small)
                    let free = width - metrics.period - metrics.time - LessonRowMetrics.spacing - LessonRowMetrics.badgeSpacing
                    Text(teacher).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        .frame(idealWidth: max(0, min(metrics.detail(teacher), free)), alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
        .opacity(ended ? 0.5 : 1)
    }

    private var small: Bool { family == .systemMedium }

    private func details(_ room: String, teacher: String = "", timeBeside: Bool) -> String {
        ((timeBeside ? [] : [lesson.timeText]) + [room, teacher] + (showsClass ? [lesson.className] : [])).filter { !$0.isEmpty }.joined(separator: "  ")
    }

    /// The time follows the periods; it moves below only when even the shortest subject would be cut.
    /// A long room is shortened in its own line and does not move the time.
    private var layout: (timeBeside: Bool, subject: String, details: String, teacher: String) {
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: small)
        let below = width - metrics.period, beside = below - metrics.time
        /// The teacher comes last: it never adds a line, shortens another name or keeps the text from being enlarged.
        func line(_ room: String, timeBeside: Bool) -> (details: String, teacher: String) {
            let plain = details(room, timeBeside: timeBeside)
            guard showsTeacher, !plain.isEmpty, let teacher = lesson.cell?.teacher, !teacher.isEmpty else { return (plain, "") }
            let full = details(room, teacher: teacher, timeBeside: timeBeside)
            // The row also has a gap before its trailing spacer; the rest is slack, since an enlarged row that is
            // measured too narrow would be refused as a whole.
            guard metrics.detail(full) + LessonRowMetrics.spacing + LessonRowMetrics.badgeSpacing <= (timeBeside ? beside : below) else { return (plain, "") }
            return (full, teacher)
        }
        // Text is enlarged only while the full names fit.
        if isEnlarged {
            let shown = line(lesson.room, timeBeside: true)
            return (true, lesson.subject, shown.details, shown.teacher)
        }
        func subject(_ width: CGFloat) -> String? { lesson.subjects.first { metrics.subject($0) + metrics.badge <= width } }
        let short = subject(beside)
        let timeBeside = short != nil
        let room = lesson.rooms.first { metrics.detail(details($0, timeBeside: timeBeside)) <= (timeBeside ? beside : below) }
        let shown = line(room ?? lesson.rooms.last ?? "", timeBeside: timeBeside)
        return (timeBeside, short ?? subject(below) ?? lesson.subjects.last ?? lesson.subject, shown.details, shown.teacher)
    }
}

/// One lesson in one line, for the medium size: the periods, time and subject, with the room at the end.
private struct CompactLessonRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    let lesson: WidgetSnapshot.Lesson
    let showsClass: Bool
    var ended = false

    var body: some View {
        Group {
            if let names {
                line(names.subject, names.room)
            } else {
                // Large text takes a second line instead of losing the subject.
                LessonRow(lesson: lesson, showsClass: showsClass)
            }
        }
        .opacity(ended ? 0.5 : 1)
        .accessibilityElement(children: .combine)
    }

    /// The first spellings that fit the line, otherwise the shortest ones when only the class and room are cut.
    private var names: (subject: String, room: String)? {
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: true)
        let free = width - metrics.period - metrics.time - metrics.symbol
        let className = showsClass ? metrics.detail(lesson.className) : 0
        let shown = lesson.spellings { subject, room in
            let details = [className, room.isEmpty ? 0 : metrics.detail(room)].filter { $0 > 0 }
            return metrics.subject(subject) + details.reduce(0) { $0 + LessonRowMetrics.spacing + $1 } <= free
        }
        if let shown { return shown }
        guard let subject = lesson.subjects.last, let room = lesson.rooms.last, showsClass || !room.isEmpty,
              metrics.subject(subject) + LessonRowMetrics.spacing + LessonRowMetrics.cutWidth <= free else { return nil }
        return (subject, room)
    }

    private func line(_ subject: String, _ room: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
            LeadingLabel(text: lesson.periodText, widest: LessonRowMetrics.widestPeriod, small: true)
            LeadingLabel(text: lesson.timeText, widest: LessonRowMetrics.widestTime, small: true)
            Text(subject).font(.subheadline.weight(.medium)).lineLimit(1).layoutPriority(1).accessibilityLabel(lesson.subject)
            ChangedSymbol(lesson: lesson)
            if !showsClass && room.isEmpty {
                Spacer(minLength: 0)
            } else {
                // The class is cut before the room.
                HStack(spacing: LessonRowMetrics.spacing) {
                    if showsClass { Text(lesson.className) }
                    if !room.isEmpty { Text(room).layoutPriority(1).accessibilityLabel(lesson.room) }
                }
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

/// The periods and time of the first lesson in the small size. English leaves out the word "Periods" where the end
/// of the time would be cut even in the smallest text.
private struct SmallPeriodAndTime: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    @Environment(\.showsEveryRow) private var isEnlarged
    private static let smallestScale: CGFloat = 0.7
    /// The short text would fit at the full size, but the line would then be higher than the shrunk full text and
    /// leave no height for the second of the later lessons.
    private static let shortScale: CGFloat = 0.8
    let lesson: WidgetSnapshot.Lesson

    var body: some View {
        let full = "\(lesson.periodText)  \(lesson.timeText)"
        let numbers = "\(NextLessonWidgetText.periodNumbers(lesson.startPeriod, lesson.endPeriod))  \(lesson.timeText)"
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: true)
        // Japanese has no shorter text. Text is enlarged only while the full text fits.
        let short = numbers != full && !isEnlarged && metrics.digits(full, scale: Self.smallestScale) + 1 > width
        Text(short ? numbers : full)
            .font(short ? .system(size: metrics.size(.subheadline) * Self.shortScale).monospacedDigit() : .subheadline.monospacedDigit())
            .lineLimit(1).minimumScaleFactor(short ? Self.smallestScale / Self.shortScale : Self.smallestScale)
            .accessibilityLabel(full)
    }
}

/// The lessons after the first one, in the small size: a heading and as many rows as the first lesson leaves room
/// for, otherwise only their number, or nothing. A row has the periods and the subject; the rest has no room.
private struct SmallLaterLessons: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    let lessons: [WidgetSnapshot.Lesson]

    var body: some View {
        // More than three never fit.
        let most = min(3, lessons.count)
        ViewThatFits(in: .vertical) {
            ForEach(0..<most, id: \.self) { rows(most - $0) }
            MoreRows(count: lessons.count).padding(.top, 4)
            Color.clear.frame(height: 0)
        }
    }

    private func rows(_ count: Int) -> some View {
        // Close together, so that two lessons fit the 167-point widget in Japanese, whose lines are higher.
        VStack(alignment: .leading, spacing: 2) {
            // The count stands beside the heading, because a line of its own would cost a lesson.
            HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
                WidgetHeading(text: NextLessonWidgetText.later)
                Spacer(minLength: 0)
                MoreRows(count: lessons.count - count).lineLimit(1)
            }
            ForEach(0..<count, id: \.self) { row(lessons[$0]) }
        }
        .padding(.top, 2)
    }

    private func row(_ lesson: WidgetSnapshot.Lesson) -> some View {
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: true)
        let free = width - metrics.period - metrics.symbol
        let subject = lesson.subjects.first { metrics.subject($0, .footnote) <= free } ?? lesson.subjects.last ?? lesson.subject
        return HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
            LeadingLabel(text: lesson.periodText, widest: LessonRowMetrics.widestPeriod, small: true)
            Text(subject).font(.footnote.weight(.medium)).lineLimit(1).accessibilityLabel(lesson.subject)
            ChangedSymbol(lesson: lesson)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension WidgetSnapshot.Personal {
    /// The calendar's color, or the app's color for personal events (PersonalEventStyle.color).
    var tint: Color { color.map { Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue) } ?? .teal }
}

/// A personal event as a row between the lessons: a dot in its calendar's color in place of the periods, then its
/// time and name (#264). Its place is shown in the app only, because it can hold the address of a meeting.
private struct PersonalEventRow: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    let event: WidgetSnapshot.Personal
    let ended: Bool

    var body: some View {
        let small = family == .systemMedium, beside = timeBeside
        HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
            LeadingLabel(text: "", widest: LessonRowMetrics.widestPeriod, small: small)
                .overlay { PersonalEventDot(event: event) }
            if beside { LeadingLabel(text: event.timeText, widest: LessonRowMetrics.widestTime, small: small) }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: event.title).font(.subheadline.weight(.medium)).lineLimit(1)
                if !beside { Text(event.timeText).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
        }
        .opacity(ended ? 0.5 : 1)
        .accessibilityElement(children: .combine)
    }

    /// As in a lesson's row, the time moves below where too little of a name would be left beside it.
    private var timeBeside: Bool {
        let metrics = LessonRowMetrics(nil, width: width, size: typeSize, small: family == .systemMedium)
        let free = width - metrics.period - metrics.time
        return free >= min(metrics.subject(event.title), metrics.size(.subheadline) * 5)
    }
}

private struct PersonalEventDot: View {
    static let diameter: CGFloat = 8
    @ScaledMetric(relativeTo: .caption) private var size = PersonalEventDot.diameter
    let event: WidgetSnapshot.Personal

    var body: some View { Circle().fill(event.tint).frame(width: size, height: size).accessibilityHidden(true) }
}

/// The day's all-day events in one line: the first name and how many more. The extra-large size has room for more
/// names side by side.
private struct AllDayLine: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    private static let spacing: CGFloat = 12
    let events: [WidgetSnapshot.Personal]

    var body: some View {
        if let first = events.first {
            let shown = shown
            HStack(spacing: Self.spacing) {
                ForEach(0..<shown, id: \.self) { index in
                    HStack(spacing: LessonRowMetrics.badgeSpacing) {
                        PersonalEventDot(event: events[index])
                        Text(verbatim: events[index].title).lineLimit(1)
                        if family != .systemExtraLarge { more(events.count - shown) }
                    }
                }
                if family == .systemExtraLarge { more(events.count - shown) }
            }
            .font(.caption.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(([first.timeText] + events.map(\.title)).joined(separator: " "))
        }
    }

    @ViewBuilder private func more(_ count: Int) -> some View {
        if count > 0 { Text(NextLessonWidgetText.moreLessons(count)).foregroundStyle(.secondary).fixedSize() }
    }

    /// As many names as fit with the number of the others behind them, at least one.
    private var shown: Int {
        guard family == .systemExtraLarge else { return 1 }
        let metrics = LessonRowMetrics(nil, width: width, size: typeSize, small: false)
        let names = events.map { metrics.allDayEvent($0.title) }
        return (1...events.count).last { count in
            let others = count < events.count ? Self.spacing + metrics.allDayText(NextLessonWidgetText.moreLessons(events.count - count)) : 0
            return names.prefix(count).reduce(0, +) + Self.spacing * CGFloat(count - 1) + others <= width
        } ?? 1
    }
}

/// The columns at the end of the extra-large rows of 「今日の予定」, the same for every lesson of the day.
@MainActor
private struct TodayColumns {
    static let spacing: CGFloat = 14
    static let style = UIFont.TextStyle.subheadline
    let subject: CGFloat
    /// 0 where no lesson has one.
    let room: CGFloat
    let teacher: CGFloat
    let className: CGFloat

    /// nil where even the shortest spellings do not stand beside each other; the room then stays below the subject.
    init?(_ lessons: [WidgetSnapshot.Lesson], showsClass: Bool, width: CGFloat, size: DynamicTypeSize, enlarged: Bool) {
        let rows = lessons.map { LessonRowMetrics($0, width: width, size: size, small: false) }
        guard let metrics = rows.first else { return nil }
        // One point more than measured, so that rounding does not cut the longest text.
        func column(_ texts: [String]) -> CGFloat { texts.filter { !$0.isEmpty }.map { metrics.detail($0, Self.style) + 1 }.max() ?? 0 }
        func taken(_ column: CGFloat) -> CGFloat { column > 0 ? column + Self.spacing : 0 }
        func subjects(_ text: (WidgetSnapshot.Lesson) -> String) -> CGFloat {
            zip(lessons, rows).map { $1.subject(text($0)) + $1.badge }.max() ?? 0
        }
        let period = rows.map(\.period).max() ?? 0, time = rows.map(\.time).max() ?? 0
        // The last spacing stands for the gaps of a row that are not counted elsewhere.
        let whole = width - period - time - LessonRowMetrics.spacing
        let classes = showsClass ? column(lessons.map(\.className)) : 0
        let free = whole - taken(classes)
        // Several teachers end in 「…」 instead of taking the names' room.
        let teachers = min(column(lessons.map { $0.cell?.teacher ?? "" }), whole * 0.3)
        let fullRooms = column(lessons.map(\.room)), fullSubjects = subjects { $0.subject }
        if enlarged {
            // Text is enlarged only while the full names fit; a row that is too wide is refused.
            room = fullRooms
            teacher = teachers
            subject = max(fullSubjects, free - taken(fullRooms) - taken(teachers))
        } else {
            let shortSubjects = subjects { $0.subjects.last ?? $0.subject }
            let shortRooms = column(lessons.map { $0.rooms.last ?? $0.room })
            guard let rooms = [fullRooms, shortRooms].first(where: { shortSubjects + taken($0) <= free }) else { return nil }
            let left = free - taken(rooms)
            // The teacher takes what the subjects leave, and nothing where hardly a name would be seen.
            let beside = min(teachers, left - min(fullSubjects, left) - Self.spacing)
            let shown = beside >= min(teachers, LessonRowMetrics.cutWidth * 2) ? max(0, beside) : 0
            room = rooms
            teacher = shown
            subject = left - taken(shown)
        }
        className = classes
    }
}

/// One lesson in one line of the extra-large size, with the room and the teacher in columns at the end.
private struct WideLessonRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    @Environment(\.showsEveryRow) private var isEnlarged
    let lesson: WidgetSnapshot.Lesson
    let columns: TodayColumns
    let ended: Bool

    var body: some View {
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: false)
        let subject = isEnlarged ? lesson.subject
            : lesson.subjects.first { metrics.subject($0) + metrics.badge <= columns.subject } ?? lesson.subjects.last ?? lesson.subject
        let room = isEnlarged ? lesson.room
            : lesson.rooms.first { metrics.detail($0, TodayColumns.style) <= columns.room } ?? lesson.rooms.last ?? lesson.room
        HStack(alignment: .firstTextBaseline, spacing: TodayColumns.spacing) {
            HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
                LeadingLabel(text: lesson.periodText, widest: LessonRowMetrics.widestPeriod, small: false)
                LeadingLabel(text: lesson.timeText, widest: LessonRowMetrics.widestTime, small: false)
                HStack(spacing: LessonRowMetrics.badgeSpacing) {
                    Text(subject).font(.subheadline.weight(.medium)).lineLimit(1).accessibilityLabel(lesson.subject)
                    if lesson.changed { ChangedBadge() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            column(room, width: columns.room, label: lesson.room)
            column(lesson.cell?.teacher ?? "", width: columns.teacher)
            column(lesson.className, width: columns.className)
        }
        .opacity(ended ? 0.5 : 1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func column(_ text: String, width: CGFloat, label: String? = nil) -> some View {
        if width > 0 {
            Text(text).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).accessibilityLabel(label ?? text)
                .frame(width: width, alignment: .leading)
        }
    }
}

/// As many rows as fit the height, trying the larger counts first, with the rest counted below.
private struct FittingRows<Row: View>: View {
    @Environment(\.showsEveryRow) private var showsEveryRow
    @Environment(\.addsTeacherLines) private var addsTeacherLines
    let counts: [Int]
    let total: Int
    var spacing: CGFloat = 5
    /// The rows to show when only so many fit; the first ones without it.
    var shown: ((Int) -> [Int])? = nil
    /// Lower forms of a single row, with the count of the others inside, for when no whole row fits.
    var short: [AnyView] = []
    @ViewBuilder let row: (Int) -> Row

    var body: some View {
        if showsEveryRow || addsTeacherLines {
            rows(counts.first ?? 0)
        } else {
            ViewThatFits(in: .vertical) {
                ForEach(Array(counts.enumerated()), id: \.offset) { _, count in rows(count) }
                ForEach(short.indices, id: \.self) { short[$0] }
                MoreRows(count: total)
            }
        }
    }

    private func rows(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(shown?(count) ?? Array(0..<min(count, total)), id: \.self) { row($0) }
            MoreRows(count: total - count)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Next lesson

struct NextLessonWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind is the #250 prototype's, so widgets already on the Home Screen are kept.
        StaticConfiguration(kind: "NextLesson", provider: SnapshotProvider(showsCurrentLesson: true)) { entry in
            NextLessonView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.name)
        .description(NextLessonWidgetText.description)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct NextLessonView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var today: WidgetSnapshot.Today { entry.snapshot?.upcoming(at: entry.date) ?? .stale }

    var body: some View {
        switch family {
        case .accessoryInline: inline.widgetFrame()
        case .accessoryCircular: circular.widgetFrame()
        case .accessoryRectangular: rectangular.widgetFrame(.leading)
        case .systemSmall: small.measuresRowWidth().widgetFrame()
        default: list.enlargedToFit(family != .systemMedium, wraps: showsMessage, teacherLines: !showsMessage).measuresRowWidth().widgetFrame()
        }
    }

    private var showsMessage: Bool {
        if case .lessons = today { false } else { true }
    }

    private var message: String {
        switch today {
        case .lessons: ""
        case .finished: NextLessonWidgetText.finished
        case .noLessons(let note): note ?? NextLessonWidgetText.noLessons
        case .unconfirmed(let note): [note, NextLessonWidgetText.unconfirmed].compactMap { $0 }.joined(separator: "\n")
        case .stale: NextLessonWidgetText.stale
        }
    }

    private func heading(_ inProgress: Bool) -> String {
        inProgress ? NextLessonWidgetText.inProgress : NextLessonWidgetText.upcoming
    }

    @ViewBuilder private var inline: some View {
        if case .lessons(let lessons, _, _) = today, let lesson = lessons.first {
            Text("\(lesson.periodText) \(lesson.subject)")
        } else if case .unconfirmed = today {
            // One line has no room for the event's title too.
            Text(NextLessonWidgetText.unconfirmed)
        } else {
            Text(message)
        }
    }

    @ViewBuilder private var circular: some View {
        if case .lessons(let lessons, _, _) = today, let lesson = lessons.first {
            VStack(spacing: 0) {
                Text(lesson.periodText).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
                Text(lesson.subject).font(.caption.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Image(systemName: "calendar").font(.title3).frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(message)
        }
    }

    @ViewBuilder private var rectangular: some View {
        if case .lessons(let lessons, let inProgress, _) = today, let lesson = lessons.first {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(heading(inProgress))  \(lesson.periodText)").font(.caption2.weight(.semibold)).lineLimit(1)
                FittingSpelling(values: lesson.subjects).font(.headline).lineLimit(1)
                FittingSpelling(values: lesson.rooms.map { [lesson.timeText, $0].filter { !$0.isEmpty }.joined(separator: "  ") })
                    .font(.caption2).lineLimit(1)
            }
        } else {
            Text(message).font(.caption).lineLimit(3)
        }
    }

    /// The first lesson takes the height it needs and is enlarged as if it were alone; the later ones share what is left.
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) { smallFirst }.enlargedToFit(wraps: showsMessage).layoutPriority(1)
            if case .lessons(let lessons, _, _) = today, lessons.count > 1 {
                SmallLaterLessons(lessons: Array(lessons.dropFirst()))
            }
        }
    }

    @ViewBuilder private var smallFirst: some View {
        if case .lessons(let lessons, let inProgress, let showsClass) = today, let lesson = lessons.first {
            WidgetHeading(text: heading(inProgress))
            SmallPeriodAndTime(lesson: lesson)
            Text(lesson.subject).font(.headline).lineLimit(2).minimumScaleFactor(0.7)
            if !lesson.room.isEmpty {
                Text(lesson.room).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if showsClass {
                Text(lesson.className).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            if lesson.changed { ChangedBadge() }
        } else {
            WidgetHeading(text: NextLessonWidgetText.name)
            WidgetMessage(text: message)
        }
    }

    /// Medium and larger: the current or next lesson, then the ones after it.
    @ViewBuilder private var list: some View {
        if case .lessons(let lessons, let inProgress, let showsClass) = today, let lesson = lessons.first {
            let limit = 7
            let later = Array(lessons.dropFirst())
            let medium = family == .systemMedium
            // The medium size is just high enough for both headings and a day of four lessons.
            VStack(alignment: .leading, spacing: medium ? 4 : 6) {
                WidgetHeading(text: heading(inProgress))
                if medium {
                    CompactLessonRow(lesson: lesson, showsClass: showsClass)
                } else {
                    LessonRow(lesson: lesson, showsClass: showsClass, showsTeacher: true)
                }
                if !later.isEmpty && medium {
                    WidgetHeading(text: NextLessonWidgetText.later)
                    FittingRows(counts: [4, 3, 2, 1], total: later.count, spacing: 3) { CompactLessonRow(lesson: later[$0], showsClass: showsClass) }
                } else if !later.isEmpty {
                    WidgetHeading(text: NextLessonWidgetText.later)
                    FittingRows(counts: Array((1...limit).reversed()), total: later.count) { LessonRow(lesson: later[$0], showsClass: showsClass, showsTeacher: true) }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                WidgetHeading(text: NextLessonWidgetText.name)
                WidgetMessage(text: message)
            }
        }
    }
}

// MARK: - Today

struct TodayTimetableWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayTimetable", provider: SnapshotProvider(showsCurrentLesson: true, showsPersonalEvents: true)) { entry in
            TodayTimetableView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.todayName)
        .description(NextLessonWidgetText.todayDescription)
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct TodayTimetableView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    /// Neither lessons nor a note, which take one line each.
    private var showsMessage: Bool {
        guard let day = entry.snapshot?.today(at: entry.date) else { return true }
        return day.lessons.isEmpty && day.timedEvents.isEmpty && (day.note == nil || day.unconfirmed == true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.todayName)
            if let snapshot = entry.snapshot, let day = snapshot.today(at: entry.date) {
                if let note = day.note { Text(note).font(.caption.weight(.semibold)).lineLimit(1) }
                AllDayLine(events: day.allDayEvents)
                let rows = WidgetSnapshot.todayRows(day, at: entry.date)
                if rows.isEmpty {
                    if day.unconfirmed == true {
                        WidgetMessage(text: NextLessonWidgetText.unconfirmed)
                    } else if day.note == nil { WidgetMessage(text: NextLessonWidgetText.noLessons) }
                } else {
                    if day.unconfirmed == true { Text(NextLessonWidgetText.unconfirmed).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    let showsClass = snapshot.showsClass(on: day), priority = snapshot.personalPriority ?? .earliest
                    // Lessons alone are at most eight; events can fill what is left of the height.
                    let most = family == .systemMedium ? 6 : min(14, max(8, rows.count))
                    TodayColumnsReader(lessons: family == .systemExtraLarge ? day.lessons : [], showsClass: showsClass) { columns in
                        FittingRows(counts: Array((1...most).reversed()), total: rows.count,
                                    shown: { WidgetSnapshot.shownRows(rows, count: $0, priority: priority) },
                                    short: family == .systemMedium ? shortRows(rows, priority: priority) : []) { index in
                            switch rows[index].content {
                            case .personal(let event):
                                PersonalEventRow(event: event, ended: rows[index].ended)
                            case .lesson(let lesson):
                                if family == .systemMedium {
                                    CompactLessonRow(lesson: lesson, showsClass: showsClass, ended: rows[index].ended)
                                } else if let columns {
                                    WideLessonRow(lesson: lesson, columns: columns, ended: rows[index].ended)
                                } else {
                                    LessonRow(lesson: lesson, showsClass: showsClass, ended: rows[index].ended, showsTeacher: true)
                                }
                            }
                        }
                    }
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
        // The extra-large size has a column for the teachers instead of lines.
        .enlargedToFit(family != .systemMedium, wraps: showsMessage, teacherLines: !showsMessage && family != .systemExtraLarge)
        .measuresRowWidth()
        .widgetFrame()
    }
}

/// Measures the columns once for all rows, at the text size being tried.
private struct TodayColumnsReader<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    @Environment(\.showsEveryRow) private var isEnlarged
    let lessons: [WidgetSnapshot.Lesson]
    let showsClass: Bool
    @ViewBuilder let content: (TodayColumns?) -> Content

    var body: some View {
        content(TodayColumns(lessons, showsClass: showsClass, width: width, size: typeSize, enlarged: isEnlarged))
    }
}

private extension TodayTimetableView {
    /// The row that is kept longest, with its time below and then without it.
    func shortRows(_ rows: [WidgetSnapshot.TodayRow], priority: PersonalEventWidgetPriority) -> [AnyView] {
        guard let index = WidgetSnapshot.shownRows(rows, count: 1, priority: priority).first else { return [] }
        return [true, false].map { AnyView(TodayShortRow(row: rows[index], others: rows.count - 1, showsTime: $0)) }
    }
}

/// The only row of the medium size when large text leaves no height for a whole one: the periods or the dot and the
/// name, with the number of the other rows at the end of the last line.
private struct TodayShortRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    let row: WidgetSnapshot.TodayRow
    let others: Int
    let showsTime: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
                name
                if !showsTime {
                    Spacer(minLength: 0)
                    MoreRows(count: others).fixedSize()
                }
            }
            if showsTime {
                HStack(alignment: .firstTextBaseline, spacing: LessonRowMetrics.spacing) {
                    Text(timeText).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 0)
                    MoreRows(count: others).fixedSize()
                }
            }
        }
        .opacity(row.ended ? 0.5 : 1)
        // What is left out of sight is still read.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.filter { !$0.isEmpty }.joined(separator: " "))
    }

    private var label: [String] {
        let more = others > 0 ? NextLessonWidgetText.moreLessons(others) : ""
        return switch row.content {
        case .lesson(let lesson):
            [lesson.periodText, lesson.timeText, lesson.subject, lesson.changed ? NextLessonWidgetText.changed : "", more]
        case .personal(let event): [event.timeText, event.title, more]
        }
    }

    private var timeText: String {
        switch row.content {
        case .lesson(let lesson): lesson.timeText
        case .personal(let event): event.timeText
        }
    }

    @ViewBuilder private var name: some View {
        switch row.content {
        case .lesson(let lesson):
            let layout = self.layout(lesson)
            if layout.showsPeriod { LeadingLabel(text: lesson.periodText, widest: "", small: true) }
            Text(layout.subject).font(.subheadline.weight(.medium)).lineLimit(1)
            ChangedSymbol(lesson: lesson)
        case .personal(let event):
            PersonalEventDot(event: event)
            Text(verbatim: event.title).font(.subheadline.weight(.medium)).lineLimit(1)
        }
    }

    /// The first spelling that fits beside the rest of the line. The largest text sizes leave out the periods, which
    /// would leave hardly a character of the subject.
    private func layout(_ lesson: WidgetSnapshot.Lesson) -> (showsPeriod: Bool, subject: String) {
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: true)
        let count = showsTime || others == 0 ? 0 : LessonRowMetrics.spacing * 2 + metrics.detail(NextLessonWidgetText.moreLessons(others))
        let whole = width - metrics.symbol - count, beside = whole - metrics.period
        let shortest = lesson.subjects.map { metrics.subject($0) }.min() ?? 0
        let showsPeriod = beside >= min(shortest, metrics.size(.subheadline) * 4)
        let free = showsPeriod ? beside : whole
        return (showsPeriod, lesson.subjects.first { metrics.subject($0) <= free } ?? lesson.subjects.last ?? lesson.subject)
    }
}

// MARK: - Week

struct WeekTimetableWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekTimetable", provider: SnapshotProvider()) { entry in
            WeekTimetableView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.weekName)
        .description(NextLessonWidgetText.weekDescription)
        .supportedFamilies([.systemLarge, .systemExtraLarge])
    }
}

/// The week as in the app's timetable: one row per period, and a card with the short names over the
/// periods of each lesson.
struct WeekTimetableView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: SnapshotEntry

    private let gap: CGFloat = 2
    private let periodWidth: CGFloat = 14
    private let headerHeight: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeading(text: NextLessonWidgetText.weekName)
            if let week = entry.snapshot?.week(at: entry.date) {
                GeometryReader { proxy in grid(week, size: proxy.size) }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
        .widgetFrame()
    }

    private func grid(_ week: [WidgetSnapshot.Day], size: CGSize) -> some View {
        let column = max(1, (size.width - periodWidth) / CGFloat(max(1, week.count)) - gap)
        let allDayLines = min(Self.maximumAllDayLines, week.map(\.allDayEvents.count).max() ?? 0)
        let top = headerHeight + CGFloat(allDayLines) * Self.allDayHeight + gap
        let layout = WidgetSnapshot.weekLayout(week, height: size.height - top, spacing: gap,
                                               style: entry.snapshot?.personalStyle ?? .frame)
        let today = WidgetSnapshot.dayString(entry.date)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(layout.origins.enumerated()), id: \.offset) { index, origin in
                Text(verbatim: "\(index + 1)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: periodWidth, height: layout.row, alignment: .leading)
                    .offset(y: top + origin)
                    .accessibilityHidden(true)
            }
            ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                dayColumn(day, isToday: day.day == today, layout: layout, boxes: layout.boxes[index], top: top, column: column)
                    .offset(x: periodWidth + gap + CGFloat(index) * (column + gap))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private static let maximumAllDayLines = 2
    private static let allDayHeight: CGFloat = 13

    private func dayColumn(_ day: WidgetSnapshot.Day, isToday: Bool, layout: WidgetSnapshot.WeekLayout,
                           boxes: [PersonalEventGrid.Box], top: CGFloat, column: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Text(day.shortDateText ?? day.dateText)
                .font(.caption2.weight(isToday ? .bold : .regular)).foregroundStyle(isToday ? .primary : .secondary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: column, height: headerHeight)
            allDayEvents(day, column: column).offset(y: headerHeight)
            if boxes.isEmpty {
                lessons(day, layout: layout, boxes: boxes, column: column).offset(y: top)
            } else {
                ZStack(alignment: .topLeading) {
                    lessons(day, layout: layout, boxes: boxes, column: column)
                    // Nothing of a covered lesson shows through; the color alone would not hide it on a tinted Home Screen.
                    ForEach(Array(boxes.enumerated()), id: \.offset) { _, box in
                        if let lane = WeekEventBox.lane(box, column: column) {
                            RoundedRectangle(cornerRadius: WeekEventBox.radius(box.height))
                                .frame(width: lane.width, height: box.height)
                                .offset(x: lane.x, y: box.y)
                                .blendMode(.destinationOut)
                        }
                    }
                }
                .frame(width: column, height: layout.height, alignment: .topLeading)
                .compositingGroup()
                .offset(y: top)
                ForEach(Array(boxes.enumerated()), id: \.offset) { _, box in
                    let events = day.timedEvents
                    WeekEventBox(box: box, events: events, dateText: day.dateText, column: column,
                                 names: frameNames(at: box.y, day: day, boxes: boxes, layout: layout))
                        .offset(y: top + box.y)
                }
            }
        }
        .frame(width: column, alignment: .topLeading)
    }

    /// Below the date: at most two lines, the second one with how many more there are.
    @ViewBuilder private func allDayEvents(_ day: WidgetSnapshot.Day, column: CGFloat) -> some View {
        let events = day.allDayEvents
        if !events.isEmpty {
            let named = events.count > Self.maximumAllDayLines ? Self.maximumAllDayLines - 1 : events.count
            VStack(spacing: 1) {
                ForEach(Array(events.prefix(named).enumerated()), id: \.offset) { _, event in
                    Text(verbatim: event.title).font(.system(size: WeekEventBox.nameSize, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 2)
                        .frame(width: column, height: Self.allDayHeight - 1)
                        .background { WeekEventBox.fill(event, RoundedRectangle(cornerRadius: 3), scheme: scheme) }
                        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(event.tint, lineWidth: 0.5) }
                }
                if events.count > named {
                    Text(NextLessonWidgetText.moreLessons(events.count - named)).font(.system(size: WeekEventBox.nameSize))
                        .foregroundStyle(.secondary).lineLimit(1).frame(width: column, height: Self.allDayHeight - 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(([day.dateText, events[0].timeText] + events.map(\.title)).joined(separator: " "))
        }
    }

    @ViewBuilder private func lessons(_ day: WidgetSnapshot.Day, layout: WidgetSnapshot.WeekLayout,
                                      boxes: [PersonalEventGrid.Box], column: CGFloat) -> some View {
        if day.lessons.isEmpty {
            let note = [day.note, day.unconfirmed == true ? NextLessonWidgetText.unconfirmedDay : nil].compactMap { $0 }.joined(separator: "\n")
            if !note.isEmpty {
                Text(note).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                    .padding(2)
                    .frame(width: column, height: layout.height)
                    .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 5))
            }
        } else {
            ZStack(alignment: .topLeading) {
                ForEach(Array(WidgetSnapshot.weekCards(day).enumerated()), id: \.offset) { _, card in
                    let width = (column + gap) / CGFloat(card.laneCount) - gap
                    let place = layout.card(card.lesson.startPeriod, card.lesson.endPeriod)
                    cardView(card, day: day, width: width, height: place.height,
                             names: frameNames(at: place.y, day: day, boxes: boxes, layout: layout))
                        .offset(x: CGFloat(card.lane) * (width + gap), y: place.y)
                }
            }
        }
    }

    /// The names at the top of the frames that start at `y`, for the lowest lesson that starts there.
    private func frameNames(at y: CGFloat, day: WidgetSnapshot.Day, boxes: [PersonalEventGrid.Box],
                            layout: WidgetSnapshot.WeekLayout) -> WeekFrameNames? {
        let count = boxes.filter { box in
            if case .frame = box.style { abs(box.y - y) < 0.5 } else { false }
        }.count
        guard count > 0 else { return nil }
        let heights = day.lessons.map { layout.card($0.startPeriod, $0.endPeriod) }.filter { abs($0.y - y) < 0.5 }.map(\.height)
        return WeekFrameNames(count: count, height: heights.min() ?? layout.row)
    }

    /// The subject first, then the count of hidden lessons, the room and the teacher, as far as whole lines fit.
    private func cardView(_ card: WidgetSnapshot.WeekCard, day: WidgetSnapshot.Day, width: CGFloat, height cardHeight: CGFloat,
                          names: WeekFrameNames?) -> some View {
        let lesson = card.lesson
        let large = family == .systemExtraLarge
        // Below the names of the events that frame the lesson.
        let height = cardHeight - (names?.bottom ?? 0) - (names?.inset ?? 0)
        // The frames already keep the text off the card's edge.
        let margin: CGFloat = names == nil ? 4 : 2
        let side = max(2, (names?.inset ?? 0) + 0.5)
        let subjectSize: CGFloat = large ? 12 : 10.5, detailSize: CGFloat = large ? 9 : 8.5
        let subjectLine = subjectSize * 1.25, detailLine = detailSize * 1.25
        // A framed lesson of one period keeps only its subject.
        let subjectOnly = names != nil && lesson.startPeriod == lesson.endPeriod
        let teacher = subjectOnly ? "" : lesson.cell?.teacher ?? "", room = subjectOnly ? "" : lesson.cell?.room ?? lesson.room
        let hidden = card.hidden > 0 ? NextLessonWidgetText.moreLessons(card.hidden) : ""
        // Two subject lines only when every other line still fits.
        let wanted = [hidden, teacher, room].filter { !$0.isEmpty }
        let subjectLines = height - margin >= subjectLine * 2 + detailLine * CGFloat(wanted.count) ? 2 : 1
        let free = max(0, Int((height - margin - subjectLine * CGFloat(subjectLines)) / detailLine))
        // In reading order: teacher, room, hidden count; the count is kept first, then the room.
        let lines = [teacher, room, hidden]
        let kept = Set([2, 1, 0].filter { !lines[$0].isEmpty }.prefix(free))
        let label = [day.dateText, lesson.periodText, lesson.subject, lesson.cell?.teacher ?? "", lesson.cell?.room ?? lesson.room, lesson.changed ? NextLessonWidgetText.changed : "", hidden]
        return VStack(spacing: 0) {
            FittingSpelling(values: lesson.cell?.subjects ?? [lesson.subject])
                .font(.system(size: subjectSize, weight: .semibold)).lineLimit(subjectLines).minimumScaleFactor(0.75)
            ForEach([0, 1, 2].filter(kept.contains), id: \.self) { index in
                // Not the hierarchical style: on a changed card it would be a pale orange.
                FittingSpelling(values: index == 1 ? lesson.cell?.rooms ?? [room] : [lines[index]]).font(.system(size: detailSize)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Color.secondary)
            }
        }
        .multilineTextAlignment(.center)
        // The frames go around the whole column, so a card beside another one touches them on one side only.
        .padding(.leading, card.lane == 0 ? side : 2)
        .padding(.trailing, card.lane == card.laneCount - 1 ? side : 2)
        .frame(width: max(1, width), height: max(1, height))
        .padding(.top, names?.bottom ?? 0)
        .padding(.bottom, names?.inset ?? 0)
        .foregroundStyle(lesson.changed ? Color.orange : Color.primary)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            // An outline, because a tinted Home Screen removes the color.
            if lesson.changed { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.orange, lineWidth: 1) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.filter { !$0.isEmpty }.joined(separator: " "))
    }
}

/// The names inside the frames of the events from exactly a lesson's start to a lesson's end: as many as leave room
/// for the subject between the frames, and at least one. The events without a name are counted in the last line.
private struct WeekFrameNames {
    static let subjectHeight: CGFloat = 14
    let count: Int
    /// The lines at the top, of which the last one is only the count when there are several and a name is left out.
    let lines: Int
    let line: CGFloat
    let step: CGFloat
    let strip: CGFloat

    init(count: Int, height: CGFloat) {
        self.count = count
        line = count > 2 ? 1 : 1.5
        step = count > 2 ? 1.5 : 2
        strip = min(11, max(1, height * 0.45))
        let inset = CGFloat(count - 1) * step + line
        lines = min(count, max(1, Int((height - Self.subjectHeight - inset * 2) / strip)))
    }

    /// The events with a name.
    var named: Int { lines < count && lines > 1 ? lines - 1 : lines }

    /// The inner edge of the innermost frame.
    var inset: CGFloat { CGFloat(count - 1) * step + line }
    var bottom: CGFloat { inset + CGFloat(lines) * strip }
}

/// A timed event of the week widget, as in the app's timetable (PersonalEventBoxes) but without its time.
private struct WeekEventBox: View {
    @Environment(\.colorScheme) private var scheme
    static let nameSize: CGFloat = 8.5
    private static let cardRadius: CGFloat = 5

    let box: PersonalEventGrid.Box
    let events: [WidgetSnapshot.Personal]
    let dateText: String
    let column: CGFloat
    let names: WeekFrameNames?

    var body: some View {
        if let index = Int(box.item.event.id), events.indices.contains(index) {
            switch box.style {
            case .filled: filled(events[index])
            case .frame(let place, _): if let names { frame(events[index], place: place, names: names) }
            case .outline: EmptyView()
            }
        }
    }

    static func radius(_ height: CGFloat) -> CGFloat { min(cardRadius, height / 2) }

    /// The part of the column that a box takes beside others at the same time.
    static func lane(_ box: PersonalEventGrid.Box, column: CGFloat) -> (x: CGFloat, width: CGFloat)? {
        guard case .filled(let lane, let lanes) = box.style else { return nil }
        let width = column / CGFloat(max(1, lanes))
        return (CGFloat(lane) * width, width)
    }

    /// The mix of PersonalEventStyle.fill, but translucent, because iOS replaces the widget's background on a tinted or clear Home Screen.
    static func fill(_ event: WidgetSnapshot.Personal, _ shape: some Shape, scheme: ColorScheme) -> some View {
        shape.fill(event.tint.opacity(scheme == .dark ? 0.42 : 0.22))
    }

    @ViewBuilder private func filled(_ event: WidgetSnapshot.Personal) -> some View {
        if let lane = Self.lane(box, column: column) {
            let shape = RoundedRectangle(cornerRadius: Self.radius(box.height))
            // A little larger where the height allows; without room for the smallest size only the color is left.
            let size = min(10, max(Self.nameSize, box.height * 0.5)), line = size * 1.2
            Group {
                if box.height + 0.5 >= line {
                    Text(verbatim: event.title).font(.system(size: size, weight: .semibold))
                        .lineLimit(max(1, Int(box.height / line))).multilineTextAlignment(.center)
                } else {
                    Color.clear
                }
            }
            .padding(.horizontal, 2)
            .frame(width: lane.width, height: box.height)
            .background { Self.fill(event, shape, scheme: scheme) }
            .overlay { shape.strokeBorder(event.tint, lineWidth: 0.75) }
            .clipShape(shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([dateText, event.timeText, event.title].joined(separator: " "))
            .offset(x: lane.x)
        }
    }

    private func frame(_ event: WidgetSnapshot.Personal, place: Int, names: WeekFrameNames) -> some View {
        let inset = CGFloat(place) * names.step
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: max(0, Self.cardRadius - inset)).strokeBorder(event.tint, lineWidth: names.line)
                .frame(width: max(0, column - inset * 2), height: max(0, box.height - inset * 2))
                .offset(x: inset, y: inset)
            if place < names.lines {
                HStack(spacing: 2) {
                    if place < names.named { Text(verbatim: event.title).fontWeight(.semibold) }
                    // Beside a name only when there is a single line.
                    if place == names.lines - 1 && names.count > names.named {
                        Text(NextLessonWidgetText.moreLessons(names.count - names.named)).fixedSize()
                    }
                }
                .font(.system(size: min(Self.nameSize, names.strip / 1.2))).lineLimit(1)
                .padding(.horizontal, 1)
                .frame(width: max(0, column - names.inset * 2), height: names.strip)
                .background { if place < names.named { Self.fill(event, Rectangle(), scheme: scheme) } }
                .offset(x: names.inset, y: names.inset + CGFloat(place) * names.strip)
            }
        }
        .frame(width: column, height: box.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([dateText, event.timeText, event.title].joined(separator: " "))
    }
}

/// The first spelling that fits one line at full size, as on the timetable's cards; the last one when
/// none does, which then wraps or shrinks as far as the card allows.
private struct FittingSpelling: View {
    let values: [String]

    var body: some View {
        if values.count > 1 {
            ViewThatFits(in: .horizontal) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in Text(value) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(values[0])
        } else {
            Text(values.first ?? "")
        }
    }
}

// MARK: - Changes

struct TimetableChangesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TimetableChanges", provider: SnapshotProvider()) { entry in
            TimetableChangesView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.changesName)
        .description(NextLessonWidgetText.changesDescription)
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct TimetableChangesView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.changesName)
            if let changes = entry.snapshot?.upcomingChanges(at: entry.date) {
                if changes.isEmpty {
                    WidgetMessage(text: entry.snapshot?.lacksChanges == true ? NextLessonWidgetText.lacksChanges : NextLessonWidgetText.noChanges)
                } else {
                    if family == .systemMedium {
                        FittingRows(counts: [3, 2, 1], total: changes.count) { index in
                            VStack(alignment: .leading, spacing: 0) {
                                Text([changes[index].dateText, changes[index].period, changes[index].classes].filter { !$0.isEmpty }.joined(separator: "  "))
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                Text(changes[index].summary).font(.subheadline).lineLimit(1)
                            }
                        }
                    } else {
                        FittingRows(counts: Array((1...6).reversed()), total: changes.count) { index in
                            VStack(alignment: .leading, spacing: 0) {
                                Text([changes[index].dateText, changes[index].period, changes[index].classes].filter { !$0.isEmpty }.joined(separator: "  "))
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                Text(changes[index].summary).font(.subheadline).lineLimit(2)
                            }
                        }
                    }
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
        .enlargedToFit(family != .systemMedium, wraps: true)
        .widgetFrame()
    }
}

// MARK: - School events

struct SchoolEventsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchoolEvents", provider: SnapshotProvider()) { entry in
            SchoolEventsView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.eventsName)
        .description(NextLessonWidgetText.eventsDescription)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct SchoolEventsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var limit: Int { family == .systemSmall ? 2 : 8 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.eventsName)
            if let events = entry.snapshot?.upcomingEvents(at: entry.date) {
                if events.isEmpty {
                    WidgetMessage(text: entry.snapshot?.lacksEvents == true ? NextLessonWidgetText.lacksEvents : NextLessonWidgetText.noEvents)
                } else {
                    if family == .systemMedium {
                        FittingRows(counts: [5, 4, 3, 2, 1], total: events.count) { index in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(events[index].title).font(.subheadline).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(events[index].dateText).font(.caption2).foregroundStyle(.secondary)
                                    .lineLimit(1).layoutPriority(1)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } else {
                        FittingRows(counts: Array((1...limit).reversed()), total: events.count) { index in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(events[index].dateText).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                Text(events[index].title).font(.subheadline).lineLimit(family == .systemSmall ? 2 : 1)
                            }
                        }
                    }
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
        .enlargedToFit(family != .systemMedium, wraps: entry.snapshot?.upcomingEvents(at: entry.date)?.isEmpty ?? true)
        .widgetFrame()
    }
}

// MARK: - Countdown

struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Countdown", provider: SnapshotProvider()) { entry in
            CountdownView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.countdownName)
        .description(NextLessonWidgetText.countdownDescription)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct CountdownView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize
    let entry: SnapshotEntry

    private var items: [(countdown: WidgetSnapshot.Countdown, phase: WidgetSnapshot.CountdownPhase)]? {
        entry.snapshot?.countdowns(at: entry.date).map { Array($0.prefix(3)) }
    }

    private var message: String { items == nil ? NextLessonWidgetText.stale : NextLessonWidgetText.noCountdowns }

    private func label(_ phase: WidgetSnapshot.CountdownPhase) -> String { NextLessonWidgetText.phase(phase) }

    var body: some View {
        content.widgetFrame(family == .accessoryRectangular ? .leading : .topLeading)
    }

    /// Small: the first countdown large, the others in one line each. Medium: side by side. Large: one row each.
    @ViewBuilder private func home(_ items: [(countdown: WidgetSnapshot.Countdown, phase: WidgetSnapshot.CountdownPhase)]) -> some View {
        switch family {
        case .systemSmall:
            card(items[0].countdown, items[0].phase, number: 44)
            ForEach(Array(items.dropFirst().enumerated()), id: \.offset) { _, item in
                Text("\(item.countdown.title) \(short(item.phase))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel("\(item.countdown.title) \(label(item.phase))")
            }
        case .systemMedium where typeSize > (items.count == 3 ? .xLarge : .xxLarge):
            // Cards would cut large text; one line each keeps the user's size.
            FittingRows(counts: [3, 2, 1], total: items.count) { index in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(items[index].countdown.title).font(.headline).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(short(items[index].phase)).font(.headline.monospacedDigit()).lineLimit(1).layoutPriority(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(items[index].countdown.title) \(label(items[index].phase))")
            }
        case .systemMedium, .systemExtraLarge:
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    card(item.countdown, item.phase, number: family == .systemExtraLarge ? 96 : items.count == 1 ? 64 : items.count == 2 ? 52 : 40)
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        default:
            // One layout for every row, so that rows with and without dates look the same.
            ViewThatFits(in: .vertical) {
                rows(items) { card($0, $1, number: 56, titleLines: items.count == 3 ? 1 : 2, reservesDates: true) }
                rows(items) { card($0, $1, number: 36, titleLines: 1, reservesDates: true) }
                rows(items) { line($0, $1, showsDates: true) }
                rows(items) { line($0, $1, showsDates: false) }
            }
        }
    }

    private func rows<Row: View>(_ items: [(countdown: WidgetSnapshot.Countdown, phase: WidgetSnapshot.CountdownPhase)],
                                 @ViewBuilder row: @escaping (WidgetSnapshot.Countdown, WidgetSnapshot.CountdownPhase) -> Row) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                row(item.countdown, item.phase)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    /// The title beside the days left, which are never cut; for rows too low for a card.
    private func line(_ countdown: WidgetSnapshot.Countdown, _ phase: WidgetSnapshot.CountdownPhase, showsDates: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(countdown.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                if showsDates, let dates = countdown.dateText {
                    Text(dates).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            Spacer(minLength: 4)
            Group {
                if showsDates {
                    Text(emphasized(phase, number: 36))
                } else {
                    Text(short(phase)).font(.headline.monospacedDigit())
                }
            }
            .lineLimit(1).minimumScaleFactor(0.4).layoutPriority(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(countdown, phase))
    }

    private func spoken(_ countdown: WidgetSnapshot.Countdown, _ phase: WidgetSnapshot.CountdownPhase) -> String {
        [countdown.title, label(phase), countdown.dateText ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func short(_ phase: WidgetSnapshot.CountdownPhase) -> String {
        if case .before(let days) = phase { return NextLessonWidgetText.daysLeft(days) }
        return label(phase)
    }

    /// The title, the days left with a large number (or 「今日」 and so on), and the dates.
    private func card(_ countdown: WidgetSnapshot.Countdown, _ phase: WidgetSnapshot.CountdownPhase, number: CGFloat,
                      titleLines: Int = 2, reservesDates: Bool = false) -> some View {
        let isExtraLarge = family == .systemExtraLarge
        return VStack(alignment: .leading, spacing: 2) {
            Text(countdown.title).font(isExtraLarge ? .title2.weight(.semibold) : .headline).lineLimit(titleLines).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Text(emphasized(phase, number: number)).lineLimit(1).minimumScaleFactor(0.3)
            if let dates = countdown.dateText ?? (reservesDates ? " " : nil) {
                Text(dates).font(isExtraLarge ? .title3 : .footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(countdown, phase))
    }

    private func emphasized(_ phase: WidgetSnapshot.CountdownPhase, number: CGFloat) -> AttributedString {
        var text = AttributedString(short(phase))
        guard case .before(let days) = phase, let range = text.range(of: String(days)) else {
            text.font = .system(size: number * 0.6, weight: .bold, design: .rounded)
            return text
        }
        text.font = .title3.weight(.semibold)
        text[range].font = .system(size: number, weight: .bold, design: .rounded)
        return text
    }

    @ViewBuilder private var content: some View {
        let items = items ?? []
        switch family {
        case .accessoryInline:
            if let item = items.first { Text("\(item.countdown.title) \(label(item.phase))") } else { Text(message) }
        case .accessoryCircular:
            if let item = items.first {
                VStack(spacing: 0) {
                    if case .before(let days) = item.phase {
                        Text(NextLessonWidgetText.days(days)).font(.title3.weight(.semibold).monospacedDigit()).minimumScaleFactor(0.5)
                    } else {
                        Text(label(item.phase)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    Text(item.countdown.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(item.countdown.title) \(label(item.phase))")
            } else {
                Image(systemName: "hourglass").font(.title3).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(message)
            }
        case .accessoryRectangular:
            if items.isEmpty {
                Text(message).font(.caption).lineLimit(3)
            } else {
                VStack(alignment: .leading, spacing: items.count == 2 ? 4 : 1) {
                    if items.count == 1 {
                        Text(items[0].countdown.title).font(.caption).lineLimit(1)
                        Text(short(items[0].phase)).font(.headline).lineLimit(1)
                    } else {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(item.countdown.title).lineLimit(1)
                                Spacer(minLength: 0)
                                Text(short(item.phase)).fontWeight(.semibold).lineLimit(1).layoutPriority(1)
                            }
                            .font(.caption)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(items.map { "\($0.countdown.title) \(label($0.phase))" }.joined(separator: "\n"))
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                // The days left explain themselves; only the empty widget needs its name.
                if items.isEmpty {
                    WidgetHeading(text: NextLessonWidgetText.countdownName)
                    WidgetMessage(text: message)
                } else {
                    home(items)
                }
            }
        }
    }
}
