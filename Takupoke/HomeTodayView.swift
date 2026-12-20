import SwiftUI
import Combine
import UIKit

@MainActor
final class HomeScheduleClock: ObservableObject {
    @Published private(set) var epoch = 0
    private(set) var acceptsPlans = false
    private let nowProvider: @MainActor () -> Date
    init(now: @escaping @MainActor () -> Date = Date.init) { nowProvider = now }
    private lazy var driver = TimetableBoundaryClock(now:{ [unowned self] in nowProvider() },schedule:{ date,action in
        let timer = Timer(fire:date,interval:0,repeats:false) { _ in Task { @MainActor in action() } }
        RunLoop.main.add(timer,forMode:.common)
        return { timer.invalidate() }
    },changed:{ [weak self] in self?.epoch += 1 })
    var currentDate:Date { driver.currentDate }
    func allow() { acceptsPlans = true }
    func configure(_ intervals:[TimetableBoundaryClock.Interval]) { if acceptsPlans { driver.configure(intervals) } }
    func start() { if acceptsPlans { driver.start() } }
    func pause() { driver.stop() }
    func refresh() { if acceptsPlans { driver.refresh() } }
    func suspend() { acceptsPlans = false; driver.clear() }
}

/// Embedded in HomeView's List; every row uses the same saved models as the timetable.
struct HomeTodayView: View {
    @EnvironmentObject private var times: TimetableTimesModel
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    @EnvironmentObject private var mappings: MappingModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorContrast
    @AppStorage("timetableSelectedClasses") private var classesValue = ""
    @AppStorage(ChangeNormalizer.schoolYearSettingKey) private var changeSchoolYear = ""
    @AppStorage("timetableInternationalStudent") private var international = false
    @EnvironmentObject private var mainColor: MainColorModel
    @ObservedObject private var homeClock = ApplicationData.shared.homeClock
    private var now:Date { homeClock.currentDate }
    @Binding var selectedLesson: LessonSelection?
    @Binding var selectedSpecial: SpecialSelection?
    @Binding var selectedChange: ChangeSelection?
    let openTimetable: () -> Void

    private var day: SchoolDate { TimetableDaySchedule.schoolDay(at: now) }
    private var classes: [String] { TimetableView.decode(classesValue) }
    private var accent: Color { mainColor.selection.displayColor(for: colorScheme, contrast: colorContrast) }
    private var schedule: TimetableDaySchedule {
        TimetableDaySchedule(timetable: materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue],
            changes: materials.state.changeAnalysis, events: schoolEvents.analysis,
            specials: specialSchedules.scheduleAnalyses,
            includesChanges: true, customTimes: times.current?.data,
            sourceIndex:ApplicationData.shared.scheduleSourceIndex(materials:materials,specials:specialSchedules,events:schoolEvents))
    }
    private var presentation: TimetablePresentation { TimetablePresentation(schedule: schedule, mappings: mappings, sourceRecord: materials.state.record(for: .changes)) }
    private var availability: HomeScheduleAvailability {
        HomeScheduleAvailability(materials: .init(ready: materials.ready, busy: materials.busy, failed: materials.failed),
            specials: .init(ready: specialSchedules.ready, busy: specialSchedules.busy, failed: specialSchedules.failed),
            events: .init(ready: schoolEvents.ready, busy: schoolEvents.busy, failed: schoolEvents.failed))
    }
    private var ready: Bool { availability.ready }
    private var eventsAvailable: Bool {
        SchoolEventsCoverage(savedYears: Set(schoolEvents.saved.keys)).contains(day: day)
    }

    private var loadFailed: Bool { availability.loadFailed }

    private func retryLoading() {
        materials.loadIfNeeded()
        specialSchedules.loadIfNeeded()
        schoolEvents.loadIfNeeded()
        mappings.loadIfNeeded()
    }

    private var materialWarnings: [String] {
        let year = ChangeNormalizer.effectiveSchoolYear(configured: changeSchoolYear, today: day)
        return [MaterialKind.timetable, .changes].compactMap { materials.state.scheduleWarning(for: $0, changeSchoolYear: year) }
    }

    // Selections hold lesson snapshots. Close them when their underlying
    // accepted data or display scope changes; loading status is not a revision.
    private var detailRevision: [String] {
        var values = [day.iso8601, classesValue, String(international)]
        values.append(times.current?.revision ?? "")
        values.append(mappings.current?.revision ?? "")
        for kind: MaterialKind in [.timetable,.changes] {
            let source = materials.state.record(for:kind)
            values.append(source?.digest ?? ""); values.append(source?.storedName ?? "")
        }
        for analysis in [schedule.timetable,schedule.events] {
            values.append(analysis?.sourceDigest ?? "")
            values.append(String(analysis?.version ?? 0))
            values.append(String(analysis?.parsedAt.timeIntervalSinceReferenceDate ?? 0))
        }
        values.append(schedule.changes?.sourceDigest ?? "")
        values.append(String(schedule.changes?.version ?? 0))
        values.append(String(schedule.changes?.parsedAt.timeIntervalSinceReferenceDate ?? 0))
        for kind in SpecialScheduleKind.allCases {
            let source = specialSchedules.sources[kind]
            let analysis = specialSchedules.records[kind]?.analysis
            values.append(source?.digest ?? ""); values.append(source?.storedName ?? "")
            values.append(analysis?.sourceDigest ?? "")
            values.append(String(analysis?.version ?? 0))
            values.append(String(analysis?.parsedAt.timeIntervalSinceReferenceDate ?? 0))
        }
        return values
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(JapaneseDateDisplay.monthDayWithWeekday(day))
                    .font(.headline)
                let titles = TimetableSchedule.events(on: day, analysis: schedule.events).map(\.title)
                if !titles.isEmpty {
                    Text(TimetableDisplayText.kana(titles.joined(separator: "・")))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(materialWarnings, id: \.self) { InlineWarning(verbatim: $0) }
            SpecialScheduleWarnings(model: specialSchedules)
            SchoolEventsWarnings(model: schoolEvents)
            if schoolEvents.ready && !eventsAvailable { status(String(localized: "学校行事は未取得です。")) }
            if loadFailed {
                InlineWarning("データを読み込めませんでした。")
                Button("再試行", action: retryLoading)
            } else if !ready {
                LoadingRow(title: "読み込み中⋯")
            } else if classes.isEmpty {
                NavigationLink("クラスを選択") {
                    TimetablePrimaryClassSelection(classes: TimetableSchedule.selectableClasses, value: $classesValue)
                }
            } else {
                if schedule.changes == nil { status(String(localized: "時間割変更の解析結果がありません。")) }
                let groups = visibleClassBlocks
                ForEach(groups.indices, id: \.self) { index in
                    let group = groups[index]
                    classRows(group.name, blocks: group.blocks, sharedChanges: group.sharedChanges)
                }
            }
        } header: {
            HStack {
                Text("今日の予定")
                Spacer()
                Button(action: openTimetable) {
                    HStack(spacing: 4) {
                        Text("時間割を見る")
                        Image(systemName: "chevron.right")
                    }
                }
                .font(.subheadline)
                .buttonStyle(.plain)
                .foregroundStyle(accent)
            }
            .textCase(nil)
        }
        .onAppear { configureClock() }
        .onDisappear { homeClock.configure([]) }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)) { _ in
            if scenePhase == .active { homeClock.refresh() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { configureClock() }
        }
        .onChange(of: detailRevision) { _ in
            selectedLesson = nil; selectedSpecial = nil; selectedChange = nil
            configureClock()
        }
    }

    private func configureClock() {
        guard homeClock.acceptsPlans else { return }
        let day = self.day, schedule = self.schedule
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"Asia/Tokyo")!
        guard let midnight = calendar.date(from:DateComponents(year:day.year,month:day.month,day:day.day)) else { return }
        let plan = schedule.changePlan(on: day, classes: classes, international: international, matchedByRule: isMappedInternational)
        var intervals = [TimetableBoundaryClock.Interval]()
        var widgetLessons = [WidgetSnapshot.Lesson]()
        for className in classes {
            let blocks = plan.blocks(for: className, isInternationalStudent: international, matchedByRule: isMappedInternational)
            for (index,block) in blocks.enumerated() {
                let ranges = schedule.activityMinuteRanges(block,on:day,className:className)
                for range in ranges {
                    intervals.append(.init(id:className+":\(index)",start:midnight.addingTimeInterval(Double(range.lowerBound)*60),
                        end:midnight.addingTimeInterval(Double(range.upperBound)*60)))
                }
                if let first = ranges.map(\.lowerBound).min(), let last = ranges.map(\.upperBound).max(),
                   let lesson = widgetLesson(block, className: className, start: midnight.addingTimeInterval(Double(first)*60),
                                             end: midnight.addingTimeInterval(Double(last)*60)) {
                    widgetLessons.append(lesson)
                }
            }
        }
        homeClock.configure(intervals)
        // #250 prototype: share today's lessons with the widget once every source has loaded, so a
        // loading or failed state never replaces the last complete snapshot.
        if ready && !loadFailed && !classes.isEmpty {
            WidgetSnapshotStore.publish(WidgetSnapshot(day: day.iso8601, lessons: widgetLessons))
        }
    }

    /// A lesson as the widget shows it, with the same names as the Home row; canceled lessons are left out.
    private func widgetLesson(_ block: TimetableSchedule.GridBlock, className: String, start: Date, end: Date) -> WidgetSnapshot.Lesson? {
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
            subject: TimetableDisplayText.cellSubject(subject),
            room: TimetableDisplayText.continuous(raw ? names.room : names.cellRoom), changed: changed)
    }

    private var visibleClassBlocks: [(name: String, blocks: [TimetableSchedule.GridBlock], sharedChanges: [ScheduleChange])] {
        let plan = schedule.changePlan(on: day, classes: classes, international: international, matchedByRule: isMappedInternational)
        var seen = Set<TimetableSchedule.ExpandedBlock>()
        return classes.map { name in
            let blocks = TimetableSchedule.positioned(plan.blocks(for: name, isInternationalStudent: international,
                matchedByRule: isMappedInternational)).map(\.block)
            var sharedChanges = [ScheduleChange]()
            let visible = blocks.filter { block in
                guard let shared = TimetableSchedule.ExpandedBlock(block) else { return true }
                if seen.insert(shared).inserted { return true }
                if case .change(let change) = block.content { sharedChanges.append(change) }
                return false
            }
            return (name, visible, ScheduleChange.distinctSourceRows(sharedChanges))
        }
    }

    private func isMappedInternational(_ subject: String, _ className: String, _ year: Int?) -> Bool {
        mappings.current?.rules.isInternationalStudentChangeField(subject, className: className, schoolYear: year) == true
    }

    @ViewBuilder private func classRows(_ className: String, blocks: [TimetableSchedule.GridBlock], sharedChanges: [ScheduleChange]) -> some View {
        let missing = schedule.missingMessages(on: day, className: className) + (mappings.failed && mappings.current == nil
            ? [String(localized: "名称データを読み込めません。資料に記載された名称で表示しています。")] : [])
        let pending = schedule.changes?.pendingTargets(for: [className], dates: day...day) ?? []
        Text(TimetableDisplayText.className(className))
            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        ForEach(missing, id: \.self) { InlineWarning(verbatim: $0) }
        ChangePendingWarning(targets: pending, accessibilityID: "home-change-pending-targets")
        ForEach(Array(sharedChanges.enumerated()), id: \.offset) { _, change in
            Button(change.retainedFrom == nil
                ? String(localized: "\(TimetableDisplayText.changePeriod(change))の共通の変更", comment: "Opens a timetable change shared by multiple classes. Argument is the affected period label.")
                : String(localized: "\(TimetableDisplayText.changePeriod(change))の共通の変更（前回結果）", comment: "Opens a retained timetable change shared by multiple classes. Argument is the affected period label.")) {
                selectedChange = presentation.changeSelection(for: change, classes: classes)
            }
            .font(.caption)
        }
        if sharedChanges.isEmpty && blocks.isEmpty && missing.isEmpty && pending.isEmpty && schedule.changes != nil && eventsAvailable {
            // The event title is already shown once above all classes.
            Text("授業はありません。")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
            HomeLessonRow(block: block, time: schedule.cardTime(block, on: day, className: className),
                names: names(for: block), inProgress: schedule.isInProgress(block, on: day, className: className, now: now),
                accent: accent) {
                switch block.content {
                case .normal(let lesson):
                    selectedLesson = LessonSelection(lesson: lesson, date: day,
                        startPeriod: block.startPeriod, endPeriod: block.endPeriod)
                case .special(let item):
                    selectedSpecial = SpecialSelection(item: item, startPeriod: block.startPeriod,
                        endPeriod: block.endPeriod, timeRange: schedule.cardTime(block, on: day, className: className))
                case .change(let change): selectedChange = presentation.changeSelection(for: change, classes: classes)
                }
            }
        }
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

    private func status(_ message: String) -> some View {
        Text(message).font(.subheadline).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}


struct SpecialScheduleWarnings: View {
    @ObservedObject var model: SpecialSchedulesModel
    var showLoadState = true

    var body: some View {
        let availability = model.availability
        if !availability.ready && showLoadState {
            if availability.loadFailed {
                InlineWarning(verbatim: ReferenceTimetableNotice.unavailable(.specialSchedules))
                Button("試験・返却資料を再読み込み") { model.loadIfNeeded() }
            } else {
                LoadingRow(title: "試験・返却資料を読み込み中⋯")
                Text(ReferenceTimetableNotice.checking(.specialSchedules))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        ForEach(SpecialScheduleKind.allCases) { kind in
            if let message = availability.message(for: kind) {
                InlineWarning(verbatim: message)
                NavigationLink("\(kind.title)の資料を確認") {
                    SpecialScheduleAnalysisView(model: model, kind: kind)
                }
            }
        }
    }
}
