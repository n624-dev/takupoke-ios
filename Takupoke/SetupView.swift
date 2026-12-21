import SwiftUI

struct SetupView: View {
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    @ObservedObject var mappings: MappingModel
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    @EnvironmentObject private var notifications: ScheduleNotifications
    @State private var step = 0
    @AppStorage("notificationsSetupCompleted") private var notificationsSetupCompleted = false
    @State private var permissionTask: Task<Void, Never>?
    let finish: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case 0: AccountDataSettingsView(setupMode: true)
                case 1:
                    MaterialsView(model: materials, specialSchedules: specialSchedules,
                                  schoolEvents: schoolEvents, mappings: mappings, setupMode: true)
                case 2:
                    TimetablePrimaryClassSelection(classes: TimetableSchedule.selectableClasses, value: $selectedClasses, setupMode: true)
                default:
                    List {
                        Text("時間割変更や試験時間割の更新を通知します。通知の種類は設定で変更できます。")
                    }
                    .navigationTitle("通知")
                }
            }
            .safeAreaInset(edge: .bottom) {
                // #252: on a book-folded iPhone Duo, keep each control on one side of the fold.
                VerticalFoldReader { fold in
                    if let fold {
                        HStack(spacing: 0) {
                            HStack {
                                backButton.fixedSize()
                                Spacer(minLength: 8)
                                stepIndicator.fixedSize()
                            }
                            .frame(width: fold.minX)
                            Color.clear.frame(width: fold.width)
                            HStack {
                                Spacer(minLength: 8)
                                nextButton.fixedSize()
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                backButton.fixedSize()
                                Spacer()
                                stepIndicator.fixedSize()
                                Spacer()
                                nextButton.fixedSize()
                            }
                            VStack(spacing: 8) {
                                stepIndicator
                                HStack {
                                    backButton
                                    Spacer(minLength: 8)
                                    nextButton
                                }
                            }
                        }
                    }
                }
                .padding()
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("あとで設定") {
                        permissionTask?.cancel()
                        permissionTask = nil
                        finish()
                    }
                }
            }
        }
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private var backButton: some View {
        if step > 0 {
            Button("戻る") { step -= 1 }.disabled(permissionTask != nil)
        }
    }

    private var stepIndicator: some View {
        Text("\(step + 1) / 4").font(.footnote).foregroundStyle(.secondary)
    }

    private var nextButton: some View {
        let title: LocalizedStringKey =
            step != 3 ? "次へ" : notificationsSetupCompleted ? "はじめる" : "通知をオンにする"
        return Button {
            if step < 3 {
                step += 1
            } else if notificationsSetupCompleted {
                finish()
            } else {
                permissionTask = Task {
                    await notifications.enableFromSetup()
                    guard !Task.isCancelled else { return }
                    permissionTask = nil
                    finish()
                }
            }
        } label: {
            Text(title).multilineTextAlignment(.center)
        }
        .buttonStyle(.borderedProminent)
        .disabled(permissionTask != nil)
    }
}
