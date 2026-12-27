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
    @AppStorage(ArtElective.storageKey) private var artElective = ""
    private var visibility: LessonVisibility {
        LessonVisibility(international: international, art: ArtElective(rawValue: artElective), ownClasses: classes)
    }
    @EnvironmentObject private var mainColor: MainColorModel
    @ObservedObject private var homeClock = ApplicationData.shared.homeClock
    @ObservedObject private var personalEvents = PersonalEventsModel.shared
    @State private var personalEventsScreen = UUID()
    private var now:Date { homeClock.currentDate }
    @Binding var selectedLesson: LessonSelection?
    @Binding var selectedSpecial: SpecialSelection?
    @Binding var selectedChange: ChangeSelection?
    @Binding var selectedPersonalDay: PersonalEventDaySelection?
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
    /// The names are made right after the same files are read.
    private var ready: Bool { availability.ready && mappings.ready }
    private var eventsAvailable: Bool {
        SchoolEventsCoverage(savedYears: Set(schoolEvents.saved.keys)).contains(day: day)
    }

    private var loadFailed: Bool { availability.loadFailed }

    private func retryLoading() {
        materials.loadIfNeeded()
        specialSchedules.loadIfNeeded()
        schoolEvents.loadIfNeeded()
    }

    private var materialWarnings: [String] {
        let year = ChangeNormalizer.effectiveSchoolYear(configured: changeSchoolYear, today: day)
        return [MaterialKind.timetable, .changes].compactMap { materials.state.scheduleWarning(for: $0, changeSchoolYear: year) }
    }

    // Selections hold lesson snapshots. Close them when their underlying
    // accepted data or display scope changes; loading status is not a revision.
    private var detailRevision: [String] {
        let schedule = self.schedule
        var values = [day.iso8601, classesValue, visibility.revision]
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
        // One schedule for the whole evaluation; each read of the property assembles it again.
        let schedule = self.schedule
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
                let groups = visibleClassBlocks(in: schedule)
                ForEach(groups.indices, id: \.self) { index in
                    let group = groups[index]
                    classRows(group.name, blocks: group.blocks, sharedChanges: group.sharedChanges, schedule: schedule)
                }
            }
            personalEventRows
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
        .onAppear { configureClock(); personalEvents.show(day, on: personalEventsScreen) }
        .onChange(of: day) { _, day in personalEvents.show(day, on: personalEventsScreen) }
        .onDisappear { homeClock.configure([]); personalEvents.hide(personalEventsScreen) }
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

    /// #254: shown only when the user turned Home on; it does not depend on the school's documents.
    @ViewBuilder private var personalEventRows: some View {
        if personalEvents.active && personalEvents.showsOnHome {
            let items = personalEvents.items(on: day)
            if !items.isEmpty {
                Text("個人予定").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(items, id: \.self) { item in
                    Button { selectedPersonalDay = PersonalEventDaySelection(day: day) } label: {
                        PersonalEventRow(item: item).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("personal-event-row")
                }
            }
        }
    }

    private func configureClock() {
        guard homeClock.acceptsPlans else { return }
        let day = self.day, schedule = self.schedule
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"Asia/Tokyo")!
        guard let midnight = calendar.date(from:DateComponents(year:day.year,month:day.month,day:day.day)) else { return }
        let plan = schedule.changePlan(on: day, classes: classes, visibility: visibility, matchedByRule: isMappedInternational)
        var intervals = [TimetableBoundaryClock.Interval]()
        for className in classes {
            let blocks = plan.blocks(for: className, visibility: visibility, matchedByRule: isMappedInternational)
            for (index,block) in blocks.enumerated() {
                let ranges = schedule.activityMinuteRanges(block,on:day,className:className)
                for range in ranges {
                    intervals.append(.init(id:className+":\(index)",start:midnight.addingTimeInterval(Double(range.lowerBound)*60),
                        end:midnight.addingTimeInterval(Double(range.upperBound)*60)))
                }
            }
        }
        homeClock.configure(intervals)
        // #251: ApplicationData writes the widgets' snapshot (WidgetSnapshotBuilder); Home only asks for
        // it when it shows the day, for example after returning to the app.
        ApplicationData.shared.scheduleWidgetSnapshot()
    }

    private func visibleClassBlocks(in schedule: TimetableDaySchedule)
        -> [(name: String, blocks: [TimetableSchedule.GridBlock], sharedChanges: [ScheduleChange])] {
        let plan = schedule.changePlan(on: day, classes: classes, visibility: visibility, matchedByRule: isMappedInternational)
        var seen = Set<TimetableSchedule.ExpandedBlock>()
        return classes.map { name in
            let blocks = TimetableSchedule.positioned(plan.blocks(for: name, visibility: visibility,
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

    @ViewBuilder private func classRows(_ className: String, blocks: [TimetableSchedule.GridBlock], sharedChanges: [ScheduleChange],
                                        schedule: TimetableDaySchedule) -> some View {
        let missing = schedule.missingMessages(on: day, className: className)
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
            Group {
                if schedule.expectsMakeUpLessons(on: day) { Text("補講の登録はありません。") } else { Text("授業はありません。") }
            }
                .font(.subheadline).foregroundStyle(.secondary)
        }
        ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
            HomeLessonRow(block: block, time: schedule.cardTime(block, on: day, className: className),
                names: names(for: block), inProgress: schedule.isInProgress(block, on: day, className: className, now: now),
                accent: accent) {
                switch block.content {
                case .normal(let lesson):
                    selectedLesson = LessonSelection(lesson: lesson, date: day,
                        startPeriod: block.startPeriod, endPeriod: block.endPeriod, originals: block.originals)
                case .special(let item):
                    selectedSpecial = SpecialSelection(item: item, startPeriod: block.startPeriod,
                        endPeriod: block.endPeriod, timeRange: schedule.cardTime(block, on: day, className: className),
                        originals: block.originals)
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
            return mappings.current?.rules.applying(to: source, className: item.lesson.className, special: item.kind) ?? source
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
