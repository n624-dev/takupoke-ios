import SwiftUI

struct HomeView: View {
    private enum Destination: Hashable { case accountData }
    @EnvironmentObject private var times: TimetableTimesModel
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    let openTimetable: () -> Void
    @EnvironmentObject private var links: LinksModel
    @EnvironmentObject private var mappings: MappingModel
    @State private var safariPage: SafariPage?
    @State private var linkActionOwner = UUID()
    @State private var selectedLesson: LessonSelection?
    @State private var selectedSpecial: SpecialSelection?
    @State private var selectedChange: ChangeSelection?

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
                if let notice = updateNotice {
                    Section {
                        NavigationLink(value: Destination.accountData) {
                            Label(notice, systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }
                LinksPreferencesWarning(model: links)
                HomeTodayView(materials: materials, specialSchedules: specialSchedules,
                              schoolEvents: schoolEvents, selectedLesson: $selectedLesson,
                              selectedSpecial: $selectedSpecial, selectedChange: $selectedChange,
                              openTimetable: openTimetable)
                CountdownHomeSection(events: schoolEvents)
                if !links.visibleFavorites.isEmpty {
                    Section("お気に入り") {
                        ForEach(links.visibleFavorites) { item in
                            LinkRow(item: item, model: links, actionOwner: linkActionOwner) { safariPage = SafariPage(url: $0) }.equatable()
                        }
                    }
                }
                if !links.visibleRecommendations.isEmpty {
                    Section("おすすめ") {
                        ForEach(links.visibleRecommendations) { item in
                            LinkRow(item: item, model: links, actionOwner: linkActionOwner) { safariPage = SafariPage(url: $0) }.equatable()
                        }
                    }
                }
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
            .fullScreenCover(item: $safariPage) { page in
                SafariLinkView(url: page.url) { safariPage = nil }.ignoresSafeArea()
            }
        }
    }

    private var updateNotice: String? {
        let linksUpdated = links.saved != nil && links.updateAvailable
        let mappingsUpdated = mappings.current != nil && mappings.updateAvailable
        switch (linksUpdated, mappingsUpdated, times.updateAvailable) {
        case (true, true, true): return String(localized: "一覧・名称データ・授業時刻に更新があります")
        case (true, false, true): return String(localized: "一覧・授業時刻に更新があります")
        case (false, true, true): return String(localized: "名称データ・授業時刻に更新があります")
        case (false, false, true): return String(localized: "授業時刻に更新があります")
        case (true, true, false): return String(localized: "一覧・名称データに更新があります")
        case (true, false, false): return String(localized: "一覧に更新があります")
        case (false, true, false): return String(localized: "名称データに更新があります")
        case (false, false, false): return nil
        }
    }
}
