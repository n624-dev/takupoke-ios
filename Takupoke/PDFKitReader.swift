import Foundation

#if canImport(PDFKit)
import PDFKit
import CoreGraphics

/// PDFKit opens documents and validates text; Core Graphics reads timetable
/// text placement and painted rules. Calendar selection handling stays unchanged.
/// No JavaScript, links, embedded files, or actions in a PDF are executed.
enum PDFKitReader {
    static func read(_ url: URL, kind: MaterialKind, diagnostics: PDFDiagnosticRecorder? = nil, capture: RecoveryReadCapture? = nil,
                     check: @escaping () throws -> Void = {}) throws -> [PDFPageLayout] {
        guard kind == .timetable else {
            return try readCertified(url,kind:kind,diagnostics:diagnostics,capture:capture,check:check)
        }
        // Strict uses the complete 239.1 contract. A successful legacy read is
        // not evidence that Recovery's added visibility conditions are met.
        capture?.reset()
        return try PDF239KitReader.read(url,kind:kind,diagnostics:diagnostics,check:check)
    }

    static func readSpecial(_ url: URL, diagnostics: PDFDiagnosticRecorder? = nil, capture: RecoveryReadCapture? = nil,
                            check: @escaping () throws -> Void = {}) throws -> [PDFPageLayout] {
        capture?.reset()
        return try PDF239KitReader.readSpecial(url,diagnostics:diagnostics,check:check)
    }

    static func readCertified(_ url: URL, kind: MaterialKind, diagnostics: PDFDiagnosticRecorder? = nil, capture: RecoveryReadCapture? = nil,
                     check: @escaping () throws -> Void = {}) throws -> [PDFPageLayout] {
        let recorder = kind == .timetable ? (diagnostics ?? PDFDiagnosticRecorder()) : nil
        do { return try readPages(url, kind: kind, diagnostics: recorder, capture: capture, check: check) }
        catch {
            if let recorder = recorder { throw recorder.attaching(to: error) }
            throw error
        }
    }

    /// Special schedules use individually validated PDFKit selections plus an
    /// independent content-stream visibility check. Unsupported visibility is
    /// recovered from raster pages, rather than from selectable hidden text.
    static func readCertifiedSpecial(_ url: URL, diagnostics: PDFDiagnosticRecorder? = nil, capture: RecoveryReadCapture? = nil,
                            check: @escaping () throws -> Void = {}) throws -> [PDFPageLayout] {
        do { return try readPages(url, kind: .events, diagnostics: diagnostics, capture: capture, verifyVisibility: true, dottedRules: true, check: check) }
        catch {
            if let diagnostics { throw diagnostics.attaching(to: error) }
            throw error
        }
    }

    private static func readPages(_ url: URL, kind: MaterialKind, diagnostics: PDFDiagnosticRecorder?, capture: RecoveryReadCapture?, verifyVisibility: Bool = false, dottedRules: Bool = false,
                                  check: @escaping () throws -> Void) throws -> [PDFPageLayout] {
        capture?.reset()
        diagnostics?.record(.file)
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        diagnostics?.record(.file, values: [Double(size ?? -1)])
        guard let size = size, size > 0, size <= MaterialLibrary.maximumBytes else { throw PDFParseError(code: .unreadable, branch:.b091) }
        let opened = PDFDocument(url: url)
        diagnostics?.record(.document, values: [Double(opened?.pageCount ?? -1), opened?.isLocked == true ? 1 : 0])
        guard let document = opened, !document.isLocked,
              document.pageCount > 0, document.pageCount <= 12 else { throw PDFParseError(code: .unreadable, branch:.b092) }
        capture?.begin(pageCount: document.pageCount)
        var output: [PDFPageLayout] = []
        for index in 0..<document.pageCount {
            try check()
            diagnostics?.record(.page, page: index + 1)
            guard let page = document.page(at: index), let ref = page.pageRef,
                  page.numberOfCharacters <= 100000 else {
                throw PDFParseError(code: .unreadable, page: index + 1, branch:.b093)
            }
            if verifyVisibility || kind == .timetable {
                let media = ref.getBoxRect(.mediaBox), crop = ref.getBoxRect(.cropBox)
                guard media == crop else {
                    // The viewer displays CropBox. Selectable content outside it
                    // must never become a complete timetable through MediaBox.
                    throw PDFParseError(code:.unsupported,page:index+1,stage:.rasterInput, branch:.b094)
                }
            }
            guard let string = page.string, !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw PDFParseError(code: .unsupported, page: index + 1, stage: .rasterInput, branch:.b095)
            }
            let media = ref.getBoxRect(.mediaBox)
            let rotation = ((page.rotation % 360) + 360) % 360
            guard [0, 90, 180, 270].contains(rotation) else {
                throw PDFParseError(code: .unsupported, page: index + 1, stage: .pageRotation, branch:.b096)
            }
            let transform = PDFDisplayTransform(media: media, rotation: rotation)
            diagnostics?.record(.pageText, page: index + 1,
                values: [Double(string.utf16.count), Double(page.numberOfCharacters), Double(rotation)], bounds: media)
            var glyphs: [PDFGlyph]
            var recoveryGlyphs: [PDFGlyph]? = nil
            var recoveryComplete = true
            var textPaintBounds: [PDFBox] = []
            func displayedBox(_ box: PDFBox) -> PDFBox {
                let b = transform.rect(CGRect(x:box.left,y:box.top,width:box.right-box.left,height:box.bottom-box.top))
                return PDFBox(left:Double(b.minX),top:Double(b.minY),right:Double(b.maxX),bottom:Double(b.maxY))
            }
            if kind == .timetable {
                do {
                    let drawnReader = PDFDrawnTextReader(deferFillValidation: true, check: check)
                    func transformed(_ glyph:PDFGlyph) -> PDFGlyph {
                        let b = transform.rect(CGRect(x: glyph.x, y: glyph.y, width: glyph.width, height: glyph.height))
                        return PDFGlyph(text: glyph.text, x: Double(b.minX), y: Double(b.minY),
                                        width: Double(b.width), height: Double(b.height),
                                        sourceLine: glyph.sourceLine, sourceOrder: glyph.sourceOrder)
                    }
                    glyphs = try drawnReader.read(ref,expectedText:string).map(transformed)
                    textPaintBounds = drawnReader.engine.paintedGlyphBounds.map(displayedBox)
                    recoveryGlyphs = drawnReader.engine.recoveryGlyphs.map(transformed)
                    recoveryComplete = drawnReader.engine.recoveryComplete
                } catch var error as PDFParseError { error.page = index + 1; throw error }
            } else {
                let ns = string as NSString
                guard ns.length == page.numberOfCharacters else {
                    throw PDFParseError(code: .unsupported, page: index + 1, stage: .characterMapping, branch:.b097)
                }
                diagnostics?.record(.pageSelection, page: index + 1)
                guard ns.length > 0, let pageSelection = page.selection(for: NSRange(location: 0, length: ns.length)) else {
                    throw PDFParseError(code: .unsupported, page: index + 1, stage: .textOrder, branch:.b098)
                }
                var sourceLines = [Int?](repeating: nil, count: ns.length)
                let textLines = pageSelection.selectionsByLine()
                diagnostics?.record(.lines, page: index + 1, values: [Double(textLines.count)])
                guard textLines.count <= 100000 else { throw PDFParseError(code: .limit, page: index + 1, branch:.b099) }
                var coveredUnits = 0
                for (lineID, line) in textLines.enumerated() {
                    try check()
                    let count = line.numberOfTextRanges(on: page)
                    diagnostics?.record(.lineRanges, page: index + 1, line: lineID, values: [Double(count)])
                    guard count <= 100000 else { throw PDFParseError(code: .limit, page: index + 1, branch:.b100) }
                    for rangeIndex in 0..<count {
                        let range = line.range(at: rangeIndex, on: page)
                        diagnostics?.record(.lineRange, page: index + 1, index: range.location, length: range.length, line: lineID)
                        guard range.location >= 0, range.location <= ns.length,
                              range.length >= 0, range.length <= ns.length - range.location else {
                            throw PDFParseError(code: .unsupported, page: index + 1, stage: .textOrder, branch:.b101)
                        }
                        coveredUnits += range.length
                        guard coveredUnits <= ns.length * 2 else { throw PDFParseError(code: .limit, page: index + 1, branch:.b102) }
                        for offset in range.location..<NSMaxRange(range) {
                            if let scalar = UnicodeScalar(UInt32(ns.character(at: offset))),
                               CharacterSet.whitespacesAndNewlines.contains(scalar) { continue }
                            guard sourceLines[offset] == nil || sourceLines[offset] == lineID else {
                                diagnostics?.record(.lineOffset, page: index + 1, index: offset, line: lineID,
                                                    values: [Double(sourceLines[offset] ?? -1)])
                                throw PDFParseError(code: .ambiguous, page: index + 1, stage: .textOrder, branch:.b103)
                            }
                            sourceLines[offset] = lineID
                        }
                    }
                }
                glyphs = []
                var cursor = 0
                while cursor < ns.length {
                    if cursor % 128 == 0 { try check() }
                    let range = ns.rangeOfComposedCharacterSequence(at: cursor)
                    let text = ns.substring(with: range)
                    diagnostics?.record(.characterRange, page: index + 1, index: range.location, length: range.length,
                        line: sourceLines[cursor], values: [text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0,
                        text.unicodeScalars.allSatisfy { CharacterSet.controlCharacters.contains($0) } ? 1 : 0])
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        guard let sourceLine = sourceLines[cursor],
                              (range.location..<NSMaxRange(range)).allSatisfy({ sourceLines[$0] == sourceLine }) else {
                            throw PDFParseError(code: .unsupported, page: index + 1, stage: .textOrder, branch:.b104)
                        }
                        // Keep the calendar's UTF-16 selection verification.
                        let selected = page.selection(for: range)
                        diagnostics?.record(.selection, page: index + 1, index: range.location, length: range.length,
                            line: sourceLine, values: [selected == nil ? 0 : 1, selected?.string == text ? 1 : 0],
                            bounds: selected?.bounds(for: page))
                        guard let selection = selected, selection.string == text else {
                            throw PDFParseError(code: .unsupported, page: index + 1, stage: .characterMapping, branch:.b105)
                        }
                        // The calendar path is intentionally kept unchanged.
                        let box = selection.bounds(for: page)
                        guard !box.isNull, !box.isEmpty,
                              [box.minX, box.minY, box.width, box.height].allSatisfy(\.isFinite) else {
                            // Dropping a visible character could silently change a subject or date.
                            throw PDFParseError(code: .unsupported, page: index + 1, stage: .characterMapping, branch:.b106)
                        }
                        let b = transform.rect(box)
                        diagnostics?.record(.displayBounds, page: index + 1, index: range.location, length: range.length,
                                            line: sourceLine, bounds: b)
                        glyphs.append(PDFGlyph(text: text, x: Double(b.minX), y: Double(b.minY),
                                               width: Double(b.width), height: Double(b.height),
                                               sourceLine: sourceLine, sourceOrder: cursor))
                    }
                    cursor = NSMaxRange(range)
                }
            }
            let textLayout = PDFPageLayout(width:Double(transform.width),height:Double(transform.height),glyphs:glyphs,lines:[])
            if verifyVisibility || kind == .timetable {
                do { try textLayout.requireVisibleBounds(check:check) }
                catch var error as PDFParseError { error.page = index+1; throw error }
            }
            var capturedText = textLayout
            capturedText.glyphs = recoveryGlyphs ?? glyphs
            capture?.record(page: index + 1, state: .partial, layout: capturedText)
            let reader = PDFPathReader(transform: transform, verifyVisibility: verifyVisibility || kind == .timetable, dottedRules: dottedRules, textBoxes:glyphs.map { PDFBox(left:$0.x,top:$0.y,right:$0.x+$0.width,bottom:$0.y+$0.height) }, check: check)
            diagnostics?.record(.paths, page: index + 1)
            let lines: [PDFRule]
            do {
                defer { diagnostics?.record(.paths,page:index+1,values:[Double(reader.operations),Double(reader.paintWork)]) }
                lines = try reader.read(ref)
                if reader.hasOutlinedText && kind != .timetable {
                    // Preserve the validated PDFKit selections and their source
                    // order. Reuse direct drawing only to bound outlined ink.
                    let outlineReader = PDFDrawnTextReader(deferFillValidation:true,check:check)
                    _ = try outlineReader.read(ref,expectedText:string)
                    textPaintBounds = outlineReader.engine.paintedGlyphBounds.map(displayedBox)
                }
                if reader.hasOutlinedText { try reader.validateTextPaintBounds(textPaintBounds) }
            } catch var error as PDFParseError { error.page = index + 1; throw error }
            let layout = PDFPageLayout(width: Double(transform.width), height: Double(transform.height), glyphs: glyphs, lines: lines, arrows: reader.arrows)
            if verifyVisibility || kind == .timetable {
                do { try layout.requireVisibleBounds(check:check) }
                catch var error as PDFParseError { error.page = index+1; throw error }
            }
            var capturedLayout = layout
            capturedLayout.glyphs = recoveryGlyphs ?? glyphs
            capture?.record(page: index + 1, state: glyphs.isEmpty ? .rasterOnly : recoveryComplete && !lines.isEmpty ? .complete : .partial, layout: capturedLayout)
            guard !glyphs.isEmpty else { throw PDFParseError(code: .unsupported, page: index + 1, stage: .rasterInput, branch:.b107) }
            guard !lines.isEmpty else { throw PDFParseError(code: .unsupported, page: index + 1, stage: .gridCell, branch:.b108) }
            diagnostics?.record(.pageComplete, page: index + 1,
                values: [Double(glyphs.count), Double(lines.count), Double(reader.arrows.count), Double(reader.operations)])
            output.append(layout)
        }
        diagnostics?.record(.readComplete, values: [Double(output.count)])
        capture?.finish()
        return output
    }

}
#endif
