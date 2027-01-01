import SwiftUI
import Combine
import UIKit

struct ContentView: View {
    private enum Tab: Hashable { case home, learning, timetable, settings }

    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Tab = .home
    @State private var timetableTodayRequest: UUID?
    @State private var timetableUpdateRequest: ScheduleUpdateNotice?
    /// The opened countdown notification, shown in this window only (#252: one window takes it).
    @State private var openedCountdown: ScheduleNotifications.CountdownDestination?
    /// This window's scene, to match a notification's target scene.
    @State private var sceneID: String?
    @StateObject private var application = ApplicationData.shared
    private var dataReady: Bool { application.readyForCurrentPeriod }
    private var loadedPeriod: SchoolDataPeriod? { application.loadedPeriod }
    private var retentionFailure: Bool { application.retentionFailure }
    private var retentionNotice: Bool { application.retentionNotice }
    @AppStorage("setupPresented") private var setupPresented = false
    @State private var showingSetup = false
    @State private var protectedDataAvailable = UIApplication.shared.isProtectedDataAvailable
    @ObservedObject private var notifications = ApplicationData.shared.notifications
    private let materials = ApplicationData.shared.materials
    private let specialSchedules = ApplicationData.shared.specialSchedules
    private let schoolEvents = ApplicationData.shared.schoolEvents
    private let mappings = ApplicationData.shared.mappings
    private let links = ApplicationData.shared.links
    private let account = ApplicationData.shared.account
    private let boundaryCheck = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if dataReady { tabs }
            else {
                NavigationStack { VStack(spacing: 16) {
                    if retentionFailure {
                        InlineWarning(verbatim: application.retentionFailureMessage)
                        Button("再試行") { Task { await activate() } }
                        if protectedDataAvailable {
                            NavigationLink("公開の学校行事") { SchoolEventsSettingsView(model: schoolEvents) }
                            NavigationLink("カウントダウン") {
                                CountdownManagementView(events: schoolEvents)
                                    .task { schoolEvents.loadIfNeeded(); application.updatePublicCountdown() }
                            }
                        }
                    } else { LoadingRow(title: "読み込み中⋯") }
                }.padding() }
            }
        }
        .alert("保存期間の復旧", isPresented: Binding(get: { application.recoveredRetention != nil },
            set: { if !$0 { application.recoveredRetention = nil } })) {
            Button("閉じる", role: .cancel) { application.recoveredRetention = nil }
        } message: { Text(application.recoveredRetention ?? "") }
        .environmentObject(account)
        .environmentObject(links)
        .environmentObject(mappings)
        .environmentObject(application.notifications)
        .environmentObject(application.countdown)
        .environmentObject(application.times)
        .environmentObject(application.syllabus)
        .environmentObject(application.syllabusDepartment)
        .onChange(of: scenePhase) { phase in
            if phase == .active { BackgroundRefresh.noteForeground(); Task { await activate() } }
            // #252: with several iPad windows, one window moving to the background must not stop the
            // app-wide file monitoring; the app notification below covers the last window.
            else if phase == .background, UIApplication.shared.applicationState == .background { setFileMonitoring(false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            setFileMonitoring(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            if scenePhase == .active { schoolEvents.reevaluate(); application.updateCountdown() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            protectedDataAvailable = true
            if scenePhase == .active { Task { await activate() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            protectedDataAvailable = false
        }
        .onReceive(boundaryCheck) { _ in
            if scenePhase == .active, loadedPeriod != SchoolDataPeriod.current() {
                Task { await activate() }
            }
        }
        .task { await activate() }
        // Another window's scene going away or to the background hands a deferred notification back.
        .onReceive(NotificationCenter.default.publisher(for: UIScene.didEnterBackgroundNotification)) { _ in openPendingScheduleUpdate(); openPendingCountdown() }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) { _ in openPendingScheduleUpdate(); openPendingCountdown() }
        .background(SceneIdentifierReader { id in
            sceneID = id
            openPendingScheduleUpdate()
            openPendingCountdown()
        })
        .sheet(item: Binding(get: { dataReady ? openedCountdown : nil },
                             set: { openedCountdown = $0 })) { destination in
            NavigationStack {
                CountdownNotificationDestination(destination: destination, events: schoolEvents)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { openedCountdown = nil } } }
            }
            .environmentObject(application.countdown)
        }
        .onChange(of: dataReady) { ready in
            if !ready { showingSetup = false }
            else { openPendingScheduleUpdate(); openPendingCountdown() }
        }
        .onChange(of: notifications.openedUpdate, initial: true) { _, _ in openPendingScheduleUpdate() }
        .onChange(of: notifications.openedCountdown?.id, initial: true) { _, _ in openPendingCountdown() }
        .onChange(of: scenePhase) { _, _ in openPendingScheduleUpdate(); openPendingCountdown() }
        .onChange(of: showingSetup) { _, _ in openPendingScheduleUpdate() }
        .onChange(of: retentionNotice) { _, _ in openPendingScheduleUpdate() }
        .onReceive(setupReadiness) { ready in
            if ready {
                // Published emits before the final model assignment.
                Task { @MainActor in offerSetupIfNeeded() }
            }
        }
        .fullScreenCover(isPresented: $showingSetup) {
            SetupView(materials: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents,
                      mappings: mappings, finish: { setupPresented = true; showingSetup = false })
                .environmentObject(account).environmentObject(links).environmentObject(mappings)
                .environmentObject(application.notifications)
                .environmentObject(application.times)
                .environmentObject(application.syllabus)
                .environmentObject(application.syllabusDepartment)
        }
        .alert("保存データを削除しました", isPresented: $application.retentionNotice) {
            Button("設定する") { showingSetup = true }
            Button("あとで", role: .cancel) { setupPresented = true }
        } message: {
            Text("保存期間が切り替わりました。ファイルの再選択と授業時刻の再取得が必要です。リンク一覧とシラバスは自動で取得し直します。")
        }
    }

    private func openPendingScheduleUpdate() {
        guard dataReady, scenePhase == .active, UIApplication.shared.isProtectedDataAvailable,
              !retentionNotice, !showingSetup, let update = notifications.openedUpdate,
              !belongsToAnotherWindow(notifications.openedUpdateSceneID) else { return }
        timetableTodayRequest = nil
        timetableUpdateRequest = update
        selectedTab = .timetable
        notifications.openedUpdate = nil
    }

    /// Moves an opened countdown notification into the first active window that can show it, so with
    /// several iPad windows only that one shows the sheet and closing it does not close another window's
    /// sheet. Until the data is ready it stays shared, so closing a window does not lose it.
    private func openPendingCountdown() {
        guard dataReady, scenePhase == .active, let destination = notifications.openedCountdown,
              !belongsToAnotherWindow(destination.sceneID) else { return }
        openedCountdown = destination
        notifications.openedCountdown = nil
    }

    /// Whether iOS opened a notification for another window that is on the screen. That window takes it when
    /// its own check runs (it may still be becoming active).
    private func belongsToAnotherWindow(_ target: String?) -> Bool {
        guard let target, target != sceneID else { return false }
        return UIApplication.shared.connectedScenes.contains {
            $0.session.persistentIdentifier == target &&
                ($0.activationState == .foregroundActive || $0.activationState == .foregroundInactive)
        }
    }

    private var setupReadiness: AnyPublisher<Bool,Never> {
        Publishers.CombineLatest3(materials.$ready,specialSchedules.$ready,application.times.$ready)
            .map { $0 && $1 && $2 }.removeDuplicates().eraseToAnyPublisher()
    }

    private func offerSetupIfNeeded() {
        guard dataReady, !retentionNotice, materials.ready, specialSchedules.ready, application.times.ready else { return }
        // Setup opened from Settings also continues where iOS ended the app.
        if SetupView.takeInterruptionAtLaunch() { showingSetup = true; return }
        guard !setupPresented else { return }
        let hasFiles = materials.state.record(for: .timetable) != nil ||
            materials.state.record(for: .changes) != nil || !specialSchedules.sources.isEmpty
        // Links and the syllabus come by themselves, so they do not show whether the app was set up.
        // Setup that was left halfway continues, even though some of the data is already here.
        if SetupView.isInterrupted || (!hasFiles && application.times.current == nil) { showingSetup = true }
        else { setupPresented = true }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            HomeView(materials: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents) {
                timetableTodayRequest = UUID()
                selectedTab = .timetable
            }
                .tabItem { Label("ホーム", systemImage: "house") }.tag(Tab.home)
            LearningView(links: links)
                .tabItem { Label("学習", systemImage: "books.vertical") }.tag(Tab.learning)
            TimetableView(model: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents, mappings: mappings, todayRequest: $timetableTodayRequest, updateRequest: $timetableUpdateRequest)
                .tabItem { Label("時間割", systemImage: "calendar") }.tag(Tab.timetable)
            SettingsView(materials: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents, mappings: mappings)
                .tabItem { Label("設定", systemImage: "gearshape") }.tag(Tab.settings)
        }
        .onChange(of: selectedTab) { tab in
            guard tab == .learning else { return }
            Task { await links.refresh() }
            Task { await application.syllabusDepartment.refresh() }
        }
    }

    @MainActor private func activate() async {
        await application.activate()
    }

    @MainActor private func setFileMonitoring(_ foreground: Bool) {
        application.setFileMonitoring(foreground)
        // Both the scene phase and the app notification arrive for one move to the background (#261).
        if !foreground { BackgroundRefresh.scheduleOnEnteringBackground() }
    }
}

/// Reports the persistent identifier of the scene that shows this view (#252: per-window routing).
private struct SceneIdentifierReader: UIViewRepresentable {
    let changed: (String?) -> Void

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.changed = changed
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) { view.changed = changed }

    final class ReaderView: UIView {
        var changed: ((String?) -> Void)?
        private var reported: String?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            let id = window?.windowScene?.session.persistentIdentifier
            guard id != reported else { return }
            reported = id
            // Not during the view update that attached it.
            DispatchQueue.main.async { [weak self] in self?.changed?(id) }
        }
    }
}
