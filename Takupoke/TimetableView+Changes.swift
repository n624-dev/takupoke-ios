import SwiftUI

extension TimetableView {
    var changesSection: some View { TimetableChangesSection(timetable: self) }

    fileprivate var changesSectionContent: some View {
        let range = changeRange
        let start = range == .week ? weekStart : today
        let filtered = listClasses.flatMap { className in
            TimetableSchedule.changes(in: changes, className: className, range: range,
                                      today: today, weekStart: start)
        }.filter { TimetableSchedule.shouldDisplay($0, isInternationalStudent: isInternationalStudent,
                                                   matchedByRule: isMappedInternational) }
            .sorted { ($0.change_date, $0.period, $0.displayClassName) < ($1.change_date, $1.period, $1.displayClassName) }
        let visible = ScheduleChange.sourceRowGroups(filtered)
        let pending = listClasses.isEmpty ? [] : (changes?.pendingTargets(for: listClasses) ?? []).filter { target in
            guard let date = SchoolDate(iso8601: target.date) else { return false }
            switch range {
            case .today: return date >= today
            case .week: return date >= weekStart && weekStart.addingDays(7).map { date < $0 } == true
            case .all: return true
            }
        }
        return Section {
            Picker("表示範囲", selection: Binding(
                get: { changeRange }, set: { changeRangeValue = $0.rawValue })) {
                ForEach(ChangeRange.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            NavigationLink {
                TimetableChangeClassSelection(classes: classes, value: Binding(
                    get: { changeClassesValue.isEmpty ? selectedClassesValue : changeClassesValue },
                    set: { changeClassesValue = $0 }))
            } label: {
                LabeledContent("対象クラス", value: changeClassesValue.isEmpty
                    ? (savedClasses.isEmpty ? String(localized: "未選択") : TimetableDisplayText.classNames(savedClasses))
                    : TimetableDisplayText.classNames(savedChangeClasses))
            }
            if !changeClassesValue.isEmpty && savedChangeClasses.contains(where: { !availableClasses.contains($0) }) {
                InlineWarning("保存した対象クラスの一部は現在の資料にありません。選択は保持しています。")
            }
            if !changeClassesValue.isEmpty {
                Button("時間割設定に戻す") { changeClassesValue = "" }
            }
            if !includesChanges || changeRange != .week || Set(listClasses) != Set(selectedClasses) {
                ChangePendingWarning(targets: pending, accessibilityID: "change-list-pending-targets")
            }
            if listClasses.isEmpty {
                Text("対象クラスを選んでください。")
                    .foregroundStyle(.secondary)
            } else if changes == nil {
                if !includesChanges {
                    NavigationLink("時間割変更の資料を確認") {
                        ChangeAnalysisView(model: model, mappings: mappings)
                    }
                }
            } else if visible.isEmpty {
                if pending.isEmpty {
                    Text("この範囲の時間割変更はありません。")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, group in
                    if let change = group.first {
                        if group.count == 1 {
                            let selection = presentation.changeSelection(for: change, classes: listClasses)
                            Button { selectedChange = selection } label: {
                                changeRowLabel(change, classes: [change.displayClassName], summary: selection.comparison.summary)
                            }
                                .buttonStyle(.plain)
                        } else {
                            Menu {
                                ForEach(group, id: \.displayClassName) { member in
                                    Button(TimetableDisplayText.className(member.displayClassName)) {
                                        selectedChange = presentation.changeSelection(for: member, classes: listClasses)
                                    }
                                }
                            } label: {
                                changeRowLabel(change, classes: group.map(\.displayClassName),
                                    summary: [TimetableDisplayText.changeKind(change), change.after_subject].filter { !$0.isEmpty }.joined(separator: " · "))
                            }
                        }
                    }
                }
            }
        } header: { Text("時間割変更一覧") }
    }

    private func changeRowLabel(_ change: ScheduleChange, classes: [String], summary: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            let period = change.period.isEmpty ? String(localized: "時限未記載", comment: "Missing period in the timetable changes list.") : TimetableDisplayText.changePeriod(change)
            Text(String(localized: "\(TimetableDisplayText.changeDate(change)) · \(TimetableDisplayText.classNames(classes)) · \(period)", comment: "Timetable change row metadata. Arguments are the date, class names, and period label."))
                .font(.caption).foregroundStyle(.secondary)
            Text(TimetableDisplayText.kana(summary)).font(.subheadline)
            if change.retainedFrom != nil { Text("前回結果・対象クラス確認待ち").font(.caption).foregroundStyle(.secondary) }
            if change.detailPeriods == nil {
                Text("時間割・ホームに未反映").font(.caption).foregroundStyle(.secondary)
            }
            if !(change.remainingNote ?? change.note).isEmpty { Text(TimetableDisplayText.kana(change.remainingNote ?? change.note)).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func changeSelection(for change: ScheduleChange) -> ChangeSelection {
        presentation.changeSelection(for: change, classes: selectedClasses)
    }
}

private struct TimetableChangesSection: View {
    let timetable: TimetableView
    var body: some View { timetable.changesSectionContent }
}
