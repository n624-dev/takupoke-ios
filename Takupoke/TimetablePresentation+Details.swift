import SwiftUI

extension TimetablePresentation {
    func lessonDetail(_ selection: LessonSelection) -> some View {
        let lesson = selection.lesson
        let names = mappings.names(for: lesson)
        return LessonDetailList(selectionID: selection.id, subject: names.detailSubject, className: lesson.className, date: selection.date) {
            Section("通常の授業") {
                LabeledContent("日付", value: JapaneseDateDisplay.full(selection.date))
                LabeledContent("クラス", value: TimetableDisplayText.classNames(
                    selection.classNames.isEmpty ? [lesson.className] : selection.classNames))
                LabeledContent("時限", value: TimetableDisplayText.periodLabel(selection.startPeriod, selection.endPeriod))
                LabeledContent("時刻", value: formattedClockRange(schedule.normalTime(from: selection.startPeriod, to: selection.endPeriod, on: selection.date)))
                LabeledContent("科目", value: TimetableDisplayText.continuous(names.detailSubject))
                LabeledContent("教員", value: names.detailTeacher.isEmpty ? String(localized: "記載なし") : TimetableDisplayText.continuous(names.detailTeacher))
                LabeledContent("教室", value: names.detailRoom.isEmpty ? String(localized: "記載なし") : TimetableDisplayText.continuous(names.detailRoom))
                if selection.classNames.count > 1 || selection.originals.count > 1 {
                    originalCells(selection.originals, otherwise: lesson.sourceText)
                }
            }
        }
        .navigationTitle("授業詳細")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Periods merged into one lesson can carry different notes, so each distinct cell names its periods.
    private func originalCells(_ originals: [TimetableSchedule.GridBlock.Original], otherwise text: String) -> some View {
        DisclosureGroup("元のセルの記載") {
            if originals.count > 1 {
                ForEach(originals, id: \.startPeriod) { original in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(TimetableDisplayText.periodLabel(original.startPeriod, original.endPeriod))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(TimetableDisplayText.kana(original.text)).textSelection(.enabled)
                    }
                }
            } else {
                Text(TimetableDisplayText.kana(text)).textSelection(.enabled)
            }
        }
    }

    func specialDetail(_ selection: SpecialSelection) -> some View {
        let item = selection.item
        let lesson = item.lesson
        return List {
            Section(item.kind.title) {
                LabeledContent("日付", value: SchoolDate(iso8601: lesson.date).map { JapaneseDateDisplay.full($0) } ?? lesson.date)
                LabeledContent("クラス", value: TimetableDisplayText.classNames(
                    selection.classNames.isEmpty ? [lesson.className] : selection.classNames))
                LabeledContent("時限", value: TimetableDisplayText.periodLabel(selection.startPeriod, selection.endPeriod))
                if let time = selection.timeRange { LabeledContent("時刻", value: formattedClockRange(time)) }
                LabeledContent("科目", value: TimetableDisplayText.continuous(lesson.subject))
                LabeledContent("教員", value: lesson.teacher.isEmpty ? String(localized: "記載なし") : TimetableDisplayText.continuous(lesson.teacher))
                LabeledContent("教室", value: lesson.room.isEmpty ? String(localized: "記載なし") : TimetableDisplayText.continuous(lesson.room))
                originalCells(selection.originals, otherwise: lesson.lines.joined(separator: "\n"))
            }
        }
        .navigationTitle("授業詳細")
        .navigationBarTitleDisplayMode(.inline)
    }

    func changeDetail(_ selection: ChangeSelection) -> some View {
        let change = selection.change
        let comparison = selection.comparison
        let times = schedule.changeTimeRanges(change)
        return List {
            Section("変更内容") {
                if change.retainedFrom != nil {
                    InlineWarning("現在の変更表で対象を確認中です。この変更は前回の確定済み結果です。")
                }
                LabeledContent("日付", value: TimetableDisplayText.changeDate(change))
                LabeledContent("クラス", value: TimetableDisplayText.className(change.displayClassName))
                if let targets = change.allTargets {
                    ChangeAllTargetFields(targets: targets)
                } else if let targets = change.explicitTargets {
                    LabeledContent("元のファイルの行の対象クラス", value: TimetableDisplayText.classNames(targets))
                }
                LabeledContent("時限", value: TimetableDisplayText.changePeriod(change))
                if change.detailPeriods == nil {
                    InlineWarning("対象時限を特定できないため、時間割とホームには反映していません。")
                }
                if times.contains(where: { $0 != nil }) {
                    ForEach(Array(times.enumerated()), id: \.offset) { _, time in
                        LabeledContent("時刻", value: time.map(formattedClockRange) ?? String(localized: "時刻未確認"))
                    }
                }
                if change.personallyEdited == true { Text("個人修正を反映").font(.caption) }
            }
            if !selection.additionalAffiliations.isEmpty {
                Section("共通の変更の適用先") {
                    Text(TimetableDisplayText.classNames([change.displayClassName] +
                        selection.additionalAffiliations.map(\.change.displayClassName)))
                    ForEach(selection.additionalAffiliations) { affiliation in
                        NavigationLink("\(TimetableDisplayText.className(affiliation.change.displayClassName))の適用内容") {
                            AnyView(changeDetail(affiliation))
                        }
                    }
                }
            }
            ForEach(Array(comparison.groups.enumerated()), id: \.offset) { _, group in
                let numbers = group.periods.map(String.init).joined(separator: String(localized: "・"))
                if change.isRoomChange {
                    // #258: the lesson stays as it is; only its room changes.
                    Section(changeGroupTitle(String(localized: "対象の授業"), numbers: numbers, needsPeriods: comparison.groups.count > 1)) {
                        ForEach(group.pairs.filter { $0.field != .room }, id: \.field) { pair in
                            let value = pair.after.isEmpty ? pair.before : pair.after
                            if !value.isEmpty {
                                LabeledContent(pair.field.title, value: TimetableDisplayText.kana(value))
                                if pair.after == pair.before, let source = pair.source { Text("\(source.title)から補完").font(.caption) }
                            }
                        }
                        if let room = group.pairs.first(where: { $0.field == .room }), !room.after.isEmpty {
                            LabeledContent {
                                Text(TimetableDisplayText.kana(room.after)).fontWeight(.bold)
                            } label: { Text("変更後の教室") }
                            .accessibilityIdentifier("change-detail-room")
                        }
                    }
                } else if change.kind == .unclassified {
                    Section(changeGroupTitle(comparison.heading, numbers: numbers, needsPeriods: comparison.groups.count > 1)) {
                        ForEach(group.pairs, id: \.field) { pair in
                            let value = pair.after.isEmpty ? pair.before : pair.after
                            if !value.isEmpty { LabeledContent(pair.field.title, value: TimetableDisplayText.kana(value)) }
                        }
                    }
                } else if change.isCancellation || change.isMakeup {
                    Section(changeGroupTitle(comparison.heading, numbers: numbers, needsPeriods: comparison.groups.count > 1)) {
                        ForEach(group.pairs, id: \.field) { pair in
                            let value = change.isMakeup ? pair.after :
                                (pair.before.isEmpty && pair.field != .subject ? pair.after : pair.before)
                            if !value.isEmpty {
                                LabeledContent(pair.field.title, value: TimetableDisplayText.kana(value))
                                if change.isCancellation, let source = pair.source { Text("\(source.title)から補完").font(.caption) }
                            }
                        }
                    }
                } else {
                    let changed = group.pairs.filter(\.changed)
                    if !changed.isEmpty {
                        Section(changeGroupTitle(String(localized: "変更した項目"), numbers: numbers, needsPeriods: comparison.groups.count > 1)) {
                            ForEach(changed, id: \.field) { pair in ChangeFieldRow(pair: pair) }
                        }
                    }
                    // Items written nowhere are not listed as blanks (#258).
                    let remaining = group.pairs.filter { !$0.changed && !($0.before.isEmpty && $0.after.isEmpty) }
                    if !remaining.isEmpty {
                        Section(changeGroupTitle(String(localized: "その他の授業情報"), numbers: numbers, needsPeriods: comparison.groups.count > 1)) {
                            ForEach(remaining, id: \.field) { pair in ChangeFieldRow(pair: pair) }
                        }
                    }
                }
                if !group.unresolved.isEmpty {
                    Section("変更前の候補") {
                        ForEach(Array(group.unresolved.enumerated()), id: \.offset) { _, base in
                            VStack(alignment: .leading) {
                                Text("\(numbers)限　\(base.source.title)").font(.caption)
                                Text([base.names.detailSubject, base.names.detailTeacher, base.names.detailRoom]
                                    .filter { !$0.isEmpty }.joined(separator: "　"))
                            }
                        }
                    }
                }
            }
            if change.reason != nil || !change.displayedNote.isEmpty {
                Section("変更理由・備考") {
                    if let reason = change.reason {
                        LabeledContent("変更理由", value: reason)
                        Text(change.personalReason == true ? String(localized: "個人修正") :
                            (change.reasonSource.map { String(localized: "元の資料の「\($0)」") } ?? String(localized: "元の資料"))).font(.caption)
                    }
                    if !change.displayedNote.isEmpty {
                        LabeledContent("備考", value: TimetableDisplayText.kana(change.displayedNote))
                    }
                }
            }
            Section("更新情報") {
                if let row = change.updated {
                    let updateTitle: LocalizedStringKey = row.hasTime ? "この変更の更新日時" : "この変更の更新日"
                    LabeledContent(updateTitle, value: formattedChangeTimestamp(row.display))
                    let sourceTitle: LocalizedStringKey = change.personalUpdate == true ? "個人修正" : "元の資料"
                    Text(sourceTitle).font(.caption)
                }
                if let previous = change.retainedFrom {
                    LabeledContent("前回結果の資料", value: previous.sourceName)
                    LabeledContent("前回結果の解析日時", value: formattedChangeTimestamp(ChangeTimestamp.japan(previous.parsedAt)))
                    if let date = previous.sourceModifiedAt {
                        LabeledContent("前回結果の元ファイル更新日時", value: formattedChangeTimestamp(ChangeTimestamp.japan(date)))
                    }
                } else if let file = displayedSourceDate {
                    LabeledContent("元ファイルの更新日時", value: formattedChangeTimestamp(ChangeTimestamp.japan(file)))
                }
                if change.retainedFrom == nil, let parsed = schedule.changes?.parsedAt {
                    LabeledContent("端末での解析日時", value: formattedChangeTimestamp(ChangeTimestamp.japan(parsed)))
                }
            }
            Section {
                DisclosureGroup("元の記載") {
                    if !change.before_subject.isEmpty { LabeledContent("変更前", value: change.before_subject) }
                    if !change.after_subject.isEmpty { LabeledContent("変更後", value: change.after_subject) }
                    if !change.raw_text.isEmpty { Text(change.originalForDisplay).textSelection(.enabled) }
                }
            }
            if !selection.relatedChanges.isEmpty {
                Section("同じ時限のほかの変更") {
                    ForEach(Array(selection.relatedChanges.enumerated()), id: \.offset) { _, related in
                        let relatedNames = mappings.names(for: related)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(TimetableDisplayText.changeKind(related).isEmpty ? String(localized: "授業・行事") : TimetableDisplayText.changeKind(related))
                                .font(.headline)
                            if let previous = related.retainedFrom {
                                Text("前回結果・参考").font(.caption).foregroundStyle(.secondary)
                                Text(previous.sourceName + "・" + formattedChangeTimestamp(ChangeTimestamp.japan(previous.parsedAt)))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if related.displayClassName != change.displayClassName {
                                Text(TimetableDisplayText.className(related.displayClassName)).font(.caption)
                            }
                            Text("時限：\(TimetableDisplayText.changePeriod(related))")
                            if !relatedNames.before.detailSubject.isEmpty {
                                Text("変更前：\(TimetableDisplayText.kana(relatedNames.before.detailSubject))")
                            }
                            if !relatedNames.after.detailSubject.isEmpty {
                                Text("変更後：\(TimetableDisplayText.kana(relatedNames.after.detailSubject))")
                            }
                            if !related.raw_text.isEmpty {
                                Text("元の記載：\(related.originalForDisplay)").font(.caption)
                                    .foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("時間割変更")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func changeGroupTitle(_ heading: String, numbers: String, needsPeriods: Bool) -> String {
        needsPeriods ? String(localized: "\(numbers)限　\(heading)") : heading
    }
}

private struct ChangeFieldRow: View {
    let pair: ChangeComparison.Pair
    @Environment(\.dynamicTypeSize) private var size
    private var before: String { pair.before.isEmpty ? String(localized: "記載なし") : TimetableDisplayText.kana(pair.before) }
    private var after: String { pair.after.isEmpty ? String(localized: "記載なし") : TimetableDisplayText.kana(pair.after) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if pair.before == pair.after {
                LabeledContent(pair.field.title, value: before)
            } else {
                Text(pair.field.title).font(.headline)
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .top))
                layout {
                    VStack(alignment: .leading) { Text("変更前").font(.caption); Text(before) }
                    VStack(alignment: .leading) { Text("変更後").font(.caption); Text(after).fontWeight(pair.changed ? .bold : .regular) }
                }
            }
            if let source = pair.source { Text("変更前は\(source.title)から補完").font(.caption).foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pair.before == pair.after ? "\(pair.field.title)、\(before)" :
            "\(pair.field.title)、変更前、\(before)、変更後、\(after)")
        .accessibilityIdentifier("change-detail-" + (pair.field == .room ? "room" : pair.field == .teacher ? "teacher" : "subject"))
        .accessibilityValue(pair.source.map { String(localized: "変更前は\($0.title)から補完") } ?? "")
    }
}

private func formattedClockRange(_ range: String) -> String {
    TimetableDisplayText.clockRange(range)
}

private func formattedChangeTimestamp(_ value: String) -> String {
    JapaneseDateDisplay.savedTimestamp(value)
}
