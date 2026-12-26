import Foundation

/// Application-owned lifetime, independent of busy/error publications.
@MainActor
final class TimetableProjectionCache {
    struct Key: Equatable {
        let materials: UUID
        let specials: UUID
        let events: UUID
    }
    private var stored: (Key,TimetableSchedule.SourceIndex)?
    struct ClockKey:Hashable {
        let period:Int
        let days:[SchoolDate]
        let classes:[String]
        let includesChanges:Bool
        let international:Bool
        let mappingRevision:String
        let timesRevision:String
    }
    struct WeekBoundsKey: Hashable {
        let anchor: SchoolDate
        let classes: [String]
        let includesChanges: Bool
    }
    private let clocks = TimetableBoundedMemo<ClockKey,String?>(limit:512)
    private let weekBounds = TimetableBoundedMemo<WeekBoundsKey, ClosedRange<SchoolDate>>(limit: 8)
    private let empty = TimetableSchedule.SourceIndex(timetable:nil,changes:nil,events:nil,specials:[])
    private var suspended: Bool
    init(suspended:Bool = false) { self.suspended = suspended }
    func sourceIndex(for key:Key,make:() -> TimetableSchedule.SourceIndex) -> TimetableSchedule.SourceIndex {
        guard !suspended else { return empty }
        if let stored, stored.0 == key { return stored.1 }
        let value = make()
        clocks.removeAll()
        weekBounds.removeAll()
        stored = (key, value)
        return value
    }
    func periodTime(for key:ClockKey,index:TimetableSchedule.SourceIndex,make:() -> String?) -> String? {
        guard !suspended, stored?.1 === index else { return nil }
        return clocks.value(for:key,make:make)
    }
    func reachableWeeks(for key: WeekBoundsKey, index: TimetableSchedule.SourceIndex,
                        make: () -> ClosedRange<SchoolDate>) -> ClosedRange<SchoolDate> {
        guard !suspended, stored?.1 === index else { return make() }
        return weekBounds.value(for: key, make: make)
    }
    func suspend() {
        stored = nil
        clocks.removeAll()
        weekBounds.removeAll()
        suspended = true
    }
    func resume() { suspended = false }
}

/// Shared, read-only schedule and clock projection for the home and week views.
struct TimetableDaySchedule {
    let timetable: PDFAnalysis?
    let changes: ChangeAnalysis?
    let events: PDFAnalysis?
    let specials: [SpecialScheduleAnalysis]
    let includesChanges: Bool
    var customTimes: TimetableTimes? = nil
    let sourceIndex: TimetableSchedule.SourceIndex

    init(timetable:PDFAnalysis?,changes:ChangeAnalysis?,events:PDFAnalysis?,specials:[SpecialScheduleAnalysis],
         includesChanges:Bool,customTimes:TimetableTimes? = nil,sourceIndex:TimetableSchedule.SourceIndex? = nil) {
        self.timetable = timetable; self.changes = changes; self.events = events; self.specials = specials
        self.includesChanges = includesChanges; self.customTimes = customTimes
        self.sourceIndex = sourceIndex ?? TimetableSchedule.SourceIndex(timetable:timetable,changes:changes,events:events,specials:specials)
    }

    func commonPeriodTime(_ period: Int, days: [SchoolDate], classes: [String],
                          international: Bool, matchedByRule: ((String, String, Int?) -> Bool)? = nil) -> String? {
        var times: Set<String> = []
        for day in days {
            let dayPlan = sourceIndex.plan(on: day)
            if dayPlan.isNoClass && !dayPlan.apiNoClass { continue }
            let changes = changePlan(on: day, classes: classes, international: international,
                                     matchedByRule: matchedByRule, periods: period...period)
            for className in classes {
                guard let slot = changes.projectedSlot(for: className, period: period) else { continue }
                let visibleSpecials = slot.specialLessons.filter {
                    TimetableSchedule.shouldDisplay($0, isInternationalStudent: international, matchedByRule: matchedByRule)
                }
                if !slot.changes.isEmpty || slot.baseLessons.contains(where: {
                    TimetableSchedule.shouldDisplay($0, isInternationalStudent: international, matchedByRule: matchedByRule)
                }) {
                    guard let time = slotTime(slot, on: day, className: className, period: period,
                                              visibleSpecialLessons: []) else { return nil }
                    times.insert(time)
                }
                if !visibleSpecials.isEmpty {
                    guard let time = specialSlotTime(visibleSpecials, period: period) else { return nil }
                    times.insert(time)
                }
                if times.count > 1 { return nil }
            }
        }
        return times.first
    }
    /// The time of a period in one day's column, by which personal events find their place. A period without lessons follows
    /// the day's own clock too; another day of the week can have a different one. `own` and `week` are the common times of the
    /// lessons on this day and in this week.
    func columnTime(_ period: Int, on day: SchoolDate, own: String?, week: String?, classes: [String]) -> String? {
        if let own { return own }
        let clocks = Set(classes.map { className in
            slotTime(sourceIndex.slot(on: day, period: period, className: className, includesChanges: includesChanges),
                     on: day, className: className, period: period)
        })
        if clocks.count == 1, let clock = clocks.first, let clock { return clock }
        return customTimes?.time(on: day, period: period) ?? week ?? TimetableSchedule.normalPeriodTime(period)
    }

    func slotTime(_ slot: TimetableSchedule.Slot, on day: SchoolDate,
                          className: String, period: Int,
                          visibleSpecialLessons: [TimetableSchedule.SpecialItem]? = nil) -> String? {
        if !slot.changes.isEmpty {
            guard hasRequiredSpecialSources(on: day, className: className) else { return nil }
            let applicable = sourceIndex.applicableSpecials(on: day, className: className)
            if !applicable.isEmpty {
                return specialChangeTime(on: day, className: className, periods: period...period, sources: applicable)
            }
        }
        let specialItems = visibleSpecialLessons ?? slot.specialLessons
        if !specialItems.isEmpty { return specialSlotTime(specialItems, period: period) }
        let sourceTimes = Set(specials.flatMap { analysis in
            analysis.lessons.filter { $0.date == day.iso8601 && $0.className == className &&
                $0.period == period }.compactMap { analysis.displayTime(for: $0, in: period...period) }
        })
        if sourceTimes.count == 1 { return sourceTimes.first }
        if sourceTimes.count > 1 { return nil }
        let applicable = specials.filter { $0.applies(date: day.iso8601, className: className) }
        if applicable.isEmpty {
            let plan = sourceIndex.plan(on:day)
            return plan.apiTest || plan.apiTestReturn ? nil : (customTimes?.time(on: day, period: period) ?? TimetableSchedule.normalPeriodTime(period))
        }
        let times = Set(applicable.compactMap { $0.periodTime(on: day.iso8601, period: period) })
        return times.count == 1 && applicable.allSatisfy({ $0.periodTime(on: day.iso8601, period: period) != nil })
            ? times.first : nil
    }

    private func specialSlotTime(_ items: [TimetableSchedule.SpecialItem], period: Int) -> String? {
        let clocks = items.map { item -> String? in
            let sources = specials.filter { $0.kind == item.kind && $0.lessons.contains(item.lesson) }
            let values = sources.map { $0.displayTime(for: item.lesson, in: period...period) }
            let confirmed = values.compactMap { $0 }
            return !values.isEmpty && values.count == confirmed.count && Set(confirmed).count == 1 ? confirmed.first : nil
        }
        let times = clocks.compactMap { $0 }
        return times.count == clocks.count && Set(times).count == 1 ? times.first : nil
    }

    private func hasRequiredSpecialSources(on day: SchoolDate, className: String) -> Bool {
        let plan = sourceIndex.plan(on:day)
        return (!plan.apiTest || specials.contains { $0.kind == .exam && $0.applies(date: day.iso8601, className: className) }) &&
            (!plan.apiTestReturn || specials.contains { $0.kind == .examReturn && $0.applies(date: day.iso8601, className: className) })
    }

    private func specialChangeTime(on day: SchoolDate, className: String, periods: ClosedRange<Int>,
                                   sources: [SpecialScheduleAnalysis]) -> String? {
        let ranges = sources.map { source -> String? in
            var clocks: [String] = []
            for period in periods {
                let lessons = source.lessons.filter { $0.date == day.iso8601 && $0.className == className && $0.period == period }
                let values = lessons.isEmpty ? [source.periodTime(on: day.iso8601, period: period)] :
                    lessons.map { source.displayTime(for: $0, in: periods) }
                let confirmed = values.compactMap { $0 }
                guard confirmed.count == values.count, Set(confirmed).count == 1, let clock = confirmed.first else { return nil }
                clocks.append(clock)
            }
            guard let start = clocks.first?.components(separatedBy: "〜").first,
                  let end = clocks.last?.components(separatedBy: "〜").last else { return nil }
            return "\(start)〜\(end)"
        }
        let confirmed = ranges.compactMap { $0 }
        return confirmed.count == ranges.count && Set(confirmed).count == 1 ? confirmed.first : nil
    }

    func cardTime(_ block: TimetableSchedule.GridBlock, on day: SchoolDate, className: String) -> String? {
        if let clock = explicitSpecialClock(block, on: day, className: className) { return clock }
        return ordinaryCardTime(block, on: day, className: className)
    }

    private func ordinaryCardTime(_ block: TimetableSchedule.GridBlock, on day: SchoolDate,
                                  className: String) -> String? {
        if case .special(let item) = block.content {
            if block.startPeriod == block.endPeriod && item.lesson.spanStart == item.lesson.spanEnd { return item.timeRange }
            let sources = specials.filter { $0.kind == item.kind && $0.lessons.contains(item.lesson) }
            let ranges = sources.map { source -> String? in
                var clocks: [String] = []
                for period in block.startPeriod...block.endPeriod {
                    let lessons = source.lessons.filter { $0.date == day.iso8601 && $0.className == className &&
                        $0.period == period && $0.subject == item.lesson.subject &&
                        $0.teacher == item.lesson.teacher && $0.room == item.lesson.room }
                    let times = lessons.compactMap { source.displayTime(for: $0, in: block.startPeriod...block.endPeriod) }
                    guard !lessons.isEmpty, times.count == lessons.count, Set(times).count == 1,
                          let time = times.first else { return nil }
                    clocks.append(time)
                }
                guard let first = clocks.first?.components(separatedBy: "〜").first,
                      let last = clocks.last?.components(separatedBy: "〜").last else { return nil }
                return "\(first)〜\(last)"
            }
            let confirmed = ranges.compactMap { $0 }
            return !ranges.isEmpty && confirmed.count == ranges.count && Set(confirmed).count == 1 ? confirmed.first : nil
        }
        if case .change = block.content {
            guard hasRequiredSpecialSources(on: day, className: className) else { return nil }
            let applicable = sourceIndex.applicableSpecials(on: day, className: className)
            if !applicable.isEmpty {
                return specialChangeTime(on: day, className: className,
                                         periods: block.startPeriod...block.endPeriod, sources: applicable)
            }
        }
        let firstSlot = TimetableSchedule.slot(on: day, period: block.startPeriod, className: className,
                                               timetable: timetable, changes: changes,
                                               includesChanges: includesChanges, events: events, specials: specials,sourceIndex:sourceIndex)
        guard let first = slotTime(firstSlot, on: day, className: className,
                                   period: block.startPeriod) else { return nil }
        if block.startPeriod == block.endPeriod { return first }
        let lastSlot = TimetableSchedule.slot(on: day, period: block.endPeriod, className: className,
                                              timetable: timetable, changes: changes,
                                              includesChanges: includesChanges, events: events, specials: specials,sourceIndex:sourceIndex)
        guard let last = slotTime(lastSlot, on: day, className: className,
                                  period: block.endPeriod),
              let startTime = first.components(separatedBy: "〜").first,
              let endTime = last.components(separatedBy: "〜").last else { return nil }
        return "\(startTime)〜\(endTime)"
    }

    func changeTimeRanges(_ change: ScheduleChange) -> [String?] {
        guard let day = SchoolDate(iso8601: change.change_date),
              let periods = change.detailPeriods else { return [] }
        var ranges: [ClosedRange<Int>] = []
        for period in periods.sorted() {
            if let last = ranges.last, last.upperBound + 1 == period {
                ranges[ranges.count - 1] = last.lowerBound...period
            } else { ranges.append(period...period) }
        }
        return ranges.map { range in
            cardTime(TimetableSchedule.GridBlock(startPeriod: range.lowerBound,
                endPeriod: range.upperBound, content: .change(change)),
                on: day, className: change.displayClassName)
        }
    }

    /// For normal (PDF) lessons, which are always within the 8 standard periods.
    func normalTime(from start: Int, to end: Int, on day: SchoolDate? = nil) -> String {
        let first = day.flatMap { customTimes?.time(on: $0, period: start) } ?? TimetableSchedule.normalPeriodTimes[start - 1]
        let last = day.flatMap { customTimes?.time(on: $0, period: end) } ?? TimetableSchedule.normalPeriodTimes[end - 1]
        return "\(first.components(separatedBy: "〜").first ?? first)〜\(last.components(separatedBy: "〜").last ?? last)"
    }
}

extension TimetableDaySchedule {
    static func schoolDay(at date: Date) -> SchoolDate {
        let calendar = SchoolDate.japanCalendar
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return SchoolDate(year: parts.year!, month: parts.month!, day: parts.day!)!
    }

    func blocks(on day: SchoolDate, className: String, international: Bool,
                matchedByRule: ((String, String, Int?) -> Bool)? = nil) -> [TimetableSchedule.GridBlock] {
        TimetableSchedule.positioned(changePlan(on: day, classes: [className], international: international,
            matchedByRule: matchedByRule).blocks(for: className, isInternationalStudent: international,
                matchedByRule: matchedByRule)).map(\.block)
    }

    func changePlan(on day: SchoolDate, classes: [String], international: Bool,
                    matchedByRule: ((String, String, Int?) -> Bool)? = nil,
                    periods: ClosedRange<Int> = TimetablePeriods.all) -> TimetableSchedule.DayChangePlan {
        TimetableSchedule.dayChangePlan(on: day, classes: classes, timetable: timetable, changes: changes,
            includesChanges: includesChanges, events: events, specials: specials, isInternationalStudent: international,
            matchedByRule: matchedByRule, sourceIndex: sourceIndex, periods: periods)
    }

    func relatedChanges(for change: ScheduleChange, on day: SchoolDate, classes: [String]) -> [ScheduleChange] {
        let className = change.displayClassName
        let periods = change.detailPeriods ?? []
        var related = TimetableSchedule.changes(on: day, className: className, analysis: changes)
            .filter { $0 != change && !Set($0.detailPeriods ?? []).isDisjoint(with: periods) }
        guard change.retainedFrom == nil, changes?.isPartial == true else { return related }
        let counterpartClasses = classes.filter {
            TimetableSchedule.compatibleAdditionalClass($0, with: className)
        }
        for period in periods {
            let slot = sourceIndex.slot(on: day, period: period, className: className, includesChanges: true)
            let lessons = Set(slot.applicationLessons.filter { $0 != .unoccupied })
            guard !lessons.isEmpty else { continue }
            for counterpart in counterpartClasses {
                let other = sourceIndex.slot(on: day, period: period, className: counterpart, includesChanges: true)
                guard !lessons.isDisjoint(with: other.applicationLessons) else { continue }
                for retained in other.changes where retained.retainedFrom != nil && !related.contains(retained) {
                    related.append(retained)
                }
            }
        }
        return related
    }

    /// Use the same lesson and change decisions as the timetable.
    func examSubjects(on day: SchoolDate, classes: [String], international: Bool,
                      matchedByRule: ((String, String, Int?) -> Bool)? = nil) -> [String] {
        let plan = changePlan(on: day, classes: classes, international: international, matchedByRule: matchedByRule)
        var subjects: [String] = []
        var seen = Set<String>()
        for name in classes {
            for period in TimetablePeriods.all {
                for application in plan.applications(for: name, period: period) {
                    guard case .special(.exam, let original, _, _) = application.affectedLesson,
                          let change = application.memberships[name], !change.isCancellation,
                          international || !TimetableSchedule.isInternationalStudentSubject(original, className: name,
                                                                                              matchedByRule: matchedByRule)
                    else { continue }
                    let after = change.after_subject.trimmingCharacters(in: .whitespacesAndNewlines)
                    let subject = after.isEmpty ? original : after
                    if seen.insert(subject).inserted { subjects.append(subject) }
                }
                for exam in plan.projectedSlot(for: name, period: period)?.specialLessons ?? [] where
                    exam.kind == .exam && TimetableSchedule.shouldDisplay(exam, isInternationalStudent: international,
                                                                         matchedByRule: matchedByRule) {
                    let subject = exam.lesson.subject
                    if seen.insert(subject).inserted { subjects.append(subject) }
                }
            }
        }
        return subjects
    }

    private func explicitSpecialClock(_ block: TimetableSchedule.GridBlock, on day: SchoolDate,
                                      className: String) -> String? {
        let periods = block.startPeriod...block.endPeriod
        guard periods.count > 1 else { return nil }
        let anchor: SpecialScheduleLesson?
        switch block.content {
        case .normal: return nil
        case .special(let item): anchor = item.lesson
        case .change(let change):
            guard !change.isCancellation, hasRequiredSpecialSources(on: day, className: className) else { return nil }
            anchor = nil
        }
        let sources = sourceIndex.applicableSpecials(on: day, className: className)
        let clocks = sources.compactMap { $0.independentContinuousClock(on: day.iso8601, className: className,
                                                                      periods: periods, matching: anchor) }
        guard clocks.count == sources.count, Set(clocks).count == 1 else { return nil }
        return clocks.first
    }

    /// A visual merge does not prove continuous activity. Retain a source's
    /// explicit merged clock only when the entire original span is represented.
    private func activityTimes(_ block: TimetableSchedule.GridBlock, on day: SchoolDate,
                               className: String) -> [String] {
        let item: TimetableSchedule.SpecialItem?
        let sources: [SpecialScheduleAnalysis]
        if case .special(let special) = block.content {
            item = special
            sources = specials.filter { $0.kind == special.kind && $0.lessons.contains(special.lesson) }
        } else {
            item = nil
            sources = specials.filter { $0.applies(date: day.iso8601, className: className) }
            if sources.isEmpty {
                // A period after the 8th has a time only when the school's data gives one (#259).
                let times = (block.startPeriod...block.endPeriod).compactMap {
                    customTimes?.time(on: day, period: $0) ?? TimetableSchedule.normalPeriodTime($0)
                }
                return times.count == block.endPeriod - block.startPeriod + 1 ? times : []
            }
        }
        guard !sources.isEmpty else { return [] }
        var agreed: Set<String>?
        for source in sources {
            var intervals = Set<String>()
            for period in block.startPeriod...block.endPeriod {
                let lessons = source.lessons.filter { lesson in
                    lesson.date == day.iso8601 && lesson.className == className && lesson.period == period &&
                        (item == nil || (lesson.subject == item!.lesson.subject &&
                                         lesson.teacher == item!.lesson.teacher && lesson.room == item!.lesson.room))
                }
                let values: [String?] = lessons.isEmpty && item == nil ?
                    [source.periodTime(on: day.iso8601, period: period)] : lessons.map { lesson in
                        lesson.timeRange == nil ? source.periodTime(on: day.iso8601, period: period) :
                            source.displayTime(for: lesson, in: block.startPeriod...block.endPeriod)
                    }
                let verified = values.compactMap { $0 }
                guard !values.isEmpty, verified.count == values.count else { return [] }
                intervals.formUnion(verified)
            }
            if let agreed, agreed != intervals { return [] }
            agreed = intervals
        }
        return Array(agreed ?? [])
    }

    func activityMinuteRanges(_ block:TimetableSchedule.GridBlock,on day:SchoolDate,className:String) -> [Range<Int>] {
        if case .change(let change) = block.content, change.isCancellation { return [] }
        let clocks: [String?]
        if case .normal = block.content {
            // Normal cards are a visual merge; their internal breaks remain.
            clocks = (block.startPeriod...block.endPeriod).map { period in
                customTimes?.time(on: day, period: period) ?? TimetableSchedule.normalPeriodTime(period)
            }
        } else if let explicit = explicitSpecialClock(block, on: day, className: className) {
            clocks = [explicit]
        } else {
            guard ordinaryCardTime(block, on: day, className: className) != nil else { return [] }
            clocks = activityTimes(block, on: day, className: className).map { Optional($0) }
        }
        return clocks.compactMap(Self.minuteRange)
    }

    /// The minutes from midnight of a 「08:50〜09:35」 time.
    static func minuteRange(_ clock: String?) -> Range<Int>? {
        guard let ends = clock?.components(separatedBy: "〜"), ends.count == 2,
              let start = minutes(ends[0]), let end = minutes(ends[1]), start < end else { return nil }
        return start..<end
    }
    func isInProgress(_ block: TimetableSchedule.GridBlock, on day: SchoolDate,
                      className: String, now: Date) -> Bool {
        guard day == Self.schoolDay(at: now) else { return false }
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"Asia/Tokyo")!
        let minute = calendar.component(.hour,from:now)*60+calendar.component(.minute,from:now)
        return activityMinuteRanges(block,on:day,className:className).contains { $0.contains(minute) }
    }

    private static func minutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    /// Missing input must not be presented as a confirmed day without lessons.
    func expectsMakeUpLessons(on day: SchoolDate) -> Bool { sourceIndex.plan(on: day).expectsMakeUpLessons }

    func missingMessages(on day: SchoolDate, className: String) -> [String] {
        let warning = sourceIndex.plan(on: day).weekdayOverrideConflict ? [DayIssue.weekdayOverride.message] : []
        return warning + missingDocuments(on: day, className: className).map(\.message)
    }

    enum RequiredDocument: Hashable {
        case timetable
        case special(SpecialScheduleKind)
    }

    struct DocumentNotice: Equatable {
        enum Cause: Equatable { case unselected, pending, acquisitionFailure, analysisFailure, cancelled, previous }

        let cause: Cause
        let hasPrevious: Bool
        var previousTargetsUnknown = false
        var showsWarning: Bool {
            cause == .acquisitionFailure || cause == .analysisFailure || cause == .previous
        }

        func message(for title: String) -> String {
            let message: String
            switch cause {
            case .unselected: message = String(format: NSLocalizedString("%@の資料は未選択です。", comment: "No source document is selected for this timetable."), title)
            case .pending: message = String(format: NSLocalizedString("%@の選択した資料はまだ反映されていません。", comment: "Selected timetable document awaits application."), title)
            case .acquisitionFailure: message = String(format: NSLocalizedString("%@の資料を取得できませんでした。", comment: "Downloading the named timetable document failed."), title)
            case .analysisFailure: message = String(format: NSLocalizedString("%@の資料を解析できませんでした。", comment: "Analysis failed for the named timetable document."), title)
            case .cancelled: message = String(format: NSLocalizedString("%@の資料の処理を中止しました。", comment: "Processing was canceled for this timetable document."), title)
            case .previous: message = String(format: NSLocalizedString("%@の新しい資料はまだ反映されていません。", comment: "A newer document for this timetable has not been applied."), title)
            }
            if hasPrevious { return String(format: NSLocalizedString("%@適用できる範囲には保存済みの正常な解析結果を表示しています。", comment: "Warning explaining that a previous successful analysis remains active. Argument is the preceding document status sentence."), message) }
            if previousTargetsUnknown { return String(format: NSLocalizedString("%@前回の結果にも対象クラスの確認が残っています。利用できる変更を確認できません。", comment: "Warning explaining that the previous result has unresolved class coverage. Argument is the preceding status sentence."), message) }
            if cause == .unselected { return message }
            return String(format: NSLocalizedString("%@正常な解析結果がありません。", comment: "Warning explaining that no usable analysis exists. Argument is the preceding status sentence."), message)
        }

        func weekSummary(for title: String, busy: Bool, hasUncoveredScope: Bool = false) -> String? {
            switch cause {
            case .cancelled: return nil
            case .unselected: return String(format: NSLocalizedString("%@の資料は未選択", comment: "Weekly warning summary for an unselected timetable document."), title)
            case .pending: return busy ? nil : String(format: NSLocalizedString("%@は未反映", comment: "Weekly warning summary for a timetable analysis waiting to be applied."), title)
            case .acquisitionFailure, .analysisFailure, .previous:
                if hasUncoveredScope { return String(format: NSLocalizedString("%@の一部は未反映", comment: "Weekly warning summary for an analysis with uncovered scope."), title) }
                if hasPrevious { return String(format: NSLocalizedString("%@は前回の結果を保持", comment: "Weekly warning summary for a timetable with a previous successful result."), title) }
                if previousTargetsUnknown { return String(format: NSLocalizedString("%@の対象は確認待ち", comment: "Weekly warning summary for an unresolved target scope."), title) }
                if cause == .acquisitionFailure { return String(format: NSLocalizedString("%@を取得できません", comment: "Weekly warning summary for a timetable download failure."), title) }
                if cause == .analysisFailure { return String(format: NSLocalizedString("%@を解析できません", comment: "Weekly warning summary for a timetable analysis failure."), title) }
                return String(format: NSLocalizedString("%@は未反映", comment: "Weekly warning summary for a timetable analysis waiting to be applied."), title)
            }
        }

        static func material(_ state: MaterialLibraryState, kind: MaterialKind, changeSchoolYear: Int?) -> Self? {
            let source = state.record(for: kind)
            let attempt = state.attempts[kind.rawValue]
            let saved: Bool
            let previousTargetsUnknown: Bool
            let current: Bool
            let analysisFailed: Bool
            let analysisCancelled: Bool
            if kind == .changes {
                let analysis = state.changeAnalysis
                previousTargetsUnknown = analysis?.hasOnlyUnresolvedTargets == true
                saved = analysis != nil && !previousTargetsUnknown
                current = source.map { analysis?.matches(record: $0, defaultYear: changeSchoolYear) == true } ?? false
                let parsed = state.changeParseAttempt
                let failure = source.flatMap { parsed?.matches(digest: $0.digest, defaultYear: changeSchoolYear) == true ? parsed?.failure : nil }
                analysisCancelled = failure?.code == .cancelled
                analysisFailed = failure != nil && !analysisCancelled
            } else {
                let analysis = state.pdfAnalyses?[kind.rawValue]
                previousTargetsUnknown = false
                saved = analysis != nil
                current = source.map { analysis?.sourceDigest == $0.digest &&
                    analysis?.version == PDFAnalysis.currentVersion(for: kind) } ?? false
                let parsed = state.pdfParseAttempts?[kind.rawValue]
                let failure = source.flatMap { parsed?.sourceDigest == $0.digest ? parsed?.failure : nil }
                analysisCancelled = failure?.code == .cancelled
                analysisFailed = failure != nil && !analysisCancelled
            }
            return resolve(selected: source != nil, saved: saved, current: current,
                           acquisitionFailed: attempt?.failedToAcquire == true, analysisFailed: analysisFailed,
                           cancelled: attempt?.wasCancelled == true || analysisCancelled,
                           previousTargetsUnknown: previousTargetsUnknown)
        }

        static func special(_ availability: SpecialScheduleAvailability, kind: SpecialScheduleKind) -> Self? {
            guard availability.ready else { return nil }
            let source = availability.sources[kind]
            let attempt = availability.acquisitionAttempts[kind]
            let cancelled = source?.failure?.code == .cancelled
            return resolve(selected: source != nil, saved: availability.records[kind] != nil,
                           current: availability.state(for: kind) == .current,
                           acquisitionFailed: attempt?.failedToAcquire == true || source?.acquisitionFailure != nil,
                           analysisFailed: source?.failure != nil && !cancelled,
                           cancelled: cancelled || attempt?.wasCancelled == true)
        }

        private static func resolve(selected: Bool, saved: Bool, current: Bool, acquisitionFailed: Bool,
                                    analysisFailed: Bool, cancelled: Bool, previousTargetsUnknown: Bool = false) -> Self? {
            let cause: Cause
            if acquisitionFailed { cause = .acquisitionFailure }
            else if analysisFailed { cause = .analysisFailure }
            else if cancelled { cause = .cancelled }
            else if current { return nil }
            else if saved || previousTargetsUnknown { cause = .previous }
            else { cause = selected ? .pending : .unselected }
            return .init(cause: cause, hasPrevious: saved, previousTargetsUnknown: previousTargetsUnknown)
        }
    }

    enum DayIssue: Hashable {
        case weekdayOverride, timetableMissing, termUnknown, outsideTerm, classMissing
        case special(SpecialScheduleKind)

        var document: RequiredDocument? {
            switch self {
            case .weekdayOverride: return nil
            case .special(let kind): return .special(kind)
            default: return .timetable
            }
        }

        var message: String {
            switch self {
            case .weekdayOverride: return NSLocalizedString("曜日振替を確定できません", comment: "The school announced a weekday substitution whose effective weekday is unresolved.")
            case .timetableMissing: return NSLocalizedString("通常時間割の解析結果がありません。", comment: "The selected day has no saved analysis from the Regular Timetable.")
            case .termUnknown: return NSLocalizedString("通常時間割の学期を確認できません。元PDFを再解析してください。", comment: "The Regular Timetable analysis does not confirm its applicable term.")
            case .outsideTerm: return NSLocalizedString("この日に適用できる通常時間割がありません。", comment: "This day falls outside the saved Regular Timetable term.")
            case .classMissing: return NSLocalizedString("このクラスの通常時間割がありません。", comment: "This class is missing from the saved Regular Timetable.")
            case .special(let kind): return String(format: NSLocalizedString("%@が反映されていません。", comment: "A special timetable expected for this day has not been applied."), kind.title)
            }
        }
    }

    struct WeekIssue: Equatable, Identifiable {
        struct Scope: Equatable {
            var dates: [SchoolDate]
            let classes: [String]
        }

        let issue: DayIssue
        var scopes: [Scope]
        var id: DayIssue { issue }

        var scopeLabel: String {
            scopes.map { scope in
                let dates = JapaneseDateDisplay.dateList(scope.dates)
                guard !scope.classes.isEmpty else { return dates }
                return String(format: NSLocalizedString("%@（%@）", comment: "Warning scope with affected dates, followed by unchanged class names."), dates, TimetableDisplayText.classNames(scope.classes))
            }.joined(separator: JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? ", " : "、")
        }
    }

    func dayIssues(on day: SchoolDate, classes: [String]) -> [(issue: DayIssue, classes: [String])] {
        var issues: [(issue: DayIssue, classes: [String])] = []
        if sourceIndex.plan(on: day).weekdayOverrideConflict { issues.append((.weekdayOverride, [])) }
        for className in classes {
            for issue in missingIssues(on: day, className: className) {
                if let index = issues.firstIndex(where: { $0.issue == issue }) { issues[index].classes.append(className) }
                else { issues.append((issue, [className])) }
            }
        }
        return issues
    }

    func pendingChangePeriods(on day: SchoolDate, classes: [String]) -> Set<Int> {
        guard includesChanges else { return [] }
        let targets = sourceIndex.pendingChanges(on: day, classes: classes)
        return Set(targets.flatMap { ScheduleChange.periods(in: $0.period) ?? Array(1...TimetablePeriods.minimum) })
    }

    func weekIssues(on days: [SchoolDate], classes: [String]) -> [WeekIssue] {
        var result = [WeekIssue]()
        for day in days {
            for (issue, affected) in dayIssues(on: day, classes: classes) {
                if let existing = result.firstIndex(where: { $0.issue == issue }) {
                    if let scope = result[existing].scopes.firstIndex(where: { $0.classes == affected }) {
                        result[existing].scopes[scope].dates.append(day)
                    } else { result[existing].scopes.append(.init(dates: [day], classes: affected)) }
                } else { result.append(.init(issue: issue, scopes: [.init(dates: [day], classes: affected)])) }
            }
        }
        return result
    }

    func missingDocuments(on day: SchoolDate, className: String) -> [(document: RequiredDocument, message: String)] {
        missingIssues(on: day, className: className).compactMap { issue in issue.document.map { ($0, issue.message) } }
    }

    private func missingIssues(on day: SchoolDate, className: String) -> [DayIssue] {
        let plan = sourceIndex.plan(on: day)
        let applicable = sourceIndex.applicableSpecials(on: day, className: className)
        var missing: [DayIssue] = []
        for kind in SpecialScheduleKind.allCases {
            let expected = kind == .exam ? plan.apiTest : plan.apiTestReturn
            if expected && !applicable.contains(where: { $0.kind == kind }) { missing.append(.special(kind)) }
        }
        if (plan.weekdayOverride ?? day.schoolWeekday) <= 5 &&
            !plan.isNoClass && !plan.isSupplementary && !plan.apiTest && !plan.apiTestReturn && applicable.isEmpty {
            if let timetable {
                if let range = TimetableSchedule.termRange(for: timetable) {
                    if !range.contains(day) {
                        missing.append(.outsideTerm)
                    } else if !sourceIndex.normalClassCoverage.contains(className) {
                        missing.append(.classMissing)
                    }
                } else { missing.append(.termUnknown) }
            } else { missing.append(.timetableMissing) }
        }
        return missing
    }
}
