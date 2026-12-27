import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The full names of the timetable's subjects, teachers and rooms. They are made on this device from the saved
/// timetable files and the public syllabus, and nothing of them is downloaded or stored.
@MainActor
final class MappingModel: ObservableObject {
    /// The saved data the names are made from.
    struct Source: Sendable {
        /// Changes whenever one of the values below can have changed.
        struct Key: Equatable, Sendable {
            let materials, specials: UUID
            let syllabus: String?
            let schoolYear: Int
        }
        let key: Key
        let timetable: PDFAnalysis?
        let changes: ChangeAnalysis?
        let specials: [SpecialScheduleAnalysis]
        let syllabus: SyllabusData?

        func input() -> SchoolNames.Input {
            let year = timetable?.schoolYear ?? specials.map(\.schoolYear).max() ?? key.schoolYear
            var input = SchoolNames.Input(schoolYear: year)
            input.syllabus = syllabus
            input.weekly = (timetable?.lessons ?? []).map {
                .init(className: $0.className, subject: $0.names.subject, teacher: $0.names.teacher, room: $0.names.room)
            }
            input.weeklyLegend = timetable?.legend
            for analysis in specials where analysis.schoolYear == year {
                let lessons = analysis.lessons.map {
                    SchoolNames.Lesson(className: $0.className, subject: $0.subject, teacher: $0.teacher, room: $0.room)
                }
                switch analysis.kind {
                case .exam: input.exam += lessons; input.examLegend = analysis.legend
                case .examReturn: input.returned += lessons; input.returnLegend = analysis.legend
                }
            }
            for row in changes?.scheduleRecords ?? [] where SchoolDate(iso8601: row.change_date)?.schoolYear ?? year == year {
                let className = row.displayClassName
                input.changes.append(.init(className: className, text: row.before_subject, isRoomChange: false))
                input.changes.append(.init(className: className, text: row.after_subject, isRoomChange: row.isRoomChange))
                input.changeTeachers.append(row.teacher)
                input.changeRooms.append(row.room)
            }
            return input
        }
    }

    @Published private(set) var current: SchoolNames?
    /// True once the names were made from the saved data for the first time.
    @Published private(set) var ready = false
    private var key: Source.Key?
    private var task: Task<Void, Never>?
    private var retired = false
    private(set) var generation = UUID()

    static var protectedDataAvailable: Bool {
        #if os(iOS)
        return UIApplication.shared.isProtectedDataAvailable
        #else
        return true
        #endif
    }

    func resumeAfterRetention() { retired = false }

    /// Earlier versions downloaded the names into a database, which nothing reads any more.
    nonisolated static func removeDownloadedNames(applicationSupport: URL? = nil) {
        let manager = FileManager.default
        guard let base = applicationSupport ?? (try? manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                                 appropriateFor: nil, create: false)) else { return }
        let directory = base.appendingPathComponent("NameMappings", isDirectory: true)
        guard let files = try? manager.contentsOfDirectory(atPath: directory.path) else { return }
        for file in files where file.hasPrefix("mappings") || file == "MappingReplacement" {
            try? manager.removeItem(at: directory.appendingPathComponent(file))
        }
        if (try? manager.contentsOfDirectory(atPath: directory.path))?.isEmpty == true { try? manager.removeItem(at: directory) }
    }

    /// Makes the names again when their source changed. The current ones stay until the new ones are complete.
    func update(from source: Source) {
        guard !retired, key != source.key else { return }
        key = source.key
        task?.cancel()
        task = Task { [weak self] in
            let work = Task.detached(priority: .userInitiated) {
                try SchoolNames(source.input(), check: { try Task.checkCancellation() })
            }
            let names = await withTaskCancellationHandler { try? await work.value } onCancel: { work.cancel() }
            guard let self, !Task.isCancelled, self.key == source.key else { return }
            // Without a result, for example over the rule limit, the files' own spelling is shown.
            if self.current != names { self.current = names }
            if !self.ready { self.ready = true }
        }
    }

    /// Returns once the names of the latest source are in use.
    func waitUntilCurrent() async {
        while !Task.isCancelled, let running = task {
            await running.value
            if running == task { return }
        }
    }

    func resetForRetention() {
        retired = true
        generation = UUID()
        task?.cancel()
        task = nil
        key = nil
        current = nil
        ready = false
    }

    func names(for lesson: PDFLesson) -> TimetableLessonNames {
        guard let rules = current?.rules else { return lesson.names }
        // The choice is read only for the lessons it can change.
        let art = ArtElective.applies(to: lesson.className) && ArtElective.options(in: lesson.names.subject) != nil
            ? LessonVisibility(defaults: .standard).art(for: lesson.className) : nil
        return rules.applying(to: lesson, art: art)
    }

    func names(for change: ScheduleChange) -> ChangePresentation {
        current?.rules.presenting(change) ?? .source(change)
    }
}
