import Foundation

extension TimetableSchedule {
    struct GridBlock: Equatable {
        enum Content: Equatable {
            case normal(PDFLesson)
            case special(SpecialItem)
            case change(ScheduleChange)
        }

        var startPeriod: Int
        var endPeriod: Int
        let content: Content
    }

    struct ExpandedBlock: Hashable {
        let sourceRow: Int
        let previous: ChangeEditionProvenance?
        let start, end: Int

        init?(_ block: GridBlock) {
            guard case .change(let change) = block.content,
                  change.hasMultipleTargets, let row = change.sourceRow else { return nil }
            sourceRow = row
            previous = change.retainedFrom
            start = block.startPeriod
            end = block.endPeriod
        }
    }

    struct PositionedBlock: Equatable {
        let block: GridBlock
        let lane: Int
    }

    /// An original row is applied once to each logical lesson slot. The
    /// affected memberships keep their own records and underlying lessons.
    struct DayChangePlan {
        enum Lesson: Hashable {
            case normal(subject: String, teacher: String, room: String)
            case special(SpecialScheduleKind, subject: String, teacher: String, room: String)
            case unoccupied
        }

        struct Application {
            let period: Int
            let affectedLesson: Lesson
            var memberships: [String: ScheduleChange]
        }

        let applications: [Application]
        fileprivate let slotsByClass: [String: [Slot]]
        fileprivate let applicationIndicesByClass: [String: [Int: [Int]]]

        func blocks(for className: String, isInternationalStudent: Bool,
                    matchedByRule: ((String, String, Int?) -> Bool)? = nil) -> [GridBlock] {
            TimetableSchedule.blocks(slots: slotsByClass[className] ?? [], isInternationalStudent: isInternationalStudent,
                matchedByRule: matchedByRule) { period in
                    guard let index = applicationIndicesByClass[className]?[period]?.first else { return nil }
                    return applications[index].memberships[className]
                }
        }
    }

    static func dayChangePlan(on day: SchoolDate, classes: [String], timetable: PDFAnalysis?,
                              changes: ChangeAnalysis?, includesChanges: Bool, events: PDFAnalysis?,
                              specials: [SpecialScheduleAnalysis], isInternationalStudent: Bool,
                              matchedByRule: ((String, String, Int?) -> Bool)?,
                              sourceIndex: SourceIndex?) -> DayChangePlan {
        struct SharedEffect: Hashable {
            let row: Int
            let previous: ChangeEditionProvenance?
            let period: Int
            let lesson: DayChangePlan.Lesson
        }

        var applications: [DayChangePlan.Application] = []
        var shared = [SharedEffect: Int]()
        var slotsByClass = [String: [Slot]]()
        var indices = [String: [Int: [Int]]]()
        for className in classes where slotsByClass[className] == nil {
            let slots = (1...8).map { period in
                slot(on: day, period: period, className: className, timetable: timetable, changes: changes,
                     includesChanges: includesChanges, events: events, specials: specials, sourceIndex: sourceIndex)
                    .filteringChanges(isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule)
            }
            slotsByClass[className] = slots
            for (offset, slot) in slots.enumerated() {
                guard let change = effectiveChange(slot.changes) else { continue }
                let period = offset + 1
                for lesson in slot.applicationLessons {
                    let key = change.hasMultipleTargets ? change.sourceRow.map { row in
                        SharedEffect(row: row, previous: change.retainedFrom, period: period, lesson: lesson)
                    } : nil
                    let index: Int
                    if let key, let previous = shared[key] {
                        index = previous
                        applications[index].memberships[className] = change
                    } else {
                        index = applications.count
                        if let key { shared[key] = index }
                        applications.append(.init(period: period, affectedLesson: lesson, memberships: [className: change]))
                    }
                    indices[className, default: [:]][period, default: []].append(index)
                }
            }
        }
        return DayChangePlan(applications: applications, slotsByClass: slotsByClass, applicationIndicesByClass: indices)
    }

    static func blocks(on day: SchoolDate, className: String, timetable: PDFAnalysis?,
                       changes: ChangeAnalysis?, includesChanges: Bool, events: PDFAnalysis? = nil,
                       specials: [SpecialScheduleAnalysis] = [], isInternationalStudent: Bool = false,
                       matchedByRule: ((String, String, Int?) -> Bool)? = nil,
                       sourceIndex:SourceIndex? = nil) -> [GridBlock] {
        dayChangePlan(on: day, classes: [className], timetable: timetable, changes: changes,
            includesChanges: includesChanges, events: events, specials: specials,
            isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule, sourceIndex: sourceIndex)
            .blocks(for: className, isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule)
    }

    private static func blocks(slots: [Slot], isInternationalStudent: Bool, matchedByRule: ((String, String, Int?) -> Bool)?,
                               appliedChange: (Int) -> ScheduleChange?) -> [GridBlock] {
        var result = [GridBlock]()
        for (offset, item) in slots.enumerated() {
            let period = offset + 1
            let change = appliedChange(period)
            let displayedLessons = change == nil ? item.baseLessons : []
            for lesson in displayedLessons where shouldDisplay(lesson, isInternationalStudent: isInternationalStudent,
                                                                    matchedByRule: matchedByRule) {
                if let previous = result.indices.last(where: { index in
                    guard result[index].endPeriod == period - 1,
                          case .normal(let old) = result[index].content else { return false }
                    return old.names.subject == lesson.names.subject && old.names.teacher == lesson.names.teacher &&
                        old.names.room == lesson.names.room
                }) {
                    result[previous].endPeriod = period
                } else {
                    result.append(GridBlock(startPeriod: period, endPeriod: period, content: .normal(lesson)))
                }
            }
            let displayedSpecials = change == nil ? item.specialLessons : []
            for special in displayedSpecials where shouldDisplay(special, isInternationalStudent: isInternationalStudent,
                                                                            matchedByRule: matchedByRule) {
                if let previous = result.indices.last(where: { index in
                    guard result[index].endPeriod == period - 1,
                          case .special(let old) = result[index].content else { return false }
                    return old.kind == special.kind && old.lesson.subject == special.lesson.subject &&
                        old.lesson.teacher == special.lesson.teacher && old.lesson.room == special.lesson.room
                }) {
                    result[previous].endPeriod = period
                } else {
                    result.append(GridBlock(startPeriod: period, endPeriod: period, content: .special(special)))
                }
            }
            if let change {
                if let previous = result.indices.last(where: { index in
                    guard result[index].endPeriod == period - 1,
                          case .change(let old) = result[index].content else { return false }
                    return old == change
                }) {
                    result[previous].endPeriod = period
                } else {
                    result.append(GridBlock(startPeriod: period, endPeriod: period, content: .change(change)))
                }
            }
        }
        return result
    }

    /// Place overlapping cards in separate horizontal lanes within one class.
    static func positioned(_ blocks: [GridBlock]) -> [PositionedBlock] {
        var laneEnds: [Int] = []
        return blocks.enumerated().sorted {
            ($0.element.startPeriod, $0.offset) < ($1.element.startPeriod, $1.offset)
        }.map { _, block in
            let lane = laneEnds.firstIndex(where: { $0 < block.startPeriod }) ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(block.endPeriod) }
            else { laneEnds[lane] = block.endPeriod }
            return PositionedBlock(block: block, lane: lane)
        }
    }
}

private extension TimetableSchedule.Slot {
    var applicationLessons: [TimetableSchedule.DayChangePlan.Lesson] {
        typealias Lesson = TimetableSchedule.DayChangePlan.Lesson
        let normal = baseLessons.map { lesson in
            Lesson.normal(subject: lesson.names.subject, teacher: lesson.names.teacher, room: lesson.names.room)
        }
        let specials = specialLessons.map { special in
            let lesson = special.lesson
            return Lesson.special(special.kind, subject: lesson.subject, teacher: lesson.teacher, room: lesson.room)
        }
        var seen = Set<Lesson>()
        let lessons = (normal + specials).filter { seen.insert($0).inserted }
        return lessons.isEmpty ? [.unoccupied] : lessons
    }
}
