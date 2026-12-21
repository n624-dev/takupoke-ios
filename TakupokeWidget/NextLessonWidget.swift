import SwiftUI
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
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: WidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshotStore.load()
        let dates = [now] + (snapshot?.refreshDates(after: now) ?? [])
        completion(Timeline(entries: dates.map { SnapshotEntry(date: $0, snapshot: snapshot) }, policy: .atEnd))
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

private struct MoreRows: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(NextLessonWidgetText.moreLessons(count)).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private extension View {
    func widgetFrame() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.fill.tertiary, for: .widget)
    }
}

private extension WidgetSnapshot.Lesson {
    var timeText: String { time ?? NextLessonWidgetText.unconfirmedTime }
    var periodText: String { NextLessonWidgetText.period(startPeriod, endPeriod) }
}

/// One lesson as a row of the today's and next-lesson lists.
private struct LessonRow: View {
    let lesson: WidgetSnapshot.Lesson
    let showsClass: Bool
    var ended = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(lesson.periodText).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                .fixedSize()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(lesson.subject).font(.subheadline.weight(.medium)).lineLimit(1)
                    if lesson.changed { ChangedBadge() }
                }
                Text(details).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .opacity(ended ? 0.5 : 1)
    }

    private var details: String {
        ([lesson.timeText, lesson.room] + (showsClass ? [lesson.className] : [])).filter { !$0.isEmpty }.joined(separator: "  ")
    }
}

// MARK: - Next lesson

struct NextLessonWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind is the #250 prototype's, so widgets already on the Home Screen are kept.
        StaticConfiguration(kind: "NextLesson", provider: SnapshotProvider()) { entry in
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
        case .accessoryRectangular: rectangular.widgetFrame()
        case .systemSmall: VStack(alignment: .leading, spacing: 4) { small }.widgetFrame()
        default: list.widgetFrame()
        }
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
                Text(lesson.subject).font(.headline).lineLimit(1)
                Text([lesson.timeText, lesson.room].filter { !$0.isEmpty }.joined(separator: "  "))
                    .font(.caption2).lineLimit(1)
            }
        } else {
            Text(message).font(.caption).lineLimit(3)
        }
    }

    @ViewBuilder private var small: some View {
        if case .lessons(let lessons, let inProgress, let showsClass) = today, let lesson = lessons.first {
            WidgetHeading(text: heading(inProgress))
            Text("\(lesson.periodText)  \(lesson.timeText)").font(.subheadline.monospacedDigit()).lineLimit(1)
                .minimumScaleFactor(0.7)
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
            let limit = family == .systemMedium ? 2 : 7
            let later = Array(lessons.dropFirst())
            VStack(alignment: .leading, spacing: 6) {
                WidgetHeading(text: heading(inProgress))
                LessonRow(lesson: lesson, showsClass: showsClass)
                if !later.isEmpty {
                    WidgetHeading(text: NextLessonWidgetText.later)
                    ForEach(Array(later.prefix(limit).enumerated()), id: \.offset) { _, lesson in
                        LessonRow(lesson: lesson, showsClass: showsClass)
                    }
                    MoreRows(count: later.count - limit)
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
        StaticConfiguration(kind: "TodayTimetable", provider: SnapshotProvider()) { entry in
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.todayName)
            if let snapshot = entry.snapshot, let day = snapshot.today(at: entry.date) {
                if let note = day.note { Text(note).font(.caption.weight(.semibold)).lineLimit(1) }
                if day.lessons.isEmpty {
                    if day.note == nil { WidgetMessage(text: NextLessonWidgetText.noLessons) }
                } else {
                    let limit = family == .systemMedium ? 3 : 8
                    let showsClass = snapshot.showsClass(on: day)
                    ForEach(Array(day.lessons.prefix(limit).enumerated()), id: \.offset) { _, lesson in
                        LessonRow(lesson: lesson, showsClass: showsClass, ended: lesson.end <= entry.date)
                    }
                    MoreRows(count: day.lessons.count - limit)
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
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

struct WeekTimetableView: View {
    let entry: SnapshotEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.weekName)
            if let week = entry.snapshot?.week(at: entry.date) {
                grid(week)
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
        .widgetFrame()
    }

    private func grid(_ week: [WidgetSnapshot.Day]) -> some View {
        let periods = Array(Set(week.flatMap { $0.lessons.map(\.startPeriod) })).sorted()
        let today = WidgetSnapshot.dayString(entry.date)
        return Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 3) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                ForEach(week, id: \.day) { day in
                    Text(day.dateText.isEmpty ? day.day : day.dateText)
                        .font(.caption2.weight(day.day == today ? .bold : .regular))
                        .foregroundStyle(day.day == today ? .primary : .secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ForEach(periods, id: \.self) { period in
                GridRow {
                    Text("\(period)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    ForEach(week, id: \.day) { day in
                        cell(day.lessons.filter { $0.startPeriod == period }, note: period == periods.first ? day.note : nil)
                    }
                }
            }
            if periods.isEmpty {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    ForEach(week, id: \.day) { day in cell([], note: day.note) }
                }
            }
        }
    }

    @ViewBuilder private func cell(_ lessons: [WidgetSnapshot.Lesson], note: String?) -> some View {
        if let lesson = lessons.first {
            VStack(alignment: .leading, spacing: 0) {
                Text(lesson.subject).font(.caption2.weight(.medium)).lineLimit(2).minimumScaleFactor(0.7)
                    .foregroundStyle(lessons.contains(where: \.changed) ? .orange : .primary)
                if lessons.count > 1 {
                    Text(NextLessonWidgetText.moreLessons(lessons.count - 1)).font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let note {
            Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(3).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 1)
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
                    let limit = family == .systemMedium ? 2 : 6
                    ForEach(Array(changes.prefix(limit).enumerated()), id: \.offset) { _, change in
                        VStack(alignment: .leading, spacing: 0) {
                            Text([change.dateText, change.period, change.classes].filter { !$0.isEmpty }.joined(separator: "  "))
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            Text(change.summary).font(.subheadline).lineLimit(2)
                        }
                    }
                    MoreRows(count: changes.count - limit)
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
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

    private var limit: Int {
        switch family {
        case .systemSmall: 2
        case .systemMedium: 3
        default: 8
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: NextLessonWidgetText.eventsName)
            if let events = entry.snapshot?.upcomingEvents(at: entry.date) {
                if events.isEmpty {
                    WidgetMessage(text: NextLessonWidgetText.noEvents)
                } else {
                    ForEach(Array(events.prefix(limit).enumerated()), id: \.offset) { _, event in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.dateText).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            Text(event.title).font(.subheadline).lineLimit(family == .systemSmall ? 2 : 1)
                        }
                    }
                    MoreRows(count: events.count - limit)
                }
            } else {
                WidgetMessage(text: NextLessonWidgetText.stale)
            }
        }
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
    let entry: SnapshotEntry

    private var items: [(countdown: WidgetSnapshot.Countdown, phase: WidgetSnapshot.CountdownPhase)]? {
        entry.snapshot?.countdowns(at: entry.date).map { Array($0.prefix(3)) }
    }

    private var message: String { items == nil ? NextLessonWidgetText.stale : NextLessonWidgetText.noCountdowns }

    private func label(_ phase: WidgetSnapshot.CountdownPhase) -> String { NextLessonWidgetText.phase(phase) }

    var body: some View {
        content.widgetFrame()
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
                        Text("\(days)").font(.title2.weight(.semibold).monospacedDigit()).minimumScaleFactor(0.5)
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
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Text("\(item.countdown.title) \(label(item.phase))").font(.caption).lineLimit(1)
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                WidgetHeading(text: NextLessonWidgetText.countdownName)
                if items.isEmpty {
                    WidgetMessage(text: message)
                } else {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.countdown.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Text(label(item.phase)).font(.headline.monospacedDigit()).lineLimit(1)
                        }
                    }
                }
            }
        }
    }
}
