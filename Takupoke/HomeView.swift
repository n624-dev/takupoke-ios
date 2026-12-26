import SwiftUI

struct HomeView: View {
    fileprivate enum Destination: Hashable { case accountData }
    @EnvironmentObject private var times: TimetableTimesModel
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    let openTimetable: () -> Void
    @EnvironmentObject private var mappings: MappingModel
    @State private var safariPage: SafariPage?
    @State private var linkActionOwner = UUID()
    @State private var selectedLesson: LessonSelection?
    @State private var selectedSpecial: SpecialSelection?
    @State private var selectedChange: ChangeSelection?
    @State private var selectedPersonalDay: PersonalEventDaySelection?

    private var presentation: TimetablePresentation {
        TimetablePresentation(schedule: TimetableDaySchedule(
            timetable: materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue],
            changes: materials.state.changeAnalysis, events: schoolEvents.analysis,
            specials: specialSchedules.scheduleAnalyses,
            includesChanges: true, customTimes: times.current?.data,
            sourceIndex:ApplicationData.shared.scheduleSourceIndex(materials:materials,specials:specialSchedules,events:schoolEvents)), mappings: mappings,
            sourceRecord: materials.state.record(for: .changes))
    }

    var body: some View {
        NavigationStack {
            List {
                HomeNotices()
                HomeTodayView(materials: materials, specialSchedules: specialSchedules,
                              schoolEvents: schoolEvents, selectedLesson: $selectedLesson,
                              selectedSpecial: $selectedSpecial, selectedChange: $selectedChange,
                              selectedPersonalDay: $selectedPersonalDay,
                              openTimetable: openTimetable)
                CountdownHomeSection(events: schoolEvents)
                HomeLinkSections(actionOwner: linkActionOwner) { safariPage = SafariPage(url: $0) }
            }
            .navigationTitle("たくポケ")
            .navigationDestination(for: Destination.self) { _ in AccountDataSettingsView() }
            // A Section is flattened into List rows. Keep modal presenters on
            // the single List host rather than duplicating them across rows.
            .sheet(item: $selectedLesson) { selection in
                NavigationStack { presentation.lessonDetail(selection) }
            }
            .sheet(item: $selectedSpecial) { selection in
                NavigationStack { presentation.specialDetail(selection) }
            }
            .sheet(item: $selectedChange) { selection in
                NavigationStack { presentation.changeDetail(selection) }
            }
            .sheet(item: $selectedPersonalDay) { selection in
                NavigationStack { PersonalEventDayView(day: selection.day) }
            }
            .fullScreenCover(item: $safariPage) { page in
                SafariLinkView(url: page.url) { safariPage = nil }.ignoresSafeArea()
            }
        }
    }
}

/// The notices above today's schedule. They observe the distributed data, so a check that starts or
/// ends does not evaluate the whole Home screen again.
private struct HomeNotices: View {
    @EnvironmentObject private var links: LinksModel
    @EnvironmentObject private var mappings: MappingModel
    @EnvironmentObject private var times: TimetableTimesModel
    @EnvironmentObject private var syllabus: SyllabusModel

    var body: some View {
        if let notice = updateNotice {
            Section {
                NavigationLink(value: HomeView.Destination.accountData) {
                    Label(notice, systemImage: "arrow.triangle.2.circlepath")
                }
            }
        }
        LinksPreferencesWarning(model: links)
    }

    private var updateNotice: String? {
        let linksUpdated = links.saved != nil && links.updateAvailable
        let mappingsUpdated = mappings.current != nil && mappings.updateAvailable
        let timesUpdated = times.current != nil && times.updateAvailable
        let syllabusUpdated = syllabus.current != nil && syllabus.updateAvailable
        let updated: [(Bool, String)] = [
            (linksUpdated, String(localized: "一覧")), (mappingsUpdated, String(localized: "名称データ")),
            (timesUpdated, String(localized: "授業時刻")), (syllabusUpdated, String(localized: "シラバス")),
        ]
        return StatusPresentation.updateNotice(updated.filter(\.0).map(\.1))
    }
}

private struct HomeLinkSections: View {
    @EnvironmentObject private var links: LinksModel
    let actionOwner: UUID
    let open: (URL) -> Void

    var body: some View {
        // Each list filters every saved link, so it is read once.
        let favorites = links.visibleFavorites
        let recommendations = links.visibleRecommendations
        if !favorites.isEmpty {
            Section("お気に入り") {
                ForEach(favorites) { item in
                    LinkRow(item: item, model: links, actionOwner: actionOwner, openInApp: open).equatable()
                }
            }
        }
        if !recommendations.isEmpty {
            Section("おすすめ") {
                ForEach(recommendations) { item in
                    LinkRow(item: item, model: links, actionOwner: actionOwner, openInApp: open).equatable()
                }
            }
        }
    }
}
