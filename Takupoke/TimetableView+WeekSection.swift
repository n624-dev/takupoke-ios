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
                LabeledContent("通知から表示した日", value: String(localized: "\(updateFocus.month)月\(updateFocus.day)日"))
                    .accessibilityIdentifier("timetable-update-day")
            }
            if let updateMessage { Text(updateMessage).font(.caption).foregroundStyle(.secondary) }
            TimetableWeekNotices(timetable: self)
            TimetableWeekEventCoverage(timetable: self)
            SchoolEventsWarnings(model: schoolEvents)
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

    @ViewBuilder fileprivate var weekEventCoverage: some View {
        if schoolEvents.ready && !SchoolEventsCoverage(savedYears: Set(schoolEvents.saved.keys)).coversWeek(starting: weekStart) {
            weekNotice("学校行事は未取得です。", warning: false)
            NavigationLink("学校行事を確認") { SchoolEventsSettingsView(model: schoolEvents) }
        }
    }

    @ViewBuilder fileprivate func weekNotices(on week: SchoolDate) -> some View {
        let days = (0..<7).compactMap { week.addingDays($0) }
        let schedule = daySchedule
        let issues = schedule.weekIssues(on: days, classes: selectedClasses)
        let year = ChangeNormalizer.effectiveSchoolYear(configured: changeSchoolYear, today: today)
        let normal = TimetableDaySchedule.DocumentNotice.material(model.state, kind: .timetable, changeSchoolYear: year)
        timetableNotices(normal, issues: issues.filter { $0.issue.document == .timetable })
        if includesChanges {
            changeNotices(on: days, sourceIndex: schedule.sourceIndex, schoolYear: year)
        }
        if let weekday = issues.first(where: { $0.issue == .weekdayOverride }) {
            weekNotice(weekday.issue.message + "。曜日振替を反映していません。", scope: weekday.scopeLabel, warning: true)
                .accessibilityIdentifier("timetable-warning-weekday")
            NavigationLink("曜日振替の学校行事を確認") { SchoolEventsSettingsView(model: schoolEvents) }
        }
        specialNotices(issues)
    }

    @ViewBuilder private func changeNotices(on days: [SchoolDate], sourceIndex: TimetableSchedule.SourceIndex,
                                            schoolYear: Int?) -> some View {
        let notice = TimetableDaySchedule.DocumentNotice.material(model.state, kind: .changes, changeSchoolYear: schoolYear)
        let pending = days.map { day in (day, sourceIndex.pendingChanges(on: day, classes: selectedClasses)) }
            .filter { !$0.1.isEmpty }
        if let notice {
            weekNotice(notice.message(for: MaterialKind.changes.title), warning: notice.showsWarning)
                .accessibilityIdentifier("timetable-warning-changes")
        }
        if !pending.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ChangePendingWarning(targets: pending.flatMap { $0.1 }, accessibilityID: "week-change-pending-targets")
                Text(pending.map { day, targets in
                    let classes = selectedClasses.filter { name in targets.contains { $0.scope.includes(name) } }
                    return "\(day.month)月\(day.day)日（\(TimetableDisplayText.classNames(classes))）"
                }.joined(separator: "、"))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if notice != nil || !pending.isEmpty {
            NavigationLink("時間割変更の資料を確認") { ChangeAnalysisView(model: model, mappings: mappings) }
        }
    }

    @ViewBuilder private func timetableNotices(_ notice: TimetableDaySchedule.DocumentNotice?,
                                              issues: [TimetableDaySchedule.WeekIssue]) -> some View {
        let unresolved = issues.filter { $0.issue != .timetableMissing || notice == nil }
        if let notice, !issues.isEmpty || notice.cause != .unselected {
            let scope = issues.first { $0.issue == .timetableMissing }?.scopeLabel
            weekNotice(notice.message(for: MaterialKind.timetable.title), scope: scope, warning: notice.showsWarning)
                .accessibilityIdentifier("timetable-warning-timetable")
        }
        ForEach(unresolved) { issue in
            weekNotice(issue.issue.message, scope: issue.scopeLabel, warning: true)
                .accessibilityIdentifier("timetable-warning-timetable-\(issue.issue)")
        }
        if !unresolved.isEmpty || notice.map({ $0.cause != .unselected || !issues.isEmpty }) == true {
            NavigationLink("通常時間割の資料を確認") {
                PDFAnalysisView(model: model, mappings: mappings, kind: .timetable)
            }
        }
    }

    @ViewBuilder private func specialNotices(_ issues: [TimetableDaySchedule.WeekIssue]) -> some View {
        let availability = specialSchedules.availability
        if !availability.ready {
            if availability.loadFailed {
                InlineWarning("試験・返却資料の保存情報を読み込めませんでした。通常時間割は参考表示です。")
                Button("試験・返却資料を再読み込み") { specialSchedules.loadIfNeeded() }
            } else {
                LoadingRow(title: "試験・返却資料を読み込み中⋯")
                Text("試験・返却資料は未確認です。通常時間割は参考表示です。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        ForEach(SpecialScheduleKind.allCases) { kind in
            let issue = issues.first { $0.issue == .special(kind) }
            let notice = TimetableDaySchedule.DocumentNotice.special(availability, kind: kind)
            if issue != nil || notice.map({ $0.cause != .unselected }) == true {
                let needsScope = notice?.hasPrevious == true && issue != nil
                let summary = [
                    notice?.message(for: kind.title),
                    notice == nil || needsScope ? issue?.issue.message : nil
                ].compactMap { $0 }.joined(separator: " ")
                weekNotice(summary, scope: issue?.scopeLabel, warning: notice?.showsWarning ?? true)
                    .accessibilityIdentifier("timetable-warning-\(kind.rawValue)")
                NavigationLink("\(kind.title)の資料を確認") {
                    SpecialScheduleAnalysisView(model: specialSchedules, kind: kind)
                }
            }
        }
    }

    private func weekNotice(_ message: String, scope: String? = nil, warning: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if warning { InlineWarning(verbatim: message) }
            else {
                Label(message, systemImage: "doc.questionmark")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let scope {
                Text(scope)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

private struct TimetableWeekEventCoverage: View {
    let timetable: TimetableView
    var body: some View { timetable.weekEventCoverage }
}

private struct TimetableWeekNotices: View {
    let timetable: TimetableView
    var body: some View { timetable.weekNotices(on: timetable.weekStart) }
}

private struct TimetableWeekGridRow: View {
    let timetable: TimetableView
    let bounds: ClosedRange<SchoolDate>
    var body: some View { timetable.weekGrid(within: bounds) }
}
