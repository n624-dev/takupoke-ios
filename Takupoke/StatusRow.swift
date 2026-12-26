import SwiftUI
import UniformTypeIdentifiers

extension StatusPresentation {
    func omittingRepeatedDetail(_ message: String?) -> Self {
        guard let message, detail == message else { return self }
        return .init(title: title, tone: tone, updateState: updateState)
    }

    var color: Color {
        switch tone {
        case .good: return .green
        case .checking: return .blue
        case .neutral, .unknown: return .secondary
        case .attention: return .orange
        case .unavailable: return .red
        }
    }
}

struct StatusLabel: View {
    let value: StatusPresentation
    var body: some View {
        Label(value.title, systemImage: value.symbol)
            .foregroundStyle(value.color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct StatusRow: View {
    let title: String
    let status: StatusPresentation
    var subtitle: String? = nil
    var date: Date? = nil
    var dateLabel = String(localized: "最終確認")
    /// The status screen lists states only; causes and dates are on each item's detail screen.
    var showsDetail = true

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline).foregroundStyle(.primary)
            if let subtitle {
                Text(verbatim: subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? nil : 2)
            }
            StatusLabel(value: status).font(.subheadline)
            if showsDetail, let detail = status.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            if let date {
                Text("\(dateLabel)：\(date.formatted(JapaneseDateDisplay.timestamp))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct FileSelectionRequest: Identifiable {
    enum Target { case material(MaterialKind), special(SpecialScheduleKind) }
    let id = UUID()
    let target: Target
    var type: UTType {
        if case .material(.changes) = target { return UTType(filenameExtension: "xlsx") ?? .data }
        return .pdf
    }
    var instruction: String {
        switch target {
        case .material(.changes): return String(localized: "時間割変更のExcelファイルを選んでください")
        case .material: return String(localized: "通常時間割のPDFを選んでください")
        case .special(let kind): return String(localized: "\(kind.title)のPDFを選んでください")
        }
    }
}

struct FileRefreshControls: View {
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specials: SpecialSchedulesModel
    @ObservedObject private var center = FileCheckCenter.shared
    @ObservedObject private var fileStages = FileStageActivity.shared
    private var paused: Bool { materials.fileRefreshQueue.suspended || specials.fileRefreshQueue.suspended }
    private var busy: Bool {
        materials.busy || specials.busy || !FilePipeline.shared.activeSources.isEmpty
    }
    private var hasRefreshableSelection: Bool {
        (materials.ready && (materials.state.record(for: .timetable) != nil || materials.state.record(for: .changes) != nil)) ||
            (specials.ready && !specials.sources.isEmpty)
    }

    private struct ActiveFile: Identifiable {
        let source: FileRefreshDiagnostics.Source
        let status: FilePipeline.Status
        var id: String { source.rawValue }
    }
    /// The rows take their status as data. Read inside the row closure instead, the list had no changed
    /// input and kept the first status on screen after the work had ended.
    private var activeFiles: [ActiveFile] {
        let observation = FilePipeline.shared.observation
        return [FileRefreshDiagnostics.Source.timetable, .changes, .exam, .examReturn].compactMap { source in
            guard observation.activeSources.contains(source), let status = observation.statuses[source] else { return nil }
            return ActiveFile(source: source, status: status)
        }
    }

    private var summary: StatusPresentation {
        var values = [MaterialKind.timetable, .changes].map { materials.fileStatus($0) } +
            SpecialScheduleKind.allCases.map { specials.fileStatus($0) }
        if !materials.ready {
            values.append(.init(title: String(localized: "通常時間割・時間割変更の保存データを確認"), tone: materials.failed ? .unavailable : .checking))
        }
        if !specials.ready {
            values.append(.init(title: String(localized: "試験・返却の保存データを確認"), tone: specials.failed ? .unavailable : .checking))
        }
        return .summary(values, checking: busy, paused: paused)
    }
    var body: some View {
        StatusLabel(value: summary).accessibilityIdentifier("files-summary")
        StatusRow(title: String(localized: "ファイルの自動確認"),
                  status: .automaticFileChecks(materialsPaused: materials.fileRefreshQueue.suspended,
                                               specialsPaused: specials.fileRefreshQueue.suspended))
            .accessibilityIdentifier("files-automatic-checks")
        ForEach(activeFiles) { file in
            StatusRow(title: file.source.title, status: file.status.presentation)
                .accessibilityIdentifier("file-check-active-\(file.source.rawValue)")
        }
        Button("選択したファイルの更新を確認", systemImage: "arrow.clockwise") {
            center.checkSelectedFiles(materials: materials, specials: specials)
        }
        .disabled(busy || !hasRefreshableSelection)
        if let run = center.selectedFiles {
            FileCheckRunView(run: run)
        } else if !busy && (materials.lastOperationWasCancelled || specials.lastOperationWasCancelled) {
            StatusLabel(value: .init(title: String(localized: "前回の処理を中止しました"), tone: .neutral))
                .font(.footnote)
        }
        if busy {
            Button("処理を中止", role: .cancel) {
                materials.cancelCurrentOperation(); specials.cancelCurrentOperation()
                center.cancelRunning()
            }
            .disabled(!busy)
        }
        if paused {
            Button("自動確認を再開", systemImage: "play") {
                FileRefreshQueue.setPausedByUser(false)
                materials.resumeAutomaticChecks(); specials.resumeAutomaticChecks()
            }
            .disabled(busy)
            Text("自動確認を一時停止しています。次にアプリを開き直すと再開します。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct FileRefreshMenu: View {
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specials: SpecialSchedulesModel
    var body: some View {
        Menu("ファイルの操作", systemImage: "ellipsis.circle") {
            if materials.fileRefreshQueue.suspended || specials.fileRefreshQueue.suspended {
                Button("自動確認を再開", systemImage: "play") {
                    FileRefreshQueue.setPausedByUser(false)
                    materials.resumeAutomaticChecks(); specials.resumeAutomaticChecks()
                }.disabled(materials.busy || specials.busy)
            } else {
                Button("自動確認を一時停止", systemImage: "pause") {
                    FileRefreshQueue.setPausedByUser(true)
                    materials.pauseAutomaticChecks(); specials.pauseAutomaticChecks()
                }
            }
        }
        .accessibilityIdentifier("file-refresh-menu")
    }
}

