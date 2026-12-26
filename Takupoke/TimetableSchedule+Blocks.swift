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
        var continuation: [Content] = []
        var span: Int { endPeriod - startPeriod + 1 }

        struct Original: Equatable {
            let startPeriod: Int
            var endPeriod: Int
            let text: String
        }

        /// The cells of the merged periods as printed. Neighbouring periods with the same text are one entry;
        /// a note that stands in only one of them keeps its period.
        var originals: [Original] {
            var result = [Original]()
            for (offset, item) in ([content] + continuation).enumerated() {
                let text: String
                switch item {
                case .normal(let lesson): text = lesson.sourceText
                case .special(let item): text = item.lesson.lines.joined(separator: "\n")
                case .change: continue
                }
                let period = startPeriod + offset
                if result.last?.text == text { result[result.count - 1].endPeriod = period }
                else { result.append(.init(startPeriod: period, endPeriod: period, text: text)) }
            }
            return result
        }

        func overlaps(_ other: Self) -> Bool {
            startPeriod <= other.endPeriod && other.startPeriod <= endPeriod
        }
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
        fileprivate let slotsByClass: [String: [Int: Slot]]
        fileprivate let applicationIndicesByClass: [String: [Int: [Int]]]
        fileprivate let confirmedCounterpartLessons: [String: [Int: Set<Lesson>]]

        func applications(for className: String, period: Int) -> [Application] {
            applicationIndicesByClass[className]?[period]?.map { applications[$0] } ?? []
        }

        func projectedSlot(for className: String, period: Int) -> Slot? {
            guard let slot = slotsByClass[className]?[period] else { return nil }
            let applied = applications(for: className, period: period)
            let affected = (confirmedCounterpartLessons[className]?[period] ?? []).union(applied.map(\.affectedLesson))
            let change = applied.first?.memberships[className]
            return Slot(baseLessons: slot.baseLessons.filter { !affected.contains(Lesson($0)) },
                        specialLessons: slot.specialLessons.filter { !affected.contains(Lesson($0)) },
                        changes: change.map { [$0] } ?? [])
        }

        func blocks(for className: String, isInternationalStudent: Bool,
                    matchedByRule: ((String, String, Int?) -> Bool)? = nil) -> [GridBlock] {
            let slots = TimetablePeriods.all.compactMap { period in
                projectedSlot(for: className, period: period).map { (period, $0) }
            }
            return TimetableSchedule.blocks(slots: slots, isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule)
        }
    }

    static func dayChangePlan(on day: SchoolDate, classes: [String], timetable: PDFAnalysis?,
                              changes: ChangeAnalysis?, includesChanges: Bool, events: PDFAnalysis?,
                              specials: [SpecialScheduleAnalysis], isInternationalStudent: Bool,
                              matchedByRule: ((String, String, Int?) -> Bool)?,
                              sourceIndex: SourceIndex?, periods: ClosedRange<Int> = TimetablePeriods.all) -> DayChangePlan {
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

        var slotsByClass = [String: [Int: Slot]]()
        var candidates = [(className: String, slot: LessonSlot, change: ScheduleChange)]()
        var confirmed = [LessonSlot: Set<String>]()
        for className in classes where slotsByClass[className] == nil {
            for period in periods {
                let slot = slot(on: day, period: period, className: className, timetable: timetable, changes: changes,
                     includesChanges: includesChanges, events: events, specials: specials, sourceIndex: sourceIndex)
                    .filteringChanges(isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule)
                slotsByClass[className, default: [:]][period] = slot
                guard let change = effectiveChange(slot.changes) else { continue }
                for lesson in slot.applicationLessons {
                    let key = LessonSlot(period: period, lesson: lesson)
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

    struct DayCard: Equatable {
        let blocks: [GridBlock]
        let classNames: [String]
        let isInternational: Bool

        var block: GridBlock { blocks[0] }
    }

    struct DayPlacement: Equatable {
        let card: DayCard
        let lane: Int
        var startLane: Double
        var laneSpan: Double = 1

        var horizontalRange: Range<Double> { startLane..<(startLane + laneSpan) }
    }

    struct DayLayout: Equatable {
        let laneCount: Int
        let placements: [DayPlacement]
        let emptyPeriods: [Int]
        /// The last period this day needs: the 8th, or a later one its cards reach (#259).
        var periodCount: Int { TimetablePeriods.shown(upTo: placements.map(\.card.block.endPeriod)).upperBound }

        /// Empty periods when the week shows `count` periods; the rows after this day's own end are empty too.
        func emptyPeriods(upTo count: Int) -> [Int] {
            emptyPeriods + (periodCount < count ? Array(periodCount + 1...count) : [])
        }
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

    private static func blocks(slots: [(Int, Slot)], isInternationalStudent: Bool,
                               matchedByRule: ((String, String, Int?) -> Bool)?) -> [GridBlock] {
        var result = [GridBlock]()
        for (period, item) in slots {
            for lesson in item.baseLessons where shouldDisplay(lesson, isInternationalStudent: isInternationalStudent,
                                                                    matchedByRule: matchedByRule) {
                if let previous = result.indices.last(where: { index in
                    guard result[index].endPeriod == period - 1,
                          case .normal(let old) = result[index].content else { return false }
                    return old.names.subject == lesson.names.subject && old.names.teacher == lesson.names.teacher &&
                        old.names.room == lesson.names.room
                }) {
                    result[previous].endPeriod = period
                    result[previous].continuation.append(.normal(lesson))
                } else {
                    result.append(GridBlock(startPeriod: period, endPeriod: period, content: .normal(lesson)))
                }
            }
            for special in item.specialLessons where shouldDisplay(special, isInternationalStudent: isInternationalStudent,
                                                                            matchedByRule: matchedByRule) {
                if let previous = result.indices.last(where: { index in
                    guard result[index].endPeriod == period - 1,
                          case .special(let old) = result[index].content else { return false }
                    return old.kind == special.kind && old.lesson.subject == special.lesson.subject &&
                        old.lesson.teacher == special.lesson.teacher && old.lesson.room == special.lesson.room
                }) {
                    result[previous].endPeriod = period
                    result[previous].continuation.append(.special(special))
                } else {
                    result.append(GridBlock(startPeriod: period, endPeriod: period, content: .special(special)))
                }
            }
            if let change = item.changes.first {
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

    static func dayLayout(on day: SchoolDate, classes: [String], timetable: PDFAnalysis?, changes: ChangeAnalysis?,
                          includesChanges: Bool, events: PDFAnalysis?, specials: [SpecialScheduleAnalysis],
                          isInternationalStudent: Bool, matchedByRule: ((String, String, Int?) -> Bool)? = nil,
                          sourceIndex: SourceIndex? = nil) -> DayLayout {
        let plan = dayChangePlan(on: day, classes: classes, timetable: timetable, changes: changes,
            includesChanges: includesChanges, events: events, specials: specials,
            isInternationalStudent: isInternationalStudent, matchedByRule: matchedByRule, sourceIndex: sourceIndex)
        let candidates = classes.flatMap { className in
            plan.blocks(for: className, isInternationalStudent: isInternationalStudent,
                        matchedByRule: matchedByRule).map { block -> DayCard in
                let general: Bool
                switch block.content {
                case .normal(let lesson):
                    general = shouldDisplay(lesson, isInternationalStudent: false, matchedByRule: matchedByRule)
                case .special(let item):
                    general = shouldDisplay(item, isInternationalStudent: false, matchedByRule: matchedByRule)
                case .change(let change):
                    general = shouldDisplay(change, isInternationalStudent: false, matchedByRule: matchedByRule)
                }
                return DayCard(blocks: [block], classNames: [className], isInternational: !general)
            }
        }
        return placeDayCards(sharedDayCards(candidates))
    }

    private static func sharedDayCards(_ candidates: [DayCard]) -> [DayCard] {
        var used = Set<Int>()
        return candidates.indices.compactMap { index in
            guard !used.contains(index) else { return nil }
            let candidate = candidates[index]
            let sameSource = candidates.indices.filter { other in
                sameSourceBlock(candidate.block, candidates[other].block)
            }
            let group = sameSource.map { candidates[$0] }
            let classes = group.flatMap(\.classNames)
            // A source can be shared only if the match is unambiguous in
            // every affiliation. Preserve repeated parallel records.
            guard classes.count > 1, Set(classes).count == classes.count else { return candidate }
            used.formUnion(sameSource)
            return DayCard(blocks: group.flatMap(\.blocks), classNames: classes,
                           isInternational: group.allSatisfy(\.isInternational))
        }
    }

    private static func sameSourceBlock(_ lhs: GridBlock, _ rhs: GridBlock) -> Bool {
        guard lhs.startPeriod == rhs.startPeriod, lhs.endPeriod == rhs.endPeriod else { return false }
        switch (lhs.content, rhs.content) {
        case (.change(var a), .change(var b)):
            guard let identity = ExpandedBlock(lhs), identity == ExpandedBlock(rhs),
                  a.sourceClasses.contains(a.displayClassName), a.sourceClasses.contains(b.displayClassName) else { return false }
            // These fields are materialized separately for each target of one row.
            a.class_name = b.class_name
            a.canonical_text = ""
            b.canonical_text = ""
            a.retainedPeriods = nil
            b.retainedPeriods = nil
            return a == b
        default:
            let a = [lhs.content] + lhs.continuation
            let b = [rhs.content] + rhs.continuation
            return a.count == lhs.endPeriod - lhs.startPeriod + 1 && a.count == b.count &&
                zip(a, b).allSatisfy { sameSourceLesson($0.0, $0.1) }
        }
    }

    private static func sameSourceLesson(_ lhs: GridBlock.Content, _ rhs: GridBlock.Content) -> Bool {
        switch (lhs, rhs) {
        case (.normal(let a), .normal(let b)):
            return (a.sourceClassName ?? a.className) == (b.sourceClassName ?? b.className) &&
                a.page == b.page && a.weekday == b.weekday && a.period == b.period &&
                !a.sourceText.isEmpty && a.sourceText == b.sourceText && a.names == b.names
        case (.special(let a), .special(let b)):
            let first = a.lesson, second = b.lesson
            return a.kind == b.kind && a.sourceDigest != nil && a.sourceDigest == b.sourceDigest &&
                (first.sourceClassName ?? first.className) == (second.sourceClassName ?? second.className) &&
                first.page == second.page && first.date == second.date && first.period == second.period &&
                first.spanStart == second.spanStart && first.spanEnd == second.spanEnd &&
                a.timeRange == b.timeRange && first.timeRange == second.timeRange && first.lines == second.lines
        default: return false
        }
    }

    private static func placeDayCards(_ cards: [DayCard]) -> DayLayout {
        let periods = TimetablePeriods.shown(upTo: cards.map(\.block.endPeriod))
        let occupancy = periods.map { period in
            cards.count { $0.block.startPeriod <= period && period <= $0.block.endPeriod }
        }
        let laneCount = max(1, occupancy.max() ?? 0)
        let order = cards.indices.sorted {
            let a = cards[$0], b = cards[$1]
            return (a.block.startPeriod, a.isInternational ? 1 : 0, $0) <
                (b.block.startPeriod, b.isInternational ? 1 : 0, $1)
        }
        var placements: [DayPlacement] = []
        var component: [DayCard] = []
        var componentEnd = 0
        for index in order {
            let card = cards[index]
            if card.block.startPeriod > componentEnd && !component.isEmpty {
                placements += placeComponent(component, filling: laneCount)
                component.removeAll(keepingCapacity: true)
            }
            component.append(card)
            componentEnd = max(componentEnd, card.block.endPeriod)
        }
        placements += placeComponent(component, filling: laneCount)
        balancePairs(&placements, laneCount: laneCount, occupancy: occupancy)
        return DayLayout(laneCount: laneCount, placements: placements,
                         emptyPeriods: occupancy.indices.filter { occupancy[$0] == 0 }.map { $0 + 1 })
    }

    private static func placeComponent(_ cards: [DayCard], filling dayLanes: Int) -> [DayPlacement] {
        guard !cards.isEmpty else { return [] }
        let laneCount = TimetablePeriods.all.map { period in
            cards.count { $0.block.startPeriod <= period && period <= $0.block.endPeriod }
        }.max()!
        var laneEnds = Array(repeating: 0, count: laneCount)
        let initialLanes = cards.map { card in
            let canUse = { (end: Int) in end < card.block.startPeriod }
            // At most laneCount - 1 previous cards meet the first period.
            let lane = (card.isInternational ? laneEnds.lastIndex(where: canUse) : laneEnds.firstIndex(where: canUse))!
            laneEnds[lane] = card.block.endPeriod
            return lane
        }
        let lanes = orderedLanes(for: cards, count: laneCount, initial: initialLanes)
        var placements = zip(cards, lanes).map { card, lane in
            DayPlacement(card: card, lane: lane, startLane: Double(lane))
        }
        for index in placements.indices {
            let entry = placements[index]
            let block = entry.card.block
            var left = 0.0, right = Double(laneCount)
            for other in placements.indices where other != index {
                let neighbor = placements[other]
                guard neighbor.card.block.overlaps(block) else { continue }
                if neighbor.lane < entry.lane { left = max(left, neighbor.horizontalRange.upperBound) }
                else { right = min(right, neighbor.startLane) }
            }
            placements[index].startLane = left
            placements[index].laneSpan = right - left
        }
        let ratio = Double(dayLanes) / Double(laneCount)
        return placements.map { entry in
            var scaled = entry
            scaled.startLane *= ratio
            scaled.laneSpan *= ratio
            return scaled
        }
    }

    private static func orderedLanes(for cards: [DayCard], count: Int, initial: [Int]) -> [Int] {
        // Bound the search on unusually crowded inputs.
        guard cards.count <= 128 else { return initial }
        let ordinary = cards.indices.filter { !cards[$0].isInternational }
        let international = cards.indices.filter { cards[$0].isInternational }
        guard ordinary.contains(where: { left in
            international.contains { right in
                initial[left] > initial[right] && cards[left].block.overlaps(cards[right].block)
            }
        }) else { return initial }

        // A collision-safe lane count is fixed by the peak concurrency. A
        // spanning card may need another free lane to preserve the ordering
        // at a later period.
        let ordinaryCounts = simultaneousCounts(cards, indices: ordinary)
        let internationalCounts = simultaneousCounts(cards, indices: international)
        let bounds = cards.map { card -> (lower: Int, upper: Int) in
            let periods = card.block.startPeriod...card.block.endPeriod
            if card.isInternational {
                return (periods.map { ordinaryCounts[$0] }.max() ?? 0, count - 1)
            }
            return (0, count - 1 - (periods.map { internationalCounts[$0] }.max() ?? 0))
        }
        var slotEnds = Array(repeating: 0, count: count)
        var lanes = initial
        var remainingChoices = 4_096
        func place(_ index: Int) -> Bool {
            guard index < cards.count else { return true }
            let card = cards[index]
            var (lower, upper) = bounds[index]
            for earlier in 0..<index where cards[earlier].block.endPeriod >= card.block.startPeriod {
                guard cards[earlier].isInternational != card.isInternational else { continue }
                if card.isInternational { lower = max(lower, lanes[earlier] + 1) }
                else { upper = min(upper, lanes[earlier] - 1) }
            }
            guard lower <= upper else { return false }
            let candidates = card.isInternational ? stride(from: upper, through: lower, by: -1)
                : stride(from: lower, through: upper, by: 1)
            for lane in candidates where slotEnds[lane] < card.block.startPeriod {
                guard remainingChoices > 0 else { return false }
                remainingChoices -= 1
                let previousEnd = slotEnds[lane]
                slotEnds[lane] = card.block.endPeriod
                lanes[index] = lane
                if place(index + 1) { return true }
                slotEnds[lane] = previousEnd
            }
            return false
        }
        // Some interval chains require more lanes to obey every precedence.
        // Preserve continuous non-colliding cards at the required width.
        return place(0) ? lanes : initial
    }

    private static func simultaneousCounts(_ cards: [DayCard], indices: [Int]) -> [Int] {
        (0...TimetablePeriods.limit).map { period in
            indices.count { cards[$0].block.startPeriod <= period && period <= cards[$0].block.endPeriod }
        }
    }

    private static func balancePairs(_ placements: inout [DayPlacement], laneCount: Int, occupancy: [Int]) {
        guard laneCount > 2 else { return }
        let half = Double(laneCount) / 2
        // A pair can share the full day evenly only if each complete rectangle
        // still clears every neighbor, including periods outside the overlap.
        for offset in occupancy.indices where occupancy[offset] == 2 {
            let pair = placements.indices.filter {
                let block = placements[$0].card.block
                return block.startPeriod <= offset + 1 && offset + 1 <= block.endPeriod
            }.sorted { placements[$0].lane < placements[$1].lane }
            let (left, right) = (pair[0], pair[1])
            func fits(_ range: Range<Double>, for index: Int) -> Bool {
                let candidate = placements[index]
                return placements.indices.allSatisfy { other in
                    let neighbor = placements[other]
                    guard other != left, other != right, neighbor.card.block.overlaps(candidate.card.block) else { return true }
                    // Keep the established order for all overlaps, including
                    // the general/international preference in different rows.
                    return neighbor.lane < candidate.lane
                        ? neighbor.horizontalRange.upperBound <= range.lowerBound
                        : neighbor.startLane >= range.upperBound
                }
            }
            guard fits(0..<half, for: left), fits(half..<Double(laneCount), for: right) else { continue }
            placements[left].startLane = 0
            placements[left].laneSpan = half
            placements[right].startLane = half
            placements[right].laneSpan = half
        }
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
