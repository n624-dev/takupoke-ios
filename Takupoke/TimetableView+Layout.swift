import SwiftUI
import UIKit

@MainActor
private enum GridScaleCache {
    static var scales: [DynamicTypeSize: CGFloat] = [:]
}

extension TimetableView {
    // Use one Dynamic Type ratio for the entire grid, keeping its existing
    // typography proportions and never going below the standard (.large) size.
    var gridScale: CGFloat {
        // Every font and measurement of every card reads this; it depends only on the text size.
        if let scale = GridScaleCache.scales[gridDynamicTypeSize] { return scale }
        let scale = Self.gridScale(for: gridDynamicTypeSize)
        GridScaleCache.scales[gridDynamicTypeSize] = scale
        return scale
    }

    private static func gridScale(for size: DynamicTypeSize) -> CGFloat {
        let category: UIContentSizeCategory
        switch size {
        case .xSmall: category = .extraSmall
        case .small: category = .small
        case .medium: category = .medium
        case .large: category = .large
        case .xLarge: category = .extraLarge
        case .xxLarge: category = .extraExtraLarge
        case .xxxLarge: category = .extraExtraExtraLarge
        case .accessibility1: category = .accessibilityMedium
        case .accessibility2: category = .accessibilityLarge
        case .accessibility3: category = .accessibilityExtraLarge
        case .accessibility4: category = .accessibilityExtraExtraLarge
        case .accessibility5: category = .accessibilityExtraExtraExtraLarge
        @unknown default: category = .large
        }
        return max(1, UIFontMetrics(forTextStyle: .caption2).scaledValue(for: 11,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: category)) / 11)
    }

    func gridUIFont(_ size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        UIFont.systemFont(ofSize: size * gridScale, weight: weight)
    }

    func gridFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * gridScale, weight: weight)
    }

    var changeBadgeIconWidth: CGFloat { 12 * gridScale }

    func changeBadgeNeedsStack(_ title: String, width: CGFloat) -> Bool {
        // The card has 3 points of padding on each side and 1 between the icon and title.
        let labelWidth = width - 7 - changeBadgeIconWidth
        return !ApplicationData.shared.textMeasurements.fits(title, font: gridUIFont(11, weight: .semibold),
                                                             width: labelWidth, lines: 1)
    }

    func dayLayout(_ day: SchoolDate) -> DayGridLayout {
        let schedule = daySchedule
        let index = schedule.sourceIndex
        let layout = TimetableSchedule.dayLayout(on: day, classes: selectedClasses, timetable: timetable,
            changes: changes, includesChanges: includesChanges, events: events, specials: specials,
            isInternationalStudent: isInternationalStudent, matchedByRule: isMappedInternational, sourceIndex: index)
        let issues = schedule.dayIssues(on: day, classes: selectedClasses).map(\.issue)
        let pending = schedule.pendingChangePeriods(on: day, classes: selectedClasses)
        let title = !pending.isEmpty || issues.contains { $0.document != nil } ? nil :
            TimetableSchedule.fullDayEventTitle(plan: index.plan(on: day), hasCards: !layout.placements.isEmpty)
        let personal = personalEventsModel.items(on: day)
        let overlaps = !personalEventsModel.showsInTimetable || !personal.contains { $0.minutes != nil } ? [] :
            layout.placements.map { placement in
                PersonalEventDay.overlapValue(personal, lesson: zip(placement.card.blocks, placement.card.classNames).flatMap { block, className in
                    schedule.activityMinuteRanges(block, on: day, className: className)
                })
            }
        return DayGridLayout(day: day, layout: layout, width: laneWidth(Double(layout.laneCount)),
                             fullDayEventTitle: title, hasWarning: !issues.isEmpty || !pending.isEmpty,
                             unconfirmedPeriods: issues.isEmpty ? pending : Set(TimetablePeriods.all),
                             personalItems: personal, personalOverlaps: overlaps)
    }

    /// - Parameter eventsOnly: a week without lessons has no rows, and its height comes from the events alone.
    func gridRows(_ columns: [DayGridLayout], days: [SchoolDate], heights: [CGFloat], eventsOnly: Bool) -> GridRows {
        let origins = heights.reduce(into: [CGFloat(0)]) { offsets, height in offsets.append(offsets[offsets.count - 1] + height + gridSpacing) }
        func plain(_ boxes: [[PersonalEventGrid.Box]] = []) -> GridRows {
            GridRows(heights: heights, origins: Array(origins.dropLast()), total: origins[heights.count] - gridSpacing, boxes: boxes)
        }
        let shows = personalEventsModel.showsInTimetable
        guard columns.contains(where: { $0.personalItems.contains { $0.minutes != nil } }), shows || !eventsOnly else { return plain() }
        let rows = eventsOnly ? [] : heights, schedule = daySchedule
        let common = rows.indices.map { commonPeriodTime($0 + 1, days: days) }
        let eventDays = columns.map { column in
            // Boxes follow the day's own clock where it differs from the week's.
            PersonalEventGrid.Day(items: column.personalItems, periods: rows.indices.map { row in
                TimetableDaySchedule.minuteRange(schedule.columnTime(row + 1, on: column.day, own: commonPeriodTime(row + 1, days: [column.day]),
                                                                     week: common[row], classes: selectedClasses))
            }, lessons: column.layout.placements.map {
                PersonalEventGrid.Lesson(rows: ($0.card.block.startPeriod - 1)...($0.card.block.endPeriod - 1),
                                         minutes: TimetableDaySchedule.minuteRange(cardTime($0.card, on: column.day)))
            })
        }
        guard shows else {
            return plain(PersonalEventGrid.outlines(days: eventDays, rowHeights: rows, spacing: gridSpacing, scale: gridScale,
                                                    style: personalEventsModel.exactStyle))
        }
        let grid = PersonalEventGrid(days: eventDays, rowHeights: rows, spacing: gridSpacing, scale: gridScale, style: personalEventsModel.exactStyle)
        // The week's holiday cards need room for their titles.
        let least = !eventsOnly ? 0 : columns.map { column in
            measuredTextHeight(TimetableDisplayText.kana(column.fullDayEventTitle ?? ""), font: gridUIFont(14, weight: .semibold), width: column.width - 6) + 6
        }.reduce(gridRowHeight, max)
        return GridRows(heights: rows, origins: grid.rowOrigins, total: max(least, grid.height), boxes: grid.days)
    }

    func laneWidth(_ lanes: Double) -> CGFloat {
        CGFloat(lanes) * (dayColumnWidth + gridSpacing) - gridSpacing
    }

    func gridRowHeights(_ columns: [DayGridLayout], days: [SchoolDate]) -> [CGFloat] {
        // At least 8 rows; more when a day of the shown week has later periods (#259).
        let periodCount = columns.map(\.layout.periodCount).max() ?? TimetablePeriods.minimum
        var heights = (1...periodCount).map { period -> CGFloat in
            let clock = commonPeriodTime(period, days: days).map(TimetableDisplayText.periodTime)
            let clockHeight = clock.map { measuredTextHeight($0, font: gridUIFont(9), width: periodColumnWidth) } ?? 0
            return max(gridRowHeight, gridUIFont(15, weight: .semibold).lineHeight +
                (clock == nil ? 0 : clockHeight + 2) + 6)
        }
        let entries = columns.flatMap { column in column.layout.placements.map { (column.day, $0) } }
            .sorted { $0.1.card.block.span < $1.1.card.block.span }
        for (day, entry) in entries {
            let block = entry.card.block
            let start = block.startPeriod - 1
            let end = block.endPeriod
            let required = cardRequiredHeight(entry.card, on: day, days: days, width: laneWidth(entry.laneSpan))
            let available: CGFloat = heights[start..<end].reduce(CGFloat.zero, +) +
                CGFloat(end - start - 1) * gridSpacing
            if required > available { heights[end - 1] += required - available }
        }
        for column in columns {
            guard let title = column.fullDayEventTitle else { continue }
            let required = measuredTextHeight(TimetableDisplayText.kana(title),
                                             font: gridUIFont(14, weight: .semibold), width: column.width - 6) + 6
            let available = heights.reduce(0, +) + CGFloat(heights.count - 1) * gridSpacing
            if required > available { heights[heights.count - 1] += required - available }
        }
        return heights
    }

    func cardRequiredHeight(_ card: TimetableSchedule.DayCard, on day: SchoolDate,
                            days: [SchoolDate], width: CGFloat) -> CGFloat {
        let block = card.block
        var parts: [(String, UIFont, Int?)] = []
        var badgeExtraHeight: CGFloat = 0
        switch block.content {
        case .normal(let lesson):
            parts.append((cardText(TimetableDisplayText.cellSubject(TimetableDisplayText.continuous(lesson.names.cellSubject)),
                                   fontSize: 11, weight: .semibold, lines: 2, width: width), gridUIFont(11, weight: .semibold), 2))
            if !lesson.names.cellTeacher.isEmpty {
                parts.append((cardText(TimetableDisplayText.continuous(lesson.names.cellTeacher), fontSize: 9, width: width), gridUIFont(9), 1))
            }
            if !lesson.names.cellRoom.isEmpty { parts.append((cardRoom(lesson.names.cellRoom, width: width), gridUIFont(9), 1)) }
        case .special(let item):
            parts.append((cardText(TimetableDisplayText.cellSubject(TimetableDisplayText.kana(item.lesson.subject)),
                                   fontSize: 11, weight: .semibold, lines: 2, width: width), gridUIFont(11, weight: .semibold), 2))
            if !item.lesson.teacher.isEmpty {
                parts.append((cardText(TimetableDisplayText.kana(item.lesson.teacher), fontSize: 9, width: width), gridUIFont(9), 1))
            }
            if !item.lesson.room.isEmpty { parts.append((cardRoom(item.lesson.room, width: width), gridUIFont(9), 1)) }
        case .change(let change):
            let kind = TimetableDisplayText.changeKind(change)
            if !kind.isEmpty { parts.append((kind, gridUIFont(11, weight: .semibold), nil)) }
            if JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) && changeBadgeNeedsStack(kind, width: width) {
                badgeExtraHeight = gridUIFont(8).lineHeight + 1
            }
            if change.retainedFrom != nil { parts.append((String(localized: "前回結果", comment: "Badge or VoiceOver description indicating a retained prior timetable change."), gridUIFont(9), nil)) }
            if !change.isCancellation {
                parts.append((changeCardSubject(change, names: mappings.names(for: change).after, width: width), gridUIFont(11, weight: .semibold), nil))
            }
            let names = mappings.names(for: change).after
            if !names.cellTeacher.isEmpty {
                parts.append((cardText(TimetableDisplayText.kana(names.cellTeacher), fontSize: 9, width: width), gridUIFont(9), 1))
            }
            if !names.cellRoom.isEmpty { parts.append((cardRoom(names.cellRoom, width: width), gridUIFont(9), 1)) }
        }
        let isCancellation: Bool = {
            if case .change(let change) = block.content { return change.isCancellation }
            return false
        }()
        if (isCancellation || block.startPeriod != block.endPeriod || commonPeriodTime(block.startPeriod, days: days) == nil),
           let time = cardTime(card, on: day) {
            let timeIndex: Int
            if case .change = block.content { timeIndex = 2 }
            else { timeIndex = 1 }
            parts.insert((cardTimeText(time), UIFont.systemFont(ofSize: cardTimeFontSize(time, width: width)), 1),
                         at: min(parts.count, timeIndex))
        }
        let textHeight = parts.reduce(CGFloat.zero) { total, part in
            let (value, font, limit) = part
            let measured = measuredTextHeight(value, font: font, width: width - 10)
            return total + (limit.map { min(measured, font.lineHeight * CGFloat($0)) } ?? measured)
        }
        return textHeight + CGFloat(max(0, parts.count - 1)) + badgeExtraHeight + 10
    }

    func measuredTextHeight(_ value: String, font: UIFont, width: CGFloat) -> CGFloat {
        ApplicationData.shared.textMeasurements.height(value,font:font,width:width)
    }
}
