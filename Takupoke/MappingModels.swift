import Foundation

enum MappingRevisionResult: Equatable, Sendable {
    case unchanged
    case available(String)

    static func isValidRevision(_ value: String) -> Bool {
        value.range(of: "^[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil
    }
}

/// Each observation belongs to the exact installation inspected by the request.
struct DistributedRevisionConfirmation: Codable, Equatable {
    struct Installation: Codable, Equatable {
        let revision: String?
        let acquiredAt: Date
    }

    struct Observation: Codable, Equatable {
        let revision: String
        let checkedAt: Date
    }

    enum Outcome: String, Codable {
        case unchanged, updateAvailable, adopted, failed
    }

    let installation: Installation
    private(set) var lastSuccess: Observation?
    private(set) var lastAttemptAt: Date
    private(set) var outcome: Outcome

    var hasNewerRevision: Bool {
        guard let lastSuccess else { return false }
        return lastSuccess.revision != installation.revision
    }

    init(installation: Installation, result: MappingRevisionResult, at time: Date) {
        self.installation = installation
        self.lastAttemptAt = time
        switch result {
        case .unchanged:
            self.lastSuccess = installation.revision.map { .init(revision: $0, checkedAt: time) }
            self.outcome = .unchanged
        case .available(let revision):
            self.lastSuccess = .init(revision: revision, checkedAt: time)
            self.outcome = .updateAvailable
        }
    }

    init(adopted installation: Installation, at time: Date) {
        self.installation = installation
        self.lastAttemptAt = time
        self.outcome = .adopted
    }

    init(failed installation: Installation, previous: Self?, at time: Date) {
        self.installation = installation
        self.lastAttemptAt = time
        self.lastSuccess = previous?.installation == installation ? previous?.lastSuccess : nil
        self.outcome = .failed
    }

    static func load(beside dataFile: URL, installation: Installation) -> Self? {
        let url = confirmationURL(beside: dataFile)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 4096,
              let data = try? Data(contentsOf: url), data.count <= 4096,
              let record = try? JSONDecoder().decode(Self.self, from: data),
              record.installation == installation, record.isValid else { return nil }
        return record
    }

    func save(beside dataFile: URL?) {
        guard isValid, let dataFile, let data = try? JSONEncoder().encode(self) else { return }
        let url = Self.confirmationURL(beside: dataFile)
        #if os(iOS)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try? data.write(to: url, options: .atomic)
        #endif
    }

    private static func confirmationURL(beside dataFile: URL) -> URL {
        dataFile.appendingPathExtension("revision-check.json")
    }

    private var isValid: Bool {
        guard installation.revision.map(MappingRevisionResult.isValidRevision) ?? true,
              lastSuccess.map({ MappingRevisionResult.isValidRevision($0.revision) }) ?? true else { return false }
        switch outcome {
        case .unchanged:
            return lastSuccess?.revision != nil && lastSuccess?.revision == installation.revision
        case .updateAvailable:
            return lastSuccess?.revision != nil && lastSuccess?.revision != installation.revision
        case .adopted:
            return installation.revision != nil && lastSuccess == nil
        case .failed:
            return true
        }
    }
}

enum MappingError: Error, LocalizedError {
    case invalidPackage, invalidResponse, authentication, unavailable, storage, changedDuringDownload
    case authenticationTimedOut, authenticationNetwork

    var authenticationFailureDescription: String? {
        switch self {
        case .authentication: return NSLocalizedString("認証を完了できませんでした。", comment: "User-facing name mappings or authentication error.")
        case .authenticationTimedOut: return NSLocalizedString("認証の待ち時間を超えました。", comment: "User-facing name mappings or authentication error.")
        case .authenticationNetwork: return NSLocalizedString("認証サービスに接続できませんでした。", comment: "User-facing name mappings or authentication error.")
        default: return nil
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidPackage: return NSLocalizedString("名称データの形式または整合性を確認できませんでした。", comment: "User-facing name mappings or authentication error.")
        case .invalidResponse: return NSLocalizedString("名称データの配信応答を確認できませんでした。", comment: "User-facing name mappings or authentication error.")
        case .authentication, .authenticationTimedOut, .authenticationNetwork: return authenticationFailureDescription
        case .unavailable: return NSLocalizedString("名称データを取得できませんでした。", comment: "User-facing name mappings or authentication error.")
        case .storage: return NSLocalizedString("名称データを保存できませんでした。", comment: "User-facing name mappings or authentication error.")
        case .changedDuringDownload: return NSLocalizedString("取得中に名称データが更新されました。もう一度お試しください。", comment: "User-facing name mappings or authentication error.")
        }
    }
}

struct MappingRule: Codable, Equatable {
    let alias: String
    let fullName: String
    let classes: [String]?
    let internationalStudent: Bool?
}

struct TeacherContextRule: Codable, Equatable {
    let alias: String
    let fullName: String
    let subject: String
    let className: String
    let schoolYear: Int
}

struct ChangePresentation: Equatable {
    let before: TimetableLessonNames
    let after: TimetableLessonNames

    static func source(_ change: ScheduleChange) -> Self {
        let before = TimetableLessonNames(subject: change.before_subject)
        guard change.isRoomChange else {
            return Self(before: before, after: TimetableLessonNames(subject: change.after_subject,
                                                                   teacher: change.teacher, room: change.room))
        }
        // Without name data a single parenthesis is the room (#258).
        let parsed = MappingRules.empty.separatingRoomChange(change.after_subject)
        return Self(before: before, after: TimetableLessonNames(subject: parsed.subject,
            teacher: change.teacher.isEmpty ? parsed.teacher : change.teacher,
            room: change.room.isEmpty ? parsed.room : change.room))
    }
}

struct SavedMapping: Codable, Equatable {
    let revision: String
    let version: String
    let schemaVersion: Int
    let archiveETag: String
    let archiveSHA256: String
    let publishedAt: String
    let fetchedAt: Date
    let rules: MappingRules
}

/// A candidate belongs to one period of the selected row, even when that row
/// also changes a nonadjacent period.
struct ChangeBaseCandidate: Equatable {
    enum Source: Equatable {
        case regular, exam, examReturn

        var title: String {
            switch self {
            case .regular: return NSLocalizedString("通常時間割", comment: "Regular timetable used as evidence for a change.")
            case .exam: return NSLocalizedString("試験時間割", comment: "Exam timetable used as evidence for a change.")
            case .examReturn: return NSLocalizedString("試験返却時間割", comment: "Exam return timetable used as evidence for a change.")
            }
        }
    }

    let names: TimetableLessonNames
    let source: Source
}

struct ChangeComparison {
    enum Field: String, CaseIterable {
        case subject = "科目", teacher = "教員", room = "教室"

        var title: String {
            switch self {
            case .subject: return NSLocalizedString("科目", comment: "Field name in a timetable change.")
            case .teacher: return NSLocalizedString("教員", comment: "Field name in a timetable change.")
            case .room: return NSLocalizedString("教室", comment: "Field name in a timetable change.")
            }
        }

        func value(_ names: TimetableLessonNames) -> String {
            switch self {
            case .subject: return names.detailSubject
            case .teacher: return names.detailTeacher
            case .room: return names.detailRoom
            }
        }
    }
    struct Pair: Equatable {
        let field: Field
        let before: String
        let after: String
        let source: ChangeBaseCandidate.Source?
        var changed: Bool { !before.isEmpty && !after.isEmpty && before != after }
    }
    struct Group: Equatable {
        var periods: [Int]
        let pairs: [Pair]
        let unresolved: [ChangeBaseCandidate]
    }

    let change: ScheduleChange
    let groups: [Group]

    init(change: ScheduleChange, names: ChangePresentation, candidates: [Int: [ChangeBaseCandidate]]) {
        self.change = change
        var result: [Group] = []
        let periods = change.detailPeriods ?? []
        for period in periods.isEmpty ? [0] : periods {
            let available = candidates[period] ?? []
            let compatible = available.filter { base in
                Field.allCases.allSatisfy { field in
                    let explicit = field.value(names.before), candidate = field.value(base.names)
                    return explicit.isEmpty || candidate.isEmpty || explicit == candidate
                }
            }
            let original = compatible.count == 1 ? compatible.first : nil
            let pairs = Field.allCases.map { field in
                let printed = field.value(names.before)
                let infer = printed.isEmpty ? original : nil
                let before = infer.map { field.value($0.names) } ?? printed
                // A room change keeps the lesson's subject and teacher (#258).
                let written = field.value(names.after)
                let after = change.isRoomChange && field != .room && written.isEmpty ? before : written
                return Pair(field: field, before: before, after: after,
                            source: before.isEmpty ? nil : infer?.source)
            }
            let unresolved = original == nil ? available : []
            if let index = result.firstIndex(where: { $0.pairs == pairs && $0.unresolved == unresolved }) {
                result[index].periods.append(period)
            } else {
                result.append(Group(periods: period == 0 ? [] : [period], pairs: pairs, unresolved: unresolved))
            }
        }
        groups = result
    }

    /// The workbook's kind (#258); a 「-」 row has no kind name.
    var heading: String {
        switch change.kind {
        case .unclassified: return NSLocalizedString("授業・行事", comment: "Heading of a timetable change row without a classification.")
        default: return TimetableDisplayText.changeKind(change)
        }
    }

    /// One piece of a list row; `emphasized` marks what the row is about (the lesson after a change, the new room).
    struct Part: Equatable {
        let text: String
        var emphasized = false
    }

    private func value(_ field: Field, after: Bool) -> String {
        var seen = Set<String>()
        return groups.compactMap { $0.pairs.first { $0.field == field } }
            .map { after ? $0.after : $0.before }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .joined(separator: JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? " · " : "　")
    }

    /// The list row by kind (#258): 休講 = the cancelled lesson, 補講 = the lesson held, 変更 = the lesson
    /// after the change (and before it when known), 教室変更 = the lesson and its new room, 「-」 = the name only.
    var summaryParts: [Part] {
        let kind = TimetableDisplayText.changeKind(change)
        let label = kind.isEmpty ? [] : [Part(text: kind)]
        switch change.kind {
        case .cancellation:
            let subject = value(.subject, after: false)
            return label + (subject.isEmpty ? [] : [Part(text: subject)])
        case .makeup:
            let subject = value(.subject, after: true)
            return label + (subject.isEmpty ? [] : [Part(text: subject)])
        case .roomChange:
            let subject = value(.subject, after: true)
            let room = value(.room, after: true)
            return label + (subject.isEmpty ? [] : [Part(text: subject)])
                + (room.isEmpty ? [] : [Part(text: String(format: NSLocalizedString("教室：%@", comment: "The room a lesson moves to, in the timetable changes list."), room), emphasized: true)])
        case .unclassified:
            let name = value(.subject, after: true)
            let fallback = value(.subject, after: false)
            let text = !name.isEmpty ? name : !fallback.isEmpty ? fallback : change.after_subject.isEmpty ? change.before_subject : change.after_subject
            return text.isEmpty ? [Part(text: heading)] : [Part(text: text)]
        case .change:
            let before = value(.subject, after: false)
            let after = value(.subject, after: true)
            if !after.isEmpty && !before.isEmpty && before != after {
                return label + [Part(text: String(format: NSLocalizedString("%@ →", comment: "The lesson before a change, followed by the lesson after it."), before)),
                                Part(text: after, emphasized: true)]
            }
            if !after.isEmpty { return label + [Part(text: after, emphasized: true)] }
            if !before.isEmpty { return label + [Part(text: before)] }
            return label
        }
    }

    var summary: String {
        summaryParts.map(\.text).joined(separator: Self.separator)
    }

    static var separator: String { JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? " " : "　"
    }
}
