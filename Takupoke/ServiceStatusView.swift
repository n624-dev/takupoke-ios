import SwiftUI

struct ServiceStatusView: View {
    let service: MonitoredService
    @ObservedObject var model: ServiceStatusModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var owner = UUID()
    @State private var selectedDay: ServiceStatusSnapshot.Day?
    /// The chosen day until its details open, once those of another day have left the screen.
    @State private var nextDay: ServiceStatusSnapshot.Day?
    @State private var historyRow = PopoverPassthrough.Row()
    @State private var historyFrames = HistoryFrames()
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
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 14), spacing: ServiceStatusSnapshot.historySpacing.width)],
                                  spacing: ServiceStatusSnapshot.historySpacing.height) {
                            ForEach(resource.history) { day in
                                historyCell(day)
                            }
                        }
                        // One tap for the whole grid. With a button for each day, a tap on one of these narrow days
                        // could reach the button beside it on iOS 26 (51356195966).
                        .contentShape(Rectangle())
                        .gesture(SpatialTapGesture().onEnded { tap(at: $0.location, in: resource.history) })
                        .coordinateSpace(.named(HistoryFrames.space))
                        // The whole row passes touches through, so a tap beside the days closes the details like a
                        // tap outside. The negative padding also covers the row's own margins.
                        .background { Color.clear.contentShape(Rectangle()).onTapGesture { select(nil) }.padding(-40).accessibilityHidden(true) }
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
        // A day that left the history does not reopen when it comes back.
        .onChange(of: model.cache.retained[service]?.value.history) { _, history in
            let ids = Set((history ?? []).map(\.id))
            if let day = nextDay, !ids.contains(day.id) { nextDay = nil }
            if let day = selectedDay, !ids.contains(day.id) { selectedDay = nil }
        }
        .task(id: nextDay?.id) { await openNextDay() }
        .onAppear { visible = true }
        .onDisappear { visible = false; select(nil); model.endObserving(owner) }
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
        let selected = (nextDay ?? selectedDay)?.id == day.id
        return RoundedRectangle(cornerRadius: 3)
            .fill(presentation.color)
            .frame(height: 20)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.primary, lineWidth: selected ? 2 : 0))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(HistoryFrames.space)) } action: { historyFrames.days[day.id] = $0 }
        // Pointing away closes the day it opened.
        .onHover { inside in
            if inside { select(day) } else if (nextDay ?? selectedDay)?.id == day.id { select(nil) }
        }
        // The grid takes the taps; VoiceOver and the keyboard use the day as a button.
        .accessibilityElement()
        .accessibilityLabel(Text("\(JapaneseDateDisplay.full(day.date))：\(presentation.title)"))
        .accessibilityHint(Text("その日の状態と停止時間を表示します。"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle(day) }
        .accessibilityIdentifier("status-monitor-day-\(day.id)")
        .popover(isPresented: Binding(get: { selectedDay?.id == day.id },
                                      set: { if !$0, selectedDay?.id == day.id { selectedDay = nil } }),
                 attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
            dayDetail(day)
                // Large text that does not fit next to the grid uses a sheet instead.
                .presentationCompactAdaptation(dynamicTypeSize.isAccessibilitySize ? .sheet : .popover)
                .presentationDetents([.medium])
                // Another day stays tappable while one is open, so choosing it switches the details (#260).
                // The modifier serves the sheet only: a popover still covers the screen with its dismiss region.
                .presentationBackgroundInteraction(.enabled)
                .background { PopoverPassthrough(role: .popover, row: historyRow).accessibilityHidden(true) }
        }
    }

    /// The space beside the days closes the details like a tap outside.
    private func tap(at point: CGPoint, in history: [ServiceStatusSnapshot.Day]) {
        let id = ServiceStatusSnapshot.historyDay(at: point, in: history.compactMap { day in
            historyFrames.days[day.id].map { (day.id, $0) }
        })
        if let day = history.first(where: { $0.id == id }) { toggle(day) } else { select(nil) }
    }

    private func toggle(_ day: ServiceStatusSnapshot.Day) {
        select((nextDay ?? selectedDay)?.id == day.id ? nil : day)
    }

    /// Every day waits in `nextDay` first, so that the next popover opens after the last one has closed. One popover
    /// for the whole grid instead left the other days untappable (51318789417).
    private func select(_ day: ServiceStatusSnapshot.Day?) {
        if let day, day.id == (nextDay ?? selectedDay)?.id { return }
        nextDay = day
        selectedDay = nil
    }

    /// Opens `nextDay` once UIKit has finished closing the last popover. Another choice cancels the wait.
    private func openNextDay() async {
        guard let day = nextDay else { return }
        // Waits at least once: a popover chosen just before may not be on the screen yet.
        repeat {
            do { try await Task.sleep(nanoseconds: 50_000_000) } catch { return }
        } while historyRow.showsPopover
        guard nextDay?.id == day.id else { return }
        nextDay = nil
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

/// Where each day of the history grid is. Not observed: only a tap reads it.
@MainActor
private final class HistoryFrames {
    nonisolated static let space = "status-history"
    var days: [String: CGRect] = [:]
}

/// Lets touches reach the history row while a popover from it is open (#260). SwiftUI has no such setting for
/// popovers, so one instance marks the row and another, inside the popover, passes the row to UIKit.
private struct PopoverPassthrough: UIViewRepresentable {
    enum Role { case row, popover }
    @MainActor
    final class Row {
        weak var marker: UIView?
        weak var popover: UIViewController?
        /// Also true while the popover is closing: UIKit clears the presenter when the dismissal has finished.
        var showsPopover: Bool { popover?.presentingViewController != nil }
    }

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
            guard let controller, controller.presentingViewController != nil else { return }
            row.popover = controller
            guard let cell else { return }
            // Nil for the sheet that large text uses.
            controller.popoverPresentationController?.passthroughViews = [cell]
        }
    }
}
