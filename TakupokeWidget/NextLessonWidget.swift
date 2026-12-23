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

    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: WidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshotStore.load()
        let dates = [now] + (snapshot?.timelineDates(after: now, lessons: showsCurrentLesson) ?? [])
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
            .containerBackground(.fill.tertiary, for: .widget)
    }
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

    let lesson: WidgetSnapshot.Lesson
    let width: CGFloat
    let small: Bool
    let traits: UITraitCollection

    init(_ lesson: WidgetSnapshot.Lesson, width: CGFloat, size: DynamicTypeSize, small: Bool) {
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

    var period: CGFloat { leading(lesson.periodText, widest: Self.widestPeriod) }
    var time: CGFloat { leading(lesson.timeText, widest: Self.widestTime) }
    func subject(_ text: String, _ style: UIFont.TextStyle = .subheadline) -> CGFloat {
        measured(text, .systemFont(ofSize: size(style), weight: .medium))
    }
    /// At the scaled size itself, because small text has wider letter spacing than large text made smaller.
    func digits(_ text: String, scale: CGFloat) -> CGFloat {
        measured(text, .monospacedDigitSystemFont(ofSize: size(.subheadline) * scale, weight: .regular))
    }
    func detail(_ text: String) -> CGFloat { measured(text, .systemFont(ofSize: size(.caption2))) }
    var badge: CGFloat {
        lesson.changed ? Self.badgeSpacing + measured(NextLessonWidgetText.changed, .systemFont(ofSize: size(.caption2), weight: .semibold)) : 0
    }
    /// The symbol of a change; a little more than its width.
    var symbol: CGFloat { lesson.changed ? Self.spacing + size(.caption2) * 1.5 : 0 }
}

private extension View {
    /// Larger text while everything still fits; never smaller than the user's text size.
    /// `wraps` is for text that may take more lines, where only the height counts.
    func enlargedToFit(_ enabled: Bool = true, wraps: Bool = false) -> some View {
        modifier(EnlargedToFit(enabled: enabled, axes: wraps ? .vertical : [.horizontal, .vertical]))
    }
}

private extension EnvironmentValues {
    /// Set while a larger text size is tried, so that enlarging never hides a row.
    @Entry var showsEveryRow = false
}

private struct EnlargedToFit: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    let enabled: Bool
    let axes: Axis.Set

    func body(content: Content) -> some View {
        if enabled {
            ViewThatFits(in: axes) {
                content.dynamicTypeSize(max(size, .accessibility1)).environment(\.showsEveryRow, true)
                content.dynamicTypeSize(max(size, .xxxLarge)).environment(\.showsEveryRow, true)
                content.dynamicTypeSize(max(size, .xLarge)).environment(\.showsEveryRow, true)
                content
            }
        } else {
            content
        }
    }
}

/// One lesson as a row of the today's and next-lesson lists.
private struct LessonRow: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.rowWidth) private var width
    @Environment(\.showsEveryRow) private var isEnlarged
    let lesson: WidgetSnapshot.Lesson
    let showsClass: Bool
    var ended = false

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
                        .accessibilityLabel(details(lesson.room, timeBeside: layout.timeBeside))
                }
            }
            Spacer(minLength: 0)
        }
        .opacity(ended ? 0.5 : 1)
    }

    private var small: Bool { family == .systemMedium }

    private func details(_ room: String, timeBeside: Bool) -> String {
        ((timeBeside ? [] : [lesson.timeText]) + [room] + (showsClass ? [lesson.className] : [])).filter { !$0.isEmpty }.joined(separator: "  ")
    }

    /// The time follows the periods; it moves below only when even the shortest subject would be cut.
    /// A long room is shortened in its own line and does not move the time.
    private var layout: (timeBeside: Bool, subject: String, details: String) {
        // Text is enlarged only while the full names fit.
        if isEnlarged { return (true, lesson.subject, details(lesson.room, timeBeside: true)) }
        let metrics = LessonRowMetrics(lesson, width: width, size: typeSize, small: small)
        let below = width - metrics.period, beside = below - metrics.time
        func subject(_ width: CGFloat) -> String? { lesson.subjects.first { metrics.subject($0) + metrics.badge <= width } }
        let short = subject(beside)
        let timeBeside = short != nil
        let rooms = lesson.rooms.map { details($0, timeBeside: timeBeside) }
        return (timeBeside, short ?? subject(below) ?? lesson.subjects.last ?? lesson.subject,
                rooms.first { metrics.detail($0) <= (timeBeside ? beside : below) } ?? rooms.last ?? "")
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

/// As many rows as fit the height, trying the larger counts first, with the rest counted below.
private struct FittingRows<Row: View>: View {
    @Environment(\.showsEveryRow) private var showsEveryRow
    let counts: [Int]
    let total: Int
    var spacing: CGFloat = 5
    @ViewBuilder let row: (Int) -> Row

    var body: some View {
        if showsEveryRow {
            rows(counts.first ?? 0)
        } else {
            ViewThatFits(in: .vertical) {
                ForEach(Array(counts.enumerated()), id: \.offset) { _, count in rows(count) }
                MoreRows(count: total)
            }
        }
    }

    private func rows(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(0..<min(count, total), id: \.self) { row($0) }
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
        default: list.enlargedToFit(family != .systemMedium, wraps: showsMessage).measuresRowWidth().widgetFrame()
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
        case .stale: NextLessonWidgetText.stale
        }
    }

    private func heading(_ inProgress: Bool) -> String {
        inProgress ? NextLessonWidgetText.inProgress : NextLessonWidgetText.upcoming
    }

    @ViewBuilder private var inline: some View {
        if case .lessons(let lessons, _, _) = today, let lesson = lessons.first {
            Text("\(lesson.periodText) \(lesson.subject)")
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
                    LessonRow(lesson: lesson, showsClass: showsClass)
                }
                if !later.isEmpty && medium {
                    WidgetHeading(text: NextLessonWidgetText.later)
                    FittingRows(counts: [4, 3, 2, 1], total: later.count, spacing: 3) { CompactLessonRow(lesson: later[$0], showsClass: showsClass) }
                } else if !later.isEmpty {
                    WidgetHeading(text: NextLessonWidgetText.later)
                    FittingRows(counts: Array((1...limit).reversed()), total: later.count) { LessonRow(lesson: later[$0], showsClass: showsClass) }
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
        StaticConfiguration(kind: "TodayTimetable", provider: SnapshotProvider(showsCurrentLesson: true)) { entry in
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
        return day.lessons.isEmpty && day.note == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.todayName)
            if let snapshot = entry.snapshot, let day = snapshot.today(at: entry.date) {
                if let note = day.note { Text(note).font(.caption.weight(.semibold)).lineLimit(1) }
                if day.lessons.isEmpty {
                    if day.note == nil { WidgetMessage(text: NextLessonWidgetText.noLessons) }
                } else {
                    let showsClass = snapshot.showsClass(on: day)
                    if family == .systemMedium {
                        FittingRows(counts: [6, 5, 4, 3, 2, 1], total: day.lessons.count) { index in
                            CompactLessonRow(lesson: day.lessons[index], showsClass: showsClass,
                                             ended: day.lessons[index].end <= entry.date)
                        }
                    } else {
                        FittingRows(counts: Array((1...8).reversed()), total: day.lessons.count) { index in
                            LessonRow(lesson: day.lessons[index], showsClass: showsClass, ended: day.lessons[index].end <= entry.date)
                        }
                    }
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
        .enlargedToFit(family != .systemMedium, wraps: showsMessage)
        .measuresRowWidth()
        .widgetFrame()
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
        let periods = WidgetSnapshot.weekPeriodCount(week)
        let column = max(1, (size.width - periodWidth) / CGFloat(max(1, week.count)) - gap)
        let row = max(1, (size.height - headerHeight) / CGFloat(periods) - gap)
        let today = WidgetSnapshot.dayString(entry.date)
        return ZStack(alignment: .topLeading) {
            ForEach(1...periods, id: \.self) { period in
                Text(verbatim: "\(period)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: periodWidth, height: row, alignment: .leading)
                    .offset(y: top(period, row: row))
                    .accessibilityHidden(true)
            }
            ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                dayColumn(day, isToday: day.day == today, periods: periods, column: column, row: row)
                    .offset(x: periodWidth + gap + CGFloat(index) * (column + gap))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func top(_ period: Int, row: CGFloat) -> CGFloat { headerHeight + gap + CGFloat(period - 1) * (row + gap) }

    private func dayColumn(_ day: WidgetSnapshot.Day, isToday: Bool, periods: Int, column: CGFloat, row: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Text(day.shortDateText ?? day.dateText)
                .font(.caption2.weight(isToday ? .bold : .regular)).foregroundStyle(isToday ? .primary : .secondary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: column, height: headerHeight)
            if day.lessons.isEmpty {
                if let note = day.note {
                    Text(note).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                        .padding(2)
                        .frame(width: column, height: CGFloat(periods) * (row + gap) - gap)
                        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 5))
                        .offset(y: top(1, row: row))
                }
            } else {
                ForEach(Array(WidgetSnapshot.weekCards(day).enumerated()), id: \.offset) { _, card in
                    let width = (column + gap) / CGFloat(card.laneCount) - gap
                    let count = CGFloat(card.lesson.endPeriod - card.lesson.startPeriod + 1)
                    cardView(card, day: day, width: width, height: count * (row + gap) - gap)
                        .offset(x: CGFloat(card.lane) * (width + gap), y: top(card.lesson.startPeriod, row: row))
                }
            }
        }
        .frame(width: column, alignment: .topLeading)
    }

    /// The subject first, then the count of hidden lessons, the room and the teacher, as far as whole lines fit.
    private func cardView(_ card: WidgetSnapshot.WeekCard, day: WidgetSnapshot.Day, width: CGFloat, height: CGFloat) -> some View {
        let lesson = card.lesson
        let large = family == .systemExtraLarge
        let subjectSize: CGFloat = large ? 12 : 10.5, detailSize: CGFloat = large ? 9 : 8.5
        let subjectLine = subjectSize * 1.25, detailLine = detailSize * 1.25
        let teacher = lesson.cell?.teacher ?? "", room = lesson.cell?.room ?? lesson.room
        let hidden = card.hidden > 0 ? NextLessonWidgetText.moreLessons(card.hidden) : ""
        // Two subject lines only when every other line still fits.
        let wanted = [hidden, teacher, room].filter { !$0.isEmpty }
        let subjectLines = height - 4 >= subjectLine * 2 + detailLine * CGFloat(wanted.count) ? 2 : 1
        let free = max(0, Int((height - 4 - subjectLine * CGFloat(subjectLines)) / detailLine))
        // In reading order: teacher, room, hidden count; the count is kept first, then the room.
        let lines = [teacher, room, hidden]
        let kept = Set([2, 1, 0].filter { !lines[$0].isEmpty }.prefix(free))
        let label = [day.dateText, lesson.periodText, lesson.subject, teacher, room, lesson.changed ? NextLessonWidgetText.changed : "", hidden]
        return VStack(spacing: 0) {
            FittingSpelling(values: lesson.cell?.subjects ?? [lesson.subject])
                .font(.system(size: subjectSize, weight: .semibold)).lineLimit(subjectLines).minimumScaleFactor(0.75)
            ForEach([0, 1, 2].filter(kept.contains), id: \.self) { index in
                // Not the hierarchical style: on a changed card it would be a pale orange.
                FittingSpelling(values: index == 1 ? lesson.cell?.rooms ?? [room] : [lines[index]]).font(.system(size: detailSize)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Color.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 2)
        .frame(width: max(1, width), height: max(1, height))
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
                    WidgetMessage(text: NextLessonWidgetText.noChanges)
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
                    WidgetMessage(text: NextLessonWidgetText.noEvents)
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
