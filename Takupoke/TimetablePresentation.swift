import SwiftUI

@MainActor
struct TimetablePresentation {
    let schedule: TimetableDaySchedule
    let mappings: MappingModel
    var sourceRecord: MaterialRecord? = nil

    var displayedSourceDate: Date? {
        guard let analysis = schedule.changes else { return nil }
        if let date = analysis.sourceModifiedAt { return date }
        guard let record = sourceRecord, record.digest == analysis.sourceDigest,
              record.originalName == analysis.sourceName else { return nil }
        return record.sourceModifiedAt
    }
    func normalTime(from start: Int, to end: Int) -> String {
        schedule.normalTime(from: start, to: end)
    }

    /// The comparison alone, without searching every change for related ones.
    func comparison(for change: ScheduleChange) -> ChangeComparison {
        ChangeComparison(change: change, names: mappings.names(for: change), candidates: candidates(for: change, originals: originals(for: change)))
    }

    private func originals(for change: ScheduleChange) -> [(period: Int, slot: TimetableSchedule.Slot)] {
        guard let day = SchoolDate(iso8601: change.change_date) else { return [] }
        return (change.detailPeriods ?? []).map { period in
            (period, schedule.sourceIndex.slot(on: day, period: period, className: change.displayClassName, includesChanges: false))
        }
    }

    private func candidates(for change: ScheduleChange, originals: [(period: Int, slot: TimetableSchedule.Slot)]) -> [Int: [ChangeBaseCandidate]] {
        var candidates: [Int: [ChangeBaseCandidate]] = [:]
        for (period, slot) in originals {
            candidates[period] = slot.baseLessons.map { ChangeBaseCandidate(names: mappings.names(for: $0), source: .regular) }
                + slot.specialLessons.map { item in
                    let source = TimetableLessonNames(subject: item.lesson.subject, teacher: item.lesson.teacher, room: item.lesson.room)
                    let mapped = mappings.current?.rules.applying(to: source, className: change.displayClassName, special: item.kind) ?? source
                    return ChangeBaseCandidate(names: mapped, source: item.kind == .exam ? .exam : .examReturn)
                }
        }
        return candidates
    }

    func changeSelection(for change: ScheduleChange, classes: [String]) -> ChangeSelection {
        let names = mappings.names(for: change)
        guard let day = SchoolDate(iso8601: change.change_date) else {
            return ChangeSelection(change: change, baseLessons: [], baseSpecialLessons: [], relatedChanges: [],
                                   comparison: ChangeComparison(change: change, names: names, candidates: [:]))
        }
        let originals = originals(for: change)
        let related = schedule.relatedChanges(for: change, on: day, classes: classes)
        return ChangeSelection(change: change, baseLessons: originals.flatMap(\.slot.baseLessons),
                               baseSpecialLessons: originals.flatMap(\.slot.specialLessons), relatedChanges: related,
                               comparison: ChangeComparison(change: change, names: names, candidates: candidates(for: change, originals: originals)))
    }


}

struct LessonSelection: Identifiable {
    let id = UUID()
    let lesson: PDFLesson
    let date: SchoolDate
    let startPeriod: Int
    let endPeriod: Int
    var classNames: [String] = []
    var originals: [TimetableSchedule.GridBlock.Original] = []
}

struct ChangeSelection: Identifiable {
    let id = UUID()
    let change: ScheduleChange
    let baseLessons: [PDFLesson]
    let baseSpecialLessons: [TimetableSchedule.SpecialItem]
    let relatedChanges: [ScheduleChange]
    let comparison: ChangeComparison
    var additionalAffiliations: [ChangeSelection] = []
}

struct SpecialSelection: Identifiable {
    let id = UUID()
    let item: TimetableSchedule.SpecialItem
    let startPeriod: Int
    let endPeriod: Int
    let timeRange: String?
    var classNames: [String] = []
    var originals: [TimetableSchedule.GridBlock.Original] = []
}
