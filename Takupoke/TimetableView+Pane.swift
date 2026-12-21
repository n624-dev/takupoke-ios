import SwiftUI

/// #252: in a horizontally regular window the timetable keeps a side pane. With nothing selected it lists
/// the timetable changes; a tapped lesson, exam or change shows its details there instead of in a sheet.
extension TimetableView {
    var usesSidePane: Bool {
        AdaptiveLayout.usesTimetablePane(horizontal: AdaptiveLayout.sizeClass(horizontalSizeClass))
    }

    /// The sheet shows a selection only in compact width; in regular width the side pane shows it.
    func sheetSelection<Value>(_ selection: Binding<Value?>) -> Binding<Value?> {
        Binding(get: { usesSidePane ? nil : selection.wrappedValue },
                set: { if !usesSidePane { selection.wrappedValue = $0 } })
    }

    var hasDetailSelection: Bool { selectedLesson != nil || selectedSpecial != nil || selectedChange != nil }

    /// The class and week controls, moved below the fold in the tabletop posture.
    @ViewBuilder func controlSections(within bounds: ClosedRange<SchoolDate>) -> some View {
        classSection
        Section {
            TimetableWeekControls(timetable: self, bounds: bounds)
            displayModePicker
        } header: { Text(String(localized: "週の時間割", comment: "Heading for the timetable of the current week.")) }
    }
}

struct TimetableSidePane: View {
    let timetable: TimetableView
    let bounds: ClosedRange<SchoolDate>
    let showsControls: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let selection = timetable.selectedLesson {
                    timetable.lessonDetail(selection).toolbar { closeButton }
                } else if let selection = timetable.selectedSpecial {
                    timetable.specialDetail(selection).toolbar { closeButton }
                } else if let selection = timetable.selectedChange {
                    timetable.changeDetail(selection).toolbar { closeButton }
                } else {
                    List {
                        if showsControls { timetable.controlSections(within: bounds) }
                        timetable.changesSection
                    }
                    .navigationTitle("時間割変更一覧")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
    }

    private var closeButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("閉じる") { timetable.closeDetailSelections() }
                .accessibilityIdentifier("timetable-side-pane-close")
        }
    }
}
