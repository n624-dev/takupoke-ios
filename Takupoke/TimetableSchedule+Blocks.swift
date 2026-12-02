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

            init(_ lesson: PDFLesson) {
                self = .normal(subject: lesson.names.subject, teacher: lesson.names.teacher, room: lesson.names.room)
            }

            init(_ item: SpecialItem) {
                let lesson = item.lesson
                self = .special(item.kind, subject: lesson.subject, teacher: lesson.teacher, room: lesson.room)
            }
        }

        struct Application {
            let period: Int
            let affectedLesson: Lesson
            var memberships: [String: ScheduleChange]
        }

        let applications: [Application]
        fileprivate let slotsByClass: [String: [Slot]]
        fileprivate let applicationIndicesByClass: [String: [Int: [Int]]]
        fileprivate let confirmedCounterpartLessons: [String: [Int: Set<Lesson>]]

        func blocks(for className: String, isInternationalStudent: Bool,
                    matchedByRule: ((String, String, Int?) -> Bool)? = nil) -> [GridBlock] {
            TimetableSchedule.blocks(slots: slotsByClass[className] ?? [], className: className, isInternationalStudent: isInternationalStudent,
                matchedByRule: matchedByRule, confirmedCounterpartLessons: confirmedCounterpartLessons[className] ?? [:]) { period in
                    applicationIndicesByClass[className]?[period, default: []].map { applications[$0] } ?? []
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
        struct LessonSlot: Hashable {
            let period: Int
            let lesson: DayChangePlan.Lesson
        }

        var slotsByClass = [String: [Slot]]()
        var candidates = [(className: String, slot: LessonSlot, change: ScheduleChange)]()
        var confirmed = [LessonSlot: Set<String>]()
        for className in classes where slotsByClass[className] == nil {
            let slots = (1...8).map { period in
                slot(on: day, period: period, className: className, timetable: timetable, changes: changes,
                     includesChanges: includesChanges, events: events, specials: specials, sourceIndex: sourceIndex)
                    .filteringChanges(isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule)
            }
            slotsByClass[className] = slots
            for (offset, slot) in slots.enumerated() {
                guard let change = effectiveChange(slot.changes) else { continue }
                for lesson in slot.applicationLessons {
                    let key = LessonSlot(period: offset + 1, lesson: lesson)
                    candidates.append((className, key, change))
                    if change.retainedFrom == nil, lesson != .unoccupied { confirmed[key, default: []].insert(className) }
                }
            }
        }
        var applications: [DayChangePlan.Application] = []
        var shared = [SharedEffect: Int]()
        var indices = [String: [Int: [Int]]]()
        var confirmedCounterpartLessons = [String: [Int: Set<DayChangePlan.Lesson>]]()
        for (className, slot, change) in candidates {
            if change.retainedFrom != nil, confirmed[slot, default: []].contains(where: {
                compatibleAdditionalClass($0, with: className)
            }) {
                confirmedCounterpartLessons[className, default: [:]][slot.period, default: []].insert(slot.lesson)
                continue
            }
            let key = change.hasMultipleTargets ? change.sourceRow.map { row in
                SharedEffect(row: row, previous: change.retainedFrom, period: slot.period, lesson: slot.lesson)
            } : nil
            let index: Int
            if let key, let previous = shared[key] {
                index = previous
                applications[index].memberships[className] = change
            } else {
                index = applications.count
                if let key { shared[key] = index }
                applications.append(.init(period: slot.period, affectedLesson: slot.lesson, memberships: [className: change]))
            }
            indices[className, default: [:]][slot.period, default: []].append(index)
        }
        return DayChangePlan(applications: applications, slotsByClass: slotsByClass, applicationIndicesByClass: indices,
                             confirmedCounterpartLessons: confirmedCounterpartLessons)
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

    private static func blocks(slots: [Slot], className: String, isInternationalStudent: Bool, matchedByRule: ((String, String, Int?) -> Bool)?,
                               confirmedCounterpartLessons: [Int: Set<DayChangePlan.Lesson>],
                               applications: (Int) -> [DayChangePlan.Application]) -> [GridBlock] {
        var result = [GridBlock]()
        for (offset, item) in slots.enumerated() {
            let period = offset + 1
            let applied = applications(period)
            let change = applied.first?.memberships[className]
            typealias Lesson = DayChangePlan.Lesson
            let affected = confirmedCounterpartLessons[period, default: []].union(applied.map(\.affectedLesson))
            let displayedLessons = item.baseLessons.filter { !affected.contains(Lesson($0)) }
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
            let displayedSpecials = item.specialLessons.filter { !affected.contains(Lesson($0)) }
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

extension TimetableSchedule.Slot {
    var applicationLessons: [TimetableSchedule.DayChangePlan.Lesson] {
        typealias Lesson = TimetableSchedule.DayChangePlan.Lesson
        var seen = Set<Lesson>()
        let lessons = (baseLessons.map(Lesson.init) + specialLessons.map(Lesson.init)).filter { seen.insert($0).inserted }
        return lessons.isEmpty ? [.unoccupied] : lessons
    }
}
