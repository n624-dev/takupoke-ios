import SwiftUI
import Combine
import Observation

struct TimetableView: View {
    @EnvironmentObject var times: TimetableTimesModel
    @ObservedObject var model: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    @ObservedObject var mappings: MappingModel
    @Binding var todayRequest: UUID?
    @Binding var updateRequest: ScheduleUpdateNotice?
    @State var updateFocus: SchoolDate?
    @State var updateMessage: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) var gridDynamicTypeSize
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @EnvironmentObject var mainColor: MainColorModel
    @AppStorage("timetableSelectedClasses") var selectedClassesValue = ""
    @AppStorage("timetableChangeClasses") var changeClassesValue = ""
    @AppStorage("timetableInternationalStudent") var isInternationalStudent = false
    @AppStorage(ArtElective.storageKey) private var artElective = ""
    /// The changes list can show other classes; the elective hides lessons of the user's own only.
    var visibility: LessonVisibility {
        LessonVisibility(international: isInternationalStudent, art: ArtElective(rawValue: artElective), ownClasses: selectedClasses)
    }
    @State var weekPull = WeekPullProgress()
    @State private var selectedWeek = TimetableWeekSelection(date: SchoolDate.today().displayWeekStart)
    var weekSelection: TimetableWeekSelection { selectedWeek }
    var weekStart: SchoolDate {
        get { selectedWeek.date }
        nonmutating set {
            guard selectedWeek.date != newValue else { return }
            selectedWeek.date = newValue
            if updateFocus != nil { updateFocus = nil }
            if updateMessage != nil { updateMessage = nil }
            closeDetailSelections()
        }
    }
    @State var navigationHalfAnchor = SchoolDate.today()
    @State var today = SchoolDate.today()
    private let clock = Timer.publish(every: 15, on: .main, in: .common).autoconnect()
    @AppStorage(ChangeNormalizer.schoolYearSettingKey) var changeSchoolYear = ""
    @AppStorage("timetableIncludesChanges") var includesChanges = true
    @AppStorage("timetableChangeRange") var changeRangeValue = ChangeRange.today.rawValue
    @State var selectedLesson: LessonSelection?
    @State var selectedSpecial: SpecialSelection?
    @State var selectedChange: ChangeSelection?
    /// #254: the day whose personal events are open.
    @State var selectedPersonalDay: PersonalEventDaySelection?
    @ObservedObject var personalEventsModel = PersonalEventsModel.shared
    @State private var personalEventsScreen = UUID()
    /// Whether the resolved arrangement currently shows the side pane (reported by TimetableAdaptiveContainer).
    @State var sidePaneShown = false
    @State var showingWeekPicker = false
    @State var weekPickerDate = Date()
    @State var gridViewportWidth: CGFloat = 0
    @State var standardPeriodColumnWidth: CGFloat = 34
    @State var measuredPeriodColumnWidth: CGFloat = 34
    var periodColumnWidth: CGFloat { max(standardPeriodColumnWidth, measuredPeriodColumnWidth) }

    var timetable: PDFAnalysis? { model.state.pdfAnalyses?[MaterialKind.timetable.rawValue] }
    var events: PDFAnalysis? { schoolEvents.analysis }
    var changes: ChangeAnalysis? { model.state.changeAnalysis }
    var specials: [SpecialScheduleAnalysis] {
        specialSchedules.scheduleAnalyses
    }
    var classes: [String] { TimetableSchedule.selectableClasses }
    var availableClasses: [String] { TimetableSchedule.classes(in: model.state, specials: specials) }
    var savedClasses: [String] { Self.decode(selectedClassesValue) }
    var selectedClasses: [String] { savedClasses.filter(classes.contains) }
    var savedChangeClasses: [String] { Self.decode(changeClassesValue) }
    var listClasses: [String] {
        changeClassesValue.isEmpty ? selectedClasses : savedChangeClasses.filter(classes.contains)
    }
    var changeRange: ChangeRange { ChangeRange(rawValue: changeRangeValue) ?? .today }
    func isMappedInternational(_ subject: String, _ className: String, _ schoolYear: Int?) -> Bool {
        guard let rules = mappings.current?.rules else { return false }
        return rules.isInternationalStudentChangeField(subject, className: className, schoolYear: schoolYear)
    }
    var standardDayColumnWidth: CGFloat {
        guard gridViewportWidth > 0 else { return 58 }
        // Five inter-column gaps plus one trailing gap inside the scroll content.
        return max(1, (gridViewportWidth - standardPeriodColumnWidth - 6 * gridSpacing) / 5)
    }
    var dayColumnWidth: CGFloat { standardDayColumnWidth * gridScale }
    var gridRowHeight: CGFloat { 72 * gridScale }
    let gridSpacing: CGFloat = 2

    struct DayGridLayout {
        let day: SchoolDate
        let layout: TimetableSchedule.DayLayout
        let width: CGFloat
        let fullDayEventTitle: String?
        let hasWarning: Bool
        let unconfirmedPeriods: Set<Int>
        /// #254: the day's personal events; empty while the link is off.
        let personalItems: [PersonalEventDay.Item]
        /// What VoiceOver says of the shown events over each card; empty without any.
        let personalOverlaps: [String]
    }

    /// Where the rows of a week are. Personal events can open space between them (#254).
    struct GridRows {
        let heights: [CGFloat]
        let origins: [CGFloat]
        let total: CGFloat
        /// The boxes over each day's lessons, in the order of the columns; empty without any.
        let boxes: [[PersonalEventGrid.Box]]

        /// From the first row's top to the last one's bottom, without the time around them.
        var lessons: ClosedRange<CGFloat> {
            guard let first = origins.first, let last = origins.last else { return 0...total }
            return first...(last + heights[heights.count - 1])
        }
        func bottom(of period: Int) -> CGFloat { origins[period - 1] + heights[period - 1] }
        func space(above period: Int) -> CGFloat { origins[period - 1] - (period == 1 ? 0 : bottom(of: period - 1)) }
    }

    // Selections hold lesson snapshots. Close them when their underlying
    // accepted data or display scope changes; loading status is not a revision.
    var detailRevision: [String] { gridRevision + [changeClassesValue, changeRangeValue] }

    /// What the week pages show. The changes list's own class and range filters do not appear in them,
    /// so choosing a filter keeps the prepared pages.
    var gridRevision: [String] {
        let schedule = daySchedule
        var values = [today.iso8601, selectedClassesValue, visibility.revision, String(includesChanges)]
        values.append(times.current?.revision ?? "")
        values.append(mappings.current?.revision ?? "")
        for kind: MaterialKind in [.timetable,.changes] {
            let source = model.state.record(for:kind)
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
        let bounds = weekBounds
        TimetableAdaptiveContainer(usesPane: usesSidePane, paneShown: $sidePaneShown) { arrangement in
            NavigationStack {
                mainList(within: bounds, arrangement: arrangement)
                    // On iPhone Duo the timetable's list also got the inset of the tabs standing at the window's
                    // trailing edge, where only the pane is (51232952386, 51256213736).
                    .ignoresSafeArea(.container, edges: arrangement.paneTakesTrailingEdge ? .trailing : [])
                    .navigationTitle("時間割")
            }
        } pane: { arrangement in
            TimetableSidePane(timetable: self, bounds: bounds, showsControls: arrangement.controlsInPane)
        }
        .onAppear { refreshToday(); consumeTodayRequest(); consumeUpdateRequest()
                    personalEventsModel.show(weekStart, on: personalEventsScreen) }
        .modifier(SelectedWeekObserver(selection: selectedWeek) { personalEventsModel.show($0, on: personalEventsScreen) })
        .onDisappear { personalEventsModel.hide(personalEventsScreen) }
        .onChange(of: todayRequest) { _ in consumeTodayRequest() }
        .onChange(of: updateRequest) { _, _ in consumeUpdateRequest() }
        .onChange(of: model.ready) { _, _ in consumeUpdateRequest() }
        .onChange(of: model.failed) { _, _ in consumeUpdateRequest() }
        .onChange(of: specialSchedules.ready) { _, _ in consumeUpdateRequest() }
        .onChange(of: specialSchedules.failed) { _, _ in consumeUpdateRequest() }
        .onReceive(clock) { _ in refreshToday() }
        .task { model.loadIfNeeded() }
        .task { specialSchedules.loadIfNeeded() }
        .task { schoolEvents.loadIfNeeded() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { refreshToday() }
            else { weekPull.completeWeekMove() }
        }
        .onChange(of: bounds) { bounds in
            weekStart = min(max(weekStart, bounds.lowerBound), bounds.upperBound)
            if showingWeekPicker {
                weekPickerDate = min(max(weekPickerDate, weekPickerRange.lowerBound),
                                     weekPickerRange.upperBound)
            }
        }
        .onChange(of: detailRevision) { _ in
            closeDetailSelections()
        }
        .sheet(item: sheetSelection($selectedLesson)) { selection in
            NavigationStack { lessonDetail(selection) }
        }
        .sheet(item: sheetSelection($selectedChange)) { selection in
            NavigationStack { changeDetail(selection) }
        }
        .sheet(item: sheetSelection($selectedSpecial)) { selection in
            NavigationStack { specialDetail(selection) }
        }
        .sheet(item: $selectedPersonalDay) { selection in
            NavigationStack { PersonalEventDayView(day: selection.day) }
        }
        .sheet(isPresented: $showingWeekPicker) {
            NavigationStack {
                DatePicker("移動する日付", selection: $weekPickerDate, in: weekPickerRange,
                           displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                    .navigationTitle("週を選ぶ")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("キャンセル") { showingWeekPicker = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("この週へ移動") { selectPickedWeek() }
                                .accessibilityLabel(Text("timetable.weekPicker.confirm.accessibility"))
                                .disabled(!pickerWeekIsReachable)
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    func mainList(within bounds: ClosedRange<SchoolDate>, arrangement: TimetablePaneArrangement) -> some View {
        List {
            if !model.ready {
                Section {
                    if model.failed && !model.busy {
                        InlineWarning(verbatim: model.message ?? String(localized: "データを読み込めませんでした。"))
                        Button("再試行") { model.loadIfNeeded() }
                            .buttonStyle(.glass)
                    } else {
                        LoadingRow(title: "読み込み中⋯")
                    }
                }
            } else if classes.isEmpty {
                Section {
                    ContentUnavailableViewPlaceholder()
                    if !savedClasses.isEmpty {
                        LabeledContent("保存したクラス", value: TimetableDisplayText.classNames(savedClasses))
                    }
                }
            } else {
                if !arrangement.controlsInPane { classSection }
                weekSection(within: bounds, includesControls: !arrangement.controlsInPane)
                if !arrangement.showsPane { changesSection }
            }
        }
    }

    var classSection: some View {
        Section("表示クラス") {
            NavigationLink {
                TimetablePrimaryClassSelection(classes: classes, value: $selectedClassesValue)
            } label: {
                LabeledContent("クラス", value: savedClasses.isEmpty ? String(localized: "未選択") : TimetableDisplayText.classNames(savedClasses))
            }
            .accessibilityIdentifier("timetable-class-selection")
            if savedClasses.contains(where: { !availableClasses.contains($0) }) {
                InlineWarning("保存したクラスの一部は現在の資料にありません。選択は保持しています。")
            }
        }
    }

    func closeDetailSelections() {
        if selectedLesson != nil { selectedLesson = nil }
        if selectedSpecial != nil { selectedSpecial = nil }
        if selectedChange != nil { selectedChange = nil }
        if selectedPersonalDay != nil { selectedPersonalDay = nil }
    }

    var weekControlColor: WeekControlAccent { WeekControlAccent(theme: mainColor.selection) }


}

@Observable
final class TimetableWeekSelection {
    var date: SchoolDate

    init(date: SchoolDate) {
        self.date = date
    }
}

/// Reads the selected week outside `TimetableView.body`, so a landing does not recompute the whole screen.
private struct SelectedWeekObserver: ViewModifier {
    let selection: TimetableWeekSelection
    let action: (SchoolDate) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: selection.date) { _, week in action(week) }
    }
}

private struct ContentUnavailableViewPlaceholder: View {
    var body: some View {
        Label("時間割の解析結果がありません。", systemImage: "calendar.badge.exclamationmark")
            .foregroundStyle(.secondary)
    }
}
