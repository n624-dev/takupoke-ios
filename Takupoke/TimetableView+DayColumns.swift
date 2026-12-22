import SwiftUI
import UIKit

extension TimetableView {
    func dayColumn(_ column: DayGridLayout, days: [SchoolDate], rowHeights: [CGFloat]) -> some View {
        let totalHeight = rowHeights.reduce(0, +) + CGFloat(rowHeights.count - 1) * gridSpacing
        return Group {
            if let title = column.fullDayEventTitle {
                fullDayEventCard(title, width: column.width, height: totalHeight)
            } else {
                dayCards(column, days: days, rowHeights: rowHeights)
            }
        }
        .frame(width: column.width, height: totalHeight, alignment: .topLeading)
    }

    func fullDayEventCard(_ title: String, width: CGFloat, height: CGFloat?) -> some View {
        Text(TimetableDisplayText.kana(title))
            .font(gridFont(14, weight: .semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(3)
            .frame(width: width, height: height, alignment: .center)
            .frame(minHeight: height == nil ? gridRowHeight : nil)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.orange.opacity(0.3)))
            .accessibilityLabel(title)
            .accessibilityIdentifier("timetable-event-\(title)")
    }
    private func dayCards(_ column: DayGridLayout, days: [SchoolDate], rowHeights: [CGFloat]) -> some View {
        let day = column.day
        let plan = daySchedule.sourceIndex.plan(on: day)
        let origins = rowHeights.reduce(into: [CGFloat(0)]) { offsets, height in
            offsets.append(offsets[offsets.count - 1] + height + gridSpacing)
        }
        return ZStack(alignment: .topLeading) {
            ForEach(column.layout.emptyPeriods(upTo: rowHeights.count), id: \.self) { period in
                Group {
                    if column.unconfirmedPeriods.contains(period) {
                        Image(systemName: "questionmark").foregroundStyle(.secondary)
                            .accessibilityLabel(String(localized: "\(JapaneseDateDisplay.monthDay(day))、\(TimetableDisplayText.periodLabel(period))、資料の確認が必要です", comment: "VoiceOver for a grid cell whose source document needs review. Arguments are the date and period label."))
                    } else if plan.isNoClass {
                        Color.clear
                    } else {
                        Text("—").foregroundStyle(.tertiary)
                    }
                }
                .frame(width: column.width, height: rowHeights[period - 1])
                .background(plan.isNoClass ? Color.orange.opacity(0.10) : Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
                .accessibilityIdentifier("timetable-empty-\(day.iso8601)-\(period)")
                .offset(y: origins[period - 1])
            }
            ForEach(column.layout.placements.indices, id: \.self) { index in
                let entry = column.layout.placements[index]
                let block = entry.card.block
                let y = origins[block.startPeriod - 1]
                let height = origins[block.endPeriod] - y - gridSpacing
                let card = gridCard(entry.card, on: day, days: days, width: laneWidth(entry.laneSpan), height: height)
                Group {
                    // While the calendar link is off, no card observes the personal events.
                    if let lessons = column.lessonMinutes {
                        card.modifier(PersonalEventBadge(day: day, lesson: lessons[index]))
                    } else {
                        card
                    }
                }
                    .offset(x: CGFloat(entry.startLane) * (dayColumnWidth + gridSpacing), y: y)
            }
        }
        .frame(width: column.width, height: origins[8] - gridSpacing, alignment: .topLeading)
    }
}
