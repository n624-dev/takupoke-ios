import SwiftUI
import WidgetKit

// #250 prototype: a Small widget with the next lesson of today, read from the snapshot the app
// writes into the App Group (WidgetSnapshot.swift).
@main
struct TakupokeWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextLessonWidget()
    }
}

struct NextLessonEntry: TimelineEntry {
    let date: Date
    let display: WidgetSnapshot.Display
}

struct NextLessonProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextLessonEntry {
        NextLessonEntry(date: Date(), display: .stale)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextLessonEntry) -> Void) {
        let now = Date()
        completion(NextLessonEntry(date: now, display: WidgetSnapshotStore.load()?.display(at: now) ?? .stale))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextLessonEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshotStore.load()
        let dates = [now] + (snapshot?.refreshDates(after: now) ?? [])
        let entries = dates.map { NextLessonEntry(date: $0, display: snapshot?.display(at: $0) ?? .stale) }
        // The app reloads the timeline whenever it writes a new snapshot.
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct NextLessonView: View {
    let entry: NextLessonEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch entry.display {
            case .lesson(let lesson, let inProgress, let showsClass):
                Text(inProgress ? NextLessonWidgetText.inProgress : NextLessonWidgetText.upcoming)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(lesson.time ?? NextLessonWidgetText.unconfirmedTime)
                    .font(.subheadline.monospacedDigit())
                Text(lesson.subject)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !lesson.room.isEmpty {
                    Text(lesson.room).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if showsClass {
                    Text(lesson.className).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                if lesson.changed {
                    Text(NextLessonWidgetText.changed).font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                }
            case .finished:
                message(NextLessonWidgetText.finished)
            case .noLessons:
                message(NextLessonWidgetText.noLessons)
            case .stale:
                message(NextLessonWidgetText.stale)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary)
    }
}

struct NextLessonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextLesson", provider: NextLessonProvider()) { entry in
            NextLessonView(entry: entry)
        }
        .configurationDisplayName(NextLessonWidgetText.name)
        .description(NextLessonWidgetText.description)
        .supportedFamilies([.systemSmall])
    }
}
