import Foundation

extension TimetableSchedule {
    struct DayPlan: Equatable {
        let events: [PDFSchoolEvent]
        let isNoClass: Bool
        let isSupplementary: Bool
        let weekdayOverride: Int?
        let apiNoClass: Bool
        let apiTest: Bool
        let apiTestReturn: Bool
        let weekendEventLabels: [String]
        var weekdayOverrideConflict = false
        /// A day for make-up lessons without any registered lesson is not a day without lessons.
        var expectsMakeUpLessons: Bool { isSupplementary && !isNoClass }
        var weekdayOverrideWarning: String? { weekdayOverrideConflict ? "曜日振替を確定できません" : nil }

        var fullDayLabels: [String] {
            Array(Set(noClassLabels + events.filter { $0.apiTag == "補講日" }
                .map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty })).sorted()
        }

        func headerEvents(hasFullDayCard: Bool) -> [PDFSchoolEvent] {
            let cardLabels = hasFullDayCard ? Set(fullDayLabels) : []
            return events.filter {
                $0.apiTag != "行事メモ" &&
                    !cardLabels.contains($0.title.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        var noClassLabels: [String] {
            Array(Set(events.compactMap { event in
                guard event.classification?.needsReview == false,
                      let type = event.classification?.type,
                      type == .noClass || type == .schoolEventNoClass else { return nil }
                return event.title.trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty })).sorted()
        }
    }

    static func fullDayEventTitle(plan: DayPlan, layouts: [[PositionedBlock]]) -> String? {
        fullDayEventTitle(plan: plan, hasCards: !layouts.allSatisfy(\.isEmpty))
    }

    static func fullDayEventTitle(plan: DayPlan, hasCards: Bool) -> String? {
        guard plan.isNoClass || !plan.fullDayLabels.isEmpty, !hasCards else { return nil }
        let labels = plan.fullDayLabels
        return labels.isEmpty ? NSLocalizedString("授業なし", comment: "Full-day timetable card when there are no lessons and no supplied event title.") :
            labels.joined(separator: NSLocalizedString("・", comment: "Separator between original school event names."))
    }

    static func events(on day: SchoolDate, analysis: PDFAnalysis?) -> [PDFSchoolEvent] {
        (analysis?.events ?? []).filter { event in
            guard let start = SchoolDate(iso8601: event.date) else { return false }
            if start == day { return true }
            guard !event.periodNeedsReview, let endText = event.endDate,
                  let end = SchoolDate(iso8601: endText), end >= start else { return false }
            return start < day && day <= end
        }
    }

    static func dayPlan(on day: SchoolDate, events analysis: PDFAnalysis?) -> DayPlan {
        let visible = events(on: day, analysis: analysis)
        return dayPlan(on:day,visible:visible)
    }
    static func dayPlan(on day:SchoolDate,visible:[PDFSchoolEvent]) -> DayPlan {
        let reliable = visible.compactMap { event -> PDFEventClassification? in
            guard event.classification?.needsReview == false else { return nil }
            return event.classification
        }
        let noClass = reliable.contains { $0.type == .noClass || $0.type == .schoolEventNoClass }
        let supplementary = reliable.contains { $0.type == .supplementary }
        let overrides = Set(reliable.filter { $0.type == .weekdayOverride }.compactMap(\.scheduleDay))
        return DayPlan(events: visible, isNoClass: noClass, isSupplementary: supplementary,
                       weekdayOverride: overrides.count == 1 ? overrides.first : nil,
                       apiNoClass: visible.contains { $0.apiTag == "授業なし" || $0.apiTag == "行事（授業なし）" },
                       apiTest: visible.contains { $0.apiTag == "テスト" },
                       apiTestReturn: visible.contains { $0.apiTag == "テスト返却" },
                       weekendEventLabels: day.schoolWeekday > 5 ? Array(Set(visible.filter {
                           $0.apiTag == "行事（授業なし）" || $0.apiTag == "補講日"
                       }.map(\.title))).sorted() : [], weekdayOverrideConflict: overrides.count > 1)
    }
}
