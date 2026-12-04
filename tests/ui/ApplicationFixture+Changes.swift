import SwiftUI
import UIKit
import CryptoKit
import UserNotifications
import PDFKit
import ZIPFoundation

enum SimulatorChangeRowSkipFixture {
    static var targetUpgradeEnabled: Bool { ProcessInfo.processInfo.arguments.contains("--change-target-upgrade") }
    static let targetUpgradeDay = SchoolDate(iso8601: "2032-04-05")!

    static func owns(_ url: URL) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--change-row-skip") || arguments.contains("--change-weekday-carryover")
            || arguments.contains("--change-review-warning-conflict") || arguments.contains("--change-review-warning-save")
            || FixtureWorkbookPerformance.enabled,
            let base = try? FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        else { return false }
        return url.standardizedFileURL
            == base.appendingPathComponent("FictionalChangeRowSkip/完全架空変更.xlsx").standardizedFileURL
    }

    static func seed(_ base: URL) throws {
        UserDefaults.standard.set("2032", forKey: ChangeNormalizer.schoolYearSettingKey)
        let directory = base.appendingPathComponent("FictionalChangeRowSkip", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("完全架空変更.xlsx")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        var rows = [
            ["学 年", "学科・クラス", "月日", "曜日", "時限", "変更内容", "科目(担当教員)"],
            ["1", "ZZ", "2032/7/10", "土", "1", "補講", "架空科目A"],
            ["1", "ZZ", "46343", "月", "2", "補講", "架空除外科目B"],
            ["", "", "", "火"],
            ["1", "ZZ", "2032/7/12", "月", "3", "補講", "架空科目C"],
            ["", "ES・IT", "2032/7/10", "土", "4", "補講", "架空科目D"],
            ["", "ZZ", "2032/7/12", "月", "5", "補講", "架空科目E"],
        ]
        rows += Array(repeating:[],count:192)
        rows += Array(repeating:["","","","土"],count:101)
        try writeWorkbook(rows, numericDate: true, to: url)
        let worker = MaterialWorker()
        try worker.open()
        try worker.selectFile(ScopedMaterialSelection(url), kind: .changes, control: AcquisitionControl())
        do {
            try worker.analyzeChanges(defaultYear: 2032, control: AcquisitionControl())
            throw NSError(domain: "FictionalRowSkipMustFailStrict", code: 1)
        } catch let failure as ChangeParseError {
            guard failure.code == .weekdayMismatch else { throw failure }
        }
    }

    static func seedLarge(_ base: URL) throws {
        UserDefaults.standard.set("2032", forKey: ChangeNormalizer.schoolYearSettingKey)
        let directory = base.appendingPathComponent("FictionalChangeRowSkip", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("完全架空変更.xlsx")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        let headers = ["学 年", "学科・クラス", "月日", "曜日", "時限", "変更内容", "科目(担当教員)"]
        let rows = [headers, ["", "ZZ", "2032/7/10", "土", "1", "補講", "架空修正対象"]]
            + (3...9_000).map { ["1", "ZZ", "2032/7/10", "土", "1", "補講", "架空科目\($0)"] }
        try writeWorkbook(rows, numericDate: false, to: url)
        let worker = MaterialWorker()
        try worker.open()
        try worker.selectFile(ScopedMaterialSelection(url), kind: .changes, control: AcquisitionControl())
        do {
            try worker.analyzeChanges(defaultYear: 2032, control: AcquisitionControl())
            throw NSError(domain: "FictionalLargeWorkbookMustFailStrict", code: 1)
        } catch let failure as ChangeParseError {
            guard failure.code == .year, failure.row == 2 else { throw failure }
        }
    }

    static func seedCarryover(_ base: URL, updated: Bool) throws {
        let directory = base.appendingPathComponent("FictionalChangeRowSkip", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("完全架空変更.xlsx")
        let saturday = ["", "", "", "土"], sunday = ["", "", "", "日"]
        let headers = ["学 年", "学科・クラス", "月日", "曜日", "時限", "変更内容", "科目(担当教員)"]
        var rows = [headers, ["1", "ZZ", "2032/7/10", "土", "1", "補講", "架空科目A"]]
            + Array(repeating: saturday, count: 46) + Array(repeating: sunday, count: 44)
        if updated {
            rows[2] = ["1", "ZZ", "2032/7/12", "月", "2", "補講", "架空追加科目B"]
            rows.append(sunday)
            let staged = directory.appendingPathComponent("更新-\(UUID().uuidString).xlsx")
            defer { try? FileManager.default.removeItem(at: staged) }
            try writeWorkbook(rows, numericDate: false, to: staged)
            // Replace bytes in the selected file so the real bookmark, source identity,
            // provider and freshness checks are exercised on reacquisition.
            let bytes = try Data(contentsOf: staged)
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: bytes)
            return
        }
        UserDefaults.standard.set("2032", forKey: ChangeNormalizer.schoolYearSettingKey)
        try writeWorkbook(rows, numericDate: false, to: url)
        let worker = MaterialWorker()
        try worker.open()
        try worker.selectFile(ScopedMaterialSelection(url), kind: .changes, control: AcquisitionControl())
        guard let library = worker.library, let record = library.state.record(for: .changes) else {
            throw ChangeParseError(code: .invalidArchive)
        }
        let view = try library.changeEditor(year: 2032)
        let edits = Dictionary(uniqueKeysWithValues: (3...92).map { ($0, ChangeRowEdit(excluded: true)) })
        try library.saveChangeEditor(view, year: 2032, expectedIdentity: record.source.selectionID ?? record.storedName,
            expectedDigest: record.digest, edits: edits, manual: true, check: {})
    }

    static func seedStoredTargetUpgrade(_ base: URL, resolving: Bool) throws {
        let library = try LocalMaterialDatabase.openLibrary(root: base.appendingPathComponent("SchoolMaterialsSQLite"))
        let today = SchoolDate.today()
        let day = targetUpgradeDay.iso8601
        let headers = ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更後"]
        func acquire(_ rows: [[String]]) throws -> String {
            let workbook = library.newStagingURL()
            try writeWorkbook([headers] + rows, numericDate: false, to: workbook)
            let bytes = try Data(contentsOf: workbook)
            let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            try library.commit(staged: workbook, kind: .changes, source: .init(), originalName: "架空対象確認.xlsx",
                byteCount: bytes.count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
            return digest
        }
        if !resolving {
            _ = try acquire([["3", "IT", day, "1", "補講", "架空前回変更A"]])
            try library.reanalyzeChanges(defaultYear: today.schoolYear)
        }
        let rows = [
            ["1", "全", "2026/6/4", "2", "補講", "架空自動対象A"],
            ["AI", "全", "2026/6/4", "3", "補講", "架空自動対象B"],
            ["3", resolving ? "IT" : "全", day, "1", "補講", "架空解決変更C"],
            ["3", "IT", day, "2", "補講", "架空確定変更D"],
            ["4", "IT", day, "3", "補講", "架空別クラス変更E"],
        ]
        let digest = try acquire(rows)
        if resolving {
            try library.reanalyzeChanges(defaultYear: today.schoolYear)
            return
        }
        var beforeUpgrade = library.state
        beforeUpgrade.changeParseAttempt = .init(date: Date(), sourceDigest: digest, defaultYear: today.schoolYear,
            failure: .init(code: .unknownAll, row: 2), parserVersion: 16)
        try library.persist(beforeUpgrade)
    }

    static func seedReviewWarnings(_ base: URL) throws {
        let year = 2032
        UserDefaults.standard.set(String(year), forKey: ChangeNormalizer.schoolYearSettingKey)
        let directory = base.appendingPathComponent("FictionalChangeRowSkip", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("完全架空変更.xlsx")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        try writeWorkbook([
            ["学 年", "学科・クラス", "月日", "曜日", "時限", "変更内容", "科目(担当教員)"],
            ["1", "ZZ", "2032/7/10", "土", "1", "補講", "架空保存前科目A"],
        ], numericDate: false, to: url)
        let worker = MaterialWorker()
        try worker.open()
        try worker.selectFile(ScopedMaterialSelection(url), kind: .changes, control: AcquisitionControl())
        try worker.analyzeChanges(defaultYear: year, control: AcquisitionControl())
        guard ProcessInfo.processInfo.arguments.contains("--change-review-warning-conflict") else { return }

        // A previous version left an ambiguous decision whose old column
        // label is no longer present. Let the real editor restore and test it.
        guard let library = worker.library,
            let recordIndex = library.state.records.firstIndex(where: { $0.kind == .changes })
        else { throw ChangeParseError(code: .storage) }
        let review = try library.changeEditor(year: year)
        let original = review.table.original(at: 2)
        let prior = ChangeEdits.Entry(row: 7, original: original, occurrences: 1,
            edit: ChangeRowEdit(values: [6: "架空旧科目"]), valueLabels: [6: "架空廃止列"])
        var next = library.state
        next.records[recordIndex].source.personalChanges = PersonalChangeSettings(
            year: year, layout: review.layout, rows: nil, history: [prior],
            reviewedDigest: next.records[recordIndex].digest, ambiguousRows: [2],
            ambiguousOriginals: [original], ambiguousLayout: review.layout)
        try library.persist(next)
    }

    static func failReviewWriteOnce() throws {
        guard ProcessInfo.processInfo.arguments.contains("--change-review-warning-save") else { return }
        let defaults = UserDefaults.standard
        let attempted = "fixture.personalChangeWriteAttempted"
        guard !defaults.bool(forKey: attempted) else { return }
        defaults.set(true, forKey: attempted)
        throw ChangeParseError(code: .storage)
    }

    private static func writeWorkbook(_ rows: [[String]], numericDate: Bool, to url: URL) throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let pkg = "http://schemas.openxmlformats.org/package/2006/relationships"
        let sheet = rows.enumerated().map { index, cells in
            "<row r=\"\(index + 1)\">"
                + cells.enumerated().map { column, value in
                    if value.isEmpty { return "" }
                    let ref = String(UnicodeScalar(65 + column)!) + String(index + 1)
                    if numericDate && ref == "C3" { return "<c r=\"C3\"><v>46343</v></c>" }
                    return "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(value)</t></is></c>"
                }.joined() + "</row>"
        }.joined()
        let entries = [
            "xl/workbook.xml":
                "<workbook xmlns=\"\(ns)\" xmlns:q=\"\(rel)\"><sheets><sheet name=\"時間割変更\" sheetId=\"1\" q:id=\"s1\"/></sheets></workbook>",
            "xl/_rels/workbook.xml.rels":
                "<Relationships xmlns=\"\(pkg)\"><Relationship Id=\"s1\" Type=\"\(rel)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>",
            "xl/worksheets/sheet1.xml":
                "<worksheet xmlns=\"\(ns)\"><sheetData>\(sheet)</sheetData></worksheet>",
        ]
        // Release the writer before the real provider/reader opens the archive.
        let archive = try Archive(url: url, accessMode: .create)
        for (path, text) in entries.sorted(by: { $0.key < $1.key }) {
            let data = Data(text.utf8)
            try archive.addEntry(
                with: path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate
            ) { position, size in
                data.subdata(in: Int(position)..<(Int(position) + size))
            }
        }
    }
}
