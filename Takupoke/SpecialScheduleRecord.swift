import Foundation

struct SpecialScheduleRecord: Codable {
    let kind: SpecialScheduleKind
    let originalName: String
    let storedName: String
    let byteCount: Int
    let digest: String
    let acquiredAt: Date
    var analysis: SpecialScheduleAnalysis
    /// The parser which last failed to read this file again while another file was selected.
    var failedRenewalVersion: Int? = nil
}

struct SpecialScheduleSource: Codable {
    let kind: SpecialScheduleKind
    var originalName: String
    let storedName: String
    let byteCount: Int
    let digest: String
    let acquiredAt: Date
    var lastAcquiredAt: Date? = nil
    var lastCheckedAt: Date? = nil
    var failure: PDFParseError?
    var recoveryJob: RecoveryJob? = nil
    var attemptParserVersion: Int? = nil
    var acquisitionFailure: String? = nil
    var grant: SourceGrant?

    /// The saved result is from an earlier parser, and that file or the one selected after it was not read with
    /// the current parser yet. Accepted text-recognition results have their own check.
    func needsRenewal(of record: SpecialScheduleRecord) -> Bool {
        let current = SpecialScheduleAnalysis.parserVersion
        return record.analysis.version != current && record.analysis.recovery == nil &&
            (attemptParserVersion != current || (digest != record.digest && record.failedRenewalVersion != current))
    }
}

/// Shared by Home and the week view. Missing analysis is distinct from a
/// document that was never selected; retained results remain visible with notice.
struct SpecialScheduleAvailability {
    enum State: Equatable {
        case loading, loadFailed, unselected, unanalysed, previous, current
    }
    let ready: Bool
    let busy: Bool
    let failed: Bool
    let sources: [SpecialScheduleKind: SpecialScheduleSource]
    let records: [SpecialScheduleKind: SpecialScheduleRecord]
    var acquisitionAttempts: [SpecialScheduleKind: AcquisitionAttempt] = [:]

    var loadFailed: Bool { !ready && !busy && failed }
    func state(for kind: SpecialScheduleKind) -> State {
        guard ready else { return loadFailed ? .loadFailed : .loading }
        guard let source = sources[kind] else { return records[kind] == nil ? .unselected : .previous }
        guard let record = records[kind] else { return .unanalysed }
        return source.digest == record.digest && record.digest == record.analysis.sourceDigest &&
            record.analysis.version == SpecialScheduleAnalysis.parserVersion ? .current : .previous
    }
    func analysisStatus(_ kind: SpecialScheduleKind, source: SpecialScheduleSource,
                        recoveryRejected: Bool = false) -> String {
        if recoveryRejected { return "保存済み復旧結果を再検証できません" }
        if source.acquisitionFailure != nil {
            return records[kind] == nil ? "更新確認失敗" : "更新確認失敗（前回結果あり）"
        }
        if source.failure != nil {
            return records[kind] == nil
                ? "解析失敗" : "解析失敗（前回結果あり）"
        }
        guard let record = records[kind] else {
            return "未解析"
        }
        return record.digest == source.digest && record.analysis.version == SpecialScheduleAnalysis.parserVersion
            ? "解析済み" : "未解析（前回結果あり）"
    }

    func message(for kind: SpecialScheduleKind) -> String? {
        guard let notice = TimetableDaySchedule.DocumentNotice.special(self, kind: kind),
              notice.cause != .unselected else { return nil }
        return notice.message(for: kind.title)
    }
}

extension MaterialLibraryState {
    func scheduleWarning(for kind: MaterialKind, changeSchoolYear: Int?) -> String? {
        guard let notice = TimetableDaySchedule.DocumentNotice.material(self, kind: kind, changeSchoolYear: changeSchoolYear),
              notice.cause != .unselected else { return nil }
        if record(for: kind) == nil, notice.cause == .acquisitionFailure, !notice.hasPrevious, !notice.previousTargetsUnknown {
            return String.localizedStringWithFormat(NSLocalizedString("%@を取得できませんでした。ファイルを選び直してください。", comment: "A timetable document could not be fetched, and no previously saved copy is available."), kind.title)
        }
        return notice.message(for: kind.title)
    }
}

enum ScheduleLoadState: CaseIterable {
    case loading, failed, ready
    init(ready: Bool, busy: Bool, failed: Bool) {
        self = ready ? .ready : failed && !busy ? .failed : .loading
    }
}

struct HomeScheduleAvailability {
    let materials: ScheduleLoadState
    let specials: ScheduleLoadState
    let events: ScheduleLoadState
    var ready: Bool { materials == .ready }
    var loadFailed: Bool { materials == .failed }
}
