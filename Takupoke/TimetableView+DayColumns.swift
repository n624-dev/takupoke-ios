import SwiftUI
import UIKit

extension TimetableView {
    func dayColumn(_ column: DayGridLayout, days: [SchoolDate], rows: GridRows, boxes: [PersonalEventGrid.Box]) -> some View {
        ZStack(alignment: .topLeading) {
            if let title = column.fullDayEventTitle {
                fullDayEventCard(title, width: column.width, height: rows.lessons.upperBound - rows.lessons.lowerBound)
                    .offset(y: rows.lessons.lowerBound)
            } else {
                dayCards(column, days: days, rows: rows)
            }
            if !boxes.isEmpty {
                PersonalEventBoxes(day: column.day, boxes: boxes, width: column.width, scale: gridScale) { openPersonalEvents(on: column.day) }
            }
        }
        .frame(width: column.width, height: rows.total, alignment: .topLeading)
    }

    func openPersonalEvents(on day: SchoolDate) {
        showDetail { selectedPersonalDay = PersonalEventDaySelection(day: day) }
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
    private func dayCards(_ column: DayGridLayout, days: [SchoolDate], rows: GridRows) -> some View {
        let day = column.day
        let plan = daySchedule.sourceIndex.plan(on: day)
        let origins = rows.origins
        return ZStack(alignment: .topLeading) {
            ForEach(column.layout.emptyPeriods(upTo: rows.heights.count), id: \.self) { period in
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
                .frame(width: column.width, height: rows.heights[period - 1])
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
                let height = rows.bottom(of: block.endPeriod) - y
                let card = gridCard(entry.card, on: day, days: days, width: laneWidth(entry.laneSpan), height: height)
                Group {
                    if column.personalOverlaps.isEmpty { card } else { card.accessibilityValue(column.personalOverlaps[index]) }
                }
                    .offset(x: CGFloat(entry.startLane) * (dayColumnWidth + gridSpacing), y: y)
            }
        }
        .frame(width: column.width, height: rows.total, alignment: .topLeading)
    }
}
