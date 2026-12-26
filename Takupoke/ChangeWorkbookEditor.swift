import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

extension XLSXReader {
    static func editableWorkbook(_ url: URL, layout: ChangeColumnLayout?, sheet requested: String? = nil,
                                 headerRow requestedRow: Int? = nil, confirmedDigest: Bool = false, check: @escaping () throws -> Void) throws -> ChangeWorkbookReview {
        try withSheet(url, requested: requested ?? layout?.sheet, editing: true, check: check) { sheet, strings, names, name, uses1904, formats in
            let source = try readCells(sheet, strings: strings, editing: true, formats: formats, check: check)
            var rows = source.rows
            if rows.isEmpty {
                guard names.count > 1 else { throw ChangeParseError(code: .empty) }
                let table = ChangeEditTable(sheet: name, headers: [], rows: [], headerRow: 0)
                let layout = ChangeColumnLayout(sheet: name, headerRow: 0, original: [], headers: [])
                return ChangeWorkbookReview(sheets: names, table: table, layout: layout, requiresLayoutConfirmation: true)
            }
            var issues = source.issues
            var sources = source.sources
            var mergedArea = 0
            for merge in sheet.child("mergeCells")?.children ?? [] where merge.name == "mergeCell" {
                try check()
                let parts = merge.attributes["ref", default: ""].split(separator: ":", omittingEmptySubsequences: false)
                guard (1...2).contains(parts.count) else { throw ChangeParseError(code: .invalidXML) }
                let start = try coordinate(String(parts[0])), end = try coordinate(String(parts[parts.count - 1]))
                guard start.row <= end.row, start.column <= end.column else { throw ChangeParseError(code: .mergedCells) }
                mergedArea += (end.row - start.row + 1) * (end.column - start.column + 1)
                guard mergedArea <= 100_000 else { throw ChangeParseError(code: .limit) }
                if end.row > rows.count { rows += Array(repeating: [], count: end.row - rows.count) }
                let anchorRow = rows[start.row - 1]
                let anchor = anchorRow.indices.contains(start.column) ? anchorRow[start.column] : ""
                let dependency = [anchor, source.sources[start.row]?[start.column] ?? "",
                                  source.issues[start.row]?[start.column]?.rawValue ?? ""]
                let fingerprint = SHA256.hash(data: Data(dependency.map { "\($0.utf8.count):" + $0 }.joined().utf8))
                    .map { String(format: "%02x", $0) }.joined()
                for row in start.row...end.row {
                    try check()
                    for column in start.column...end.column {
                        issues[row, default: [:]][column] = .mergedCells
                        sources[row, default: [:]][column, default: ""] += "/merge/\(start.row-row)/\(end.row-row)/\(start.column-column)/\(end.column-column)/\(fingerprint)"
                    }
                }
            }
            func meaningfulWidth(_ index: Int) -> Int {
                max((rows[index].lastIndex(where: { !$0.isEmpty }) ?? -1) + 1,
                    (sources[index + 1]?.keys.max() ?? -1) + 1)
            }
            func physicalHeader(_ index: Int) -> [String] {
                let width = meaningfulWidth(index)
                return Array(rows[index].prefix(width)) + Array(repeating: "", count: max(0, width - rows[index].count))
            }
            let likely = try? ChangeNormalizer.headerIndex(rows)
            let old = layout.flatMap { $0.sheet == name ? $0 : nil }
            let matches = old.map { previous in rows.indices.filter { physicalHeader($0) == previous.original } } ?? []
            if let requestedRow, !(1...rows.count).contains(requestedRow) { throw ChangeParseError(code: .headers) }
            // The confirmed heading row stays in the same file even when another row repeats its text.
            let confirmedRow = confirmedDigest ? old.flatMap { matches.contains($0.headerRow - 1) ? $0.headerRow - 1 : nil } : nil
            let position = requestedRow.map { $0 - 1 } ?? confirmedRow ?? (matches.count == 1 ? matches[0] : likely ?? rows.indices.first(where: { meaningfulWidth($0) > 0 }) ?? 0)
            let original = physicalHeader(position)
            let width = (position..<rows.count).map(meaningfulWidth).max() ?? original.count
            let headerSources = sources[position + 1, default: [:]]
            let oldWidth = old.map { $0.physicalWidth ?? $0.original.count } ?? 0
            let sameSchema = old.map { $0.original == original && ($0.headerSources ?? [:]) == headerSources && oldWidth >= width } == true
            let reuse = sameSchema && (matches.count == 1 || (old?.headerRow == position + 1 && (confirmedDigest || requestedRow != nil)))
            var headers = original + Array(repeating: "", count: width - original.count)
            if let old, reuse {
                headers = old.headers
            } else {
                let names = Set(headers.map(ChangeNormalizer.text))
                let tokens = headers.map(ChangeNormalizer.token)
                let missing = ["学 年", "学科・クラス", "月日"].filter { !names.contains($0) }
                    + ChangeNormalizer.OptionalColumn.allCases.filter { $0.index(in: tokens) == nil }.map(\.rawValue)
                headers.append(contentsOf: missing.prefix(ChangeNormalizer.maximumColumns - headers.count))
            }
            // A confirmed layout keeps the headings the user emptied; other names would no longer match its saved edits.
            if !reuse { for i in headers.indices where headers[i].isEmpty { headers[i] = ChangeNormalizer.generatedHeading(i) } }
            let proposed = ChangeColumnLayout(sheet: name, headerRow: position + 1, original: original, headers: headers,
                physicalWidth: reuse ? oldWidth : width, headerSources: headerSources.isEmpty ? nil : headerSources)
            let table = ChangeEditTable(sheet: name, headers: headers, rows: rows, headerRow: position + 1,
                cellIssues: issues, cellSources: sources, originalHeaders: original,
                headerSources: proposed.headerSources, physicalWidth: proposed.physicalWidth, uses1904: uses1904, numericCells: source.numericCells, dateCells: source.dateCells, formattedDates: source.formattedDates)
            let named = original.map(ChangeNormalizer.text).filter { !$0.isEmpty }
            let ambiguousWeekdays = named.filter { ["曜日", "曜"].contains(ChangeNormalizer.token($0)) }.count > 1
            let confirm = !reuse && (old != nil || name != "時間割変更" || likely != position || width > original.count ||
                Set(named).count != named.count || ambiguousWeekdays || issues[position + 1] != nil)
            return ChangeWorkbookReview(sheets: names, table: table, layout: proposed, requiresLayoutConfirmation: confirm)
        }
    }
}

extension MaterialLibrary {
    func changeEditor(year: Int, sheet: String? = nil, headerRow: Int? = nil,
                      check: @escaping () throws -> Void = {}) throws -> ChangeWorkbookReview {
        guard let record = state.record(for: .changes), let url = localURL(for: .changes) else { throw ChangeParseError(code: .invalidArchive) }
        let identity = record.source.selectionID ?? record.storedName
        let personal = record.source.personalChanges.flatMap { $0.year == year ? $0 : nil }
        let layout = personal?.layout
        var view: ChangeWorkbookReview
        do { view = try XLSXReader.editableWorkbook(url, layout: layout, sheet: sheet, headerRow: headerRow,
            confirmedDigest: personal?.reviewedDigest == record.digest && personal?.layoutConfirmed == true, check: check) }
        catch let failure as ChangeParseError where failure.code == .missingSheet && layout != nil && sheet == nil {
            view = try XLSXReader.editableWorkbook(url, layout: nil, check: check)
            view.requiresLayoutConfirmation = true
        }
        view.baseline = ChangeEditBaseline(source: record.source)
        let restored = view.table.restoreDetailed(personal?.rows, sourceIdentity: identity, digest: record.digest, defaultYear: year)
        view.edits = restored.edits
        view.conflicts = restored.conflicts
        view.openedHeaders = view.table.headers

        view.previous = restored.unmatched
        if let personal {
            view.previous += personal.history.map { $0.withDateContext(headers: personal.layout.headers, year: personal.year) }
        }
        if let personal, personal.ambiguousRows?.isEmpty == false {
            let scope = personal.ambiguousLayout ?? personal.layout
            let sameLayout = scope.sheet == view.layout.sheet && scope.headers == view.layout.headers &&
                scope.original == view.layout.original && scope.headerSources == view.layout.headerSources
            if sameLayout, personal.reviewedDigest == record.digest, scope.headerRow == view.layout.headerRow {
                view.conflicts.formUnion(Set(personal.ambiguousRows ?? []).intersection(view.table.rowIDs))
            } else if sameLayout {
                let unresolved = Set(personal.ambiguousOriginals ?? personal.history.map(\.original))
                for row in view.table.rowIDs where unresolved.contains(view.table.original(at: row)) { view.conflicts.insert(row) }
            }
        }
        if personal == nil {
            let weekday = record.source.weekdayConsent
            let skip = record.source.rowSkipConsent
            view.edits = try view.table.legacyEdits(weekday: weekday?.digest == record.digest && weekday?.defaultYear == year,
                excluded: Set(skip?.identifies(sourceIdentity: identity, digest: record.digest, defaultYear: year) == true ? skip?.rows ?? [] : []),
                defaultYear: year, check: check)
        }
        return view
    }

    func saveChangeEditor(_ view: ChangeWorkbookReview, year: Int, expectedIdentity: String, expectedDigest: String,
                          edits: [Int: ChangeRowEdit], manual: Bool, check: @escaping () throws -> Void) throws {
        guard let record = state.record(for: .changes), record.digest == expectedDigest,
              (record.source.selectionID ?? record.storedName) == expectedIdentity,
              !view.requiresLayoutConfirmation, view.conflicts.isEmpty,
              !manual || view.baseline == ChangeEditBaseline(source: record.source) else { throw ChangeParseError(code: .staleConfirmation) }
        let resolution = try view.table.resolution(edits: edits, defaultYear: year, check: check)
        if resolution.isEmpty, !manual, record.source.personalChanges?.reviewedDigest != expectedDigest {
            throw ChangeParseError(code: .staleConfirmation)
        }
        let rows = try view.table.savedEdits(sourceIdentity: expectedIdentity, digest: expectedDigest, defaultYear: year, edits: edits, check: check)
        let personal = PersonalChangeSettings(year: year, layout: view.layout, rows: rows, history: view.previous,
                                              reviewedDigest: record.digest, layoutConfirmed: true)
        var analysis = ChangeAnalysis(sourceDigest: record.digest, sourceName: record.originalName,
                                      defaultYear: year, parsedAt: Date(), resolution: resolution)
        analysis.sourceModifiedAt = record.sourceModifiedAt
        analysis.personalEdit = manual
        analysis.personalSourceIdentity = expectedIdentity
        analysis.sourceSelectionIdentity = expectedIdentity
        if manual || !edits.isEmpty || !view.edits.isEmpty || state.changeAnalysis?.manualNoticeEvidence != nil {
            analysis.manualNoticeEvidence = try view.table.manualNoticeEvidence(
                edits: edits, previousEdits: view.edits, accepted: resolution.records,
                previous: state.changeAnalysis, year: year, check: check)
        }
        // The columns that place a change. Once such a correction is withdrawn or replaced, the row's
        // earlier result must not stay at the old place while another row is still pending.
        // A correction also ends when its column no longer has the same meaning.
        func placements(_ headers: [String]) -> [Int: String] {
            var columns = [Int: String]()
            for column in ChangeNormalizer.OptionalColumn.columns(in: headers)[.period] ?? [] { columns[column] = "時限" }
            for (column, heading) in headers.map(ChangeNormalizer.text).enumerated()
                where ["学 年", "学科・クラス", "月日"].contains(heading) { columns[column] = heading }
            return columns
        }
        let placed = placements(view.table.headers), opened = placements(view.openedHeaders ?? view.table.headers)
        let undo = manual ? Set(view.edits.compactMap { row, prior in
            opened.contains { column, meaning in
                prior.values[column] != nil && (placed[column] != meaning || edits[row]?.values[column] != prior.values[column])
            } ? row : nil
        }) : []
        let exclusions = Set(edits.compactMap { row, edit in edit.excluded ? row : nil })
        // Rows with the same text cannot be told apart in another version of the file. Their earlier results
        // end together, once none of the rows still waits for the result it had.
        var originals = [String: [ChangeNormalizer.OriginalRows]]()
        var settled = [String: [ChangeNormalizer.OriginalRows]]()
        var excludedOriginals = [String: [ChangeNormalizer.OriginalRows]]()
        let headings = Set((view.table.originalHeaders ?? view.table.headers).map(ChangeNormalizer.headingKey))
            .union(ChangeNormalizer.knownHeadings)
        if !resolution.unresolved.isEmpty, state.changeAnalysis != nil {
            let pending = Set(resolution.unresolved.map(\.sourceRow)), accepted = Set(resolution.records.compactMap(\.sourceRow))
            let headers = view.table.originalHeaders ?? view.table.headers
            var groups = [String: [Int]]()
            for row in view.table.rowIDs {
                try check()
                let text = ChangeNormalizer.originalText(cells: view.table.rows[row - 1], headers: headers)
                groups[text, default: []].append(row)
            }
            for (text, rows) in groups where !text.isEmpty {
                let key = ChangeNormalizer.originalKey(text, headings: headings)
                let same = ChangeNormalizer.OriginalRows(cells: view.table.rows[rows[0] - 1], count: rows.count)
                if rows.allSatisfy({ !pending.contains($0) && (accepted.contains($0) || exclusions.contains($0)) }) {
                    settled[key, default: []].append(same)
                } else if rows.allSatisfy({ undo.contains($0) || (accepted.contains($0) && !pending.contains($0)) || exclusions.contains($0) }) {
                    originals[key, default: []].append(same)
                }
            }
        }
        if !resolution.unresolved.isEmpty, !exclusions.isEmpty {
            var counts = [ChangeEdits.Original: Int]()
            for row in view.table.rowIDs {
                try check()
                counts[view.table.original(at: row), default: 0] += 1
            }
            let headers = view.table.originalHeaders ?? view.table.headers
            for row in exclusions where counts[view.table.original(at: row)] == 1 {
                try check()
                let cells = view.table.rows[row - 1]
                excludedOriginals[ChangeNormalizer.originalKey(ChangeNormalizer.originalText(cells: cells, headers: headers), headings: headings),
                                  default: []].append(.init(cells: cells, count: 1))
            }
        }
        try analysis.retainLastKnown(from: state.changeAnalysis, undoneTargetRows: undo,
                                     undoneOriginals: originals, settledOriginals: settled, excludedRows: exclusions, excludedOriginals: excludedOriginals,
                                     originalHeaders: view.table.originalHeaders ?? view.table.headers,
                                     headings: headings, check: check)
        if resolution.isEmpty {
            let originalRows = view.table.rowIDs
            guard let rows, rows.entries.count == originalRows.count,
                  rows.entries.allSatisfy({ $0.edit.excluded }) else { throw ChangeParseError(code: .storage) }
            analysis.excludedSourceRowCount = originalRows.count
        }
        try check()
        var next = state
        guard let i = next.records.firstIndex(where: { $0.kind == .changes }) else { throw ChangeParseError(code: .staleConfirmation) }
        next.records[i].source.personalChanges = personal
        next.records[i].source.weekdayConsent = nil
        next.records[i].source.rowSkipConsent = nil
        next.changeAnalysis = analysis
        next.changeParseAttempt = ChangeParseAttempt(date: analysis.parsedAt, sourceDigest: record.digest, defaultYear: year,
                                                    failure: nil, parserVersion: ChangeAnalysis.parserVersion)
        try persist(next)
    }

    /// Re-anchor active edits even when another row in the new source is invalid.
    /// An intervening official correction must not reactivate when its old spelling returns.
    func reconcileChangeEdits(_ view: ChangeWorkbookReview, year: Int) throws {
        guard let index = state.records.firstIndex(where: { $0.kind == .changes }),
              let previous = state.records[index].source.personalChanges else { return }
        let record = state.records[index]
        // Until its heading row is confirmed, the new file has no rows to which the edits could belong.
        guard previous.year == year, previous.reviewedDigest != record.digest, !view.requiresLayoutConfirmation else { return }
        let rows = try view.table.savedEdits(sourceIdentity: record.source.selectionID ?? record.storedName,
            digest: record.digest, defaultYear: year, edits: view.edits)
        var next = state
        var updated = previous
        updated.rows = rows
        updated.history = view.previous
        updated.reviewedDigest = record.digest
        updated.layoutConfirmed = true
        updated.ambiguousRows = view.conflicts.sorted()
        updated.ambiguousOriginals = view.conflicts.sorted().map(view.table.original(at:))
        updated.ambiguousLayout = view.conflicts.isEmpty ? nil : view.layout
        next.records[index].source.personalChanges = updated
        try persist(next)
    }

    /// Prepare the old edits from the original XLSX before replacing its bytes.
    func legacyChangeSettings(check: @escaping () throws -> Void = {}) throws -> PersonalChangeSettings? {
        guard let source = state.record(for:.changes), source.source.personalChanges == nil,
              let year = source.source.rowSkipConsent?.defaultYear ?? source.source.weekdayConsent?.defaultYear else { return nil }
        let view = try changeEditor(year: year, check: check)
        let rows = try view.table.savedEdits(sourceIdentity: source.source.selectionID ?? source.storedName,
            digest: source.digest, defaultYear: year, edits: view.edits, check: check)
        guard let rows else { return nil }
        return PersonalChangeSettings(year:year,layout:view.layout,rows:rows,history:[])
    }

    func captureLegacyChangeEdits(check: @escaping () throws -> Void = {}) throws {
        guard let i = state.records.firstIndex(where:{ $0.kind == .changes }),
              let settings = try legacyChangeSettings(check:check) else { return }
        try check()
        var next = state
        next.records[i].source.personalChanges = settings
        try persist(next)
    }
}

private extension ChangeEditTable {
    typealias NoticeChange = ScheduleNotificationSnapshot.Change

    func manualNoticeEvidence(edits: [Int: ChangeRowEdit], previousEdits: [Int: ChangeRowEdit], accepted: [ScheduleChange],
                              previous: ChangeAnalysis?, year: Int, check: () throws -> Void) throws -> ChangeManualNoticeEvidence {
        let affected = Set(edits.filter { !$0.value.isEmpty }.keys).union(previousEdits.filter { !$0.value.isEmpty }.keys)
        let previousRecords = previous?.scheduleRecords ?? []
        guard let originals = try schoolNoticeRecords(defaultYear: year, check: check) else {
            return .init(personalResults: accepted.map { NoticeChange.from($0).fingerprint }.sorted(),
                         protectedPreviousResults: previousRecords.map { NoticeChange.from($0).fingerprint }.sorted(),
                         verifiedOriginals: [:], verifiedExclusions: [])
        }
        let rawByRow = Dictionary(grouping: originals, by: \.sourceRow).mapValues { records in
            records.map { (record: $0, identity: NoticeChange.from($0)) }
        }
        let currentSchool = Set(rawByRow.values.flatMap { $0.map(\.identity.fingerprint) })
        let priorEvidence = previous?.manualNoticeEvidence
        var priorSchool = Set(priorEvidence?.verifiedExclusions ?? [])
        let unverifiedPrior = Set(priorEvidence?.personalResults ?? [])
        var priorApplied = Set<NoticeChange>()
        var priorResults = [(record: ScheduleChange, applied: NoticeChange, original: String?)]()
        for record in previousRecords {
            try check()
            let applied = NoticeChange.from(record)
            let original = priorEvidence?.verifiedOriginals[applied.fingerprint] ??
                (record.personallyEdited == true || unverifiedPrior.contains(applied.fingerprint) ? nil : applied.fingerprint)
            if let original { priorSchool.insert(original) }
            priorApplied.insert(applied)
            priorResults.append((record, applied, original))
        }

        var personal = Set<String>()
        var verified = [String: String]()
        var verifiedSubjects = [String: ChangeManualNoticeEvidence.Subjects]()
        var currentApplied = Set<NoticeChange>()
        for record in accepted {
            try check()
            let actual = NoticeChange.from(record)
            currentApplied.insert(actual)
            let source = rawByRow[record.sourceRow, default: []].first { row in
                row.identity.date == actual.date && row.identity.className == actual.className && row.identity.period == actual.period
            }
            if let source {
                let original = source.identity
                let local = priorSchool.contains(original.fingerprint) && !priorApplied.contains(actual)
                if original != actual || record.personallyEdited == true || local {
                    verified[actual.fingerprint] = original.fingerprint
                    verifiedSubjects[actual.fingerprint] = .init(source.record)
                }
                if local { personal.insert(actual.fingerprint) }
            } else {
                personal.insert(actual.fingerprint)
            }
        }

        let invalid = try affected.filter { rawByRow[$0] == nil }.map { row in
            try check()
            return UnverifiedNoticeRow(table: self, row: row, year: year)
        }
        let byDate = Dictionary(grouping: invalid, by: \.date)
        let unknownDates = byDate[nil, default: []]
        var protected = Set<String>()
        for result in priorResults where !currentApplied.contains(result.applied) {
            try check()
            if result.original.map(currentSchool.contains) != false {
                protected.insert(result.applied.fingerprint)
                continue
            }
            // Compare printed values with the previous source, even if the previous display was corrected.
            let subjects = priorEvidence?.verifiedOriginalSubjects?[result.applied.fingerprint] ??
                (result.original == result.applied.fingerprint ? .init(result.record) : nil)
            let uncertain = byDate[result.record.change_date, default: []].contains { $0.mayDescribe(result.record, subjects: subjects) } ||
                unknownDates.contains { $0.mayDescribe(result.record, subjects: subjects) }
            if uncertain { protected.insert(result.applied.fingerprint) }
        }
        let exclusions = originals.filter { $0.sourceRow.flatMap { edits[$0]?.excluded } == true }
        return .init(personalResults: personal.sorted(), protectedPreviousResults: protected.sorted(),
                     verifiedOriginals: verified, verifiedExclusions: exclusions.map { NoticeChange.from($0).fingerprint }.sorted(),
                     verifiedOriginalSubjects: verifiedSubjects.isEmpty ? nil : verifiedSubjects)
    }

    struct UnverifiedNoticeRow {
        let date: String?
        let grades: Set<String>?
        let classes: ChangeNormalizer.ClassScope?
        let periods: Set<Int>?
        let before: String?
        let after: String?
        let subject: String?

        init(table: ChangeEditTable, row: Int, year: Int) {
            let values = table.values(at: row, defaultYear: year)
            let names = table.headers.map(ChangeNormalizer.text)
            let aliases = ChangeNormalizer.OptionalColumn.columns(in: names)
            func value(_ column: Int) -> String? {
                guard table.cellIssues[row]?[column] == nil else { return nil }
                let text = ChangeNormalizer.number(values[column])
                return text.isEmpty ? nil : text
            }
            func optional(_ field: ChangeNormalizer.OptionalColumn) -> String? {
                let fields = Set(aliases[field, default: []].compactMap(value))
                return fields.count == 1 ? fields.first : nil
            }
            date = table.normalizedDate(values, row: row, edit: .init(), defaultYear: year)
            grades = names.firstIndex(of: "学 年").flatMap(value).flatMap { try? Set(ChangeNormalizer.years($0)) }
            classes = names.firstIndex(of: "学科・クラス").flatMap(value).flatMap { try? ChangeNormalizer.classScope($0) }
            periods = optional(.period).flatMap { ScheduleChange.periods(in: $0).map(Set.init) }
            before = optional(.before).map(ScheduleUpdateNotice.digest)
            after = optional(.after).map(ScheduleUpdateNotice.digest)
            subject = optional(.subject).map(ScheduleUpdateNotice.digest)
        }

        func mayDescribe(_ record: ScheduleChange, subjects: ChangeManualNoticeEvidence.Subjects?) -> Bool {
            if let periods, let recordPeriods = record.detailPeriods, periods.isDisjoint(with: recordPeriods) { return false }
            if let subjects {
                if let before, before != subjects.before { return false }
                if let after, after != subjects.after { return false }
                if before == nil, after == nil, let subject, subject != subjects.after, subject != subjects.before { return false }
            }
            let id = record.displayClassName
            let parts = id.split(separator: "_").map(String.init)
            guard parts.count == 2 else { return true }
            if case .explicit(let targets) = classes, let grades {
                return grades.contains { grade in targets.contains { ChangeNormalizer.canonicalClassName(grade + "_" + $0) == id } }
            }
            if let grades, !grades.contains(parts[0]) { return false }
            if case .explicit(let targets) = classes {
                return targets.contains(parts[1]) || (parts[0] == "AI" && targets.contains("AI"))
            }
            return true
        }
    }
}
