import SwiftUI
import UIKit

/// The color and symbol that tell a personal event apart from lessons and changes.
enum PersonalEventStyle {
    static let color = Color.teal
    static let symbol = "person.crop.circle"
}

/// 設定 → 個人予定 (#254).
struct PersonalEventsSettingsView: View {
    @ObservedObject private var model = PersonalEventsModel.shared

    var body: some View {
        List {
            Section {
                Toggle("カレンダーと連携", isOn: Binding(get: { model.enabled || model.requesting }, set: { model.setEnabled($0) }))
                    .accessibilityIdentifier("personal-events-enabled")
                if model.access == .denied {
                    InlineWarning("カレンダーを読み取れません。設定アプリで、カレンダーへのフルアクセスを許可してください。")
                    Button("設定アプリを開く") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } footer: {
                Text("端末のカレンダーの予定を時間割に重ねて表示します。予定は読み取るだけで、保存や送信はしません。")
            }
            if model.enabled && model.access == .allowed {
                Section("表示するカレンダー") {
                    if model.calendars.isEmpty { Text("カレンダーがありません。").foregroundStyle(.secondary) }
                    ForEach(model.calendars) { calendar in
                        Toggle(isOn: Binding(get: { model.chosen.contains(calendar.id) }, set: { model.choose(calendar, $0) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: calendar.title)
                                if !calendar.account.isEmpty {
                                    Text(verbatim: calendar.account).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("personal-calendar-\(calendar.title)")
                    }
                }
                Section("表示する場所") {
                    Toggle("時間割", isOn: $model.showsInTimetable)
                        .accessibilityIdentifier("personal-events-timetable")
                    Toggle("ホームの「今日の予定」", isOn: $model.showsOnHome)
                        .accessibilityIdentifier("personal-events-home")
                }
            }
        }
        .navigationTitle("個人予定")
        .onAppear { model.refresh() }
        // The permission can change in the Settings app.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in model.refresh() }
    }
}

struct PersonalEventRow: View {
    let item: PersonalEventDay.Item

    static func time(_ item: PersonalEventDay.Item) -> String {
        guard let minutes = item.minutes else { return String(localized: "終日", comment: "A calendar event that covers the whole day.") }
        let start = clock(minutes.lowerBound)
        return minutes.isEmpty ? start : JapaneseDateDisplay.timeRange(start, clock(minutes.upperBound))
    }

    /// The end of a day is 24:00; the shared clock format covers 00:00 to 23:59.
    private static func clock(_ minute: Int) -> String {
        minute >= PersonalEventDay.dayMinutes ? "24:00" : JapaneseDateDisplay.clock(hour: minute / 60, minute: minute % 60)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: PersonalEventStyle.symbol).foregroundStyle(PersonalEventStyle.color).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.event.title)
                Text(verbatim: Self.time(item)).font(.subheadline).foregroundStyle(.secondary)
                if let location = item.event.location {
                    Text(verbatim: location).font(.caption).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("personal-event-row")
    }
}

struct PersonalEventDaySelection: Identifiable {
    let day: SchoolDate
    var id: String { day.iso8601 }
}

/// Every personal event of one day, opened from the timetable's date.
struct PersonalEventDayView: View {
    let day: SchoolDate
    @ObservedObject private var model = PersonalEventsModel.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let items = PersonalEventDay.items(model.events(around: day), on: day)
        List {
            Section(JapaneseDateDisplay.monthDayWithWeekday(day)) {
                if items.isEmpty { Text("個人予定はありません。").foregroundStyle(.secondary) }
                ForEach(items, id: \.self) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        PersonalEventRow(item: item)
                        Text(verbatim: item.event.calendarTitle).font(.caption).foregroundStyle(.secondary).padding(.leading, 28)
                    }
                }
            }
        }
        .navigationTitle("個人予定")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } }
    }
}

extension TimetableView {
    /// The personal events of a column, placed over its lessons; nil while the layer is off.
    func personalEvents(in column: DayGridLayout) -> PersonalEventDay? {
        guard personalEventsModel.active, personalEventsModel.showsInTimetable else { return nil }
        let events = personalEventsModel.events(around: column.day)
        guard !events.isEmpty else { return nil }
        let schedule = daySchedule
        return PersonalEventDay(events: events, on: column.day, lessons: column.layout.placements.map { placement in
            zip(placement.card.blocks, placement.card.classNames).flatMap { block, className in
                schedule.activityMinuteRanges(block, on: column.day, className: className)
            }
        })
    }

    /// Below the date: the events outside the lessons, and the way to every event of the day.
    @ViewBuilder func personalEventStrip(_ value: PersonalEventDay?, on day: SchoolDate) -> some View {
        if let value, !value.strip.isEmpty || value.onLessons.contains(where: { !$0.isEmpty }) {
            let count = Set(value.strip + value.onLessons.joined()).count
            Button { showDetail { selectedPersonalDay = PersonalEventDaySelection(day: day) } } label: {
                VStack(spacing: 1) {
                    if let first = value.strip.first {
                        Text(verbatim: first.event.title).lineLimit(2)
                        if count > 1 { Text(verbatim: "+\(count - 1)").fontWeight(.semibold) }
                    } else {
                        Label { Text(verbatim: "\(count)") } icon: { Image(systemName: PersonalEventStyle.symbol) }
                            .labelStyle(.titleAndIcon)
                    }
                }
                .font(.caption2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 2).padding(.vertical, 3)
                .frame(maxWidth: .infinity)
                .background(PersonalEventStyle.color.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 2).padding(.bottom, 3)
            .accessibilityLabel(String(localized: "\(JapaneseDateDisplay.monthDay(day))の個人予定、\(count)件", comment: "VoiceOver for a day's personal events. Arguments are the date and the number of events."))
            .accessibilityIdentifier("personal-events-\(day.iso8601)")
        }
    }

    /// The badge in a lesson's corner. The lesson keeps its own tap; the date's strip lists the events.
    @ViewBuilder func personalEventBadge(_ items: [PersonalEventDay.Item]) -> some View {
        if !items.isEmpty {
            Image(systemName: PersonalEventStyle.symbol + ".fill")
                .font(gridFont(9))
                .foregroundStyle(PersonalEventStyle.color)
                .padding(2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
