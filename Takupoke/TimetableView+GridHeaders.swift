import SwiftUI
import UIKit

extension TimetableView {
    var periodHeadingFont: Font { .caption.bold() }
    var periodNumberFont: Font { gridFont(15, weight: .semibold) }
    var periodClockFont: Font { gridFont(9) }

    // Measure unconstrained SwiftUI text with the same fonts and environment as
    // the visible column. Include source times even in an events-only week so
    // hiding the period labels does not shift the day columns.
    func periodColumnMeasurement(standard: Bool) -> some View {
        let customRanges = self.times.current?.data.days.flatMap { $0.periods.map { "\($0.start)〜\($0.end)" } } ?? []
        let ranges = TimetableSchedule.normalPeriodTimes + customRanges + specials.flatMap { analysis in
            Array(analysis.periodTimes.values) + analysis.lessons.compactMap(\.timeRange)
        }
        let times = Set(ranges.map(TimetableDisplayText.periodTime)).sorted()
        return VStack(spacing: 0) {
            Text("時限").font(periodHeadingFont)
            // Two-digit periods (#259) can be wider than the times.
            ForEach(1...TimetablePeriods.limit, id: \.self) { period in
                Text(period, format: .number.locale(JapaneseDateDisplay.locale)).font(.system(size: 15 * (standard ? 1 : gridScale), weight: .semibold))
            }
            ForEach(times, id: \.self) { label in
                Text(label).font(.system(size: 9 * (standard ? 1 : gridScale)))
            }
        }
        .fixedSize()
        .background(GeometryReader { proxy in
            if standard {
                Color.clear.preference(key: StandardPeriodColumnWidthKey.self, value: proxy.size.width)
            } else {
                Color.clear.preference(key: PeriodColumnWidthKey.self, value: proxy.size.width)
            }
        })
        .hidden()
        .accessibilityHidden(true)
    }

    @ViewBuilder func dayHeaderCell(_ column: DayGridLayout) -> some View {
        let header = dayHeader(on: column.day, hasFullDayCard: column.fullDayEventTitle != nil, hasIssue: column.hasWarning)
        let identifier = "timetable-day-\(column.day.iso8601)"
        if !column.personalItems.isEmpty {
            // The events are their own button, so only the date carries the header's identifier.
            dayHeaderBox(VStack(spacing: 0) {
                header.accessibilityIdentifier(identifier)
                PersonalEventHeader(day: column.day, items: column.personalItems, showsBoxes: personalEventsModel.showsInTimetable) {
                    openPersonalEvents(on: column.day)
                }
            }, column: column)
        } else {
            dayHeaderBox(header, column: column).accessibilityIdentifier(identifier)
        }
    }

    private func dayHeaderBox(_ content: some View, column: DayGridLayout) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: column.width, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10)
                if column.day == today { shape.fill(weekControlColor).opacity(0.14) }
                else { shape.fill(Color(uiColor: .secondarySystemGroupedBackground)) }
            }
    }

    private func dayHeader(on day: SchoolDate, hasFullDayCard: Bool, hasIssue: Bool) -> some View {
        let plan = daySchedule.sourceIndex.plan(on:day)
        return VStack(alignment: .center, spacing: 2) {
            VStack(spacing: 0) {
                Text(JapaneseDateDisplay.numeric(day)).font(.subheadline.bold().monospacedDigit())
                Text(JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale)
                     ? JapaneseDateDisplay.weekday(day) : "(\(JapaneseDateDisplay.weekday(day)))").font(.caption)
                if day == today { Text("今日").font(.caption2.bold()) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(day == today
                ? String(localized: "\(JapaneseDateDisplay.monthDay(day))、\(JapaneseDateDisplay.fullWeekday(day))、今日", comment: "VoiceOver for the timetable column of today. Arguments are the date and full weekday.")
                : String(localized: "\(JapaneseDateDisplay.monthDay(day))、\(JapaneseDateDisplay.fullWeekday(day))", comment: "VoiceOver for a timetable column. Arguments are the date and full weekday."))
            if hasIssue {
                Image(systemName: "exclamationmark.triangle")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("要確認。詳細は週の時間割の上部にあります")
            }
            ForEach(Array(plan.headerEvents(hasFullDayCard: hasFullDayCard).enumerated()), id: \.offset) { _, event in
                Text(TimetableDisplayText.kana(event.title))
                    .font(.caption2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(3)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
    }
}

struct PeriodColumnWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct StandardPeriodColumnWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
