"""Instrument generated Simulator copies at recovery and workbook I/O boundaries."""


def once(text, marker, replacement):
    if text.count(marker) != 1:
        raise ValueError(f"warning fixture insertion point missing or duplicated: {marker}")
    return text.replace(marker, replacement)


def instrument_coordinator(text):
    source = '                let source = kind == .timetable ? await app.materials.recoverySource() : await app.specialSchedules.recoverySource(kind == .exam ? .exam : .examReturn)'
    text = once(text, source, f'''                let acquisition = SimulatorRecoveryWarningFixture.acquisition()
{source}
                let availableSource = SimulatorRecoveryWarningFixture.sourceLookupUnavailable ? nil : source
'''.rstrip())
    text = once(text, '                guard let source else {',
                '                guard let source = availableSource else {')
    verify = '                try self.check(operation)\n                let preparationWorker'
    text = once(text, verify, '''                try self.check(operation)
                if case .recognized = acquisition {
                    // Inject captured document input before running the real validator/engine.
                    try RecoveryConversion.verifyFile(source, check: { try self.check(operation) })
                    let document = SimulatorRecoveryWarningFixture.document(for: source)
                    self.pendingDocument = document
                    await self.run(document, source: source, operation: operation, control: preparationControl)
                    return
                }
                let preparationWorker''')
    pages = '                    var pages = source.captured'
    text = once(text, pages, pages + '''
                    if acquisition != .native {
                        pages = [RecoveryReadPage(page: 1, state: .rasterOnly, layout: nil)]
                    }''')
    needs_ocr = '                    if needsOCR {'
    text = once(text, needs_ocr, needs_ocr + '''
                        switch acquisition {
                        case .readFailure: throw PDFParseError(code: .ambiguous, stage: .rasterInput)
                        case .waitForUserCancellation:
                            // Keep this isolated recognition input in flight until a real cancel.
                            try await Task.sleep(for: .seconds(60))
                            throw PDFParseError(code: .ambiguous, stage: .rasterInput)
                        case .ignoreCancellation:
                            // Like an SDK call that goes on after a cancel and returns late.
                            await SimulatorRecoveryWarningFixture.workIgnoringCancellation()
                        case .cancelled: throw CancellationError()
                        case .native, .recognized: break
                        }''')
    providers = '            let providers: [any LocalRecoveryProvider] = LocalAIFeaturePolicy.enabled ? [SystemLanguageRecoveryProvider()] + (await LocalRecoveryModelManager.shared.providers(lease:operation)) : []'
    return once(text, providers, '''            let providers: [any LocalRecoveryProvider]
            if SimulatorRecoveryWarningFixture.modelRuntimeFailure {
                providers = SimulatorRecoveryWarningFixture.runtimeProviders()
            } else if SimulatorRecoveryWarningFixture.modelUnavailable {
                providers = []
            } else {
                providers = LocalAIFeaturePolicy.enabled ? [SystemLanguageRecoveryProvider()] + (await LocalRecoveryModelManager.shared.providers(lease:operation)) : []
            }''')


def instrument(filename, text):
    if filename == 'RecoveryWaitWatch.swift':
        text = once(text, '    static let slowAfter = ', '    static let slowAfter = SimulatorRecoveryWarningFixture.ignoresCancellation ? 3 : ')
        return once(text, '    static let endingLimit = ', '    static let endingLimit = SimulatorRecoveryWarningFixture.ignoresCancellation ? 5 : ')
    if filename == 'PDFRecoveryCoordinator.swift':
        return instrument_coordinator(text)
    if filename == 'LocalRecoveryModelManager.swift':
        marker = '        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("LocalRecoveryModels",isDirectory:true)'
        return once(text, marker, '''        let directory = SimulatorRecoveryWarningFixture.modelUnavailable ? "FixtureRecoveryModelReadWarning" : "LocalRecoveryModels"
        return FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent(directory, isDirectory:true)''')
    if filename == 'MaterialWorker+Analysis.swift':
        return once(text, '        try library.savePDFAnalysis(analysis)\n        timetableFailure = nil',
                    '        try SimulatorRecoveryWarningFixture.failAdoptionWriteOnce()\n        try library.savePDFAnalysis(analysis)\n        timetableFailure = nil')
    if filename == 'ChangeWorkbookEditor.swift':
        marker = '        try persist(next)\n    }\n\n    /// Re-anchor'
        return once(text, marker, '        if manual { try SimulatorChangeRowSkipFixture.failReviewWriteOnce() }\n' + marker)
    if filename == 'ChangeWorkbookEditorView.swift':
        marker = 'text: $view.table.headers[column])\n                                .textFieldStyle(.roundedBorder)'
        return once(text, marker, marker + '\n                                .accessibilityIdentifier("change-editor-header-\\(column)")')
    return text
