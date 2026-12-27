import SwiftUI

struct SchoolEventsSettingsView: View {
    @ObservedObject var model: SchoolEventsModel
    var setupMode = false

    var body: some View {
        List {
            if setupMode {
                Section("学校行事を取得する") {
                    Text("学校年度を確認して、学校行事を取得または更新してください。空欄の場合は今年度の行事を取得します。")
                }
            }
            SchoolEventsSettingsSection(model: model)
        }
            .navigationTitle("学校行事")
            .task { model.loadIfNeeded() }
            .scrollDismissesKeyboard(.interactively)
    }
}

struct SchoolEventsSettingsSection: View {
    @ObservedObject var model: SchoolEventsModel
    @ObservedObject private var services = ApplicationData.shared.serviceStatus
    @AppStorage("eventsSelectedSchoolYear") private var yearValue = ""

    private var year: Int? {
        let value = yearValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return SchoolDate.today().schoolYear }
        guard value.count == 4, let parsed = Int(value), (1900...9998).contains(parsed) else { return nil }
        return parsed
    }

    private func checkResult(_ message: String, year: Int?) -> StatusPresentation {
        guard let year, let source = ApplicationData.shared.serviceStatus.eventsPresentation(model, year: year) else {
            return .init(title: message, tone: .good)
        }
        let join = { (second: String) in
            String.localizedStringWithFormat(NSLocalizedString("%1$@%2$@", comment: "Two sentences of a file check result, in reading order."), message, second)
        }
        if source.updateWaiting {
            return .init(title: join(NSLocalizedString("学校行事は配信元の更新待ちです。", comment: "Result of the status check: the publisher has not yet updated School Events.")), tone: .attention)
        }
        if source.evidence == .checking {
            return .init(title: join(NSLocalizedString("元PDFは配信元で確認中です。", comment: "Result of a School Events check while the publisher still checks the original PDF.")), tone: .good)
        }
        return .init(title: message, tone: .good)
    }

    var body: some View {
        Section("学校行事") {
            TextField("学校年度（空欄なら現在の学校年度）", text: $yearValue)
                .keyboardType(.numberPad)
                .disabled(model.busy)
            if let year {
                if let saved = model.saved[year] {
                    // Only the state and the last check here; the source comparison and review
                    // results are on the status screen's School Events detail (#257).
                    let source = services.eventsPresentation(model, year: year)
                    LabeledContent("更新状況", value: model.isChecking(year: year) ? String(localized: "確認中")
                                   : source?.updateWaiting == true ? String(localized: "更新待ち") : String(localized: "取得済み"))
                    if let checked = saved.lastEventsCheckedAt {
                        LabeledContent("最終確認") { Text(checked, format: JapaneseDateDisplay.timestamp) }
                    }
                    if !model.isAutomaticRefreshEnabled(year: year) {
                        Text("この年度の自動確認は終了しました。必要なときは手動で更新できます。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let source, source.updateWaiting || source.comparisonEnded {
                        Text(source.message).font(.caption).foregroundStyle(.secondary)
                        SchoolEventsSourceLink(source: source)
                    }
                    NavigationLink("詳細を見る") {
                        SchoolEventsResultView(model: model, year: year, original: saved)
                    }
                    .accessibilityLabel("\(String(year))年度の学校行事の詳細を見る")
                } else if model.failedCacheYears.contains(year) {
                    InlineWarning("再取得が必要")
                } else {
                    Text("未取得")
                        .foregroundStyle(.secondary)
                }
                let actionTitle: LocalizedStringKey = model.failedCacheYears.contains(year) ? "学校行事を再取得" :
                    model.saved[year] == nil ? "学校行事を取得" : "学校行事の更新を確認"
                Button(actionTitle) {
                    model.fetch(year: year)
                }
                    .disabled(!model.ready || model.busy)
            } else {
                InlineWarning("西暦1900〜9998の学校年度を入力してください。")
            }
            if model.busy {
                LoadingRow(title: "学校行事を取得中⋯", cancel: { model.cancel() })
            }
            if model.resultConcerns(year: year), let message = model.message {
                if model.lastOperationWasCancelled {
                    StatusLabel(value: .init(title: message, tone: .neutral))
                        .font(.callout)
                } else if model.failed {
                    InlineWarning(verbatim: message)
                } else if !model.busy {
                    // The manual check's answer, also when nothing changed (#237). A check by
                    // the publisher that is still going on, or a wait for the publisher, is
                    // said with it instead of being reported as done.
                    StatusLabel(value: checkResult(message, year: year))
                        .font(.callout)
                        .accessibilityIdentifier("events-check-result")
                }
            }
            if let warning = model.cacheWarning {
                InlineWarning(verbatim: warning)
            }
        }
        .task(id: year) {
            model.loadIfNeeded()
            if let year { model.checkSource(year: year) }
        }
    }
}

/// The year's own PDF on the school's site, or a line that says there is none. Another year's
/// PDF is never offered in its place (#222).
private struct SchoolEventsSourceLink: View {
    let source: SchoolEventsSourcePresentation

    var body: some View {
        if let url = source.officialSourceURL {
            Link("学校の元PDFを見る", destination: url)
        } else {
            Text("この年度の元PDFへのリンクはありません。").font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("events-no-source-link")
        }
    }
}

/// The School Events row of the status screen: dates, the source PDF comparison, the
/// publisher review and the saved version, with the reason for the current state (#257).
struct SchoolEventsStatusDetailView: View {
    @ObservedObject var events: SchoolEventsModel
    @ObservedObject private var services = ApplicationData.shared.serviceStatus
    let evidence: AppStatusEvidence

    var body: some View {
        let saved = evidence.year.flatMap { events.saved[$0] }
        let source = evidence.year.flatMap { services.eventsPresentation(events, year: $0) }
        List {
            Section {
                StatusRow(title: String(localized: "学校行事"), status: evidence.eventsStatus,
                          subtitle: evidence.year.map { JapaneseDateDisplay.schoolYear($0) })
                    .accessibilityIdentifier("status-events-detail")
                if let source, source.updateWaiting || source.comparisonEnded { SchoolEventsSourceLink(source: source) }
            }
            if let saved {
                Section("日時") {
                    if let checked = saved.lastEventsCheckedAt {
                        LabeledContent("行事データの更新確認") { Text(checked, format: JapaneseDateDisplay.timestamp) }
                    }
                    LabeledContent("行事データの最終更新") { Text(saved.fetchedAt, format: JapaneseDateDisplay.timestamp) }
                }
            }
            Section("照合結果") {
                if let source {
                    // While waiting, the message is already in the status row above; show it once.
                    LabeledContent("元PDFの確認", value: source.updateWaiting ? String(localized: "更新待ち") : source.message)
                    if let previous = source.lastSuccessfulMessage, let date = source.lastSuccessAt {
                        LabeledContent("最終成功の結果", value: previous)
                        LabeledContent("元資料の最終確認") { Text(date, format: JapaneseDateDisplay.timestamp) }
                    }
                }
                StatusRow(title: String(localized: "行事の内容レビュー"), status: evidence.eventsReview,
                          date: evidence.eventsLastReviewedAt, dateLabel: String(localized: "最終レビュー"))
                    .accessibilityIdentifier("status-events-review")
                StatusRow(title: String(localized: "端末に保存した行事"), status: evidence.eventsRevision)
                    .accessibilityIdentifier("status-events-revision")
            }
            Section {
                NavigationLink("学校行事を開く") { SchoolEventsSettingsView(model: events) }
            }
        }
        .navigationTitle("学校行事の確認状況")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SchoolEventsResultView: View {
    @ObservedObject var model: SchoolEventsModel
    @ObservedObject private var services = ApplicationData.shared.serviceStatus
    let year: Int
    let original: SavedSchoolEvents

    var body: some View {
        let saved = model.saved[year] ?? original
        let startYear = String(saved.payload.schoolYear)
        let endYear = String(saved.payload.schoolYear + 1)
        List {
            Section("取得結果") {
                LabeledContent("学校年度", value: JapaneseDateDisplay.schoolYear(saved.payload.schoolYear))
                LabeledContent("年度の期間") {
                    Text(verbatim: SchoolDate(year: saved.payload.schoolYear, month: 4, day: 1).flatMap { start in
                        SchoolDate(year: saved.payload.schoolYear + 1, month: 3, day: 31).map { JapaneseDateDisplay.period(start, $0) }
                    } ?? "\(startYear)〜\(endYear)")
                        .accessibilityIdentifier("events-school-year-range")
                }
                LabeledContent("件数", value: String(localized: "\(saved.payload.identifiedEvents?.count ?? saved.payload.events.count)件"))
                LabeledContent("行事データの最終更新") {
                    Text(saved.fetchedAt, format: JapaneseDateDisplay.timestamp)
                }
                if let checked = saved.lastEventsCheckedAt {
                    LabeledContent("行事データの更新確認") {
                        Text(checked, format: JapaneseDateDisplay.timestamp)
                    }
                }
                if let status = services.eventsPresentation(model, year: year) {
                    Text(status.message).font(.footnote).foregroundStyle(.secondary)
                    if let success = status.lastSuccessAt {
                        LabeledContent("元資料の最終確認") { Text(success, format: JapaneseDateDisplay.timestamp) }
                    }
                    if let received = status.receivedAt {
                        LabeledContent("状態の取得") { Text(received, format: JapaneseDateDisplay.timestamp) }
                    }
                }
            }
            ForEach(Array(saved.payload.events.enumerated()), id: \.offset) { _, event in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: event.title).font(.headline)
                    Text(verbatim: JapaneseDateDisplay.period(iso8601: event.startDate, event.endDate))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Text(verbatim: event.tag).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
            }
        }
        .navigationTitle("学校行事")
    }
}

/// A failed cache read is independent from the absence of a fetched year.
struct SchoolEventsWarnings: View {
    @ObservedObject var model: SchoolEventsModel
    @ObservedObject private var services = ApplicationData.shared.serviceStatus

    var body: some View {
        if !model.ready {
            if model.failed && !model.busy {
                InlineWarning(verbatim: ReferenceTimetableNotice.unavailable(.schoolEvents))
                Button("学校行事を再読み込み") { model.loadIfNeeded() }
            } else {
                LoadingRow(title: "学校行事を読み込み中⋯")
                Text(ReferenceTimetableNotice.checking(.schoolEvents))
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else {
            if let warning = model.cacheWarning {
                InlineWarning(verbatim: warning)
            }
            let warnings = services.eventSourceWarnings(for: model).map { warning in
                String(localized: "\(String(warning.year))年度：\(warning.message)", comment: "A School Events warning tagged with its school year.")
            }
            if !warnings.isEmpty { InlineWarning(verbatim: warnings.joined(separator: "\n")) }
        }
    }
}

extension ServiceStatusModel {
    func eventSourceWarnings(for model: SchoolEventsModel) -> [(year: Int, message: String, updateWaiting: Bool)] {
        model.saved.keys.sorted().compactMap { year in
            guard let status = eventsPresentation(model, year: year), let message = status.warningMessage else { return nil }
            return (year, message, status.updateWaiting)
        }
    }
}
