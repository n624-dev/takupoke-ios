import Foundation

enum DataUpdateState: Equatable {
    case unused, unconfirmed, checking, confirmed, updateAvailable, updateWaiting, failed, unavailable

    static func withoutLocalData(checking: Bool, failed: Bool) -> Self {
        if checking { return .checking }
        return failed ? .unavailable : .unused
    }

    static func distributed(acquired: Bool, updateAvailable: Bool, failed: Bool, busy: Bool,
                            confirmation: DistributedRevisionConfirmation?) -> Self {
        if !acquired { return withoutLocalData(checking: busy, failed: failed) }
        if busy { return .checking }
        if failed || confirmation?.outcome == .failed { return .failed }
        if updateAvailable { return .updateAvailable }
        // A download is adopted only when it is the revision being distributed, so it is confirmed too.
        switch confirmation?.outcome {
        case .unchanged, .adopted: return .confirmed
        default: return .unconfirmed
        }
    }
}

/// Evidence shown to the user, independent of the color or screen presenting it.
struct StatusPresentation: Equatable {
    enum Tone: Equatable { case good, checking, neutral, unknown, attention, unavailable }
    let title: String
    let tone: Tone
    var detail: String? = nil
    var updateState: DataUpdateState? = nil

    var needsAttention: Bool { tone == .attention || tone == .unavailable }
    var symbol: String {
        switch tone {
        case .good: return "checkmark.circle"
        case .checking: return "arrow.triangle.2.circlepath"
        case .neutral: return "minus.circle"
        case .unknown: return "questionmark.circle"
        case .attention: return "exclamationmark.triangle"
        case .unavailable: return "xmark.circle"
        }
    }

    static func summary(_ values: [Self], checking: Bool = false, paused: Bool = false) -> Self {
        let attention = values.filter(\.needsAttention)
        if !attention.isEmpty {
            if attention.allSatisfy({ $0.updateState == .updateWaiting }) {
                return .init(title: NSLocalizedString("更新待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: attention.first?.detail, updateState: .updateWaiting)
            }
            return .init(title: String.localizedStringWithFormat(NSLocalizedString("要確認 %lld件", comment: "Number of items that need attention."), attention.count), tone: .attention,
                         detail: checking ? NSLocalizedString("更新状況も確認しています。", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("詳しい状態と対処方法を確認できます。", comment: "Status shown for local files, distributed data, and their latest update."))
        }
        if checking || values.contains(where: { $0.tone == .checking }) {
            return .init(title: NSLocalizedString("確認中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        }
        if paused {
            return .init(title: NSLocalizedString("自動確認を一時停止中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral,
                         detail: NSLocalizedString("次にアプリを開き直すと再開します。", comment: "Status shown for local files, distributed data, and their latest update."))
        }
        if values.isEmpty || values.contains(where: { $0.tone == .unknown }) {
            return .init(title: NSLocalizedString("未確認の項目があります", comment: "Status shown for local files, distributed data, and their latest update."), tone: .unknown)
        }
        if values.contains(where: { $0.tone == .neutral }) {
            return .init(title: NSLocalizedString("各項目の状態を確認できます", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral)
        }
        return .init(title: NSLocalizedString("確認した項目は正常です", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good)
    }

    static func downloaded(acquired: Bool, updateAvailable: Bool, failed: Bool, busy: Bool,
                           confirmation: DistributedRevisionConfirmation? = nil) -> Self {
        switch DataUpdateState.distributed(acquired: acquired, updateAvailable: updateAvailable,
                                           failed: failed, busy: busy, confirmation: confirmation) {
        case .checking: return .init(title: NSLocalizedString("確認・取得中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .failed, .unavailable:
            return .init(title: NSLocalizedString("要確認", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention,
                         detail: acquired ? NSLocalizedString("前回取得したデータは保持しています。", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("データを取得できていません。", comment: "Status shown for local files, distributed data, and their latest update."))
        case .unused: return .init(title: NSLocalizedString("未取得", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral)
        case .updateAvailable: return .init(title: NSLocalizedString("更新あり", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention)
        case .confirmed:
            if confirmation?.outcome == .adopted {
                return .init(title: NSLocalizedString("取得済み", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good, detail: NSLocalizedString("配信版を検証して保存しました。", comment: "Status shown for local files, distributed data, and their latest update."))
            }
            return .init(title: NSLocalizedString("更新確認済み", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good)
        case .unconfirmed, .updateWaiting:
            return .init(title: NSLocalizedString("保存済み・更新未確認", comment: "Status shown for local files, distributed data, and their latest update."), tone: .unknown)
        }
    }

    /// Home notice for distributed data with a newer version (#253). Names are joined per
    /// language ("一覧・名称データ" / "Links and Name Data"), so new data sets need no new phrases.
    static func updateNotice(_ names: [String]) -> String? {
        guard !names.isEmpty else { return nil }
        return String.localizedStringWithFormat(NSLocalizedString("%@に更新があります",
            comment: "Name of the data category with an available update."), joinedNames(names))
    }

    static func joinedNames(_ names: [String]) -> String {
        guard let last = names.last else { return "" }
        switch names.count {
        case 1: return last
        case 2: return names[0] + NSLocalizedString("home.updateNotice.pairSeparator", value: "・",
            comment: "Joins two data names in the Home update notice.") + last
        default: return names.dropLast().joined(separator: NSLocalizedString("home.updateNotice.separator", value: "・",
            comment: "Separates data names, except the last two, in the Home update notice.")) +
            NSLocalizedString("home.updateNotice.lastSeparator", value: "・",
                comment: "Separates the last two of three or more data names in the Home update notice.") + last
        }
    }

    static func dataSummary(_ values: [(title: String, state: DataUpdateState)]) -> Self {
        let issues = values.filter { [.unavailable, .failed, .updateAvailable, .updateWaiting].contains($0.state) }
        let checking = values.contains { $0.state == .checking }
        let unavailable = issues.filter { $0.state == .unavailable }
        if let issue = unavailable.first {
            let title = unavailable.count == 1 ? String.localizedStringWithFormat(NSLocalizedString("%@を利用できません", comment: "A single data category is unavailable."), issue.title) : String.localizedStringWithFormat(NSLocalizedString("%lld件のデータを利用できません", comment: "Number of unavailable data categories."), unavailable.count)
            return .init(title: title, tone: .unavailable, detail: checking ? NSLocalizedString("他のデータの更新を確認中です。", comment: "Status shown for local files, distributed data, and their latest update.") : nil)
        }
        if issues.count > 1 {
            return .init(title: String.localizedStringWithFormat(NSLocalizedString("要確認 %lld件", comment: "Number of items that need attention."), issues.count), tone: .attention,
                         detail: checking ? NSLocalizedString("他のデータの更新を確認中です。", comment: "Status shown for local files, distributed data, and their latest update.") : nil)
        }
        if let issue = issues.first {
            switch issue.state {
            case .updateWaiting:
                return .init(title: NSLocalizedString("更新待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: String.localizedStringWithFormat(NSLocalizedString("%@は配信元の更新待ちです。", comment: "Explanation for a data category awaiting a publisher update."), issue.title), updateState: .updateWaiting)
            case .updateAvailable:
                return .init(title: String.localizedStringWithFormat(NSLocalizedString("%@に更新があります", comment: "Name of the data category with an available update."), issue.title), tone: .attention)
            default:
                return .init(title: String.localizedStringWithFormat(NSLocalizedString("%@の更新を確認できません", comment: "Name of the data category that could not be checked for updates."), issue.title), tone: .attention)
            }
        }
        if checking { return .init(title: NSLocalizedString("更新を確認中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking) }
        let unknown = values.filter { $0.state == .unconfirmed }
        if let item = unknown.first {
            let title = unknown.count == 1 ? String.localizedStringWithFormat(NSLocalizedString("%@の更新が未確認", comment: "Name of a data category whose update status is unknown."), item.title) : String.localizedStringWithFormat(NSLocalizedString("%lld件のデータの更新が未確認", comment: "Number of unchecked data categories."), unknown.count)
            return .init(title: title, tone: .unknown)
        }
        if values.contains(where: { $0.state == .confirmed }) {
            return .init(title: NSLocalizedString("更新確認済み", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good)
        }
        return .init(title: NSLocalizedString("データを設定してください", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral)
    }

    static func schoolEvents(ready: Bool, failed: Bool, checking: Bool, cacheFailed: Bool,
                             acquired: Bool, source: SchoolEventsSourcePresentation?) -> Self {
        guard ready else {
            return .init(title: failed ? NSLocalizedString("保存データを読み込めません", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("保存データを確認中", comment: "Status shown for local files, distributed data, and their latest update."),
                         tone: failed ? .unavailable : .checking)
        }
        if cacheFailed { return .init(title: NSLocalizedString("再取得が必要", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention) }
        if acquired, let source, source.updateWaiting || source.evidence == .differs {
            return .init(title: NSLocalizedString("更新待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: source.warningMessage ?? source.message, updateState: .updateWaiting)
        }
        if checking {
            return .init(title: acquired ? NSLocalizedString("行事データを確認中", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("行事データを取得中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        }
        if failed {
            return .init(title: NSLocalizedString("取得状況の確認が必要", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention,
                         detail: acquired ? NSLocalizedString("前回取得した行事データは保持しています。", comment: "Status shown for local files, distributed data, and their latest update.") : nil)
        }
        guard acquired else { return .init(title: NSLocalizedString("未取得", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral) }
        guard let source else { return .init(title: NSLocalizedString("元PDFは未確認", comment: "Status shown for local files, distributed data, and their latest update."), tone: .unknown) }
        if let warning = source.warningMessage {
            return .init(title: NSLocalizedString("内容・更新状況の確認が必要", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: warning)
        }
        switch source.evidence {
        case .matched: return .init(title: NSLocalizedString("元PDFの一致を確認", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good, detail: NSLocalizedString("行事内容の正確さを保証する判定ではありません。", comment: "Status shown for local files, distributed data, and their latest update."))
        case .differs: return .init(title: NSLocalizedString("更新待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: source.message, updateState: .updateWaiting)
        case .checking: return .init(title: NSLocalizedString("元PDFを確認中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .unknown: return .init(title: NSLocalizedString("元PDFは未確認", comment: "Status shown for local files, distributed data, and their latest update."), tone: .unknown, detail: source.message)
        }
    }
}

enum FileOperationOutcome {
    static func isCancellation(_ error: Error) -> Bool {
        if case MaterialError.cancelled = error { return true }
        if (error as? FilePipeline.Failure) == .cancelled { return true }
        return error is CancellationError || (error as? PDFParseError)?.code == .cancelled ||
            (error as? ChangeParseError)?.code == .cancelled
    }

    static func message(_ error: Error) -> String {
        if isCancellation(error) { return MaterialError.cancelled.localizedDescription }
        return (error as? ChangeParseError)?.localizedDescription ?? (error as? PDFParseError)?.localizedDescription
            ?? (error as? FilePipeline.Failure)?.localizedDescription ?? (error as? MaterialError)?.localizedDescription
            ?? MaterialError.unavailable.localizedDescription
    }
}

struct FileStatusPresentation {
    let status: StatusPresentation
    let hasSavedAnalysis: Bool
    let updateState: DataUpdateState

    static func material(_ state: MaterialLibraryState, kind: MaterialKind, year: Int?,
                         recoveryRejected: Bool = false) -> Self {
        guard let record = state.record(for: kind) else {
            if let attempt = state.attempts[kind.rawValue], attempt.failedToAcquire {
                return .init(status: .init(title: NSLocalizedString("取得できませんでした", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention,
                                          detail: attempt.problem?.message ?? attempt.userFailure), hasSavedAnalysis: false, updateState: .unavailable)
            }
            return .init(status: .init(title: NSLocalizedString("未選択", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral), hasSavedAnalysis: false, updateState: .unused)
        }
        let hasAnalysis: Bool
        let isCurrent: Bool
        let parseFailed: Bool
        let parseCancelled: Bool
        let changeAnalysis = kind == .changes ? state.changeAnalysis : nil
        let isPartial = changeAnalysis?.isPartial == true
        let previousTargetsUnknown = changeAnalysis?.hasOnlyUnresolvedTargets == true
        if kind == .changes {
            hasAnalysis = changeAnalysis != nil && !previousTargetsUnknown
            isCurrent = changeAnalysis?.matches(record: record, defaultYear: year) == true
            let attempt = state.changeParseAttempt
            let matching = attempt?.matches(digest: record.digest, defaultYear: year) == true
            parseCancelled = matching && attempt?.failure?.code == .cancelled
            parseFailed = matching && attempt?.failure != nil && !parseCancelled
        } else {
            let analysis = state.pdfAnalyses?[kind.rawValue]
            hasAnalysis = analysis != nil
            isCurrent = analysis?.sourceDigest == record.digest && analysis?.version == PDFAnalysis.currentVersion(for: kind)
            let failure = state.pdfParseAttempts?[kind.rawValue]?.failure
            parseCancelled = failure?.code == .cancelled
            parseFailed = failure != nil && !parseCancelled
        }
        let result: StatusPresentation
        let updateState: DataUpdateState
        if recoveryRejected {
            result = .init(title: NSLocalizedString("保存済み復旧結果を再検証できません", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention)
            updateState = .unavailable
        } else if let attempt = state.attempts[kind.rawValue], attempt.failedToAcquire {
            result = .init(title: hasAnalysis ? NSLocalizedString("取得失敗（前回結果あり）", comment: "File status with an analysis from a previous version that is still available.") : (previousTargetsUnknown ? NSLocalizedString("取得失敗（前回も対象クラス確認待ち）", comment: "File status when the previous edition also had target classes pending review.") : NSLocalizedString("取得失敗", comment: "File status without an applicable saved analysis.")), tone: .attention,
                           detail: attempt.problem?.message ?? attempt.userFailure)
            updateState = hasAnalysis ? .failed : .unavailable
        } else if parseFailed {
            result = .init(title: kind == .changes && isCurrent ? (isPartial ? NSLocalizedString("一部確認待ち（再解析は失敗）", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("解析済み（再解析は失敗）", comment: "Status shown for local files, distributed data, and their latest update.")) :
                            hasAnalysis ? NSLocalizedString("解析失敗（前回結果あり）", comment: "File status with an analysis from a previous version that is still available.") : (previousTargetsUnknown ? NSLocalizedString("解析失敗（前回も対象クラス確認待ち）", comment: "File status when the previous edition also had target classes pending review.") : NSLocalizedString("解析失敗", comment: "File status without an applicable saved analysis.")), tone: .attention)
            updateState = hasAnalysis ? .failed : .unavailable
        } else if state.attempts[kind.rawValue]?.wasCancelled == true || parseCancelled {
            let detail = previousTargetsUnknown ? NSLocalizedString("保存済みの結果では対象クラスの確認が残っています。", comment: "Status shown for local files, distributed data, and their latest update.") :
                (hasAnalysis ? NSLocalizedString("保存済みの解析結果は保持しています。", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("まだ正常な解析結果はありません。", comment: "Status shown for local files, distributed data, and their latest update."))
            result = .init(title: NSLocalizedString("確認・解析を中止しました", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral, detail: detail)
            updateState = !hasAnalysis ? .unavailable : (isCurrent && !isPartial && record.lastCheckedAt != nil ? .confirmed : .unconfirmed)
        } else if isCurrent && isPartial {
            result = .init(title: NSLocalizedString("一部確認待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention,
                           detail: changeAnalysis?.records.isEmpty == true ?
                            NSLocalizedString("現在の資料の対象クラスを確認中です。", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("確定済みの時間割変更を使用できます。", comment: "Status shown for local files, distributed data, and their latest update."))
            updateState = .unconfirmed
        } else if isCurrent {
            result = .init(title: NSLocalizedString("解析済み", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good)
            updateState = record.lastCheckedAt == nil ? .unconfirmed : .confirmed
        } else {
            result = .init(title: hasAnalysis ? NSLocalizedString("未解析（前回結果あり）", comment: "File status with an analysis from a previous version that is still available.") : (previousTargetsUnknown ? NSLocalizedString("未解析（前回も対象クラス確認待ち）", comment: "File status when the previous edition also had target classes pending review.") : NSLocalizedString("未解析", comment: "File status without an applicable saved analysis.")), tone: .attention)
            updateState = hasAnalysis ? .failed : .unavailable
        }
        return .init(status: result, hasSavedAnalysis: hasAnalysis, updateState: updateState)
    }

    static func special(_ availability: SpecialScheduleAvailability, kind: SpecialScheduleKind,
                        recoveryRejected: Bool = false) -> Self {
        let saved = availability.records[kind] != nil
        let attempt = availability.acquisitionAttempts[kind]
        guard let source = availability.sources[kind] else {
            if let attempt, attempt.failedToAcquire {
                return .init(status: .init(title: NSLocalizedString("取得できませんでした", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention,
                                          detail: attempt.problem?.message ?? attempt.userFailure),
                             hasSavedAnalysis: saved, updateState: saved ? .failed : .unavailable)
            }
            return .init(status: .init(title: saved ? NSLocalizedString("前回の解析結果あり", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("未選択", comment: "Status shown for local files, distributed data, and their latest update."),
                                      tone: saved ? .attention : .neutral), hasSavedAnalysis: saved, updateState: saved ? .failed : .unused)
        }
        let result: StatusPresentation
        let updateState: DataUpdateState
        if recoveryRejected {
            result = .init(title: NSLocalizedString("保存済み復旧結果を再検証できません", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention)
            updateState = .unavailable
        } else if source.acquisitionFailure != nil {
            result = .init(title: saved ? NSLocalizedString("更新確認失敗（前回結果あり）", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("更新確認失敗", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention,
                           detail: attempt?.problem?.message ?? source.acquisitionFailure.map { MaterialError.userMessage(forLegacyFailure: $0) })
            updateState = saved ? .failed : .unavailable
        } else if source.failure?.code == .cancelled {
            result = .init(title: NSLocalizedString("解析を中止しました", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral,
                           detail: saved ? NSLocalizedString("保存済みの解析結果は保持しています。", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("まだ正常な解析結果はありません。", comment: "Status shown for local files, distributed data, and their latest update."))
            updateState = !saved ? .unavailable :
                (availability.state(for: kind) == .current && source.lastCheckedAt != nil ? .confirmed : .unconfirmed)
        } else if source.failure != nil {
            result = .init(title: saved ? NSLocalizedString("解析失敗（前回結果あり）", comment: "File status with an analysis from a previous version that is still available.") : NSLocalizedString("解析失敗", comment: "File status with an analysis from a previous version that is still available."), tone: .attention)
            updateState = saved ? .failed : .unavailable
        } else if source.grant == nil {
            result = .init(title: NSLocalizedString("再選択が必要", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention)
            updateState = saved ? .failed : .unavailable
        } else if availability.state(for: kind) == .current {
            result = .init(title: NSLocalizedString("解析済み", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good)
            updateState = source.lastCheckedAt == nil ? .unconfirmed : .confirmed
        } else {
            result = .init(title: saved ? NSLocalizedString("未解析（前回結果あり）", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("未解析", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention)
            updateState = saved ? .failed : .unavailable
        }
        return .init(status: result, hasSavedAnalysis: saved, updateState: updateState)
    }
}

extension AcquisitionAttempt {
    var wasCancelled: Bool { failure != nil && !failedToAcquire }
}

extension MaterialLibraryState {
    func excludedChangeRows(year: Int?) -> [Int] {
        guard let source = record(for: .changes) else { return [] }
        let identity = source.source.selectionID ?? source.storedName
        if let personal = source.source.personalChanges, personal.year == year,
           let rows = personal.rows, rows.sourceIdentity == identity, rows.digest == source.digest,
           changeAnalysis?.matches(record: source, defaultYear: year) == true {
            return rows.entries.filter { $0.edit.excluded }.map(\.row)
        }
        if let skip = source.source.rowSkipConsent,
           skip.matches(sourceIdentity: identity, digest: source.digest, defaultYear: year) { return skip.rows }
        return []
    }
}


extension FilePipeline.Status {
    var presentation: StatusPresentation {
        if waitingForWorker {
            return .init(title: stage == .cancelled ? NSLocalizedString("中止しました・終了待ち", comment: "Status shown for local files, distributed data, and their latest update.") : NSLocalizedString("期限切れ・終了待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: stage == .cancelled ? .neutral : .attention,
                         detail: NSLocalizedString("同じファイルは旧処理の終了後に再取得できます。", comment: "Status shown for local files, distributed data, and their latest update."))
        }
        switch stage {
        case .queued: return .init(title: NSLocalizedString("確認待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .access: return .init(title: NSLocalizedString("ファイルへのアクセス待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .acquiring: return .init(title: NSLocalizedString("ファイルを取得中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .checkingDigest: return .init(title: NSLocalizedString("内容の変更を確認中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .parsing: return .init(title: NSLocalizedString("ファイルを解析中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .validating: return .init(title: NSLocalizedString("解析結果を検証中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .saving: return .init(title: NSLocalizedString("解析結果を保存中", comment: "Status shown for local files, distributed data, and their latest update."), tone: .checking)
        case .cancelled: return .init(title: NSLocalizedString("確認を中止しました", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral)
        case .timedOut: return .init(title: NSLocalizedString("更新確認が期限切れになりました", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: NSLocalizedString("再取得できます。", comment: "Status shown for local files, distributed data, and their latest update."))
        case .recovering: return .init(title: NSLocalizedString("旧処理の終了待ち", comment: "Status shown for local files, distributed data, and their latest update."), tone: .neutral)
        case .failed: return .init(title: NSLocalizedString("更新を確認できませんでした", comment: "Status shown for local files, distributed data, and their latest update."), tone: .attention, detail: acquisitionProblem?.message)
        case .succeeded, .unchanged: return .init(title: NSLocalizedString("更新確認済み", comment: "Status shown for local files, distributed data, and their latest update."), tone: .good)
        }
    }
}

/// The one sentence shown wherever a source that can change the day is missing, so only the
/// regular timetable is shown. It keeps the reason and avoids reading as a confirmed schedule.
enum ReferenceTimetableNotice {
    enum Source { case schoolEvents, specialSchedules }

    /// The saved source could not be read.
    static func unavailable(_ source: Source) -> String {
        switch source {
        case .schoolEvents:
            NSLocalizedString("学校行事を確認できないため、通常の時間割を表示しています。", comment: "Saved School Events could not be read, so only the Regular Timetable is shown.")
        case .specialSchedules:
            NSLocalizedString("試験・返却資料を確認できないため、通常の時間割を表示しています。", comment: "Saved Exam and Exam Return documents could not be read, so only the Regular Timetable is shown.")
        }
    }

    /// The saved source is still being read.
    static func checking(_ source: Source) -> String {
        switch source {
        case .schoolEvents:
            NSLocalizedString("学校行事を確認中のため、通常の時間割を表示しています。", comment: "Saved School Events are still loading, so only the Regular Timetable is shown.")
        case .specialSchedules:
            NSLocalizedString("試験・返却資料を確認中のため、通常の時間割を表示しています。", comment: "Saved Exam and Exam Return documents are still loading, so only the Regular Timetable is shown.")
        }
    }
}

/// The device's network path as NWPathMonitor reports it (#261). It says nothing about whether a
/// service answers, and no request is sent only to find out.
enum NetworkPathState: Equatable {
    case satisfied, unsatisfied, requiresConnection
}

extension StatusPresentation {
    static func network(_ path: NetworkPathState?) -> Self {
        let detail = NSLocalizedString("端末の接続状況です。APIの応答を保証するものではありません。", comment: "Status dashboard label describing local data or service availability.")
        switch path {
        case .satisfied: return .init(title: NSLocalizedString("ネットワーク接続あり", comment: "Status dashboard label describing local data or service availability."), tone: .good, detail: detail)
        case .unsatisfied: return .init(title: NSLocalizedString("ネットワーク接続なし", comment: "Status dashboard label describing local data or service availability."), tone: .unavailable, detail: detail)
        case .requiresConnection: return .init(title: NSLocalizedString("接続の確立が必要", comment: "Network status: the path needs a connection to be established first."), tone: .attention, detail: detail)
        case nil: return .init(title: NSLocalizedString("未確認", comment: "Status dashboard label describing local data or service availability."), tone: .unknown)
        }
    }

    /// The Timetable Files screen's automatic checks (#261). A pause the user chose is not a fault.
    static func automaticFileChecks(materialsPaused: Bool, specialsPaused: Bool) -> Self {
        switch (materialsPaused, specialsPaused) {
        case (false, false): return .init(title: NSLocalizedString("有効", comment: "Automatic file checks are on for every file."), tone: .good)
        case (true, true): return .init(title: NSLocalizedString("一時停止中", comment: "Automatic file checks are paused for every file."), tone: .neutral)
        default: return .init(title: NSLocalizedString("一部一時停止中", comment: "Automatic file checks are paused for some files."), tone: .neutral)
        }
    }

    static func backgroundRefresh(_ state: BackgroundRefreshState) -> Self {
        let retry = NSLocalizedString("次にアプリを閉じたときに、もう一度予約します。", comment: "Background update status: what happens next after a failed reservation.")
        switch state {
        case .scheduled: return .init(title: NSLocalizedString("更新予約済み", comment: "Background update status."), tone: .good,
                                      detail: NSLocalizedString("実行する時刻はiPhoneが決めます。", comment: "Background update status."))
        case .disabled: return .init(title: NSLocalizedString("バックグラウンド更新が無効", comment: "Background update status."), tone: .neutral,
                                     detail: NSLocalizedString("アプリを開いている間は更新を確認します。", comment: "Background update status."))
        case .unavailable: return .init(title: NSLocalizedString("バックグラウンド更新を利用できません", comment: "Background update status."), tone: .attention,
                                        detail: NSLocalizedString("アプリを開いている間は更新を確認します。", comment: "Background update status."))
        case .notPermitted: return .init(title: NSLocalizedString("バックグラウンド更新が許可されていません", comment: "Background update status."), tone: .attention,
                                         detail: NSLocalizedString("アプリを開いている間は更新を確認します。", comment: "Background update status."))
        case .pendingLimit: return .init(title: NSLocalizedString("更新予約数の上限に達しました", comment: "Background update status."), tone: .attention, detail: retry)
        case .otherFailure: return .init(title: NSLocalizedString("更新を予約できませんでした", comment: "Background update status."), tone: .attention, detail: retry)
        case .unknown: return .init(title: NSLocalizedString("未確認", comment: "Status dashboard label describing local data or service availability."), tone: .unknown)
        }
    }
}
