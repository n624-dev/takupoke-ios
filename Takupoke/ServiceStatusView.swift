import SwiftUI

struct ServiceStatusView: View {
    let service: MonitoredService
    @ObservedObject var model: ServiceStatusModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var owner = UUID()
    @State private var selectedDay: ServiceStatusSnapshot.Day?
    @State private var historyRow = PopoverPassthrough.Row()
    @State private var historyFrames = HistoryFrames()
    /// The selected day's place in the history grid, for the popover's arrow.
    @State private var selectedFrame = CGRect.zero
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        List {
            Section {
                StatusRow(title: service.title, status: model.cache.presentation(for: service, at: Date()),
                          date: model.cache.retained[service]?.checkedAt, dateLabel: String(localized: "このサービスの取得・確認", comment: "Date caption showing the most recent public monitoring result."))
                    .accessibilityIdentifier("status-monitor-current")
                if model.checking { LoadingRow(title: "稼働状況を確認中⋯") }
                if model.cache.failed {
                    InlineWarning("情報を更新できませんでした。現在の状況は未確認です。")
                }
                Link("公開ステータスページ", destination: ServiceStatusModel.pageURL)
            }
            Section("機能別の状態") {
                ForEach(service.featureIDs, id: \.self) { id in
                    let feature = model.functional[service]?.feature(id)
                    StatusRow(title: FunctionalStatusSnapshot.Feature.title(for: id),
                              status: model.featureStatus(id, for: service, at: Date()),
                              date: feature?.checkedAt, dateLabel: String(localized: "最終確認", comment: "Date caption showing the most recent public monitoring result."))
                        .accessibilityIdentifier("status-functional-\(id)")
                }
            }
            if let retained = model.cache.retained[service] {
                let resource = retained.value
                Section("取得した監視結果") {
                    if !model.cache.hasCurrentResource(service, at: Date()) {
                        Text("以下は前回取得した情報です。現在の状態とは異なる場合があります。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    StatusLabel(value: resource.state.presentation)
                    if let availability = resource.availability {
                        LabeledContent("公開ページの稼働率") { Text(availability, format: .percent.precision(.fractionLength(3))) }
                    }
                    if let first = resource.history.first, let last = resource.history.last {
                        let range = JapaneseDateDisplay.period(first.date, last.date)
                        LabeledContent("履歴の対象期間", value: range)
                    }
                }
                if !resource.history.isEmpty {
                    Section("日別の稼働履歴") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 14), spacing: 3)], spacing: 4) {
                            ForEach(resource.history) { day in
                                historyCell(day)
                            }
                        }
                        .coordinateSpace(.named(HistoryFrames.space))
                        // One popover for the grid, not one for each day: with two, opening the next while the last
                        // was closing could leave none open on iOS 26 (51291723392). SwiftUI replaces an item in order.
                        .popover(item: $selectedDay, attachmentAnchor: .rect(.rect(selectedFrame)),
                                 arrowEdge: .bottom) { day in
                            dayDetail(day)
                                // On iPhone, large text that does not fit next to the grid uses a sheet instead.
                                .presentationCompactAdaptation(dynamicTypeSize.isAccessibilitySize ? .sheet : .popover)
                                .presentationDetents([.medium])
                                // Another day stays tappable while one is open, so choosing it switches the details (#260).
                                // The modifier serves the sheet only: a popover still covers the screen with its dismiss region.
                                .presentationBackgroundInteraction(.enabled)
                                .background { PopoverPassthrough(role: .popover, row: historyRow).accessibilityHidden(true) }
                        }
                        // The whole row passes touches through, so a tap beside the days closes the details like a
                        // tap outside. The negative padding also covers the row's own margins.
                        .background { Color.clear.contentShape(Rectangle()).onTapGesture { selectedDay = nil }.padding(-40).accessibilityHidden(true) }
                        .background { PopoverPassthrough(role: .row, row: historyRow).accessibilityHidden(true) }
                        .accessibilityElement(children: .contain)
                        Text("古い日付から順に表示しています。日付を押すと、その日の状態を確認できます。灰色は監視対象外または未確認です。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("障害情報") {
                    if resource.incidents.isEmpty {
                        Text("取得した情報に、このサービスの障害報告はありません。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(resource.incidents) { incident in
                        DisclosureGroup {
                            if let start = incident.startsAt {
                                LabeledContent("開始") { Text(start, format: JapaneseDateDisplay.timestamp) }
                            }
                            ForEach(incident.updates) { update in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(update.publishedAt, format: JapaneseDateDisplay.timestamp)
                                        .font(.caption).foregroundStyle(.secondary)
                                    Text(ServiceStatusSnapshot.incidentText(update.message)).font(.callout)
                                }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: ServiceStatusSnapshot.incidentText(incident.title))
                                StatusLabel(value: incident.resolved ? .init(title: NSLocalizedString("解決済み", comment: "Short status displayed for a service incident."), tone: .good) :
                                    incident.state == "downtime" ? .init(title: NSLocalizedString("停止中", comment: "Short status displayed for a service incident."), tone: .unavailable) :
                                    .init(title: NSLocalizedString("詳細を確認", comment: "Short status displayed for a service incident."), tone: .unknown)).font(.caption)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("status-incident-\(incident.id)")
                        }
                    }
                }
            } else {
                Section { Text("このサービスの監視結果はまだ確認できていません。").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(service.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("稼働状況を更新", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                    .disabled(model.checking)
            }
        }
        .refreshable { await model.refresh() }
        // A refresh updates the open day's details, or closes them when the day left the history.
        .onChange(of: model.cache.retained[service]?.value.history) { _, history in
            guard let id = selectedDay?.id else { return }
            selectedDay = history?.first { $0.id == id }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false; model.endObserving(owner) }
        .task(id: visible && scenePhase == .active) {
            guard visible, scenePhase == .active else { model.endObserving(owner); return }
            model.beginObserving(owner)
            await model.refresh()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: ServiceStatusModel.refreshNanoseconds) }
                catch { break }
                guard !Task.isCancelled else { break }
                await model.refresh()
            }
        }
    }

    /// A day of the history grid. Tapping it (or pointing at it) shows that day's details (#260).
    private func historyCell(_ day: ServiceStatusSnapshot.Day) -> some View {
        let presentation = ServiceStatusSnapshot.historyPresentation(day.state)
        let selected = selectedDay?.id == day.id
        return Button {
            select(selected ? nil : day)
        } label: {
            RoundedRectangle(cornerRadius: 3)
                .fill(presentation.color)
                .frame(height: 20)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.primary, lineWidth: selected ? 2 : 0))
        }
        .buttonStyle(.plain)
        // Pointing away closes the day it opened.
        .onHover { inside in
            if inside { select(day) } else if selectedDay?.id == day.id { selectedDay = nil }
        }
        .accessibilityLabel(Text("\(JapaneseDateDisplay.full(day.date))：\(presentation.title)"))
        .accessibilityHint(Text("その日の状態と停止時間を表示します。"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("status-monitor-day-\(day.id)")
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(HistoryFrames.space)) } action: {
            historyFrames.frames[day.id] = $0
            // The grid reflows when the window's width changes.
            if selectedDay?.id == day.id { selectedFrame = $0 }
        }
    }

    private func select(_ day: ServiceStatusSnapshot.Day?) {
        // Without a day the last place stays, where the popover closes.
        if let day, let frame = historyFrames.frames[day.id] { selectedFrame = frame }
        selectedDay = day
    }

    private func dayDetail(_ day: ServiceStatusSnapshot.Day) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: JapaneseDateDisplay.fullWithWeekday(day.date))
                .font(.headline)
            StatusLabel(value: ServiceStatusSnapshot.historyPresentation(day.state))
            LabeledContent("停止時間", value: JapaneseDateDisplay.duration(day.downtime ?? 0))
            LabeledContent("メンテナンス時間", value: JapaneseDateDisplay.duration(day.maintenance ?? 0))
        }
        .padding()
        .frame(minWidth: 240, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("status-monitor-day-detail-\(day.id)")
    }

}

/// Where each day of the history grid is. Not observed, so measuring the days does not redraw the screen.
@MainActor
private final class HistoryFrames {
    nonisolated static let space = "status-history"
    var frames: [ServiceStatusSnapshot.Day.ID: CGRect] = [:]
}

/// Lets touches reach the history row while a popover from it is open (#260). SwiftUI has no such setting for
/// popovers, so one instance marks the row and another, inside the popover, passes the row to UIKit.
private struct PopoverPassthrough: UIViewRepresentable {
    enum Role { case row, popover }
    final class Row { weak var marker: UIView? }

    let role: Role
    let row: Row

    func makeUIView(context: Context) -> MarkerView {
        let view = MarkerView()
        view.isUserInteractionEnabled = false
        if role == .row { row.marker = view } else { view.row = row }
        return view
    }

    func updateUIView(_ view: MarkerView, context: Context) {
        if role == .row { row.marker = view }
    }

    final class MarkerView: UIView {
        var row: Row?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, let row else { return }
            // The list cell is the smallest UIKit view that holds the days.
            var cell = row.marker?.superview
            while let view = cell, !(view is UICollectionViewCell) { cell = view.superview }
            var responder: UIResponder? = self
            while let next = responder, !(next is UIViewController) { responder = next.next }
            var controller = responder as? UIViewController
            while let parent = controller?.parent { controller = parent }
            // Nil for the sheet that large text uses.
            guard let cell, let controller, controller.presentingViewController != nil else { return }
            controller.popoverPresentationController?.passthroughViews = [cell]
        }
    }
}
