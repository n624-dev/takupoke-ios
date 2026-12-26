import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import ZIPFoundation

/// Reads selected ZIP entries in memory. Never extracts files or follows URLs.
enum XLSXReader {
    struct PreviewTable {
        var rows: [[String]]
        var warnings: [ChangeParseError]
        var workbook: ChangeEditTable? = nil
        var defaultYear: Int? = nil

        var reviewRows: [ChangeReviewRow] {
            guard let header = try? ChangeNormalizer.headerIndex(rows) else { return [] }
            return warnings.compactMap { warning in
                guard let number = warning.row, rows.indices.contains(number - 1) else { return nil }
                let cells = rows[number - 1]
                let fields = cells.enumerated().compactMap { column, value -> ChangeReviewField? in
                    guard !ChangeNormalizer.text(value).isEmpty else { return nil }
                    let title = rows[header].indices.contains(column) ? rows[header][column] : "列\(column + 1)"
                    return ChangeReviewField(title: title, value: title == "月日" ?
                        ChangeNormalizer.readableDate(value, defaultYear: defaultYear) ?? "月日を確認" : value)
                }
                return ChangeReviewRow(id: number, warning: warning, fields: fields)
            }
        }

        func rowsExcluding(_ excluded: Set<Int>) -> [[String]] {
            rows.enumerated().map { excluded.contains($0.offset + 1) ? [] : $0.element }
        }

        func acceptedRows(defaultYear: Int?, check: () throws -> Void = {}, dateDerivedWeekdays: Bool = false, skippingRows: Set<Int> = []) throws -> [[String]] {
            guard skippingRows.isSubset(of: Set(reviewRows.filter(\.canSkip).map(\.id))) else { throw ChangeParseError(code: .unsupported) }
            if !skippingRows.isEmpty {
                // Validate populated rows before excluding them. Only placeholders
                // have no date/class fields; normal reads keep their existing path.
                let placeholders = Set(warnings.filter { $0.code == .weekdayOnly }.compactMap(\.row))
                _ = try ChangeNormalizer.resolve(rowsExcluding(placeholders), defaultYear: defaultYear,
                    check: check, allowEmptyPreview: true)
            }
            if let warning = warnings.first(where: {
                !skippingRows.contains($0.row ?? 0) && (!dateDerivedWeekdays || !$0.canCorrectWeekday)
            }) { throw warning }
            return rowsExcluding(skippingRows)
        }
    }
    static let spreadsheet = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    static let relationships = "http://schemas.openxmlformats.org/package/2006/relationships"
    static let documentRelationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    static let maximumXMLBytes = 8 * 1024 * 1024

    static func read(_ url: URL, defaultYear: Int? = nil, check: @escaping () throws -> Void = {}, dateDerivedWeekdays: Bool = false, skippingRows: Set<Int> = []) throws -> [[String]] {
        let table = try readForPreview(url, defaultYear: defaultYear, check: check)
        return try table.acceptedRows(defaultYear: defaultYear, check: check, dateDerivedWeekdays: dateDerivedWeekdays, skippingRows: skippingRows)
    }

    // Only weekday warnings are recoverable for display. All other structural
    // checks still apply, and this entry point never persists a successful result.
    static func readForPreview(_ url: URL, defaultYear: Int? = nil, check: @escaping () throws -> Void = {}) throws -> PreviewTable {
        do {
            return try withSheet(url, requested: "時間割変更", editing: false, check: check) { sheet, strings, _, _, epoch, formats in
                try readSheet(sheet, strings: strings, defaultYear: defaultYear, uses1904: epoch, formats: formats, check: check)
            }
        }
        catch let error as ChangeParseError { throw error }
        catch { throw ChangeParseError(code: .invalidArchive) }
    }

    static func withSheet<T>(_ url: URL, requested: String?, editing: Bool, check: @escaping () throws -> Void,
                             body: (XMLNode, [String], [String], String, Bool, [Int: Bool]) throws -> T) throws -> T {
        try check()
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= 50 * 1024 * 1024 else { throw ChangeParseError(code: .limit) }
        let archive = try Archive(url: url, accessMode: .read)
        var entries: [String: Entry] = [:]
        var total: UInt64 = 0
        for entry in archive {
            try check()
            let parts = entry.path.split(separator: "/", omittingEmptySubsequences: false)
            guard entries.count < 2048, entry.uncompressedSize <= 32 * 1024 * 1024 else { throw ChangeParseError(code: .limit) }
            total += entry.uncompressedSize
            guard total <= 64 * 1024 * 1024 else { throw ChangeParseError(code: .limit) }
            guard entries[entry.path] == nil, !entry.path.hasPrefix("/"), !entry.path.contains("\\"),
                  !parts.contains(".."), !parts.contains("."), entry.type != .symlink else {
                throw ChangeParseError(code: .invalidArchive)
            }
            entries[entry.path] = entry
        }
        guard entries["xl/vbaProject.bin"] == nil else { throw ChangeParseError(code: .unsupported) }
        func xml(_ path: String, root: String, namespace: String) throws -> XMLNode {
            guard let entry = entries[path], entry.type == .file else { throw ChangeParseError(code: .invalidArchive) }
            guard entry.uncompressedSize <= maximumXMLBytes else { throw ChangeParseError(code: .limit) }
            var data = Data()
            let crc = try archive.extract(entry, bufferSize: 64 * 1024, skipCRC32: false) { chunk in
                try check()
                guard data.count + chunk.count <= maximumXMLBytes else { throw ChangeParseError(code: .limit) }
                data.append(chunk)
            }
            guard data.count == entry.uncompressedSize, crc == entry.checksum else { throw ChangeParseError(code: .invalidArchive) }
            return try BoundedXML.parse(data, root: root, namespace: namespace, retainFormulaText: editing && root == "worksheet", check: check)
        }
        let workbook = try xml("xl/workbook.xml", root: "workbook", namespace: spreadsheet)
        let setting = workbook.child("workbookPr")?.attributes["date1904"] ?? "0"
        let uses1904 = ["1", "true"].contains(setting)
        if !["0", "false", "1", "true"].contains(setting) {
            throw ChangeParseError(code: .dateSystem)
        }
        guard workbook.child("externalReferences") == nil else { throw ChangeParseError(code: .unsupported) }
        let sheets = workbook.child("sheets")?.children.filter { $0.name == "sheet" } ?? []
        let names = sheets.compactMap { $0.attributes["name"] }
        let chosen = requested ?? (names.contains("時間割変更") ? "時間割変更" : names.first)
        let matching = sheets.filter { $0.attributes["name"] == chosen }
        guard let chosen, matching.count == 1, let id = matching[0].attributes["{\(documentRelationships)}id"] else {
            throw ChangeParseError(code: .missingSheet)
        }
        let rels = try xml("xl/_rels/workbook.xml.rels", root: "Relationships", namespace: relationships)
        let selected = rels.children.filter { $0.name == "Relationship" && $0.attributes["Id"] == id }
        guard selected.count == 1, selected[0].attributes["Type"] == documentRelationships + "/worksheet",
              selected[0].attributes["TargetMode", default: "Internal"] == "Internal",
              let target = selected[0].attributes["Target"], !target.contains(":"), !target.contains("%"),
              !target.contains("\\"), !target.contains("?"), !target.contains("#") else {
            throw ChangeParseError(code: .unsupported)
        }
        let path = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
        guard !path.split(separator: "/").contains(".."), !path.split(separator: "/").contains(".") else {
            throw ChangeParseError(code: .invalidArchive)
        }
        var strings: [String] = []
        if entries["xl/sharedStrings.xml"] != nil {
            let sst = try xml("xl/sharedStrings.xml", root: "sst", namespace: spreadsheet)
            for si in sst.children where si.name == "si" {
                guard strings.count < 50_000 else { throw ChangeParseError(code: .limit) }
                strings.append(try richText(si))
            }
        }
        let sheet = try xml(path, root: "worksheet", namespace: spreadsheet)
        var formats: [Int: Bool] = [:]
        if entries["xl/styles.xml"] != nil {
            let styles = try xml("xl/styles.xml", root: "styleSheet", namespace: spreadsheet)
            var custom: [Int: String] = [:]
            for format in styles.child("numFmts")?.children ?? [] {
                if let id = Int(format.attributes["numFmtId"] ?? "") { custom[id] = format.attributes["formatCode"] }
            }
            for (style, xf) in (styles.child("cellXfs")?.children ?? []).enumerated() {
                guard let id = Int(xf.attributes["numFmtId"] ?? "") else { continue }
                if [14, 15, 16, 17, 27, 28, 29, 30, 31, 34, 35, 36, 50, 51, 52, 53, 54, 57, 58].contains(id) {
                    formats[style] = false
                } else if id == 22 { formats[style] = true }
                else if let format = custom[id] {
                    let code = ChangeNormalizer.replace(format.lowercased(), #""[^"]*"|\\.|\[[^\]]*\]"#, "")
                    if (code.contains("y") && (code.contains("d") || code.contains("m"))) ||
                        (code.contains("d") && code.contains("m")) {
                        formats[style] = code.contains("h") || code.contains("s")
                    }
                }
            }
        }
        return try body(sheet, strings, names, chosen, uses1904, formats)
    }

}

// A preview is read-only and is available only for the exact source/year of a
// failed weekday check. Kept with the reader so this path is tested on Linux too.
extension MaterialLibrary {
    func needsStoredChangeAnalysis(defaultYear: Int?) -> Bool {
        localURL(for: .changes) != nil && Self.needsStoredChangeAnalysis(state, defaultYear: defaultYear)
    }

    static func needsStoredChangeAnalysis(_ state: MaterialLibraryState, defaultYear: Int?) -> Bool {
        guard let record = state.record(for: .changes) else { return false }
        let attempt = state.changeParseAttempt
        let oldFailure = attempt?.sourceDigest == record.digest &&
            (attempt?.parserVersion.map { $0 < ChangeAnalysis.parserVersion } ??
                (attempt?.failure?.code == .unknownAll))
        let oldAnalysis = state.changeAnalysis.map { $0.version < ChangeAnalysis.parserVersion } == true
        guard oldFailure || oldAnalysis else { return false }
        // This version already found that the person has to confirm the file; reading it again gives the same answer.
        if attempt?.failure?.code == .staleConfirmation, attempt?.matches(digest: record.digest, defaultYear: defaultYear) == true { return false }
        return ChangeParseAttempt.needsAnalysis(digest: record.digest, defaultYear: defaultYear,
            analysis: state.changeAnalysis, attempt: attempt,
            weekdayConsent: record.source.weekdayConsent, rowSkipConsent: record.source.rowSkipConsent,
            personalSourceIdentity: record.personalChangeIdentity(for: defaultYear))
    }

    /// Preserve the existing legacy identity before a provider refresh can
    /// replace the local copy's filename. This applies to XLSX selection only.
    func stabilizeLegacyChangeSelection() throws {
        guard let index = state.records.firstIndex(where: { $0.kind == .changes }),
              state.records[index].source.selectionID == nil else { return }
        var next = state
        next.records[index].source.selectionID = next.records[index].storedName
        try persist(next)
    }
    /// Exchange accepted results, unresolved scopes and revalidated decisions together.
    func reanalyzeChanges(defaultYear: Int?, dateDerivedWeekdays: Bool = false,
                          authorizeWeekdayCorrection: Bool = false,
                          check: @escaping () throws -> Void = {}) throws {
        guard let record = state.record(for: .changes), let url = localURL(for: .changes) else {
            throw ChangeParseError(code: .invalidArchive)
        }
        let identity = record.source.selectionID ?? record.storedName
        var skip = record.source.rowSkipConsent.flatMap {
            $0.identifies(sourceIdentity: identity, digest: record.digest, defaultYear: defaultYear) ? $0 : nil
        }
        let table = try XLSXReader.readForPreview(url, defaultYear: defaultYear, check: check)
        let rows = try table.acceptedRows(defaultYear: defaultYear, check: check,
            dateDerivedWeekdays: dateDerivedWeekdays, skippingRows: Set(skip?.rows ?? []))
        let resolution = try ChangeNormalizer.resolve(rows, defaultYear: defaultYear, check: check,
            sourceRows: table.workbook?.rows, workbook: table.workbook)
        skip?.parserVersion = ChangeAnalysis.parserVersion
        var analysis = ChangeAnalysis(sourceDigest: record.digest, sourceName: record.originalName,
            defaultYear: defaultYear, parsedAt: Date(), resolution: resolution)
        if dateDerivedWeekdays {
            analysis.weekdayConsent = ChangeWeekdayConsent(digest: record.digest,
                defaultYear: defaultYear, parserVersion: ChangeAnalysis.parserVersion)
        }
        analysis.rowSkipConsent = skip
        try check()
        do { try saveChangeAnalysis(analysis, authorizeWeekdayCorrection: authorizeWeekdayCorrection, check: check) }
        catch let error as ChangeParseError { throw error }
        catch { throw ChangeParseError(code: .storage) }
    }

    func previewChanges(defaultYear: Int? = nil, check: @escaping () throws -> Void = {}) throws -> ChangePreview {
        let previewYear = defaultYear ?? state.changeParseAttempt?.defaultYear
        guard let record = state.record(for: .changes),
              let attempt = state.changeParseAttempt,
              ((attempt.defaultYear == previewYear && attempt.failure.map({ $0.permitsPreview || [.cancelled, .storage, .staleConfirmation].contains($0.code) }) == true) ||
               state.changeAnalysis.map({ $0.matches(record: record, defaultYear: previewYear) && $0.isPartial }) == true ||
               record.source.rowSkipConsent?.matches(sourceIdentity: record.source.selectionID ?? record.storedName,
                   digest: record.digest, defaultYear: previewYear) == true),
              attempt.sourceDigest == record.digest,
              attempt.parserVersion == ChangeAnalysis.parserVersion,
              let url = localURL(for: .changes) else { throw ChangeParseError(code: .unsupported) }
        let table = try XLSXReader.readForPreview(url, defaultYear: previewYear, check: check)
        let placeholders = Set(table.warnings.filter { $0.code == .weekdayOnly }.compactMap(\.row))
        let resolution = try ChangeNormalizer.resolve(table.rowsExcluding(placeholders), defaultYear: previewYear,
            check: check, allowEmptyPreview: true, sourceRows: table.workbook?.rows, workbook: table.workbook)
        try check()
        return ChangePreview(sourceName: record.originalName, defaultYear: previewYear,
                             records: resolution.records, warnings: table.warnings, unresolvedTargets: resolution.unresolved,
                             sourceIdentity: record.source.selectionID ?? record.storedName,
                             sourceDigest: record.digest, reviewRows: table.reviewRows,
                             excludedRows: record.source.rowSkipConsent.flatMap {
                                 $0.matches(sourceIdentity: record.source.selectionID ?? record.storedName,
                                            digest: record.digest, defaultYear: previewYear) ? Set($0.rows) : nil
                             } ?? [], usesDateDerivedWeekdays: record.source.weekdayConsent?.matches(digest: record.digest, defaultYear: previewYear) == true)
    }

    func applyRowSkips(_ preview: ChangePreview, rows: Set<Int>, defaultYear: Int,
                      correctWeekdays: Bool = false,
                      check: @escaping () throws -> Void = {}) throws {
        guard preview.canSkipRows, preview.defaultYear == defaultYear,
              preview.parserVersion == ChangeAnalysis.parserVersion,
              let record = state.record(for: .changes), record.digest == preview.sourceDigest,
              (record.source.selectionID ?? record.storedName) == preview.sourceIdentity,
              let url = localURL(for: .changes), !rows.isEmpty || correctWeekdays ||
                record.source.weekdayConsent?.matches(digest: record.digest, defaultYear: defaultYear) == true else { throw ChangeParseError(code: .staleConfirmation) }
        let table = try XLSXReader.readForPreview(url, defaultYear: defaultYear, check: check)
        guard table.reviewRows == preview.reviewRows, table.warnings == preview.warnings else { throw ChangeParseError(code: .staleConfirmation) }
        let identity = record.source.selectionID ?? record.storedName
        let useDate = correctWeekdays || record.source.weekdayConsent?.matches(digest: record.digest, defaultYear: defaultYear) == true
        let filtered = try table.acceptedRows(defaultYear: defaultYear, check: check, dateDerivedWeekdays: useDate, skippingRows: rows)
        let resolution = try ChangeNormalizer.resolve(filtered, defaultYear: defaultYear, check: check,
            sourceRows: table.workbook?.rows, workbook: table.workbook)
        var analysis = ChangeAnalysis(sourceDigest: record.digest, sourceName: record.originalName,
                                      defaultYear: defaultYear, parsedAt: Date(), resolution: resolution)
        analysis.weekdayConsent = useDate ? ChangeWeekdayConsent(digest: record.digest, defaultYear: defaultYear,
                                                               parserVersion: ChangeAnalysis.parserVersion) : nil
        analysis.rowSkipConsent = rows.isEmpty ? nil : ChangeRowSkipConsent(sourceIdentity: identity, digest: record.digest,
            defaultYear: defaultYear, parserVersion: ChangeAnalysis.parserVersion, rows: rows.sorted())
        try check()
        try saveChangeAnalysis(analysis, authorizeWeekdayCorrection: correctWeekdays, authorizeRowSkip: true, check: check)
    }
}
