import Foundation

/// #251: builds the widgets' snapshot from the same sources, names and rules as Home and the timetable
/// tab, for the days from Monday of the shown week through 13 days after today.
@MainActor
struct WidgetSnapshotBuilder {
    /// Changes, events and countdowns are cut to what the largest widget can show.
    static let maximumChanges = 20
    static let maximumEvents = 20

    let schedule: TimetableDaySchedule
    let mappings: MappingModel
    let classes: [String]
    let changeClasses: [String]
    let international: Bool
    let events: [SchoolEventsPayload.Event]
    /// Every countdown card; each day keeps the ones Home shows on it (CountdownCard.home).
    let countdowns: [CountdownCard]
    /// The day the current school-data period ends; later days are left out, so nothing of this period
    /// is shown after the half-year switch (docs/private-data-lifecycle.md).
    let lastDay: SchoolDate?

    enum Outcome {
        case snapshot(WidgetSnapshot)
        /// No class is selected; Home asks for one and the widgets show that the app has to be opened.
        case noClass
        case notReady
    }

    /// The snapshot, or nil while the timetable, special schedules, school events, name data, lesson times
    /// or countdowns are loading or failed or no class is selected, so such a state never replaces the last complete snapshot.
    static func make(from data: ApplicationData, at now: Date) -> Outcome {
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
              data.mappings.ready || data.mappings.failed, data.times.ready || data.times.failed else { return .notReady }
        guard !classes.isEmpty else { return .noClass }
        // The changes list's classes (TimetableView.listClasses).
        let changeClassesValue = defaults.string(forKey: "timetableChangeClasses") ?? ""
        let changeClasses = (changeClassesValue.isEmpty ? classes : TimetableView.decode(changeClassesValue))
            .filter(TimetableSchedule.selectableClasses.contains)
        let periodEnd = SchoolDataPeriod.current(at: now).endsAt.map { TimetableDaySchedule.schoolDay(at: $0.addingTimeInterval(-1)) }
        let schedule = TimetableDaySchedule(timetable: materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue],
            changes: materials.state.changeAnalysis, events: schoolEvents.analysis,
            specials: specials.scheduleAnalyses,
            includesChanges: true, customTimes: data.times.current?.data,
            sourceIndex: data.scheduleSourceIndex(materials: materials, specials: specials, events: schoolEvents))
        let builder = WidgetSnapshotBuilder(schedule: schedule, mappings: data.mappings, classes: classes,
            changeClasses: changeClasses,
            international: defaults.bool(forKey: "timetableInternationalStudent"),
            events: schoolEvents.saved.keys.sorted().flatMap { schoolEvents.saved[$0]?.payload.events ?? [] },
            countdowns: data.countdown.cards, lastDay: periodEnd)
        return .snapshot(builder.build(today: TimetableDaySchedule.schoolDay(at: now)))
    }

    func build(today: SchoolDate) -> WidgetSnapshot {
        let first = min(today.monday, today.displayWeekStart)
        var days = [WidgetSnapshot.Day]()
        var current: SchoolDate? = first
        var countdowns = [WidgetSnapshot.Countdown]()
        var countdownIndexes = [UUID: Int]()
        while let day = current, let last = today.addingDays(13), day <= last, lastDay.map({ day <= $0 }) ?? true {
            var entry = self.day(day)
            entry.countdowns = CountdownCard.home(self.countdowns, today: day).compactMap { card in
                if let index = countdownIndexes[card.id] { return index }
                guard let dates = card.dates else { return nil }
                countdownIndexes[card.id] = countdowns.count
                countdowns.append(WidgetSnapshot.Countdown(title: card.title, start: dates.start.iso8601, end: dates.end.iso8601,
                    dateText: JapaneseDateDisplay.nearPeriod(iso8601: dates.start.iso8601, dates.end.iso8601, today: today)))
                return countdowns.count - 1
            }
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
        let todayText = today.iso8601
        let events = events.filter { $0.endDate >= todayText }
            .sorted { ($0.startDate, $0.endDate, $0.title) < ($1.startDate, $1.endDate, $1.title) }
            .prefix(Self.maximumEvents)
            .map { WidgetSnapshot.Event(start: $0.startDate, end: $0.endDate,
                                        dateText: JapaneseDateDisplay.nearPeriod(iso8601: $0.startDate, $0.endDate, today: today), title: $0.title) }
        return WidgetSnapshot(days: days, changes: changes(today: today), events: Array(events), countdowns: countdowns,
                              language: WidgetSnapshot.displayLanguage)
    }

    private func isMappedInternational(_ subject: String, _ className: String, _ year: Int?) -> Bool {
        mappings.current?.rules.isInternationalStudentChangeField(subject, className: className, schoolYear: year) == true
    }

    /// The lessons of `day` for every selected class, as Home lists them (HomeTodayView).
    private func day(_ day: SchoolDate) -> WidgetSnapshot.Day {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        guard let midnight = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) else {
            return WidgetSnapshot.Day(day: day.iso8601, dateText: JapaneseDateDisplay.monthDayWithWeekday(day), lessons: [])
        }
        let plan = schedule.changePlan(on: day, classes: classes, international: international, matchedByRule: isMappedInternational)
        var lessons = [WidgetSnapshot.Lesson]()
        var hasBlocks = false
        // A change shared by several classes is listed once, as on Home (HomeTodayView.visibleClassBlocks).
        var seen = Set<TimetableSchedule.ExpandedBlock>()
        for className in classes {
            let blocks = TimetableSchedule.positioned(plan.blocks(for: className, isInternationalStudent: international,
                                                                  matchedByRule: isMappedInternational)).map(\.block)
            hasBlocks = hasBlocks || !blocks.isEmpty
            for block in blocks {
                if let shared = TimetableSchedule.ExpandedBlock(block), !seen.insert(shared).inserted { continue }
                let ranges = schedule.activityMinuteRanges(block, on: day, className: className)
                if let first = ranges.map(\.lowerBound).min(), let last = ranges.map(\.upperBound).max(),
                   let lesson = lesson(block, on: day, className: className,
                                       start: midnight.addingTimeInterval(Double(first) * 60),
                                       end: midnight.addingTimeInterval(Double(last) * 60)) {
                    lessons.append(lesson)
                }
            }
        }
        let note = lessons.isEmpty
            ? TimetableSchedule.fullDayEventTitle(plan: TimetableSchedule.dayPlan(on: day, events: schedule.events), hasCards: hasBlocks)
            : nil
        return WidgetSnapshot.Day(day: day.iso8601, dateText: JapaneseDateDisplay.monthDayWithWeekday(day), lessons: lessons, note: note)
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
        return WidgetSnapshot.Lesson(className: TimetableDisplayText.className(className), start: start, end: end,
            time: schedule.cardTime(block, on: day, className: className).map(TimetableDisplayText.clockRange),
            startPeriod: block.startPeriod, endPeriod: block.endPeriod,
            subject: TimetableDisplayText.cellSubject(subject),
            room: TimetableDisplayText.continuous(raw ? names.room : names.cellRoom), changed: changed,
            cell: cell(names, subject: source))
    }

    /// The names on the timetable's card (TimetableView.gridCard).
    private func cell(_ names: TimetableLessonNames, subject: String) -> WidgetSnapshot.Cell {
        func line(_ value: String) -> String { TimetableDisplayText.cardLine(TimetableDisplayText.continuous(value)) }
        return WidgetSnapshot.Cell(subject: TimetableDisplayText.cellSubject(line(names.cellSubject.isEmpty ? subject : names.cellSubject)),
                                   teacher: line(names.cellTeacher), room: line(names.cellRoom))
    }

    private func names(for block: TimetableSchedule.GridBlock) -> TimetableLessonNames {
        switch block.content {
        case .normal(let lesson): return mappings.names(for: lesson)
        case .special(let item):
            let source = TimetableLessonNames(subject: item.lesson.subject, teacher: item.lesson.teacher, room: item.lesson.room)
            return mappings.current?.rules.applying(to: source, className: item.lesson.className) ?? source
        case .change(let change): return mappings.names(for: change).after
        }
    }

    /// The rows of the timetable changes list from today on (TimetableChangesSection with 「今日以降」).
    private func changes(today: SchoolDate) -> [WidgetSnapshot.Change] {
        let filtered = changeClasses.flatMap { className in
            TimetableSchedule.changes(in: schedule.changes, className: className, range: .today, today: today, weekStart: today)
        }.filter { TimetableSchedule.shouldDisplay($0, isInternationalStudent: international, matchedByRule: isMappedInternational) }
            .sorted { ($0.change_date, $0.firstPeriodNumber, $0.period, $0.displayClassName) <
                      ($1.change_date, $1.firstPeriodNumber, $1.period, $1.displayClassName) }
        let presentation = TimetablePresentation(schedule: schedule, mappings: mappings, sourceRecord: nil)
        return ScheduleChange.sourceRowGroups(filtered).prefix(Self.maximumChanges).compactMap { group in
            guard let change = group.first else { return nil }
            let period = change.period.isEmpty
                ? String(localized: "時限未記載", comment: "Missing period in the timetable changes list.")
                : TimetableDisplayText.changePeriod(change)
            let summary = presentation.changeSelection(for: change, classes: changeClasses).comparison.summaryParts
                .map { TimetableDisplayText.kana($0.text) }.joined(separator: ChangeComparison.separator)
            return WidgetSnapshot.Change(day: change.change_date, dateText: TimetableDisplayText.changeDate(change),
                                         classes: TimetableDisplayText.classNames(group.map(\.displayClassName)),
                                         period: period, summary: summary)
        }
    }
}
