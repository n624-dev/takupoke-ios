import SwiftUI

extension TimetableView {
    func weekSection(within bounds: ClosedRange<SchoolDate>) -> some View {
        Section {
            TimetableWeekControls(timetable: self, bounds: bounds)
            Picker("表示モード", selection: $includesChanges) {
                Text("通常").tag(false)
                Text("変更込み").tag(true)
            }
            .pickerStyle(.segmented)
            if let updateFocus {
                LabeledContent("通知から表示した日", value: "\(updateFocus.month)月\(updateFocus.day)日")
                    .accessibilityIdentifier("timetable-update-day")
            }
            if let updateMessage { Text(updateMessage).font(.caption).foregroundStyle(.secondary) }
            TimetableWeekNotices(timetable: self)
            if selectedClasses.isEmpty {
                if savedClasses.isEmpty {
                    Text("クラスを設定すると時間割を表示します。").foregroundStyle(.secondary)
                } else {
                    InlineWarning("保存したクラスは現在の資料に見つかりません。資料を再解析するか、クラスを選び直してください。")
                }
            } else {
                TimetableWeekGridRow(timetable: self, bounds: bounds)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            if selectedClasses.isEmpty { weekEvents(on: weekStart) }
        } header: { Text("週の時間割") }
    }

    fileprivate func weekControls(within bounds: ClosedRange<SchoolDate>) -> some View {
        let selected = weekStart
        let hasPrevious = selected.addingDays(-7).map { bounds.contains($0) } ?? false
        let hasNext = selected.addingDays(7).map { bounds.contains($0) } ?? false
        return ViewThatFits(in: .horizontal) {
            weekControlRow(start: selected, compact: false, hasPrevious: hasPrevious, hasNext: hasNext)
            weekControlRow(start: selected, compact: true, hasPrevious: hasPrevious, hasNext: hasNext)
            VStack(spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    calendarButton(start: selected, compact: false)
                    calendarButton(start: selected, compact: true, fitsOwnRow: true)
                }
                HStack {
                    previousWeekButton(available: hasPrevious)
                    Spacer()
                    nextWeekButton(available: hasNext)
                }
            }
        }
        .buttonStyle(WeekControlButtonStyle())
    }

    fileprivate func weekNotices(on week: SchoolDate, services: ServiceStatusModel) -> [TimetableWeekNotice] {
        let days = (0..<7).compactMap { week.addingDays($0) }
        let schedule = daySchedule
        let issues = schedule.weekIssues(on: days, classes: selectedClasses)
        let year = ChangeNormalizer.effectiveSchoolYear(configured: changeSchoolYear, today: today)
        let normal = TimetableDaySchedule.DocumentNotice.material(model.state, kind: .timetable, changeSchoolYear: year)
        var notices = timetableNotices(normal, issues: issues.filter { $0.issue.document == .timetable })
        if includesChanges {
            notices += changeNotices(on: days, sourceIndex: schedule.sourceIndex, schoolYear: year)
        }
        if let weekday = issues.first(where: { $0.issue == .weekdayOverride }) {
            notices.append(.init(id: "timetable-warning-weekday", summary: "曜日振替は未反映",
                message: weekday.issue.message + "。曜日振替を反映していません。", scope: weekday.scopeLabel,
                action: .weekdayOverride))
        }
        notices += specialNotices(issues)
        notices += eventNotices(on: days, services: services)
        return notices
    }

    private func changeNotices(on days: [SchoolDate], sourceIndex: TimetableSchedule.SourceIndex,
                               schoolYear: Int?) -> [TimetableWeekNotice] {
        let notice = TimetableDaySchedule.DocumentNotice.material(model.state, kind: .changes, changeSchoolYear: schoolYear)
        let pending = days.map { day in (day, sourceIndex.pendingChanges(on: day, classes: selectedClasses)) }
            .filter { !$0.1.isEmpty }
        var notices: [TimetableWeekNotice] = []
        if let notice {
            let coveredByPending = notice.cause == .previous && notice.previousTargetsUnknown && !pending.isEmpty
            notices.append(.init(id: "timetable-warning-changes",
                summary: coveredByPending ? nil : notice.weekSummary(for: MaterialKind.changes.title, busy: model.busy),
                message: notice.message(for: MaterialKind.changes.title), warning: notice.showsWarning, action: .changes))
        }
        if !pending.isEmpty {
            let scope: String = pending.map { day, targets -> String in
                let classes = selectedClasses.filter { name in targets.contains { $0.scope.includes(name) } }
                return "\(day.month)月\(day.day)日（\(TimetableDisplayText.classNames(classes))）"
            }.joined(separator: "、")
            notices.append(.init(id: "week-change-pending-targets", summary: "時間割変更の対象は確認待ち",
                message: ChangePendingWarning.message(for: pending.flatMap { $0.1 }), scope: scope, action: .changes))
        }
        return notices
    }

    private func timetableNotices(_ notice: TimetableDaySchedule.DocumentNotice?,
                                  issues: [TimetableDaySchedule.WeekIssue]) -> [TimetableWeekNotice] {
        let unresolved = issues.filter { $0.issue != .timetableMissing || notice == nil }
        var notices: [TimetableWeekNotice] = []
        if let notice, !issues.isEmpty || notice.cause != .unselected {
            let scope = issues.first { $0.issue == .timetableMissing }?.scopeLabel
            notices.append(.init(id: "timetable-warning-timetable",
                summary: notice.weekSummary(for: MaterialKind.timetable.title, busy: model.busy),
                message: notice.message(for: MaterialKind.timetable.title), scope: scope,
                warning: notice.showsWarning, action: .timetable))
        }
        notices += unresolved.map { issue in
            let summary: String
            switch issue.issue {
            case .termUnknown: summary = "通常時間割の学期は未確認"
            case .outsideTerm: summary = "通常時間割の対象外の日があります"
            case .classMissing: summary = "選択したクラスの通常時間割がありません"
            default: summary = "通常時間割は未反映"
            }
            return .init(id: "timetable-warning-timetable-\(issue.issue)", summary: summary,
                         message: issue.issue.message, scope: issue.scopeLabel, action: .timetable)
        }
        return notices
    }

    private func specialNotices(_ issues: [TimetableDaySchedule.WeekIssue]) -> [TimetableWeekNotice] {
        let availability = specialSchedules.availability
        var notices: [TimetableWeekNotice] = []
        if !availability.ready {
            if availability.loadFailed {
                notices.append(.init(id: "timetable-warning-special-load", summary: "試験・返却資料を読み込めません",
                    message: "試験・返却資料の保存情報を読み込めませんでした。通常時間割は参考表示です。",
                    action: .reloadSpecials))
            } else {
                notices.append(.init(id: "timetable-special-loading", summary: nil,
                    message: "試験・返却資料は未確認です。通常時間割は参考表示です。",
                    warning: false, loading: "試験・返却資料を読み込み中⋯"))
            }
        }
        for kind in SpecialScheduleKind.allCases {
            let issue = issues.first { $0.issue == .special(kind) }
            let notice = TimetableDaySchedule.DocumentNotice.special(availability, kind: kind)
            guard issue != nil || notice.map({ $0.cause != .unselected }) == true else { continue }
            let needsScope = notice?.hasPrevious == true && issue != nil
            let message = [
                notice?.message(for: kind.title),
                notice == nil || needsScope ? issue?.issue.message : nil
            ].compactMap { $0 }.joined(separator: " ")
            let summary: String? = if !availability.ready { nil }
                else if let notice { notice.weekSummary(for: kind.title, busy: availability.busy, hasUncoveredScope: needsScope) }
                else { "\(kind.title)は未反映" }
            notices.append(.init(id: "timetable-warning-\(kind.rawValue)", summary: summary,
                message: message, scope: issue?.scopeLabel, warning: notice?.showsWarning ?? (availability.ready || availability.loadFailed),
                action: .special(kind)))
        }
        return notices
    }

    private func eventNotices(on days: [SchoolDate], services: ServiceStatusModel) -> [TimetableWeekNotice] {
        guard schoolEvents.ready else {
            if schoolEvents.failed && !schoolEvents.busy {
                return [.init(id: "timetable-warning-events-load", summary: "学校行事を読み込めません",
                    message: "学校行事の保存情報を読み込めませんでした。通常時間割は参考表示です。", action: .reloadEvents)]
            }
            return [.init(id: "timetable-events-loading", summary: nil,
                message: "学校行事は未確認です。通常時間割は参考表示です。",
                warning: false, loading: "学校行事を読み込み中⋯")]
        }
        let coverage = SchoolEventsCoverage(savedYears: Set(schoolEvents.saved.keys))
        let missing = days.filter { !coverage.contains(day: $0) }
        let uncached = missing.filter { !schoolEvents.failedCacheYears.contains($0.schoolYear) }
        let checking = uncached.filter { schoolEvents.isChecking(year: $0.schoolYear) }
        let unacquired = uncached.filter { !checking.contains($0) }
        var notices: [TimetableWeekNotice] = []
        if !unacquired.isEmpty {
            notices.append(.init(id: "timetable-warning-events-coverage", summary: "学校行事は未取得",
                message: "学校行事は未取得です。", scope: Self.weekDateList(unacquired), warning: false, action: .events))
        }
        if !checking.isEmpty {
            notices.append(.init(id: "timetable-events-checking", summary: nil,
                message: "学校行事を確認中", scope: Self.weekDateList(checking), warning: false, action: .events))
        }
        if let warning = schoolEvents.cacheWarning {
            let affected = missing.filter { schoolEvents.failedCacheYears.contains($0.schoolYear) }
            notices.append(.init(id: "timetable-warning-events-cache", summary: "保存済みの学校行事を読み込めません",
                message: warning, scope: affected.isEmpty ? nil : Self.weekDateList(affected), action: .events))
        }
        let published = services.eventSourceWarnings(for: schoolEvents)
        for first in published {
            let matching = published.filter { $0.updateWaiting == first.updateWaiting }
            guard matching.first?.year == first.year else { continue }
            let scope = days.filter { day in matching.contains { $0.year == day.schoolYear } }
            notices.append(.init(id: "timetable-warning-events-\(first.year)",
                summary: first.updateWaiting ? "学校行事は配信元の更新待ち" : "学校行事の更新は未確認",
                message: matching.map { "\($0.year)年度：\($0.message)" }.joined(separator: "\n"),
                scope: scope.isEmpty ? nil : Self.weekDateList(scope), action: .events))
        }
        return notices
    }

    private static func weekDateList(_ days: [SchoolDate]) -> String {
        days.map { "\($0.month)月\($0.day)日" }.joined(separator: "、")
    }

    @ViewBuilder fileprivate func weekNoticeAction(_ action: TimetableWeekNotice.Action) -> some View {
        switch action {
        case .timetable:
            NavigationLink("通常時間割の資料を確認") { PDFAnalysisView(model: model, mappings: mappings, kind: .timetable) }
        case .changes:
            NavigationLink("時間割変更の資料を確認") { ChangeAnalysisView(model: model, mappings: mappings) }
        case .weekdayOverride:
            NavigationLink("曜日振替の学校行事を確認") { SchoolEventsSettingsView(model: schoolEvents) }
        case .special(let kind):
            NavigationLink("\(kind.title)の資料を確認") { SpecialScheduleAnalysisView(model: specialSchedules, kind: kind) }
        case .events:
            NavigationLink("学校行事を確認") { SchoolEventsSettingsView(model: schoolEvents) }
        case .reloadEvents:
            Button("学校行事を再読み込み") { schoolEvents.loadIfNeeded() }
        case .reloadSpecials:
            Button("試験・返却資料を再読み込み") { specialSchedules.loadIfNeeded() }
        }
    }

    private func weekControlRow(start: SchoolDate, compact: Bool, hasPrevious: Bool, hasNext: Bool) -> some View {
        HStack(spacing: 0) {
            previousWeekButton(available: hasPrevious)
            Spacer(minLength: 6)
            calendarButton(start: start, compact: compact)
            Spacer(minLength: 6)
            nextWeekButton(available: hasNext)
        }
    }

    @ViewBuilder private func previousWeekButton(available: Bool) -> some View {
        if available {
            Button { moveWeek(-7) } label: {
                Text("前週").fixedSize().foregroundStyle(weekControlColor)
            }
            .fixedSize()
        }
    }

    @ViewBuilder private func nextWeekButton(available: Bool) -> some View {
        if available {
            Button { moveWeek(7) } label: {
                Text("翌週").fixedSize().foregroundStyle(weekControlColor)
            }
            .fixedSize()
        }
    }

    private func calendarButton(start: SchoolDate, compact: Bool, fitsOwnRow: Bool = false) -> some View {
        let end = start.addingDays(6)!
        return Button(action: openWeekPicker) {
            HStack(spacing: 5) {
                Image(systemName: "calendar").fixedSize().accessibilityHidden(true)
                Text(start.weekRangeLabel(ending: end, compact: compact))
                    .lineLimit(1)
                    .minimumScaleFactor(fitsOwnRow ? 0.65 : 1)
                    .fixedSize(horizontal: !fitsOwnRow, vertical: true)
            }
            .fixedSize(horizontal: !fitsOwnRow, vertical: true)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(weekControlColor)
        }
        .fixedSize(horizontal: !fitsOwnRow, vertical: true)
        .accessibilityLabel("\(start.month)月\(start.day)日から\(end.month)月\(end.day)日")
        .accessibilityIdentifier("timetable-week-calendar")
        .accessibilityHint("カレンダーで表示する週を選びます")
    }
}

// Give ViewThatFits the width of the actual title, icon and glass insets, including in a List row.
private struct WeekControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular.interactive(), in: .capsule)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

// Each row observes the selected week independently. A landing does not
// require recomputing the section containing the data and status rows.
private struct TimetableWeekControls: View {
    let timetable: TimetableView
    let bounds: ClosedRange<SchoolDate>
    var body: some View { timetable.weekControls(within: bounds) }
}

private struct TimetableWeekNotice: Identifiable {
    enum Action: Equatable {
        case timetable, changes, weekdayOverride, special(SpecialScheduleKind), events, reloadEvents, reloadSpecials
    }

    let id: String
    let summary: String?
    let message: String
    var scope: String? = nil
    var warning = true
    var loading: String? = nil
    var action: Action? = nil
}

private struct TimetableWeekNoticeDetail: View {
    let notice: TimetableWeekNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            message.accessibilityIdentifier(notice.id)
            if let scope = notice.scope {
                Text(scope)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var message: some View {
        if notice.warning { InlineWarning(notice.message) }
        else if notice.loading != nil {
            Text(notice.message).font(.caption).foregroundStyle(.secondary)
        } else {
            Label(notice.message, systemImage: "doc.questionmark")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct TimetableWeekNotices: View {
    let timetable: TimetableView
    @ObservedObject private var services = ApplicationData.shared.serviceStatus
    private struct Presentation: Hashable {
        let week: SchoolDate
        let hasWarnings: Bool
    }

    var body: some View {
        let week = timetable.weekStart
        let notices = timetable.weekNotices(on: week, services: services)
        let summaries = notices.compactMap(\.summary)
        TimetableWeekNoticeRows(timetable: timetable, notices: notices, summaries: summaries)
            .id(Presentation(week: week, hasWarnings: !summaries.isEmpty))
    }
}

private struct TimetableWeekNoticeRows: View {
    private static let disclosureMinHeight: CGFloat = 44

    let timetable: TimetableView
    let notices: [TimetableWeekNotice]
    let summaries: [String]
    @State private var isExpanded = false

    var body: some View {
        if let first = summaries.first {
            let summary = summaries.count == 1 ? first : "時間割の警告 \(summaries.count)件"
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    InlineWarning(summary)
                    Spacer(minLength: 4)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Self.disclosureMinHeight)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .environment(\.defaultMinListRowHeight, Self.disclosureMinHeight)
            .accessibilityIdentifier("timetable-week-notice-disclosure")
            .accessibilityLabel(summary)
            .accessibilityValue(isExpanded ? "展開済み" : "折りたたみ")
            .accessibilityHint(isExpanded ? "警告の詳細を閉じます" : "対象の日とクラス、確認や復旧の方法を表示します")
            // The label supplies the touch height. Set the List's vertical insets separately.
            .listRowInsets(.horizontal, 20)
            .listRowInsets(.vertical, 0)
        }
        if summaries.isEmpty || isExpanded {
            ForEach(notices) { notice in
                if let loading = notice.loading { LoadingRow(title: loading) }
                TimetableWeekNoticeDetail(notice: notice)
                if let action = notice.action, notices.last(where: { $0.action == action })?.id == notice.id {
                    timetable.weekNoticeAction(action)
                }
            }
        }
    }
}

private struct TimetableWeekGridRow: View {
    let timetable: TimetableView
    let bounds: ClosedRange<SchoolDate>
    var body: some View { timetable.weekGrid(within: bounds) }
}
