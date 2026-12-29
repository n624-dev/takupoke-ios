import os
import Foundation

/// #251: builds the widgets' snapshot from the same sources, names and rules as Home and the timetable
/// tab, for the days from Monday of the shown week through 13 days after today, and the countdowns until the
/// school-data period ends.
struct WidgetSnapshotBuilder {
    /// Changes, events and countdowns are cut to what the largest widget can show.
    static let maximumChanges = 20
    static let maximumEvents = 20

    let schedule: TimetableDaySchedule
    let rules: MappingRules?
    let classes: [String]
    let changeClasses: [String]
    let visibility: LessonVisibility
    let events: [SchoolEventsPayload.Event]
    let eventYears: SchoolEventsCoverage
    /// The countdowns from which each day keeps the ones Home shows on it.
    let countdowns: CountdownDayCards
    /// The day the current school-data period ends; later days are left out, so nothing of this period
    /// is shown after the half-year switch (docs/private-data-lifecycle.md).
    let lastDay: SchoolDate?
    /// nil while the widgets show no personal events (#264).
    var personal: WidgetPersonalEvents? = nil

    struct Revision: Equatable, Sendable {
        let materials, specials, events: UUID
        // Timetable projections alone need not change when the public event list changes.
        let payloads: [Int: SchoolEventsPayload]
        let mapping: String?
        let times: TimetableTimes?
        let countdowns: CountdownDayCards
        let classes, changeClasses: [String]
        let visibility: LessonVisibility
        let schoolYear: String?
        let today: SchoolDate
        let period: SchoolDataPeriod
        let language: String?
        let personal: WidgetPersonalEvents?
    }

    struct Input: Sendable {
        let revision: Revision
        let timetable: PDFAnalysis?
        let changes: ChangeAnalysis?
        let events: PDFAnalysis?
        let specials: [SpecialScheduleAnalysis]
        let rules: MappingRules?

        func build() -> WidgetSnapshot {
            // The default initializer makes a private SourceIndex. Its mutable caches
            // never escape this build or touch the timetable's main-actor index.
            let schedule = TimetableDaySchedule(timetable: timetable, changes: changes, events: events,
                specials: specials, includesChanges: true, customTimes: revision.times)
            let lastDay = revision.period.endsAt.map { TimetableDaySchedule.schoolDay(at: $0.addingTimeInterval(-1)) }
            return WidgetSnapshotBuilder(schedule: schedule, rules: rules, classes: revision.classes,
                changeClasses: revision.changeClasses, visibility: revision.visibility,
                events: revision.payloads.keys.sorted().flatMap { revision.payloads[$0]?.events ?? [] },
                eventYears: SchoolEventsCoverage(savedYears: Set(revision.payloads.keys)),
                countdowns: revision.countdowns, lastDay: lastDay, personal: revision.personal)
                .build(today: revision.today, language: revision.language)
        }
    }

    enum Outcome {
        case input(Input)
        /// No class is selected; Home asks for one and the widgets show that the app has to be opened.
        case noClass
        case notReady
    }

    /// Capture the same readiness gates as Home before releasing value copies to the worker.
    /// Loading and unavailable sources must never replace the last complete snapshot.
    @MainActor
    static func capture(from data: ApplicationData, at now: Date) -> Outcome {
        let materials = data.materials, specials = data.specialSchedules, schoolEvents = data.schoolEvents
        let availability = HomeScheduleAvailability(
            materials: .init(ready: materials.ready, busy: materials.busy, failed: materials.failed),
            specials: .init(ready: specials.ready, busy: specials.busy, failed: specials.failed),
            events: .init(ready: schoolEvents.ready, busy: schoolEvents.busy, failed: schoolEvents.failed))
        let defaults = UserDefaults.standard
        let classes = TimetableView.decode(defaults.string(forKey: "timetableSelectedClasses") ?? "")
        guard [availability.materials, availability.specials, availability.events].allSatisfy({ $0 == .ready }),
              data.countdown.storageState != .unloaded,
              // Saved names and lesson times are read first (or have failed, as Home then shows the source
              // names), so a snapshot written during launch does not show names Home replaces a moment later.
              data.mappings.ready, data.times.ready || data.times.failed else { return .notReady }
        guard !classes.isEmpty else { return .noClass }
        let personal: WidgetPersonalEvents?
        switch personalEvents(at: now) {
        case .off: personal = nil
        case .pending: return .notReady
        case .events(let events): personal = events
        }
        // The changes list's classes (TimetableView.listClasses).
        let changeClassesValue = defaults.string(forKey: "timetableChangeClasses") ?? ""
        let changeClasses = (changeClassesValue.isEmpty ? classes : TimetableView.decode(changeClassesValue))
            .filter(TimetableSchedule.selectableClasses.contains)
        let revision = Revision(materials: materials.scheduleGeneration, specials: specials.scheduleGeneration,
            events: schoolEvents.scheduleGeneration, payloads: schoolEvents.saved.mapValues(\.payload),
            mapping: data.mappings.current?.revision, times: data.times.current?.data,
            countdowns: data.countdown.dayCards, classes: classes, changeClasses: changeClasses,
            visibility: LessonVisibility(defaults: defaults),
            schoolYear: defaults.string(forKey: ChangeNormalizer.schoolYearSettingKey),
            today: TimetableDaySchedule.schoolDay(at: now), period: .current(at: now),
            language: WidgetSnapshot.displayLanguage, personal: personal)
        return .input(Input(revision: revision, timetable: materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue],
            changes: materials.state.changeAnalysis, events: schoolEvents.analysis,
            specials: specials.scheduleAnalyses, rules: data.mappings.current?.rules))
    }

    /// The Mondays of the weeks that a snapshot covers.
    private static func weeks(at now: Date) -> Set<SchoolDate> {
        let today = TimetableDaySchedule.schoolDay(at: now), first = firstDay(today)
        return Set([0, 7, 14, 21].compactMap { first.addingDays($0) }.filter { monday in today.addingDays(13).map { monday <= $0 } ?? false })
    }

    private static func firstDay(_ today: SchoolDate) -> SchoolDate { min(today.monday, today.displayWeekStart) }

    /// The calendars are not touched while the widgets show no personal events.
    @MainActor
    private static func personalEvents(at now: Date) -> PersonalEventsModel.WidgetEvents {
        PersonalEventSettings.usesWidgets(.standard) ? PersonalEventsModel.shared.widgetEvents(in: weeks(at: now)) : .off
    }

    /// A background run can resume the app before it hears of a change in another app's calendars.
    @MainActor
    static func refreshPersonalEvents() {
        if PersonalEventSettings.usesWidgets(.standard) { PersonalEventsModel.shared.refresh() }
    }

    /// The calendars registered in the app are read together with the school data's checks (#265).
    @MainActor
    static func refreshRegisteredCalendars() async { await PersonalEventsModel.shared.refreshRegistered() }

    @MainActor
    static func preparePersonalEvents(at now: Date) async {
        guard PersonalEventSettings.usesWidgets(.standard) else { return }
        await PersonalEventsModel.shared.prepareWidgetEvents(in: weeks(at: now))
    }

    private func build(today: SchoolDate, language: String?) -> WidgetSnapshot {
        let first = Self.firstDay(today)
        var days = [WidgetSnapshot.Day]()
        var current: SchoolDate? = first
        var countdowns = [WidgetSnapshot.Countdown]()
        var countdownIndexes = [CountdownNoticeTarget: Int]()
        func indexes(_ cards: [CountdownCard]) -> [Int] {
            cards.compactMap { card in
                if let index = countdownIndexes[card.noticeTarget] { return index }
                guard let dates = card.dates else { return nil }
                countdownIndexes[card.noticeTarget] = countdowns.count
                countdowns.append(WidgetSnapshot.Countdown(title: card.title, start: dates.start.iso8601, end: dates.end.iso8601,
                    dateText: JapaneseDateDisplay.nearPeriod(iso8601: dates.start.iso8601, dates.end.iso8601, today: today)))
                return countdowns.count - 1
            }
        }
        while let day = current, let last = today.addingDays(13), day <= last, lastDay.map({ day <= $0 }) ?? true {
            var entry = self.day(day)
            entry.countdowns = indexes(self.countdowns.home(on: day))
            entry.shortDateText = JapaneseDateDisplay.numericWithWeekday(day)
            days.append(entry)
            current = day.addingDays(1)
        }
        // The rest of the week of the period's last day, so the week widget still shows that week.
        if let lastDay, let friday = lastDay.monday.addingDays(4), let last = today.addingDays(13) {
            var day = lastDay.addingDays(1)
            while let next = day, next <= friday, next <= last, next >= first {
                days.append(WidgetSnapshot.Day(day: next.iso8601, dateText: JapaneseDateDisplay.monthDayWithWeekday(next),
                                               shortDateText: JapaneseDateDisplay.numericWithWeekday(next),
                                               lessons: [], outsidePeriod: true))
                day = next.addingDays(1)
            }
        }
        if let personal { add(personal, to: &days) }
        var laterCountdowns: [WidgetSnapshot.LaterCountdowns]?
        if let lastDay, let first = today.addingDays(14), first <= lastDay {
            laterCountdowns = self.countdowns.homeChanges(from: first, through: lastDay)
                .map { .init(day: $0.day.iso8601, countdowns: indexes($0.cards)) }
        }
        let todayText = today.iso8601
        let events = events.filter { $0.endDate >= todayText }
            .sorted { ($0.startDate, $0.endDate, $0.title) < ($1.startDate, $1.endDate, $1.title) }
            .prefix(Self.maximumEvents)
            .map { WidgetSnapshot.Event(start: $0.startDate, end: $0.endDate,
                                        dateText: JapaneseDateDisplay.nearPeriod(iso8601: $0.startDate, $0.endDate, today: today), title: $0.title) }
        return WidgetSnapshot(days: days, changes: changes(today: today), events: Array(events), countdowns: countdowns,
                              laterCountdowns: laterCountdowns, lastDay: lastDay?.iso8601, writtenOn: todayText, lacksChanges: schedule.changes == nil ? true : nil,
                              lacksEvents: eventYears.contains(day: today) ? nil : true,
                              language: language, personalStyle: personal?.style, personalPriority: personal?.priority)
    }

    /// The events of each day, and the times of the periods in the weeks where a timed event needs its place.
    private func add(_ personal: WidgetPersonalEvents, to days: inout [WidgetSnapshot.Day]) {
        let dates = days.map { SchoolDate(iso8601: $0.day) }
        for index in days.indices {
            guard let items = dates[index].flatMap({ personal.days[$0] }), !items.isEmpty else { continue }
            days[index].personal = items.map {
                WidgetSnapshot.Personal(title: $0.event.title, timeText: PersonalEventRow.time($0),
                                        minutes: $0.minutes.map(WidgetSnapshot.Minutes.init), color: $0.event.color)
            }
        }
        // Monday to Friday, which the week widget shows.
        let weekdays = days.indices.filter { index in dates[index].map { $0 < ($0.monday.addingDays(5) ?? $0) } ?? false }
        for week in Dictionary(grouping: weekdays, by: { dates[$0]?.monday }).values {
            guard week.contains(where: { !days[$0].timedEvents.isEmpty }) else { continue }
            let shown = week.compactMap { dates[$0] }
            let periods = 1...WidgetSnapshot.weekPeriodCount(week.map { days[$0] })
            let common = periods.map { commonPeriodTime($0, days: shown) }
            for index in week {
                guard let day = dates[index] else { continue }
                // As in the timetable (TimetableView.gridRows): the day's own clock where it differs from the week's.
                days[index].periods = zip(periods, common).map { period, common in
                    TimetableDaySchedule.minuteRange(schedule.columnTime(period, on: day, own: commonPeriodTime(period, days: [day]),
                                                                         week: common, classes: classes))
                        .map(WidgetSnapshot.Minutes.init)
                }
            }
        }
    }

    private func commonPeriodTime(_ period: Int, days: [SchoolDate]) -> String? {
        schedule.commonPeriodTime(period, days: days, classes: classes, visibility: visibility, matchedByRule: isMappedInternational)
    }

    private func isMappedInternational(_ subject: String, _ className: String, _ year: Int?) -> Bool {
        rules?.isInternationalStudentChangeField(subject, className: className, schoolYear: year) == true
    }

    /// The lessons of `day` for every selected class, as Home lists them (HomeTodayView).
    private func day(_ day: SchoolDate) -> WidgetSnapshot.Day {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        guard let midnight = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) else {
            return WidgetSnapshot.Day(day: day.iso8601, dateText: JapaneseDateDisplay.monthDayWithWeekday(day), lessons: [])
        }
        let plan = schedule.changePlan(on: day, classes: classes, visibility: visibility, matchedByRule: isMappedInternational)
        var lessons = [WidgetSnapshot.Lesson]()
        var hasBlocks = false
        // A change shared by several classes is listed once, as on Home (HomeTodayView.visibleClassBlocks).
        var seen = Set<TimetableSchedule.ExpandedBlock>()
        for className in classes {
            let blocks = TimetableSchedule.positioned(plan.blocks(for: className, visibility: visibility,
                                                                  matchedByRule: isMappedInternational)).map(\.block)
            hasBlocks = hasBlocks || !blocks.isEmpty
            for block in blocks {
                if let shared = TimetableSchedule.ExpandedBlock(block), !seen.insert(shared).inserted { continue }
                let ranges = schedule.activityMinuteRanges(block, on: day, className: className)
                func date(_ minute: Int) -> Date { midnight.addingTimeInterval(Double(minute) * 60) }
                let parts = Self.parts(ranges).map { WidgetSnapshot.Lesson.Part(start: date($0.lowerBound), end: date($0.upperBound)) }
                // A lesson whose time is not known can be at any time, so it stays until the day ends.
                let end = parts.last?.end ?? date(24 * 60)
                if var lesson = lesson(block, on: day, className: className, start: parts.first?.start ?? end, end: end) {
                    if parts.count > 1 { lesson.parts = parts }
                    lessons.append(lesson)
                }
            }
        }
        let note = lessons.isEmpty
            ? TimetableSchedule.fullDayEventTitle(plan: TimetableSchedule.dayPlan(on: day, events: schedule.events), hasCards: hasBlocks)
            : nil
        return WidgetSnapshot.Day(day: day.iso8601, dateText: JapaneseDateDisplay.monthDayWithWeekday(day), lessons: lessons, note: note,
                                  unconfirmed: lessons.isEmpty && isUnconfirmed(day) ? true : nil)
    }

    /// Whether Home shows a warning instead of 「授業はありません。」 for a selected class (HomeTodayView.classRows). At a weekend
    /// without lessons in the school events a document that was never read is no warning of its own.
    private func isUnconfirmed(_ day: SchoolDate) -> Bool {
        if classes.contains(where: { !schedule.missingMessages(on: day, className: $0).isEmpty }) { return true }
        if schedule.changes?.pendingTargets(for: classes, dates: day...day).isEmpty == false { return true }
        let plan = TimetableSchedule.dayPlan(on: day, events: schedule.events)
        let canHaveLessons = day.schoolWeekday <= 5 || plan.isSupplementary || plan.weekdayOverride != nil
        return canHaveLessons && (schedule.changes == nil || !eventYears.contains(day: day))
    }

    /// The times of a lesson in order, joined where they touch or overlap.
    static func parts(_ ranges: [Range<Int>]) -> [Range<Int>] {
        ranges.sorted { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) }.reduce(into: []) { result, range in
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else { result.append(range) }
        }
    }

    /// A lesson with the same names as the Home row; canceled lessons are left out.
    private func lesson(_ block: TimetableSchedule.GridBlock, on day: SchoolDate, className: String,
                        start: Date, end: Date) -> WidgetSnapshot.Lesson? {
        var changed = false, raw = false
        switch block.content {
        case .change(let change):
            if change.isCancellation { return nil }
            changed = true
        case .special: raw = true
        case .normal: break
        }
        let names = names(for: block)
        let source = names.detailSubject.isEmpty ? NSLocalizedString("変更を確認", comment: "Fallback description for a change with no subject name.") : names.detailSubject
        let subject = raw ? TimetableDisplayText.cardLine(TimetableDisplayText.kana(source)) : TimetableDisplayText.continuous(source)
        let cell = cell(for: block)
        let fullSubject = TimetableDisplayText.cellSubject(subject)
        let room = TimetableDisplayText.continuous(raw ? names.room : names.cellRoom)
        let clock = schedule.cardTime(block, on: day, className: className)
        return WidgetSnapshot.Lesson(className: TimetableDisplayText.className(className), start: start, end: end,
            time: clock.map(TimetableDisplayText.clockRange),
            startPeriod: block.startPeriod, endPeriod: block.endPeriod,
            subject: fullSubject, room: room, changed: changed, cell: cell,
            otherSubjects: TimetableDisplayText.shorterSpellings(than: fullSubject, short: cell.subjects),
            otherRooms: TimetableDisplayText.shorterSpellings(than: room, short: cell.rooms),
            minutes: personal == nil ? nil : TimetableDaySchedule.minuteRange(clock).map(WidgetSnapshot.Minutes.init))
    }

    /// The names on the timetable's card and their other spellings, as TimetableView.gridCard writes them.
    private func cell(for block: TimetableSchedule.GridBlock) -> WidgetSnapshot.Cell {
        let subjects: [String], teacher: String, room: String
        switch block.content {
        case .normal(let lesson):
            let names = names(for: lesson)
            var spellings = [names]
            // The art elective's options give way to the printed name in a narrow cell.
            if names.subject != lesson.names.subject { spellings.append(lesson.names) }
            subjects = spellings.map { TimetableDisplayText.cellSubject(TimetableDisplayText.continuous($0.cellSubject)) }
            teacher = TimetableDisplayText.continuous(names.cellTeacher)
            room = names.cellRoom
        case .special(let item):
            subjects = [TimetableDisplayText.cellSubject(TimetableDisplayText.kana(item.lesson.subject))]
            teacher = TimetableDisplayText.kana(item.lesson.teacher)
            room = item.lesson.room
        case .change(let change):
            let names = names(for: change).after
            let source = TimetableDisplayText.cellSubject(names.cellSubject)
            let short = rules?.shortSubject(for: change, in: schedule.timetable?.lessons ?? []).map(TimetableDisplayText.cellSubject)
            subjects = source.isEmpty
                ? [NSLocalizedString("変更を確認", comment: "Fallback description for a change with no subject name.")]
                : TimetableDisplayText.changeCardSpellings(source, short: short)
            teacher = TimetableDisplayText.kana(names.cellTeacher)
            room = names.cellRoom
        }
        func others(_ values: [String]) -> [String]? { values.count > 1 ? Array(values.dropFirst()) : nil }
        let rooms = TimetableDisplayText.roomSpellings(room)
        return WidgetSnapshot.Cell(subject: TimetableDisplayText.cardLine(subjects[0]),
                                   teacher: TimetableDisplayText.cardLine(teacher), room: rooms[0],
                                   otherSubjects: others(subjects), otherRooms: others(rooms))
    }

    private func names(for block: TimetableSchedule.GridBlock) -> TimetableLessonNames {
        switch block.content {
        case .normal(let lesson): return names(for: lesson)
        case .special(let item):
            let source = TimetableLessonNames(subject: item.lesson.subject, teacher: item.lesson.teacher, room: item.lesson.room)
            return rules?.applying(to: source, className: item.lesson.className, special: item.kind) ?? source
        case .change(let change): return names(for: change).after
        }
    }

    private func names(for lesson: PDFLesson) -> TimetableLessonNames {
        rules?.applying(to: lesson, art: visibility.art(for: lesson.className)) ?? lesson.names
    }

    private func names(for change: ScheduleChange) -> ChangePresentation {
        rules?.presenting(change) ?? .source(change)
    }

    // Same original slots and candidate order as TimetablePresentation.changeSelection.
    // The widget needs only the comparison, without the main-actor MappingModel.
    private func comparison(for change: ScheduleChange) -> ChangeComparison {
        var candidates = [Int: [ChangeBaseCandidate]]()
        if let day = SchoolDate(iso8601: change.change_date) {
            for period in change.detailPeriods ?? [] {
                let slot = schedule.sourceIndex.slot(on: day, period: period,
                    className: change.displayClassName, includesChanges: false)
                candidates[period] = slot.baseLessons.map { ChangeBaseCandidate(names: names(for: $0), source: .regular) }
                    + slot.specialLessons.map { item in
                        let source = TimetableLessonNames(subject: item.lesson.subject, teacher: item.lesson.teacher, room: item.lesson.room)
                        let mapped = rules?.applying(to: source, className: change.displayClassName, special: item.kind) ?? source
                        return ChangeBaseCandidate(names: mapped, source: item.kind == .exam ? .exam : .examReturn)
                    }
            }
        }
        return ChangeComparison(change: change, names: names(for: change), candidates: candidates)
    }

    /// The rows of the timetable changes list from today on (TimetableChangesSection with 「今日以降」).
    private func changes(today: SchoolDate) -> [WidgetSnapshot.Change] {
        let filtered = changeClasses.flatMap { className in
            TimetableSchedule.changes(in: schedule.changes, className: className, range: .today, today: today, weekStart: today)
        }.filter { TimetableSchedule.shouldDisplay($0, visibility: visibility, matchedByRule: isMappedInternational) }
            .sorted { ($0.change_date, $0.firstPeriodNumber, $0.period, $0.displayClassName) <
                      ($1.change_date, $1.firstPeriodNumber, $1.period, $1.displayClassName) }
        return ChangeListRow.rows(filtered, comparison: comparison(for:)).prefix(Self.maximumChanges).compactMap { row in
            guard let change = row.group.first else { return nil }
            let period = change.period.isEmpty
                ? String(localized: "時限未記載", comment: "Missing period in the timetable changes list.")
                : TimetableDisplayText.changePeriod(change)
            let summary = ChangeComparison.text((row.combinedParts ?? comparison(for: change).summaryParts).map { part in
                var part = part
                part.text = TimetableDisplayText.kana(part.text)
                return part
            })
            return WidgetSnapshot.Change(day: change.change_date, dateText: TimetableDisplayText.changeDate(change),
                                         classes: TimetableDisplayText.classNames(row.group.map(\.displayClassName)),
                                         period: period, summary: summary)
        }
    }
}

extension WidgetSnapshotStore {
    private static let publication = WidgetSnapshotPublication<WidgetSnapshotBuilder.Revision>()

    static func invalidate(forgetRevision: Bool = false) {
        publication.invalidate(forgetRevision: forgetRevision)
    }

    @MainActor
    static func publish(_ input: WidgetSnapshotBuilder.Input, whileCurrent: @escaping @MainActor @Sendable () -> Bool) -> Task<Void, Never>? {
        guard let url else { return nil }
        let token = publication.invalidate()
        let signposter = ApplicationData.signposter
        return Task.detached(priority: .utility) {
            guard let data = publication.prepare(input.revision, at: url, generation: token, build: {
                let interval = signposter.beginInterval("Widget build", id: signposter.makeSignpostID())
                defer { signposter.endInterval("Widget build", interval) }
                return input.build()
            }), await whileCurrent() else { return }
            if publication.publish(data, revision: input.revision, at: url, generation: token) {
                reload()
            }
        }
    }

    /// Personal events leave the file as soon as they are no longer shown, without a new build (#264).
    /// The file is read and written away from the main thread.
    static func removePersonalEvents() {
        let request = publication.beginRewrite()
        Task.detached(priority: .userInitiated) {
            let removed = publication.rewrite(request, at: url) { data in
                WidgetAppGroup.decode(data)?.withoutPersonalEvents().flatMap { try? WidgetAppGroup.encode($0) }
            }
            if removed { reload() }
        }
    }

    /// Retention cannot advance until removal has succeeded, even if a build is in flight.
    static func remove() async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let result = publication.remove(at: url)
            if result.changed { reload() }
            return result.success
        }.value
    }

    /// Without a class there is nothing to show, unless one is chosen meanwhile.
    static func removeWithoutClass() -> Task<Void, Never> {
        let token = publication.invalidate()
        return Task.detached(priority: .utility) {
            if publication.remove(at: url, generation: token).changed { reload() }
        }
    }
}
