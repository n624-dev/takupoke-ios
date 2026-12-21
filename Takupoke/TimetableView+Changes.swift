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
            // #258: by date, then by period number (「10限」 after 「9限」), then class.
            .sorted { ($0.change_date, $0.firstPeriodNumber, $0.period, $0.displayClassName) <
                      ($1.change_date, $1.firstPeriodNumber, $1.period, $1.displayClassName) }
        let visible = ScheduleChange.sourceRowGroups(filtered)
        let days = Dictionary(grouping: visible.indices) { visible[$0].first?.change_date ?? "" }
        let dates = days.keys.sorted()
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
                // #258: one heading per date; the rows below it do not repeat the date.
                ForEach(dates, id: \.self) { date in
                    if let first = days[date]?.first.flatMap({ visible[$0].first }) {
                        Text(TimetableDisplayText.changeDate(first))
                            .font(.subheadline.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("change-list-date-\(date)")
                    }
                    ForEach(days[date] ?? [], id: \.self) { index in
                        let group = visible[index]
                        if let change = group.first {
                            let selection = presentation.changeSelection(for: change, classes: listClasses)
                            if group.count == 1 {
                                Button { showDetail { selectedChange = selection } } label: {
                                    changeRowLabel(change, classes: [change.displayClassName], parts: selection.comparison.summaryParts)
                                }
                                    .buttonStyle(.plain)
                            } else {
                                Menu {
                                    ForEach(group, id: \.displayClassName) { member in
                                        Button(TimetableDisplayText.className(member.displayClassName)) {
                                            showDetail { selectedChange = presentation.changeSelection(for: member, classes: listClasses) }
                                        }
                                    }
                                } label: {
                                    changeRowLabel(change, classes: group.map(\.displayClassName), parts: selection.comparison.summaryParts)
                                }
                            }
                        }
                    }
                }
            }
        } header: { Text("時間割変更一覧") }
    }

    private func changeRowLabel(_ change: ScheduleChange, classes: [String], parts: [ChangeComparison.Part]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            let period = change.period.isEmpty ? String(localized: "時限未記載", comment: "Missing period in the timetable changes list.") : TimetableDisplayText.changePeriod(change)
            Text(String(localized: "\(TimetableDisplayText.classNames(classes)) · \(period)", comment: "Timetable change row metadata under its date heading. Arguments are the class names and period label."))
                .font(.caption).foregroundStyle(.secondary)
            Text(Self.summary(parts))
                .font(.subheadline)
            if change.retainedFrom != nil { Text("前回結果・対象クラス確認待ち").font(.caption).foregroundStyle(.secondary) }
            if change.detailPeriods == nil {
                Text("時間割・ホームに未反映").font(.caption).foregroundStyle(.secondary)
            }
            if !change.displayedNote.isEmpty { Text(TimetableDisplayText.kana(change.displayedNote)).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The plain button and the menu only take touches on drawn content;
        // the whole row, including its blank space, opens the change.
        .contentShape(Rectangle())
    }

    /// The row's parts in one text, the emphasized ones bold.
    private static func summary(_ parts: [ChangeComparison.Part]) -> AttributedString {
        parts.enumerated().reduce(into: AttributedString()) { text, item in
            if item.offset > 0 { text += AttributedString(ChangeComparison.separator) }
            var part = AttributedString(TimetableDisplayText.kana(item.element.text))
            if item.element.emphasized { part.inlinePresentationIntent = .stronglyEmphasized }
            text += part
        }
    }

    func changeSelection(for change: ScheduleChange) -> ChangeSelection {
        presentation.changeSelection(for: change, classes: selectedClasses)
    }
}

private struct TimetableChangesSection: View {
    let timetable: TimetableView
    var body: some View { timetable.changesSectionContent }
}
