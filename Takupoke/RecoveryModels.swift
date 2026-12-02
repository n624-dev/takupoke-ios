import Foundation

enum RecoveryDocumentKind: String, Codable, Sendable { case timetable, exam, `return` }
enum RecoveryValueState: String, Codable, Sendable { case present, empty, unreadable, missing, ambiguous }
enum RecoveryInputState: String, Codable, Sendable { case complete, partial, rasterOnly }
enum RecoveryJobState: String, Codable, Sendable { case pending, preparing, awaitingModel, running, awaitingConfirmation, adopted, failed, superseded }
enum LocalProviderState: String, Codable, Sendable { case ready, notReady, disabled, unsupported, downloadRequired, insufficientMemory }

enum RecoveryModelAction: Equatable {
    case preparing, enableSystemModel, installModel, waitForLocalStorage, unavailable

    init(errors: [String], canInstall: Bool, localStorageBusy: Bool) {
        let reported = errors.compactMap(LocalProviderState.init(rawValue:))
        if reported.contains(.notReady) { self = .preparing }
        else if reported.contains(.disabled) { self = .enableSystemModel }
        else if localStorageBusy { self = .waitForLocalStorage }
        else if canInstall { self = .installModel }
        else { self = .unavailable }
    }

    var message: String {
        switch self {
        case .preparing: return NSLocalizedString("OSのAIモデルが準備中です。準備が完了してから再試行してください。", comment: "On-device AI availability and next step for PDF recovery.")
        case .enableSystemModel: return NSLocalizedString("端末の設定でApple Intelligenceを有効にしてから再確認してください。", comment: "On-device AI availability and next step for PDF recovery.")
        case .installModel: return NSLocalizedString("この資料の復旧には、提供済みの追加AIモデルを取得してください。", comment: "On-device AI availability and next step for PDF recovery.")
        case .waitForLocalStorage: return NSLocalizedString("保存済みAIモデルを確認しています。完了してから再確認してください。", comment: "On-device AI availability and next step for PDF recovery.")
        case .unavailable: return NSLocalizedString("この端末で利用できる復旧用AIモデルはありません。元のPDFは確認できます。", comment: "On-device AI availability and next step for PDF recovery.")
        }
    }
}
struct RecoveryBox: Codable, Equatable, Sendable {
    var x: Double; var y: Double; var width: Double; var height: Double
    var valid: Bool { [x, y, width, height, x + width, y + height].allSatisfy(\.isFinite) && x >= 0 && y >= 0 && width > 0 && height > 0 }
    func contains(_ other: Self) -> Bool { valid && other.valid && other.x >= x && other.y >= y && other.x + other.width <= x + width && other.y + other.height <= y + height }
}
struct RecoverySource: Codable, Equatable, Sendable { var id: String; var cellId: String; var page: Int; var text: String; var box: RecoveryBox; var fromOcr = false; var sourceLine: Int? = nil; var sourceOrder: Int? = nil; var nativeConfidence: Double? = nil }
struct RecoveryField: Codable, Equatable, Sendable { var state: RecoveryValueState; var value: String; var evidence: [String] }
struct RecoverySlot: Codable, Hashable, Sendable { var className: String; var day: String; var period: Int }
enum RecoveryHeaderAxis: String, Codable, Sendable { case above, left }
struct RecoveryHeaderRegion: Codable, Equatable, Sendable { var page: Int; var box: RecoveryBox; var axis: RecoveryHeaderAxis }
struct RecoveryClockBinding: Codable, Equatable, Sendable {
    var page: Int; var box: RecoveryBox; var day: String; var spanStart: Int; var spanEnd: Int
    var dayHeaderIds: [String]; var dayRegion: RecoveryHeaderRegion?
    var periodHeaderIds: [String]; var periodRegion: RecoveryHeaderRegion
    var commonScope: Bool = false
    var derivedSpan: Bool = false
}
struct RecoveryLessonBinding: Codable, Equatable, Sendable { var subject: [String]; var teacher: [String]; var room: [String] }
enum RecoveryBindingMode: String, Codable, Sendable { case fixed, roleProposal }
enum RecoveryRole: String, Codable, CaseIterable, Sendable { case subject, teacher, room
    var labels: [String] { switch self { case .subject: return ["科目", "科目名", "授業", "授業名", "授業科目"]; case .teacher: return ["教員", "教員名", "教師", "教師名", "担当", "担当者", "担当教員"]; case .room: return ["教室", "教室名", "授業教室", "場所", "会場"] } }
}
extension RecoveryRole {
    static func hasLabelPrefix(_ value: String) -> Bool {
        let compact = value.filter { !$0.isWhitespace }.replacingOccurrences(of:"･",with:"・")
        return compact.components(separatedBy:"・").contains { part in
            allCases.flatMap(\.labels).contains { part.hasPrefix($0+":") || part.hasPrefix($0+"：") }
        }
    }
}
enum RecoveryRoleProof: String, Codable, Sendable { case inlineLabel, columnHeader }
struct RecoveryRoleScope: Codable, Equatable, Sendable {
    var lessonIndex: Int; var role: RecoveryRole; var page: Int; var box: RecoveryBox
    var labelSourceIds: [String]; var labelRegion: RecoveryHeaderRegion; var proof: RecoveryRoleProof
    var emptyVerified: Bool
}
struct RecoveryAnnotation: Codable, Equatable, Sendable {
    var page: Int; var box: RecoveryBox; var sourceIds: [String]
    /// A region outside the independently bounded table; never an ignored body cell.
    var tableBox: RecoveryBox
}
/// App-owned proof of the existing normal-timetable subject/teacher/room row
/// convention. This is acquisition data, never a model's declaration.
struct RecoveryOrderedRowPiece: Codable, Equatable, Sendable {
    var text: String; var box: RecoveryBox; var sourceLine: Int?; var sourceOrder: Int?
}
struct RecoveryOrderedRowProof: Codable, Equatable, Sendable {
    var version: Int
    var sourceIds: [String]
    var rows: [[RecoveryOrderedRowPiece]]
    static func singleRow(_ pieces: [RecoveryOrderedRowPiece], source: RecoverySource? = nil) -> Bool {
        guard !pieces.isEmpty, pieces.count <= 256, pieces.allSatisfy({ $0.text.count == 1 && $0.box.valid && ($0.sourceLine ?? -1) >= 0 && ($0.sourceOrder ?? -1) >= 0 }),
              Set(pieces.compactMap(\.sourceLine)).count == 1,
              zip(pieces,pieces.dropFirst()).allSatisfy({ $0.sourceOrder! < $1.sourceOrder! && $0.box.x+$0.box.width <= $1.box.x+0.1 }) else { return false }
        let ink = pieces.filter { !$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
        guard !ink.isEmpty, zip(ink,ink.dropFirst()).allSatisfy({ $1.box.x-$0.box.x-$0.box.width <= max($0.box.height,$1.box.height)*1.5 }) else { return false }
        guard let source else { return true }
        let left=pieces.map(\.box.x).min()!, top=pieces.map(\.box.y).min()!
        let right=pieces.map { $0.box.x+$0.box.width }.max()!, bottom=pieces.map { $0.box.y+$0.box.height }.max()!
        return pieces.map(\.text).joined() == source.text && source.sourceLine == pieces[0].sourceLine && source.sourceOrder == pieces[0].sourceOrder &&
            source.box == RecoveryBox(x:left,y:top,width:right-left,height:bottom-top)
    }
}
struct RecoveryCell: Codable, Equatable, Sendable {
    var id: String; var page: Int; var box: RecoveryBox; var inputState: RecoveryInputState; var slots: [RecoverySlot]
    var sourceIds: [String]; var blankFields: [String]; var confirmedEmpty = false; var parallelCount = 1
    var classHeaderIds: [String] = []; var dayHeaderIds: [String] = []; var periodHeaderIds: [String] = []
    var lessonBindings: [RecoveryLessonBinding] = []
    var classRegion: RecoveryHeaderRegion? = nil; var dayRegion: RecoveryHeaderRegion? = nil
    var periodRegions: [String: RecoveryHeaderRegion] = [:]
    var bindingMode: RecoveryBindingMode = .fixed
    var roleScopes: [RecoveryRoleScope] = []
    var parallelSeparators: [String:String] = [:]
    var orderedRowProof: RecoveryOrderedRowProof? = nil
}
/// App-generated acquisition proof; never part of a model response schema.
struct RecoveryOCRCoveragePage: Codable, Equatable, Sendable {
    var page: Int; var width: Int; var height: Int; var grayscaleSHA256: String
}
struct RecoveryOCRCoverageProof: Codable, Equatable, Sendable {
    static let currentVersion = 2
    var version: Int; var pages: [RecoveryOCRCoveragePage]
}
struct RecoveryDocument: Codable, Equatable, Sendable {
    var pdfHash: String; var kind: RecoveryDocumentKind; var schoolYear: Int; var term: String?
    var classes: [String]; var days: [String]; var requiredSlots: [RecoverySlot]; var cells: [RecoveryCell]
    var sources: [RecoverySource]; var complete: Bool; var yearEvidence: [String]; var termEvidence: [String]
    var dayEvidence: [String: [String]]; var classEvidence: [String: [String]]; var periodEvidence: [String: [String]]
    var times: [String: String]; var timeEvidence: [String]; var normalTimeNoteEvidence: [String]
    var clockEvidence: [String: [String]] = [:]
    var spanTimes: [String: String] = [:]
    /// Complete chart-backed ranges, independent of physical multi-slot cells.
    /// Nil preserves the signed bytes of legacy recovery documents.
    var explicitSpanTimeKeys: [String]? = nil
    var clockBindings: [String: RecoveryClockBinding] = [:]
    var clockReplicas: [String: [RecoveryClockBinding]] = [:]
    var annotations: [RecoveryAnnotation] = []
    var commonClockEvidence: [String] = []
    var commonClockRegions: [String: RecoveryHeaderRegion] = [:]
    var structureMetadata: RecoveryMetadata? = nil
    var ocrCoverageProof: RecoveryOCRCoverageProof? = nil
    var nativeCapture: RecoveryOCRAcquisitionDraft? = nil
    /// Sources created from indivisible OCR lines require their native receipt.
    /// Nil keeps historical vector/character-mapped document bytes unchanged.
    var ocrLineAtomSourceIds: [String]? = nil
}
struct RecoveryLesson: Codable, Equatable, Sendable {
    var subject: RecoveryField; var teacher: RecoveryField; var room: RecoveryField
    var dateEvidence: [String]; var periodEvidence: [String]
}
struct RecoveredCell: Codable, Equatable, Sendable { var cellId: String; var state: RecoveryValueState; var lessons: [RecoveryLesson] }
struct RecoveryMetadata: Codable, Equatable, Sendable {
    var provider: String; var modelId: String; var modelVersion: String; var runtimeVersion: String; var promptVersion: String
    var recoverySchemaVersion: Int; var validatorVersion: Int; var osVersion: String; var recoveryVersion = "2"
}
struct RecoveryResult: Codable, Equatable, Sendable {
    var pdfHash: String; var kind: RecoveryDocumentKind; var schoolYear: Int; var term: String?
    var cells: [RecoveredCell]; var metadata: RecoveryMetadata
    var humanCorrections: [RecoveryHumanCorrection]? = nil
}
struct RecoveryJob: Codable, Equatable, Sendable {
    var pdfHash: String; var kind: RecoveryDocumentKind; var state: RecoveryJobState; var createdAt: Date; var resultHash: String? = nil
}
struct RecoveryAcceptance: Codable, Equatable, Sendable {
    var pdfHash: String; var resultHash: String; var scopeHash: String; var metadata: RecoveryMetadata; var acceptedAt: Date
}
struct RecoveryAdopted: Codable, Equatable, Sendable {
    var document: RecoveryDocument; var result: RecoveryResult; var acceptance: RecoveryAcceptance
    var previousAcceptance: RecoveryAcceptance? = nil
}
struct RecoveryPreview: Identifiable, Sendable {
    var id = UUID(); var document: RecoveryDocument; var result: RecoveryResult
    var source: RecoverySelectedSource
}
struct RecoverySelectedSource: Sendable {
    var kind: RecoveryDocumentKind; var url: URL; var digest: String; var originalName: String
    var storedName: String; var period: SchoolDataPeriod; var captured: [RecoveryReadPage] = []
}
struct RecoveryValidation: Equatable { var errors: [String]; var canAdopt: Bool { errors.isEmpty } }

enum RecoveryPolicy {
    static func providers(os: String, majorVersion: Int = 0) -> [String] {
        switch os {
        case "ios": return majorVersion >= 27 ? ["systemLanguageModel", "coreAI", "llamaCpp"] : ["systemLanguageModel", "llamaCpp"]
        case "android": return ["liteRtLm"]
        case "windows": return ["windowsLanguageModel", "foundryLocal"]
        default: return []
        }
    }
    static func eligible(_ failure: PDFParseError) -> Bool {
        // The 239 reader reports unavailable text/grid as unreadable. Only
        // these sites may enter opt-in acquisition; opening/size failures may not.
        // Eligibility is not proof: certified acquisition rechecks the PDF limits.
        if failure.code == .unreadable {
            return failure.branch == .b420 || failure.branch == .b408
        }
        guard failure.code == .unsupported || failure.code == .ambiguous else { return false }
        return failure.stage != .duplicateClass && failure.stage != .eventColumns && failure.stage != .monthHeading
    }
    static func mayRecover(digest: String, kind: RecoveryDocumentKind, parserVersion: Int,
                           attemptDigest: String?, attemptVersion: Int?, failure: PDFParseError?, job: RecoveryJob?) -> Bool {
        attemptDigest == digest && attemptVersion == parserVersion && failure.map(eligible) == true &&
            job?.pdfHash == digest && job?.kind == kind
    }
    static func mayTryNext(_ state: LocalProviderState) -> Bool { state == .unsupported || state == .insufficientMemory }
}

/// Ephemeral reader output. Never persisted as a complete RecoveryDocument after a reader error.
struct RecoveryReadPage: Sendable { var page: Int; var state: RecoveryInputState; var layout: PDFPageLayout? }
final class RecoveryReadCapture {
    private(set) var pages: [RecoveryReadPage] = []
    private(set) var readerCompleted = false
    var complete: Bool { readerCompleted && !pages.isEmpty && pages.allSatisfy { $0.state == .complete } }
    func reset() { pages = []; readerCompleted = false }
    func begin(pageCount: Int) { guard (1...12).contains(pageCount) else { reset(); return }; pages = (1...pageCount).map { RecoveryReadPage(page: $0, state: .rasterOnly, layout: nil) }; readerCompleted = false }
    func record(page: Int, state: RecoveryInputState, layout: PDFPageLayout) { guard pages.indices.contains(page - 1) else { return }; pages[page - 1] = RecoveryReadPage(page: page, state: state, layout: layout) }
    func finish() { readerCompleted = true }
}

// Recovery documents were not yet adopted in schema 1. Decode the old internal
// fixtures as fixed bindings; schema/version validation still gates adoption.
extension RecoveryCell {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), page: try c.decode(Int.self, forKey: .page), box: try c.decode(RecoveryBox.self, forKey: .box), inputState: try c.decode(RecoveryInputState.self, forKey: .inputState), slots: try c.decode([RecoverySlot].self, forKey: .slots), sourceIds: try c.decode([String].self, forKey: .sourceIds), blankFields: try c.decode([String].self, forKey: .blankFields), confirmedEmpty: try c.decodeIfPresent(Bool.self, forKey: .confirmedEmpty) ?? false, parallelCount: try c.decodeIfPresent(Int.self, forKey: .parallelCount) ?? 1,
            classHeaderIds: try c.decodeIfPresent([String].self, forKey: .classHeaderIds) ?? [], dayHeaderIds: try c.decodeIfPresent([String].self, forKey: .dayHeaderIds) ?? [], periodHeaderIds: try c.decodeIfPresent([String].self, forKey: .periodHeaderIds) ?? [], lessonBindings: try c.decodeIfPresent([RecoveryLessonBinding].self, forKey: .lessonBindings) ?? [], classRegion: try c.decodeIfPresent(RecoveryHeaderRegion.self, forKey: .classRegion), dayRegion: try c.decodeIfPresent(RecoveryHeaderRegion.self, forKey: .dayRegion), periodRegions: try c.decodeIfPresent([String: RecoveryHeaderRegion].self, forKey: .periodRegions) ?? [:], bindingMode: try c.decodeIfPresent(RecoveryBindingMode.self, forKey: .bindingMode) ?? .fixed, roleScopes: try c.decodeIfPresent([RecoveryRoleScope].self, forKey: .roleScopes) ?? [], parallelSeparators: try c.decodeIfPresent([String:String].self, forKey: .parallelSeparators) ?? [:],orderedRowProof:try c.decodeIfPresent(RecoveryOrderedRowProof.self,forKey:.orderedRowProof))
    }
}
extension RecoveryDocument {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(pdfHash: try c.decode(String.self, forKey: .pdfHash), kind: try c.decode(RecoveryDocumentKind.self, forKey: .kind), schoolYear: try c.decode(Int.self, forKey: .schoolYear), term: try c.decodeIfPresent(String.self, forKey: .term), classes: try c.decode([String].self, forKey: .classes), days: try c.decode([String].self, forKey: .days), requiredSlots: try c.decode([RecoverySlot].self, forKey: .requiredSlots), cells: try c.decode([RecoveryCell].self, forKey: .cells), sources: try c.decode([RecoverySource].self, forKey: .sources), complete: try c.decode(Bool.self, forKey: .complete), yearEvidence: try c.decode([String].self, forKey: .yearEvidence), termEvidence: try c.decode([String].self, forKey: .termEvidence), dayEvidence: try c.decode([String: [String]].self, forKey: .dayEvidence), classEvidence: try c.decode([String: [String]].self, forKey: .classEvidence), periodEvidence: try c.decode([String: [String]].self, forKey: .periodEvidence), times: try c.decode([String: String].self, forKey: .times), timeEvidence: try c.decode([String].self, forKey: .timeEvidence), normalTimeNoteEvidence: try c.decode([String].self, forKey: .normalTimeNoteEvidence), clockEvidence: try c.decodeIfPresent([String: [String]].self, forKey: .clockEvidence) ?? [:], spanTimes: try c.decodeIfPresent([String: String].self, forKey: .spanTimes) ?? [:], clockBindings: try c.decodeIfPresent([String: RecoveryClockBinding].self, forKey: .clockBindings) ?? [:], clockReplicas: try c.decodeIfPresent([String: [RecoveryClockBinding]].self, forKey: .clockReplicas) ?? [:], annotations: try c.decodeIfPresent([RecoveryAnnotation].self, forKey: .annotations) ?? [], commonClockEvidence: try c.decodeIfPresent([String].self, forKey: .commonClockEvidence) ?? [], commonClockRegions: try c.decodeIfPresent([String: RecoveryHeaderRegion].self, forKey: .commonClockRegions) ?? [:], structureMetadata:try c.decodeIfPresent(RecoveryMetadata.self,forKey:.structureMetadata), ocrCoverageProof:try c.decodeIfPresent(RecoveryOCRCoverageProof.self,forKey:.ocrCoverageProof), nativeCapture:try c.decodeIfPresent(RecoveryOCRAcquisitionDraft.self,forKey:.nativeCapture),ocrLineAtomSourceIds:try c.decodeIfPresent([String].self,forKey:.ocrLineAtomSourceIds))
        explicitSpanTimeKeys = try c.decodeIfPresent([String].self, forKey: .explicitSpanTimeKeys)
    }
}

extension RecoveryClockBinding {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(page: try c.decode(Int.self, forKey: .page), box: try c.decode(RecoveryBox.self, forKey: .box), day: try c.decode(String.self, forKey: .day), spanStart: try c.decode(Int.self, forKey: .spanStart), spanEnd: try c.decode(Int.self, forKey: .spanEnd), dayHeaderIds: try c.decode([String].self, forKey: .dayHeaderIds), dayRegion: try c.decodeIfPresent(RecoveryHeaderRegion.self, forKey: .dayRegion), periodHeaderIds: try c.decode([String].self, forKey: .periodHeaderIds), periodRegion: try c.decode(RecoveryHeaderRegion.self, forKey: .periodRegion), commonScope: try c.decodeIfPresent(Bool.self, forKey: .commonScope) ?? false, derivedSpan: try c.decodeIfPresent(Bool.self, forKey: .derivedSpan) ?? false)
    }
}

final class RecoverySourceCapture { var source: RecoverySelectedSource? }

enum RecoveryAdoptionResult { case saved, retryableFailure, invalidated }

/// Records a storage error on the import worker for the completion handler.
final class RecoverySaveAttempt {
    private var failed = false

    func persist(_ body: () throws -> Void) throws {
        do { try body() }
        catch { failed = true; throw error }
    }

    func result(saved: Bool) -> RecoveryAdoptionResult {
        if saved { return .saved }
        return failed ? .retryableFailure : .invalidated
    }
}

/// Canonical comparison also used by the dependency-free persistence checks.
extension JSONEncoder {
    static func sortedRecoveryEncoding<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }
}

/// Strict parsing stays available; every OCR/AI recovery operation requires opt-in.
enum LocalAIFeaturePolicy {
    static let storageKey = "useAiFeatures"
    static let changed = Notification.Name("TakupokeLocalAIFeatureChanged")
    private static let lock = NSLock()
    private static var generation: UInt64 = 0
    static var enabled: Bool { UserDefaults.standard.bool(forKey: storageKey) }
    static func capture() -> UInt64 { lock.lock(); defer { lock.unlock() }; return generation }
    static func setEnabled(_ value: Bool) {
        lock.lock(); generation &+= 1; UserDefaults.standard.set(value, forKey: storageKey); lock.unlock()
        NotificationCenter.default.post(name: changed, object: nil)
    }
    static func check(_ ticket: UInt64, requireEnabled: Bool = true) throws {
        lock.lock(); defer { lock.unlock() }
        guard ticket == generation, !requireEnabled || enabled else { throw CancellationError() }
    }
    static func usesAI(_ document: RecoveryDocument, _ result: RecoveryResult) -> Bool {
        result.metadata.provider != "rule" || document.structureMetadata.map { $0.provider != "rule" } == true
    }
}
