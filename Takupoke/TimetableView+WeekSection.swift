import SwiftUI

extension TimetableView {
    /// - Parameter includesControls: false when the tabletop posture moves the week controls below the fold (#252).
    func weekSection(within bounds: ClosedRange<SchoolDate>, includesControls: Bool = true) -> some View {
        Section {
            if includesControls {
                TimetableWeekControls(timetable: self, bounds: bounds)
                layerToggles
            }
            if let updateFocus {
                LabeledContent(String(localized: "通知から表示した日", comment: "Identification of the timetable date opened by a notification."), value: JapaneseDateDisplay.monthDay(updateFocus))
                    .accessibilityIdentifier("timetable-update-day")
            }
            if let updateMessage { Text(updateMessage).font(.caption).foregroundStyle(.secondary) }
            TimetableWeekNotices(timetable: self)
            if selectedClasses.isEmpty {
                if savedClasses.isEmpty {
                    Text(String(localized: "クラスを設定すると時間割を表示します。", comment: "No timetable class has been selected.")).foregroundStyle(.secondary)
                } else {
                    InlineWarning(verbatim: String(localized: "保存したクラスは現在の資料に見つかりません。資料を再解析するか、クラスを選び直してください。", comment: "Warning for a saved class missing from the currently available documents."))
                }
            } else {
                TimetableWeekGridRow(timetable: self, bounds: bounds)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            if selectedClasses.isEmpty { weekEvents(on: weekStart) }
        } header: { Text(String(localized: "週の時間割", comment: "Heading for the timetable of the current week.")) }
    }

    /// #254: the regular timetable is the base; each layer over it has its own switch.
    var layerToggles: some View {
        HStack(spacing: 8) {
            Toggle(isOn: $includesChanges) {
                Label("timetable.layer.changes", systemImage: "arrow.triangle.2.circlepath")
            }
            .accessibilityIdentifier("timetable-layer-changes")
            if personalEventsModel.available {
                Toggle(isOn: $personalEventsModel.showsInTimetable) {
                    Label(String(localized: "個人予定", comment: "Timetable layer that shows the user's calendar events."), systemImage: PersonalEventStyle.symbol)
                }
                .accessibilityIdentifier("timetable-layer-personal")
            }
            Spacer(minLength: 0)
        }
        .toggleStyle(LayerToggleStyle(theme: mainColor.selection))
    }

    @ViewBuilder fileprivate func weekControls(within bounds: ClosedRange<SchoolDate>) -> some View {
        let selected = weekStart
        let end = selected.addingDays(6)!
        let fullRange = selected.weekRangeLabel(ending: end, compact: false)
        let compactRange = selected.weekRangeLabel(ending: end, compact: true)
        let spokenRange = String(localized: "\(JapaneseDateDisplay.monthDay(selected))から\(JapaneseDateDisplay.monthDay(end))", comment: "VoiceOver for the week selector date range. Arguments are start and end dates.")
        let hasPrevious = selected.addingDays(-7).map { bounds.contains($0) } ?? false
        let hasNext = selected.addingDays(7).map { bounds.contains($0) } ?? false
        if JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) {
            HStack(spacing: 6) {
                weekArrow("前週", symbol: "chevron.backward", days: -7, available: hasPrevious)
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    calendarButton(fullRange, spokenRange: spokenRange)
                    calendarButton(compactRange, spokenRange: spokenRange)
                    calendarButton(compactRange, spokenRange: spokenRange, fitsOwnRow: true)
                }
                Spacer(minLength: 0)
                weekArrow("翌週", symbol: "chevron.forward", days: 7, available: hasNext)
            }
            .buttonStyle(WeekControlButtonStyle())
        } else {
            ViewThatFits(in: .horizontal) {
                weekControlRow(fullRange, spokenRange: spokenRange, hasPrevious: hasPrevious, hasNext: hasNext)
                weekControlRow(compactRange, spokenRange: spokenRange, hasPrevious: hasPrevious, hasNext: hasNext)
                VStack(spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        calendarButton(fullRange, spokenRange: spokenRange)
                        calendarButton(compactRange, spokenRange: spokenRange, fitsOwnRow: true)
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
            notices.append(.init(id: "timetable-warning-weekday", summary: String(localized: "曜日振替は未反映", comment: "Weekly warning summary for an unresolved weekday substitution."),
                message: String(localized: "曜日振替を確定できません。曜日振替を反映していません。", comment: "Weekly warning when a published weekday substitution cannot be confirmed."), scope: weekday.scopeLabel,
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
            let scopes: [String] = pending.map { day, targets -> String in
                let classes = selectedClasses.filter { name in targets.contains { $0.scope.includes(name) } }
                let format = NSLocalizedString("%@（%@）", comment: "Warning scope with affected dates, followed by unchanged class names.")
                return String.localizedStringWithFormat(format, JapaneseDateDisplay.monthDay(day), TimetableDisplayText.classNames(classes))
            }
            let scope: String = scopes.joined(separator: JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? ", " : "、")
            notices.append(.init(id: "week-change-pending-targets", summary: String(localized: "時間割変更の対象は確認待ち", comment: "Weekly warning summary for changes with unconfirmed targets."),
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
            case .termUnknown: summary = String(localized: "通常時間割の学期は未確認", comment: "Weekly warning summary for an unknown placement of an academic term.")
            case .outsideTerm: summary = String(localized: "通常時間割の対象外の日があります", comment: "Weekly warning summary for dates outside the Regular Timetable term.")
            case .classMissing: summary = String(localized: "選択したクラスの通常時間割がありません", comment: "Weekly warning summary for selected classes missing from the Regular Timetable.")
            default: summary = String(localized: "通常時間割は未反映", comment: "Weekly warning summary for the Regular Timetable.")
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
                notices.append(.init(id: "timetable-warning-special-load", summary: String(localized: "試験・返却資料を読み込めません", comment: "Weekly warning summary for stored special timetable documents."),
                    message: ReferenceTimetableNotice.unavailable(.specialSchedules),
                    action: .reloadSpecials))
            } else {
                notices.append(.init(id: "timetable-special-loading", summary: nil,
                    message: ReferenceTimetableNotice.checking(.specialSchedules),
                    warning: false, loading: String(localized: "試験・返却資料を読み込み中⋯", comment: "Reading previously saved information about the special timetables.")))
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
                else { String(localized: "\(kind.title)は未反映", comment: "Weekly warning summary for a timetable analysis waiting to be applied.") }
            notices.append(.init(id: "timetable-warning-\(kind.rawValue)", summary: summary,
                message: message, scope: issue?.scopeLabel, warning: notice?.showsWarning ?? (availability.ready || availability.loadFailed),
                action: .special(kind)))
        }
        return notices
    }

    private func eventNotices(on days: [SchoolDate], services: ServiceStatusModel) -> [TimetableWeekNotice] {
        guard schoolEvents.ready else {
            if schoolEvents.failed && !schoolEvents.busy {
                return [.init(id: "timetable-warning-events-load", summary: String(localized: "学校行事を読み込めません", comment: "Weekly warning summary for stored School Events."),
                    message: ReferenceTimetableNotice.unavailable(.schoolEvents), action: .reloadEvents)]
            }
            return [.init(id: "timetable-events-loading", summary: nil,
                message: ReferenceTimetableNotice.checking(.schoolEvents),
                warning: false, loading: String(localized: "学校行事を読み込み中⋯", comment: "Reading the saved School Events."))]
        }
        let coverage = SchoolEventsCoverage(savedYears: Set(schoolEvents.saved.keys))
        let missing = days.filter { !coverage.contains(day: $0) }
        let uncached = missing.filter { !schoolEvents.failedCacheYears.contains($0.schoolYear) }
        let checking = uncached.filter { schoolEvents.isChecking(year: $0.schoolYear) }
        let unacquired = uncached.filter { !checking.contains($0) }
        var notices: [TimetableWeekNotice] = []
        if !unacquired.isEmpty {
            notices.append(.init(id: "timetable-warning-events-coverage", summary: String(localized: "学校行事は未取得", comment: "Weekly warning summary for missing School Events."),
                message: String(localized: "学校行事は未取得です。", comment: "No School Events have been downloaded for these dates."), scope: Self.weekDateList(unacquired), warning: false, action: .events))
        }
        if !checking.isEmpty {
            notices.append(.init(id: "timetable-events-checking", summary: nil,
                message: String(localized: "学校行事を確認中", comment: "Checking availability of School Events data."), scope: Self.weekDateList(checking), warning: false, action: .events))
        }
        if let warning = schoolEvents.cacheWarning {
            let affected = missing.filter { schoolEvents.failedCacheYears.contains($0.schoolYear) }
            notices.append(.init(id: "timetable-warning-events-cache", summary: String(localized: "保存済みの学校行事を読み込めません", comment: "Weekly warning summary for unreadable stored School Events."),
                message: warning, scope: affected.isEmpty ? nil : Self.weekDateList(affected), action: .events))
        }
        let published = services.eventSourceWarnings(for: schoolEvents)
        for first in published {
            let matching = published.filter { $0.updateWaiting == first.updateWaiting }
            guard matching.first?.year == first.year else { continue }
            let scope = days.filter { day in matching.contains { $0.year == day.schoolYear } }
            notices.append(.init(id: "timetable-warning-events-\(first.year)",
                summary: first.updateWaiting ? String(localized: "学校行事は配信元の更新待ち", comment: "Weekly warning summary for a published change awaiting a supplied update.") : String(localized: "学校行事の更新は未確認", comment: "Weekly warning summary for an unconfirmed underlying update."),
                message: matching.map { warning in
                    let year = warning.year.formatted(.number.grouping(.never).locale(JapaneseDateDisplay.locale))
                    return String(localized: "\(year)年度：\(warning.message)", comment: "A School Events warning tagged with its school year.")
                }.joined(separator: "\n"),
                scope: scope.isEmpty ? nil : Self.weekDateList(scope), action: .events))
        }
        return notices
    }

    private static func weekDateList(_ days: [SchoolDate]) -> String {
        JapaneseDateDisplay.dateList(days)
    }

    @ViewBuilder fileprivate func weekNoticeAction(_ action: TimetableWeekNotice.Action) -> some View {
        switch action {
        case .timetable:
            NavigationLink(String(localized: "通常時間割の資料を確認", comment: "Opens the Regular Timetable source document settings.")) { PDFAnalysisView(model: model, mappings: mappings, kind: .timetable) }
        case .changes:
            NavigationLink(String(localized: "時間割変更の資料を確認", comment: "Opens the Timetable Changes source document settings.")) { ChangeAnalysisView(model: model, mappings: mappings) }
        case .weekdayOverride:
            NavigationLink(String(localized: "曜日振替の学校行事を確認", comment: "Opens School Events settings from a weekday substitution warning.")) { SchoolEventsSettingsView(model: schoolEvents) }
        case .special(let kind):
            NavigationLink(String(localized: "\(kind.title)の資料を確認", comment: "Opens the source document settings for the named special timetable.")) { SpecialScheduleAnalysisView(model: specialSchedules, kind: kind) }
        case .events:
            NavigationLink(String(localized: "学校行事を確認", comment: "Opens School Events settings.")) { SchoolEventsSettingsView(model: schoolEvents) }
        case .reloadEvents:
            Button(String(localized: "学校行事を再読み込み", comment: "Attempts to reload saved School Events.")) { schoolEvents.loadIfNeeded() }
        case .reloadSpecials:
            Button(String(localized: "試験・返却資料を再読み込み", comment: "Attempts to reload exam and exam return information.")) { specialSchedules.loadIfNeeded() }
        }
    }

    private func weekControlRow(_ range: String, spokenRange: String, hasPrevious: Bool, hasNext: Bool) -> some View {
        HStack(spacing: 0) {
            previousWeekButton(available: hasPrevious)
            Spacer(minLength: 6)
            calendarButton(range, spokenRange: spokenRange)
            Spacer(minLength: 6)
            nextWeekButton(available: hasNext)
        }
    }

    private func weekArrow(_ label: LocalizedStringKey, symbol: String, days: Int, available: Bool) -> some View {
        Group {
            if available {
                Button { moveWeek(days) } label: {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(weekControlColor)
                }
                .accessibilityLabel(Text(label))
            } else {
                Color.clear
                    .frame(height: 44)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: 44)
    }

    @ViewBuilder private func previousWeekButton(available: Bool) -> some View {
        if available {
            Button { moveWeek(-7) } label: {
                Text("前週", comment: "Button moving to the previous timetable week.")
                    .fixedSize()
                    .foregroundStyle(weekControlColor)
            }
            .fixedSize()
        }
    }

    @ViewBuilder private func nextWeekButton(available: Bool) -> some View {
        if available {
            Button { moveWeek(7) } label: {
                Text("翌週", comment: "Button moving to the next timetable week.")
                    .fixedSize()
                    .foregroundStyle(weekControlColor)
            }
            .fixedSize()
        }
    }

    private func calendarButton(_ range: String, spokenRange: String, fitsOwnRow: Bool = false) -> some View {
        let wrapsLabel = fitsOwnRow && JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale)
        return Button(action: openWeekPicker) {
            HStack(spacing: 5) {
                Image(systemName: "calendar").fixedSize().accessibilityHidden(true)
                Text(range)
                    .lineLimit(wrapsLabel ? nil : 1)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(fitsOwnRow && !wrapsLabel ? 0.65 : 1)
                    .fixedSize(horizontal: !fitsOwnRow, vertical: true)
            }
            .fixedSize(horizontal: !fitsOwnRow, vertical: true)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(weekControlColor)
        }
        .fixedSize(horizontal: !fitsOwnRow, vertical: true)
        .accessibilityLabel(spokenRange)
        .accessibilityIdentifier("timetable-week-calendar")
        .accessibilityHint(String(localized: "カレンダーで表示する週を選びます", comment: "VoiceOver hint for the timetable calendar button."))
    }
}

/// A shown layer is filled and carries a checkmark; a hidden one is only an outline.
private struct LayerToggleStyle: ToggleStyle {
    let theme: MainColor

    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        return Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 5) {
                if isOn { Image(systemName: "checkmark").font(.caption.bold()).accessibilityHidden(true) }
                configuration.label.labelStyle(.titleOnly).fontWeight(isOn ? .semibold : .regular)
            }
            .font(.subheadline)
            .foregroundStyle(isOn ? theme.filledLabelColor : Color.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { if isOn { Capsule().fill(WeekControlAccent(theme: theme)) } }
            .overlay { if !isOn { Capsule().strokeBorder(Color.secondary.opacity(0.4)) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
struct TimetableWeekControls: View {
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
        if notice.warning { InlineWarning(verbatim: notice.message) }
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
    @State private var expandedWeek: SchoolDate?

    var body: some View {
        let week = timetable.weekStart
        let notices = timetable.weekNotices(on: week, services: services)
        let summaries = notices.compactMap(\.summary)
        let warningWeek = summaries.isEmpty ? nil : week
        let isExpanded = warningWeek != nil && expandedWeek == warningWeek
        // Keep the List rows' identity during landing and reset just the disclosure state.
        TimetableWeekNoticeRows(timetable: timetable, notices: notices, summaries: summaries, isExpanded: isExpanded) {
            expandedWeek = isExpanded ? nil : warningWeek
        }
        .onChange(of: warningWeek) { _, _ in
            if expandedWeek != nil { expandedWeek = nil }
        }
    }
}

private struct TimetableWeekNoticeRows: View {
    private static let disclosureMinHeight: CGFloat = 44

    let timetable: TimetableView
    let notices: [TimetableWeekNotice]
    let summaries: [String]
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        if let first = summaries.first {
            let summary = summaries.count == 1 ? first : String(localized: "時間割の警告 \(summaries.count)件", comment: "Collapsed summary of multiple warnings in the weekly timetable.")
            Button(action: toggle) {
                HStack(spacing: 8) {
                    InlineWarning(verbatim: summary)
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
            .accessibilityValue(isExpanded ? String(localized: "展開済み", comment: "VoiceOver disclosure state.") : String(localized: "折りたたみ", comment: "VoiceOver disclosure state."))
            .accessibilityHint(isExpanded ? String(localized: "警告の詳細を閉じます", comment: "VoiceOver hint when the weekly warning disclosure is expanded.") : String(localized: "対象の日とクラス、確認や復旧の方法を表示します", comment: "VoiceOver hint when the weekly warning disclosure is collapsed."))
            // The label supplies the touch height. Set the List's vertical insets separately.
            .listRowInsets(.horizontal, 20)
            .listRowInsets(.vertical, 0)
        }
        if summaries.isEmpty || isExpanded {
            ForEach(notices) { notice in
                if let loading = notice.loading { LoadingRow(verbatimTitle: loading) }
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
