import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

extension Sequence where Element == UInt8 {
    /// Lowercase hexadecimal. String(format:) took most of the time when every changed row was hashed at launch.
    var hexadecimal: String {
        var text = [UInt8]()
        text.reserveCapacity(underestimatedCount * 2)
        for byte in self {
            for digit in [byte >> 4, byte & 15] { text.append(digit < 10 ? 48 + digit : 87 + digit) }
        }
        return String(decoding: text, as: UTF8.self)
    }
}

struct ScheduleUpdateNotice: Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case changes, exam, examReturn
        var identifier: String { "takupoke." + rawValue }
        /// The key and the identifier of the notice about an updated file that could not be read completely.
        var unreadableKey: String { "unreadable." + rawValue }
        var unreadableIdentifier: String { "takupoke." + unreadableKey }
        var identifiers: [String] { [identifier, unreadableIdentifier] }
    }

    enum Edition: Equatable { case same, replaced, unavailable }

    let kind: Kind
    let revision: String?
    let documentRevision: String?
    let classRevision: String?
    let days: [SchoolDate]

    init?(identifier: String, revision: String?, documentRevision: String? = nil,
          classRevision: String? = nil, days: [String] = []) {
        guard let kind = Kind.allCases.first(where: { $0.identifiers.contains(identifier) }) else { return nil }
        self.kind = kind
        self.revision = Self.verifiedRevision(revision)
        self.documentRevision = Self.verifiedRevision(documentRevision)
        self.classRevision = Self.verifiedRevision(classRevision)
        self.days = Array(Set(days.prefix(366).compactMap(SchoolDate.init(iso8601:)))).sorted()
    }

    static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).hexadecimal
    }

    static func selectedClassesRevision(_ classes: Set<String>, international: Bool = false,
                                        mappingRevision: String = "no-mapping") -> String {
        digest((classes.sorted() + [String(international), mappingRevision]).joined(separator: "|"))
    }

    func date(today: SchoolDate, upcoming: Set<SchoolDate>, edition: Edition,
              selectedClasses: Set<String>, allowsRememberedDates: Bool, international: Bool = false,
              mappingRevision: String = "no-mapping") -> SchoolDate? {
        if edition == .same, allowsRememberedDates,
           classRevision == Self.selectedClassesRevision(selectedClasses, international: international, mappingRevision: mappingRevision),
           let date = days.first(where: { $0 >= today }) { return date }
        return upcoming.filter { $0 >= today }.min()
    }

    func edition(currentRevision: String?) -> Edition {
        let expected = kind == .changes ? documentRevision : revision
        guard let expected, let current = Self.verifiedRevision(currentRevision) else { return .unavailable }
        return expected == current ? .same : .replaced
    }

    private static func verifiedRevision(_ value: String?) -> String? {
        guard let value, value.utf8.count == 64,
              value.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return value
    }
}

/// Fingerprints contain no subject, teacher, room, file name or original text.
/// Keeping all classes as a baseline prevents class selection from becoming a
/// false data update. Filtering is performed only when comparing snapshots.
struct ScheduleNotificationSnapshot: Codable, Equatable {
    enum ReadError: Error, Equatable { case malformedJSON, invalidStructure, unsupportedFormat }
    private static let currentFormat = 1
    struct Change: Codable, Hashable {
        let date: String
        let className: String
        var period: String
        var fingerprint: String
        var expansionID: String? = nil
        var legacyFingerprint: String? = nil
        var repeatedSourceRow: Bool? = nil
        var periodIndependentFingerprint: String? = nil
        var projectedPeriod: Bool? = nil

        // Presentation metadata is absent from older baselines.
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.slot == rhs.slot && lhs.fingerprint == rhs.fingerprint
        }
        func hash(into hasher: inout Hasher) {
            hasher.combine(slot)
            hasher.combine(fingerprint)
        }
        fileprivate var slot: Slot { .init(date:date,className:className,period:period) }

        fileprivate func projecting(period: String) -> Self {
            var part = self
            part.period = period
            part.projectedPeriod = true
            return part
        }

        fileprivate func comparingInWiderPeriod(_ period: String) -> Self {
            var part = projecting(period: period)
            // Make the restored periods one update in the current slot.
            part.fingerprint = ScheduleUpdateNotice.digest(fingerprint + "/period/" + self.period)
            return part
        }

        static func from(_ row: ScheduleChange) -> Self {
            // Keep the saved identity for notations that gained display support.
            let period = ScheduleChange.notificationPeriod(row.period)
            var fields = [row.change_date, row.displayClassName, period,
                          row.before_subject, row.after_subject, row.teacher, row.room, row.note]
            let legacy = row.note.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines)
            let oldKind = legacy == "休講" || legacy == "補講" ? legacy : "変更"
            if row.cardKindLabel != oldKind { fields.append(row.cardKindLabel) }
            func digest(_ values: [String]) -> String {
                let data = (try? JSONEncoder().encode(values)) ?? Data()
                return SHA256.hash(data: data).hexadecimal
            }
            let legacyFingerprint = row.hasMultipleTargets || row.notificationOccurrence != nil ? digest(fields) : nil
            var expansionID: String?
            if let occurrence = row.notificationOccurrence { fields.append("occurrence/" + String(occurrence)) }
            var content = fields
            content.remove(at: 2)
            if row.hasMultipleTargets {
                var groupFields = fields
                groupFields.remove(at: 1)
                groupFields += row.sourceClasses.sorted()
                let groupID = digest(groupFields)
                expansionID = groupID
                fields.append(groupID)
                content += row.sourceClasses.sorted()
            }
            return Self(date: row.change_date, className: row.displayClassName, period: period, fingerprint: digest(fields),
                        expansionID: expansionID, legacyFingerprint: legacyFingerprint,
                        repeatedSourceRow: row.notificationOccurrence == nil ? nil : true,
                        periodIndependentFingerprint: digest(content))
        }
    }
    struct ChangeTarget: Codable, Hashable {
        let date: String
        let className: String
        var period: String
        var expectedFingerprints: [String]
        var expansionIDs: [String]? = nil
        var priorDeliveryFingerprints: [String]? = nil
        var priorDeliveryPeriod: String? = nil
        var visibilityEvidence: VisibilityEvidence? = nil
        var earlierNoticeRevisions: [String]? = nil
        /// The rows a withdrawal removed. Without them every withdrawal in one slot would be the same notice.
        var removedFingerprints: [String]? = nil
        var key: String { [date,className,period].joined(separator: "|") }
        fileprivate var slot: Slot { .init(date:date,className:className,period:period) }
        fileprivate var deliveryTarget: Self {
            var identity = slot.target(fingerprints: priorDeliveryFingerprints ?? expectedFingerprints)
            if let priorDeliveryPeriod { identity.period = priorDeliveryPeriod }
            identity.removedFingerprints = removedFingerprints
            return identity
        }

        fileprivate func replacingExpectedFingerprints(_ fingerprints: [String]) -> Self {
            var next = self
            next.expectedFingerprints = fingerprints
            return next
        }

        fileprivate func removingUndonePersonalRows(_ undone: Set<String>) -> Self? {
            let remaining = expectedFingerprints.filter { !undone.contains($0) }
            guard remaining != expectedFingerprints else { return self }
            guard !remaining.isEmpty else { return nil }
            var copy = replacingExpectedFingerprints(remaining)
            copy.visibilityEvidence?.updatedRows.removeAll { undone.contains($0) }
            return copy
        }

        fileprivate func revalidatedWithAdditionalRows(in fingerprints: [String]) -> Self {
            guard !expectedFingerprints.isEmpty, expectedFingerprints != fingerprints,
                  Set(expectedFingerprints).isSubset(of: fingerprints) else { return self }
            var copy = replacingExpectedFingerprints(fingerprints)
            copy.priorDeliveryFingerprints = priorDeliveryFingerprints ?? expectedFingerprints
            return copy
        }

        fileprivate func remembering(_ revision: String) -> Self {
            var copy = self
            copy.earlierNoticeRevisions = Set((earlierNoticeRevisions ?? []) + [revision]).sorted()
            return copy
        }
    }
    struct VisibilityEvidence: Codable, Hashable {
        var updatedRows: [String] = []
        var removedVisibleRow = false
        var removedOrdinaryUnderRules: String? = nil
        var removedTimetableGroups: [String]? = nil
        var removedOrdinaryGroups: [String]? = nil
    }
    struct ChangeVisibility: Codable, Equatable {
        var timetable: Set<Change>
        var ordinary: Set<Change>
        /// The rules and the art elective the two sets were made with.
        let mappingRevision: String
        /// The art elective alone; nil when none is chosen, as in earlier records.
        let artRevision: String?

        init(rows: [Change: ScheduleChange], mapping: SchoolNames?, art: LessonVisibility = false) {
            // Rows of an elective the user does not take are not in their timetable.
            var shown = art
            shown.international = true
            let timetableRows = rows.filter { $0.value.detailPeriods != nil && TimetableSchedule.shouldDisplay($0.value, visibility: shown) }
            timetable = Set(timetableRows.keys)
            ordinary = Set(timetableRows.compactMap { change, row in
                TimetableSchedule.shouldDisplay(row, visibility: false, matchedByRule: { subject, name, year in
                    mapping?.rules.isInternationalStudentChangeField(subject, className: name, schoolYear: year) == true
                }) ? change : nil
            })
            mappingRevision = Self.revision(of: mapping, art: art)
            artRevision = art.artRevision
        }

        static func revision(of mapping: SchoolNames?, art: LessonVisibility = false) -> String {
            ([mapping?.visibilityRevision ?? "no-mapping"] + (art.artRevision.map { [$0] } ?? [])).joined(separator: "|")
        }

        fileprivate func retaining(_ rows: Set<Change>, from previous: Self?) -> Self {
            guard !rows.isEmpty, let previous else { return self }
            var merged = self
            if artRevision == previous.artRevision { merged.timetable.formUnion(previous.timetable.intersection(rows)) }
            if mappingRevision == previous.mappingRevision {
                merged.ordinary.formUnion(previous.ordinary.intersection(rows))
            }
            return merged
        }

        fileprivate func projecting(_ replacements: [Change: [Change]]) -> Self {
            guard !replacements.isEmpty else { return self }
            var copy = self
            copy.timetable = Set(timetable.flatMap { replacements[$0] ?? [$0] })
            copy.ordinary = Set(ordinary.flatMap { replacements[$0] ?? [$0] })
            return copy
        }
    }
    /// The rows of one accepted result in the form the comparison needs. Every row is hashed, so a result is
    /// prepared once, away from the main actor, and kept until the accepted result changes.
    struct PreparedChanges: Sendable {
        let analysis: ChangeAnalysis
        let rows: [Change: ScheduleChange]
        let changes: Set<Change>
        let previousRows: Set<Change>

        init(_ analysis: ChangeAnalysis) {
            self.analysis = analysis
            rows = Dictionary(analysis.records.map { (Change.from($0), $0) }, uniquingKeysWith: { first, _ in first })
            changes = Set(rows.keys)
            previousRows = analysis.isPartial ? Set(analysis.retainedRecords.flatMap { $0.records.map(Change.from) }) : []
        }

        func matches(_ other: ChangeAnalysis) -> Bool { TimetableSchedule.sameProjection(analysis, other) }
    }
    struct ChangeScope {
        let visibility: ChangeVisibility
        let international: Bool
        var showsChanges = true
        var previousRows: Set<Change> = []
        var manualEvidence: ChangeManualNoticeEvidence? = nil
    }
    fileprivate struct Slot: Hashable {
        let date: String
        let className: String
        let period: String

        func isRelevant(today: SchoolDate, classes: Set<String>) -> Bool {
            guard classes.contains(className), let day = SchoolDate(iso8601:date) else { return false }
            return day >= today
        }

        func target(fingerprints: [String]) -> ChangeTarget {
            ChangeTarget(date:date,className:className,period:period,expectedFingerprints:fingerprints)
        }
    }
    struct Pending: Codable, Equatable {
        let fingerprint: String
        let count: Int
        // Legacy count-only notices cannot prove that their target still exists.
        var changeTargets: [ChangeTarget]? = nil
    }

    var changeParserVersion: Int? = nil
    var changeDocument: String? = nil
    var changes: Set<Change>?
    var changeVisibility: ChangeVisibility?
    // Keep queued comparisons for an unresolved slot without delivering them.
    var heldChangeTargets: [ChangeTarget]? = nil
    var specialDigests: [String: String] = [:]
    var pending: [String: Pending] = [:]
    /// The digest of the last file seen for each kind, whether it could be read or not.
    var seenFiles: [String: String]? = nil
    /// The rows without decided classes that were in the last changes file read.
    var seenUnresolvedRows: [String]? = nil
    /// The rows of the notice that waits in `pending`; without that notice they were announced.
    var unsentUnresolvedRows: [String]? = nil
    var formatVersion: Int? = currentFormat

    static func load(from file: URL) throws -> Self {
        let original = URL(fileURLWithPath:file.path)
        guard let bytes = try readBytes(from: original) else { return Self() }
        do { return try decode(bytes) }
        catch ReadError.malformedJSON {
            let empty = Self()
            try replace(bytes, at: original, with: empty, archivePrefix: "baseline-malformed-")
            return empty
        }
    }

    static func restoreKnownStructure(at file: URL, with baseline: Self) throws {
        let original = URL(fileURLWithPath: file.path)
        guard baseline.pending.isEmpty, let bytes = try readBytes(from: original) else { throw ReadError.invalidStructure }
        do { _ = try decode(bytes) }
        catch ReadError.invalidStructure {
            try replace(bytes, at: original, with: baseline, archivePrefix: "baseline-invalid-")
            return
        }
        throw CocoaError(.fileWriteFileExists)
    }

    private static func readBytes(from original: URL) throws -> Data? {
        let info: URLResourceValues
        do { info = try original.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]) }
        catch let error as CocoaError where [.fileNoSuchFile,.fileReadNoSuchFile].contains(error.code) { return nil }
        guard info.isRegularFile == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadCorruptFile) }
        return try Data(contentsOf: original)
    }

    private static func decode(_ bytes: Data) throws -> Self {
        struct VersionEnvelope: Decodable { let formatVersion: Int? }
        guard let json = try? JSONSerialization.jsonObject(with: bytes, options: .fragmentsAllowed) else {
            throw ReadError.malformedJSON
        }
        guard let fields = json as? [String: Any] else { throw ReadError.unsupportedFormat }
        if fields.keys.contains("formatVersion") {
            guard let version = (try? JSONDecoder().decode(VersionEnvelope.self, from: bytes))?.formatVersion,
                  version == currentFormat else { throw ReadError.unsupportedFormat }
        } else {
            let legacyKeys: Set<String> = ["changeDocument", "changes", "changeVisibility", "specialDigests", "pending"]
            guard Set(fields.keys).isSubset(of: legacyKeys) else { throw ReadError.unsupportedFormat }
        }
        guard var snapshot = try? JSONDecoder().decode(Self.self, from: bytes) else { throw ReadError.invalidStructure }
        snapshot.formatVersion = currentFormat
        return snapshot
    }

    private static func replace(_ bytes: Data, at original: URL, with baseline: Self, archivePrefix: String) throws {
        let retained = original.deletingLastPathComponent().appendingPathComponent(archivePrefix + UUID().uuidString + ".json")
        try write(bytes, to: retained)
        do {
            guard try readBytes(from: original) == bytes else { throw CocoaError(.fileReadCorruptFile) }
            try baseline.save(to: original)
        } catch {
            try? FileManager.default.removeItem(at: retained)
            throw error
        }
    }

    func save(to file: URL) throws {
        try Self.write(JSONEncoder().encode(self),to:file)
    }

    private static func write(_ bytes: Data, to file: URL) throws {
        #if os(iOS)
        try bytes.write(to:file,options:[.atomic,.completeFileProtection])
        #else
        try bytes.write(to:file,options:.atomic)
        #endif
    }

    enum Readiness { case unavailable, absent, available }
    struct Availability {
        var changes: Readiness
        var specials: [String: Readiness]
        func state(for kind: String) -> Readiness { kind == "changes" ? changes : specials[kind] ?? .unavailable }
    }

    static func availability(materialsReady: Bool, specialsReady: Bool, state: MaterialLibraryState,
                             records: [SpecialScheduleKind: SpecialScheduleRecord], sources: [SpecialScheduleKind: SpecialScheduleSource]) -> Availability {
        let changes: Readiness = !materialsReady ? .unavailable : state.record(for: .changes) == nil ? .absent
            : acceptedChanges(in: state) == nil ? .unavailable : .available
        let accepted = acceptedSpecialDigests(records: records, sources: sources)
        return Availability(changes: changes, specials: Dictionary(uniqueKeysWithValues: SpecialScheduleKind.allCases.map { kind in
            (kind.rawValue, !specialsReady ? .unavailable : sources[kind] == nil ? .absent
                : accepted[kind.rawValue] == nil ? .unavailable : .available)
        }))
    }

    static func notice(_ targets: [ChangeTarget]) throws -> Pending {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let identity = targets.map(\.deliveryTarget).sorted(by: targetOrder)
        let hash = SHA256.hash(data: try encoder.encode(identity)).hexadecimal
        return Pending(fingerprint: hash, count: notificationCount(targets), changeTargets: targets)
    }

    private static func targetOrder(_ lhs: ChangeTarget, _ rhs: ChangeTarget) -> Bool {
        if lhs.key != rhs.key { return lhs.key < rhs.key }
        let left = lhs.deliveryTarget, right = rhs.deliveryTarget
        if left.key != right.key { return left.key < right.key }
        if left.expectedFingerprints != right.expectedFingerprints {
            return left.expectedFingerprints.lexicographicallyPrecedes(right.expectedFingerprints)
        }
        return (left.removedFingerprints ?? []).lexicographicallyPrecedes(right.removedFingerprints ?? [])
    }

    func undeliveredTargets(_ targets: [ChangeTarget], acceptedRevisions: Set<String>) -> [ChangeTarget] {
        targets.filter { acceptedRevisions.isDisjoint(with: $0.earlierNoticeRevisions ?? []) }
    }

    mutating func acknowledgeHeldChanges(acceptedRevisions: Set<String>) {
        guard let heldChangeTargets else { return }
        let remaining = undeliveredTargets(heldChangeTargets, acceptedRevisions: acceptedRevisions)
        self.heldChangeTargets = remaining.isEmpty ? nil : remaining
    }

    private static func coalescedTargets(_ targets: [ChangeTarget]) -> [ChangeTarget] {
        var unique = [ChangeTarget: ChangeTarget]()
        for target in targets {
            let key = target.deliveryTarget
            var chosen = target
            var revisions = Set(unique[key]?.earlierNoticeRevisions ?? [])
            revisions.formUnion(target.earlierNoticeRevisions ?? [])
            chosen.earlierNoticeRevisions = revisions.isEmpty ? nil : revisions.sorted()
            unique[key] = chosen
        }
        return unique.values.sorted(by: targetOrder)
    }

    private static func notificationCount(_ targets: [ChangeTarget]) -> Int {
        // Retain each class slot for revalidation and routing, count its shared change once.
        var groups = Set<String>()
        var individualSlots = 0
        for target in targets {
            if let ids = target.expansionIDs { groups.formUnion(ids) }
            else { individualSlots += 1 }
        }
        return individualSlots + groups.count
    }

    private struct ChangeProjection {
        let previous: Set<Change>?
        let held: Set<Change>
        let visibility: ChangeVisibility?
        let replacements: [Change: [Change]]

        func migrate(_ targets: [ChangeTarget], confirmed: Set<Change>) -> [ChangeTarget] {
            guard !replacements.isEmpty else { return targets }
            let bySlot = Dictionary(grouping: replacements.keys, by: \.slot)
            return targets.map { target in
                let expected = Set(target.expectedFingerprints)
                guard !expected.isEmpty, let candidates = bySlot[target.slot] else { return target }
                var migrated = [String: Change]()
                for old in candidates where expected.contains(old.fingerprint) {
                    let possible = replacements[old, default: []].filter { held.contains($0) || confirmed.contains($0) }
                    if possible.count == 1 { migrated[old.fingerprint] = possible.first }
                }
                let periods = Set(migrated.values.map(\.period))
                guard migrated.count == expected.count, periods.count == 1, let period = periods.first else { return target }
                var copy = target.replacingExpectedFingerprints(migrated.values.map(\.fingerprint).sorted())
                copy.priorDeliveryFingerprints = target.priorDeliveryFingerprints ?? target.expectedFingerprints
                copy.priorDeliveryPeriod = target.priorDeliveryPeriod ?? target.period
                copy.period = period
                copy.visibilityEvidence?.updatedRows = target.visibilityEvidence?.updatedRows.compactMap {
                    migrated[$0]?.fingerprint
                }.sorted() ?? []
                return copy
            }
        }
    }

    private func projectedChanges(in confirmed: Set<Change>, unresolved: PendingChangeCoverage?, undone: Set<String>,
                                  evidence: Set<Change>) -> ChangeProjection {
        guard let changes else { return .init(previous: nil, held: [], visibility: changeVisibility, replacements: [:]) }
        guard unresolved != nil || !undone.isEmpty || changes.contains(where: { $0.projectedPeriod == true }) else {
            return .init(previous: changes, held: [], visibility: changeVisibility, replacements: [:])
        }
        struct Alias: Hashable {
            let date: String
            let className: String
            let fingerprint: String?
        }
        let exact = changes.intersection(confirmed)
        let currentByContent = Dictionary(grouping: confirmed.subtracting(exact)) {
            Alias(date: $0.date, className: $0.className, fingerprint: $0.periodIndependentFingerprint)
        }
        var previous = Set<Change>()
        var held = Set<Change>()
        var replacements = [Change: [Change]]()
        var claimed = Set<Change>()
        let ordered = changes.sorted {
            ($0.date, $0.className, $0.period, $0.fingerprint) < ($1.date, $1.className, $1.period, $1.fingerprint)
        }
        for old in ordered {
            if exact.contains(old) {
                previous.insert(old)
                continue
            }
            if undone.contains(old.fingerprint) {
                replacements[old] = []
                continue
            }
            let fingerprint = old.periodIndependentFingerprint ??
                evidence.firstIndex(of: old).flatMap { evidence[$0].periodIndependentFingerprint }
            if old.projectedPeriod == true, let fingerprint, let priorSlots = ScheduleChange.periods(in: old.period) {
                let alias = Alias(date: old.date, className: old.className, fingerprint: fingerprint)
                let candidates = currentByContent[alias, default: []].filter { candidate in
                    !claimed.contains(candidate) &&
                        ScheduleChange.periods(in: candidate.period).map { Set(priorSlots).isSubset(of: $0) } == true
                }
                if candidates.count == 1, let resolved = candidates.first {
                    claimed.insert(resolved)
                    let samePeriods = ScheduleChange.periods(in: resolved.period).map { Set($0) == Set(priorSlots) } == true
                    let matched = samePeriods ? resolved : old.comparingInWiderPeriod(resolved.period)
                    previous.insert(matched)
                    replacements[old] = [matched]
                    continue
                }
            }
            guard unresolved?.includes(date: old.date, className: old.className, period: old.period) == true else {
                previous.insert(old)
                continue
            }
            if let division = unresolved?.partition(date: old.date, className: old.className, period: old.period) {
                // The old row may span both confirmed withdrawals and periods awaiting an answer.
                var uncertain = old.projecting(period: division.pending)
                uncertain.periodIndependentFingerprint = fingerprint
                let resolved = old.projecting(period: division.confirmed)
                previous.formUnion([uncertain, resolved])
                held.insert(uncertain)
                replacements[old] = [uncertain, resolved]
            } else {
                previous.insert(old)
                held.insert(old)
            }
        }
        return .init(previous: previous, held: held, visibility: changeVisibility?.projecting(replacements), replacements: replacements)
    }

    func reconciling(changes nextChanges: Set<Change>?, specials: [String: String], availability: Availability,
                     today: SchoolDate, classes: Set<String>, changesEnabled: Bool, specialsEnabled: Bool,
                     changeDocument: String? = nil, personalEdit: Bool = false, scope: ChangeScope? = nil,
                     unresolved: PendingChangeCoverage? = nil, undonePersonalRows: Set<String> = []) throws -> Self {
        var next = self
        switch availability.changes {
        case .available:
            if let nextChanges {
                // Pre-document snapshots already contain the last accepted rows. On the
                // first personal save, adopt its document identity without announcing the edit.
                let rebasePersonalEdit = personalEdit && changeDocument != nil &&
                    (self.changeDocument == nil || self.changeDocument == changeDocument)
                let upgrade = self.changeParserVersion != ChangeAnalysis.parserVersion
                let reparse = upgrade &&
                    changeDocument != nil && self.changeDocument == changeDocument
                func isUnresolved(_ slot: Slot) -> Bool {
                    unresolved?.includes(date: slot.date, className: slot.className, period: slot.period) == true
                }
                let projection = projectedChanges(in: nextChanges, unresolved: unresolved, undone: undonePersonalRows,
                    evidence: scope?.previousRows ?? [])
                next.changes = projection.previous
                next.changeVisibility = projection.visibility
                let comparison = nextChanges.union(projection.held)
                let pendingNotice = pending["changes"]
                var active = projection.migrate((pendingNotice?.changeTargets ?? [])
                    .compactMap { $0.removingUndonePersonalRows(undonePersonalRows) }, confirmed: nextChanges)
                let waiting = projection.migrate((heldChangeTargets ?? [])
                    .compactMap { $0.removingUndonePersonalRows(undonePersonalRows) }, confirmed: nextChanges)
                let fingerprints = Self.fingerprints(for: Set((active + waiting).map(\.slot)), in: nextChanges)
                let hasHeldDelivery = !waiting.isEmpty || active.contains { isUnresolved($0.slot) || $0.earlierNoticeRevisions != nil }
                if hasHeldDelivery, let revision = pendingNotice?.fingerprint {
                    active = active.map { $0.remembering(revision) }
                }
                let previousTargets = (active + waiting).map { target in
                    hasHeldDelivery ? target.revalidatedWithAdditionalRows(in: fingerprints[target.slot, default: []]) : target
                }
                let deferred = Set(previousTargets.filter { target in
                    guard isUnresolved(target.slot) else { return false }
                    return target.expectedFingerprints.isEmpty || target.expectedFingerprints != (fingerprints[target.slot] ?? [])
                })
                var retained = previousTargets.filter { !deferred.contains($0) }
                if upgrade && !retained.isEmpty {
                    retained = Self.migratingLegacyTargets(retained, in: nextChanges)
                }
                if upgrade && !reparse, let old = next.changes {
                    next.changes = Self.migratingLegacyChanges(old, in: comparison)
                }

                // Compare against every last-known row in unresolved coverage.
                // For delivery use only the fingerprints confirmed by this edition.
                var targets = validTargets(retained, in: nextChanges, today: today, classes: classes, scope: scope)
                if !rebasePersonalEdit && !reparse {
                    next.pending.removeValue(forKey: "changes")
                    var school = next
                    if let evidence = scope?.manualEvidence, let previous = school.changes {
                        let personalResults = Set(evidence.personalResults)
                        let protectedResults = Set(evidence.protectedPreviousResults)
                        let localAdds = comparison.subtracting(previous).filter { personalResults.contains($0.fingerprint) }
                        let localRemovals = previous.subtracting(comparison).filter {
                            protectedResults.contains($0.fingerprint)
                        }
                        school.changes = previous.subtracting(localRemovals).union(localAdds)
                    }
                    let updates = school.pendingChangeTargets(in: comparison, today: today, classes: classes, scope: scope)
                    let confirmed = Self.fingerprints(for: Set(updates.map(\.slot)), in: nextChanges)
                    let updatedSlots = Set(updates.map(\.slot))
                    targets.removeAll { $0.earlierNoticeRevisions == nil && updatedSlots.contains($0.slot) }
                    targets += updates.map { $0.replacingExpectedFingerprints(confirmed[$0.slot, default: []]) }
                }
                targets = Self.coalescedTargets(targets)
                next.changeParserVersion = ChangeAnalysis.parserVersion
                next.changeDocument = changeDocument
                if changesEnabled, !targets.isEmpty {
                    var notice = try Self.notice(targets)
                    if hasHeldDelivery {
                        let revision = notice.fingerprint
                        notice.changeTargets = targets.map { $0.remembering(revision) }
                    }
                    next.pending["changes"] = notice
                } else { next.pending.removeValue(forKey: "changes") }
                next.heldChangeTargets = changesEnabled && !deferred.isEmpty ? previousTargets.filter(deferred.contains) : nil
                next.changes = comparison
                next.changeVisibility = scope?.visibility.retaining(projection.held, from: projection.visibility)
            }
        case .absent:
            next.changeParserVersion = nil
            next.pending.removeValue(forKey: "changes"); next.changes = nil; next.changeDocument = nil; next.changeVisibility = nil
            next.heldChangeTargets = nil
        case .unavailable: break
        }
        for kind in SpecialScheduleKind.allCases {
            switch availability.state(for: kind.rawValue) {
            case .available:
                guard let digest = specials[kind.rawValue] else { continue }
                if specialsEnabled, next.specialChanged(kind: kind.rawValue, digest: digest) {
                    next.pending[kind.rawValue] = Pending(fingerprint: digest, count: 1)
                } else if next.pending[kind.rawValue]?.fingerprint != digest { next.pending.removeValue(forKey: kind.rawValue) }
                next.specialDigests[kind.rawValue] = digest
            case .absent:
                next.removeSpecialSchedule(kind)
            case .unavailable: break
            }
        }
        if !changesEnabled {
            next.pending.removeValue(forKey: "changes")
            next.heldChangeTargets = nil
        }
        if !specialsEnabled { for kind in SpecialScheduleKind.allCases { next.pending.removeValue(forKey: kind.rawValue) } }
        return next
    }

    mutating func removeSpecialSchedule(_ kind: SpecialScheduleKind) {
        pending.removeValue(forKey: kind.rawValue)
        if let notice = ScheduleUpdateNotice.Kind(rawValue: kind.rawValue) { pending.removeValue(forKey: notice.unreadableKey) }
        specialDigests.removeValue(forKey: kind.rawValue)
        seenFiles?.removeValue(forKey: kind.rawValue)
    }

    /// The files selected now and what could not be read in them. Files that are still being read are left out.
    struct ReadState: Equatable {
        struct File: Equatable {
            let digest: String
            let readable: Bool
        }
        struct UnresolvedRow: Equatable {
            let fingerprint: String
            let concernsUser: Bool
        }
        var files: [ScheduleUpdateNotice.Kind: File] = [:]
        /// Nil while the changes file is not read.
        var unresolvedRows: [UnresolvedRow]? = nil
        var absent: Set<ScheduleUpdateNotice.Kind> = []
    }

    static func readState(materialsReady: Bool, specialsReady: Bool, state: MaterialLibraryState, schoolYear: Int?,
                          sources: [SpecialScheduleKind: SpecialScheduleSource], acceptedChanges: ChangeAnalysis?,
                          acceptedSpecials: [String: String], classes: Set<String>, today: SchoolDate) -> ReadState {
        var result = ReadState()
        if materialsReady {
            if let source = state.record(for: .changes) {
                let attempt = state.changeParseAttempt
                if let acceptedChanges {
                    result.files[.changes] = .init(digest: source.digest, readable: true)
                    result.unresolvedRows = acceptedChanges.pendingTargets.map { row in
                        .init(fingerprint: ScheduleUpdateNotice.digest([row.date, row.period, row.original].joined(separator: "\u{0}")),
                              concernsUser: SchoolDate(iso8601: row.date).map { $0 >= today } == true &&
                                  classes.contains(where: row.scope.includes))
                    }
                } else if attempt?.matches(digest: source.digest, defaultYear: schoolYear) == true, let failure = attempt?.failure,
                          failure.code != .cancelled, failure.code != .storage {
                    result.files[.changes] = .init(digest: source.digest, readable: false)
                }
            } else { result.absent.insert(.changes) }
        }
        if specialsReady {
            for (kind, notice) in [(SpecialScheduleKind.exam, ScheduleUpdateNotice.Kind.exam), (.examReturn, .examReturn)] {
                guard let source = sources[kind] else { result.absent.insert(notice); continue }
                if acceptedSpecials[kind.rawValue] != nil {
                    result.files[notice] = .init(digest: source.digest, readable: true)
                } else if source.attemptParserVersion == SpecialScheduleAnalysis.parserVersion, let failure = source.failure,
                          failure.code != .cancelled, failure.code != .storage {
                    result.files[notice] = .init(digest: source.digest, readable: false)
                }
            }
        }
        return result
    }

    /// Queues one notice for each updated file that could not be read completely. The first file of a kind and
    /// a file that only a newer version of the app cannot read were not updated.
    /// `previous` is the snapshot before this comparison.
    mutating func noteUnreadableUpdates(_ current: ReadState, previous: Self, changesEnabled: Bool, specialsEnabled: Bool) {
        for kind in ScheduleUpdateNotice.Kind.allCases {
            let key = kind.unreadableKey, enabled = kind == .changes ? changesEnabled : specialsEnabled
            if !enabled { pending.removeValue(forKey: key) }
            if current.absent.contains(kind) {
                pending.removeValue(forKey: key)
                seenFiles?.removeValue(forKey: kind.rawValue)
                if kind == .changes { seenUnresolvedRows = nil; unsentUnresolvedRows = nil }
            }
            guard let file = current.files[kind] else { continue }
            // Records of earlier versions have only the last file that could be read.
            let known = previous.seenFiles?[kind.rawValue] ?? (kind == .changes
                ? previous.changeDocument?.split(separator: "/").last.map(String.init) : previous.specialDigests[kind.rawValue])
            let updated = known != nil && known != file.digest
            if file.readable {
                let waited = pending.removeValue(forKey: key) != nil
                // Only the changes file has these rows. The other kinds must leave its unsent notice alone.
                let unsent = waited && kind == .changes ? Set(unsentUnresolvedRows ?? []) : []
                if kind == .changes { unsentUnresolvedRows = nil }
                if kind == .changes, let rows = current.unresolvedRows {
                    // A row that stays undecided in later files is announced once; a notice that was not sent yet stays.
                    let waiting = rows.filter { row in
                        row.concernsUser && (unsent.contains(row.fingerprint)
                            || updated && !(seenUnresolvedRows ?? []).contains(row.fingerprint))
                    }
                    if enabled, !waiting.isEmpty {
                        pending[key] = Pending(fingerprint: file.digest, count: 1)
                        unsentUnresolvedRows = waiting.map(\.fingerprint)
                    }
                    seenUnresolvedRows = rows.map(\.fingerprint)
                }
            } else if updated {
                // The rows of a notice that was sent must not count as unsent beside the new one.
                if kind == .changes, pending[key] == nil { unsentUnresolvedRows = nil }
                pending[key] = enabled ? Pending(fingerprint: file.digest, count: 1) : nil
            } else if pending[key]?.fingerprint != file.digest { pending.removeValue(forKey: key) }
            seenFiles = (seenFiles ?? [:]).merging([kind.rawValue: file.digest]) { $1 }
        }
    }

    static func acceptedChanges(in state: MaterialLibraryState) -> [ScheduleChange]? {
        guard let analysis = state.changeAnalysis, let source = state.record(for: .changes),
              analysis.matches(record: source, defaultYear: analysis.defaultYear) else { return nil }
        return analysis.records
    }

    static func acceptedSpecialDigests(records: [SpecialScheduleKind: SpecialScheduleRecord],
                                      sources: [SpecialScheduleKind: SpecialScheduleSource]) -> [String: String] {
        var result: [String: String] = [:]
        for kind in SpecialScheduleKind.allCases {
            if let record = records[kind], record.analysis.version == SpecialScheduleAnalysis.parserVersion,
               record.digest == record.analysis.sourceDigest, record.digest == sources[kind]?.digest {
                result[kind.rawValue] = record.digest
            }
        }
        return result
    }

    func changeTargets(comparedWith next: Set<Change>, today: SchoolDate, classes: Set<String>) -> [ChangeTarget] {
        let slots = changedSlots(comparedWith:next,today:today,classes:classes)
        guard !slots.isEmpty else { return [] }
        let fingerprints = Self.fingerprints(for:slots,in:next)
        let before = changes ?? []
        let added = Dictionary(grouping: next.subtracting(before), by: \.slot)
        let removed = Dictionary(grouping: before.subtracting(next), by: \.slot)
        return slots.map { slot in
            var target = slot.target(fingerprints: fingerprints[slot] ?? [])
            // A replacement in one slot is one update. For withdrawals use the
            // saved row identities, since the new workbook no longer contains them.
            let rows = added[slot] ?? removed[slot] ?? []
            if added[slot] == nil { target.removedFingerprints = rows.map(\.fingerprint).sorted() }
            let ids = rows.compactMap(\.expansionID)
            if !ids.isEmpty {
                let individual = ids.count < rows.count ? ["slot/" + target.key] : []
                target.expansionIDs = ids.sorted() + individual
            }
            return target
        }.sorted { $0.key < $1.key }
    }

    // v15 collapsed equal fingerprints inside each class slot. A shared line can
    // therefore match an old slot alongside another line. Reserve unchanged single
    // rows, then recover first occurrences whose full membership is accounted for.
    private static func migratingLegacyChanges(_ old: Set<Change>, in current: Set<Change>) -> Set<Change> {
        var matched = old.intersection(current)
        let remaining = old.subtracting(matched)
        let available = Set(remaining.map(\.fingerprint))
        let candidates = current.filter { $0.legacyFingerprint != nil && $0.repeatedSourceRow != true }
        let groups = Dictionary(grouping: candidates, by: \.expansionID)
        var covered = Set<String>()
        for (id, members) in groups where id != nil {
            let prior = Set(members.compactMap(\.legacyFingerprint))
            if prior.isSubset(of: available) {
                matched.formUnion(members)
                covered.formUnion(prior)
            }
        }
        let byPrior = Dictionary(grouping: candidates) { $0.legacyFingerprint }
        for previous in remaining where !covered.contains(previous.fingerprint) {
            // Preserve withdrawals and the remaining old slot when membership changed.
            let retained = byPrior[previous.fingerprint]?.filter { $0.slot == previous.slot }
                .min { ($0.expansionID ?? "", $0.fingerprint) < ($1.expansionID ?? "", $1.fingerprint) }
            matched.insert(retained ?? previous)
        }
        return matched
    }

    private static func migratingLegacyTargets(_ targets: [ChangeTarget], in current: Set<Change>) -> [ChangeTarget] {
        let rowsBySlot = Dictionary(grouping: current, by: \.slot)
        return targets.map { old in
            let rows = rowsBySlot[old.slot] ?? []
            let prior = Set(rows.map { $0.legacyFingerprint ?? $0.fingerprint })
            guard prior == Set(old.expectedFingerprints), rows.contains(where: { $0.legacyFingerprint != nil }) else { return old }
            var migrated = old.slot.target(fingerprints: rows.map(\.fingerprint).sorted())
            migrated.priorDeliveryFingerprints = old.priorDeliveryFingerprints ?? old.expectedFingerprints
            migrated.priorDeliveryPeriod = old.priorDeliveryPeriod
            migrated.earlierNoticeRevisions = old.earlierNoticeRevisions
            migrated.visibilityEvidence = old.visibilityEvidence
            let previouslyAdded = Set(old.visibilityEvidence?.updatedRows ?? old.expectedFingerprints)
            let matching = rows.filter { previouslyAdded.contains($0.legacyFingerprint ?? $0.fingerprint) }
            migrated.visibilityEvidence?.updatedRows = matching.map(\.fingerprint).sorted()
            let groups = matching.compactMap(\.expansionID)
            if !groups.isEmpty {
                migrated.expansionIDs = groups.sorted()
                if matching.count > groups.count { migrated.expansionIDs?.append("slot/" + old.key) }
            }
            return migrated
        }
    }

    func validTargets(_ targets: [ChangeTarget], in next: Set<Change>, today: SchoolDate, classes: Set<String>, scope: ChangeScope? = nil) -> [ChangeTarget] {
        let eligible = targets.filter { $0.slot.isRelevant(today:today,classes:classes) }
        let fingerprints = Self.fingerprints(for:Set(eligible.map(\.slot)),in:next)
        let matching = eligible.filter { $0.expectedFingerprints == (fingerprints[$0.slot] ?? []) }
        guard let scope else { return matching.sorted(by: Self.targetOrder) }
        let visible = Self.visibleRows(for: scope)
        return matching.compactMap { Self.visibleTarget($0, rows: visible[$0.slot] ?? [], scope: scope) }
            .sorted(by: Self.targetOrder)
    }

    func pendingChangeTargets(in next: Set<Change>, today: SchoolDate, classes: Set<String>,
                              scope: ChangeScope? = nil) -> [ChangeTarget] {
        var bySlot = [String: ChangeTarget]()
        for target in validTargets(pending["changes"]?.changeTargets ?? [], in: next, today: today, classes: classes, scope: scope) {
            bySlot[target.key] = target
        }
        let candidates = changeTargets(comparedWith: next, today: today, classes: classes)
        guard let scope else {
            for target in candidates { bySlot[target.key] = target }
            return bySlot.values.sorted { $0.key < $1.key }
        }
        guard !candidates.isEmpty, let changes else { return bySlot.values.sorted { $0.key < $1.key } }
        let slots = Set(candidates.map(\.slot))
        let added = Self.fingerprints(for: slots, in: next.subtracting(changes))
        let removed = changes.subtracting(next)
        let previous = changeVisibility
        let removedVisible = Dictionary(grouping: removed.filter { previous?.timetable.contains($0) == true }, by: \.slot)
        let removedOrdinary = Dictionary(grouping: removed.filter { previous?.ordinary.contains($0) == true }, by: \.slot)
        let visible = Self.visibleRows(for: scope)
        for var target in candidates {
            let timetableRows = removedVisible[target.slot] ?? []
            let ordinaryRows = removedOrdinary[target.slot] ?? []
            target.visibilityEvidence = .init(updatedRows: added[target.slot] ?? [],
                removedVisibleRow: !timetableRows.isEmpty,
                removedOrdinaryUnderRules: ordinaryRows.isEmpty ? nil : previous?.mappingRevision,
                removedTimetableGroups: Self.groupIDs(timetableRows, target: target),
                removedOrdinaryGroups: Self.groupIDs(ordinaryRows, target: target))
            if let eligible = Self.visibleTarget(target, rows: visible[target.slot] ?? [], scope: scope) {
                bySlot[target.key] = eligible
            }
        }
        return bySlot.values.sorted { $0.key < $1.key }
    }

    private static func visibleRows(for scope: ChangeScope) -> [Slot: [Change]] {
        Dictionary(grouping: scope.international ? scope.visibility.timetable : scope.visibility.ordinary, by: \.slot)
    }

    private static func groupIDs(_ rows: [Change], target: ChangeTarget) -> [String]? {
        guard !rows.isEmpty else { return nil }
        return Set(rows.map { $0.expansionID ?? "slot/" + target.key }).sorted()
    }

    private static func visibleTarget(_ target: ChangeTarget, rows: [Change], scope: ChangeScope) -> ChangeTarget? {
        guard scope.showsChanges else { return nil }
        guard let evidence = target.visibilityEvidence else { return rows.isEmpty ? nil : target }
        var result = target
        let updated = Set(evidence.updatedRows)
        if let ids = groupIDs(rows.filter { updated.contains($0.fingerprint) }, target: target) {
            result.expansionIDs = ids
            return result
        }
        let removed = scope.international ? evidence.removedVisibleRow :
            evidence.removedOrdinaryUnderRules == scope.visibility.mappingRevision
        guard removed else { return nil }
        result.expansionIDs = scope.international ? evidence.removedTimetableGroups : evidence.removedOrdinaryGroups
        return result
    }

    private func changedSlots(comparedWith next: Set<Change>, today: SchoolDate, classes: Set<String>) -> Set<Slot> {
        guard let changes, !classes.isEmpty else { return [] }
        return Set(changes.symmetricDifference(next).map(\.slot)).filter { $0.isRelevant(today:today,classes:classes) }
    }

    private static func fingerprints(for slots: Set<Slot>, in changes: Set<Change>) -> [Slot:[String]] {
        guard !slots.isEmpty else { return [:] }
        var result = [Slot:[String]]()
        for change in changes {
            let slot = change.slot
            if slots.contains(slot) { result[slot,default:[]].append(change.fingerprint) }
        }
        return result.mapValues { $0.sorted() }
    }

    func changeCount(comparedWith next: Set<Change>, today: SchoolDate, classes: Set<String>) -> Int {
        Self.notificationCount(changeTargets(comparedWith:next,today:today,classes:classes))
    }

    func specialChanged(kind: String, digest: String) -> Bool {
        guard let previous = specialDigests[kind] else { return false }
        return previous != digest
    }
}
