import SwiftUI
import UIKit

/// The color and symbol that tell a personal event apart from lessons and changes.
enum PersonalEventStyle {
    static let color = Color.teal
    static let symbol = "person.crop.circle"

    static func color(_ value: PersonalEventColor?) -> Color {
        value.map { Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue) } ?? color
    }

    /// Opaque, so that nothing of a covered lesson shows through.
    static func fill(_ value: PersonalEventColor?, in scheme: ColorScheme) -> Color {
        Color(uiColor: .secondarySystemGroupedBackground).mix(with: color(value), by: scheme == .dark ? 0.42 : 0.22, in: .device)
    }
}

/// 設定 → 個人予定 (#254, #265).
struct PersonalEventsSettingsView: View {
    @ObservedObject private var model = PersonalEventsModel.shared
    @State private var adding = RegisteredCalendarAdding()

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
                Text("端末のカレンダーの予定を時間割に重ねて表示します。予定を変更したり、送信したりすることはありません。「ウィジェット」をオンにすると、表示する予定の名前、時刻、色を端末内に保存します。")
            }
            if linked || model.showsRegistered {
                Section("表示する場所") {
                    Toggle("時間割", isOn: $model.showsInTimetable)
                        .accessibilityIdentifier("personal-events-timetable")
                    Toggle("ホームの「今日の予定」", isOn: $model.showsOnHome)
                        .accessibilityIdentifier("personal-events-home")
                    Toggle("ウィジェット", isOn: $model.showsInWidgets)
                        .accessibilityIdentifier("personal-events-widgets")
                    if model.showsInWidgets {
                        Picker("入りきらない日に残すもの", selection: $model.widgetPriority) {
                            Text("これからの分").tag(PersonalEventWidgetPriority.upcoming)
                            Text("授業を優先").tag(PersonalEventWidgetPriority.lessons)
                            Text("朝から順").tag(PersonalEventWidgetPriority.earliest)
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("personal-events-widget-priority")
                    }
                }
            }
            if linked {
                if model.calendars.isEmpty {
                    Section("表示するカレンダー") { Text("カレンダーがありません。").foregroundStyle(.secondary) }
                }
                ForEach(accounts, id: \.id) { account in
                    Section {
                        ForEach(account.calendars) { calendar in calendarRow(calendar) }
                    } header: {
                        if account.name.isEmpty { Text("表示するカレンダー") } else { Text(verbatim: account.name) }
                    }
                }
            }
            RegisteredCalendarsSection(model: model.registered, adding: $adding)
            if linked || model.showsRegistered {
                Section {
                    Picker("授業とぴったりの予定", selection: $model.exactStyle) {
                        Text("枠と名前").tag(PersonalEventExactStyle.frame)
                        Text("塗りつぶし").tag(PersonalEventExactStyle.filled)
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("personal-events-exact-style")
                } footer: {
                    Text("授業の始まりから終わりまでと同じ時刻の予定の表示です。時間割と「今週の時間割」ウィジェットの両方に使います。")
                }
            }
        }
        .navigationTitle("個人予定")
        .addsRegisteredCalendars($adding, to: model.registered)
        .onAppear { model.refresh() }
        .task { await model.registered.activate() }
    }

    private var linked: Bool { model.enabled && model.access == .allowed }

    private var accounts: [(id: String, name: String, calendars: [PersonalCalendar])] {
        Dictionary(grouping: model.calendars, by: \.accountID)
            .map { (id: $0.key, name: $0.value[0].account, calendars: $0.value) }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// As in the Calendar app: a filled circle in the calendar's color is shown, an empty one is not.
    private func calendarRow(_ calendar: PersonalCalendar) -> some View {
        let chosen = model.chosen.contains(calendar.id)
        return Button { model.choose(calendar, !chosen) } label: {
            HStack(spacing: 12) {
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(chosen ? .palette : .monochrome)
                    .foregroundStyle(chosen ? Color.white : PersonalEventStyle.color(calendar.color), PersonalEventStyle.color(calendar.color))
                    .accessibilityHidden(true)
                Text(verbatim: calendar.title).foregroundStyle(Color.primary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("personal-calendar-\(calendar.id)")
    }
}

struct PersonalEventRow: View {
    let item: PersonalEventDay.Item
    /// The day's list also shows the place and tells the calendars apart; Home only tells personal events from lessons.
    var showsDetail = false

    nonisolated static func time(_ item: PersonalEventDay.Item) -> String {
        guard let minutes = item.minutes else { return String(localized: "終日", comment: "A calendar event that covers the whole day.") }
        let start = clock(minutes.lowerBound)
        return minutes.isEmpty ? start : JapaneseDateDisplay.timeRange(start, clock(minutes.upperBound))
    }

    /// The end of a day is 24:00; the shared clock format covers 00:00 to 23:59.
    private nonisolated static func clock(_ minute: Int) -> String {
        minute >= PersonalEventDay.dayMinutes ? "24:00" : JapaneseDateDisplay.clock(hour: minute / 60, minute: minute % 60)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if showsDetail {
                Image(systemName: "circle.fill").font(.caption2).foregroundStyle(PersonalEventStyle.color(item.event.color)).accessibilityHidden(true)
            } else {
                Image(systemName: PersonalEventStyle.symbol).foregroundStyle(PersonalEventStyle.color).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.event.title)
                Text(verbatim: Self.time(item)).font(.subheadline).foregroundStyle(.secondary)
                if showsDetail, let location = item.event.location {
                    Text(verbatim: location).font(.caption).foregroundStyle(.secondary)
                }
                if showsDetail && !item.event.calendarTitle.isEmpty {
                    Text(verbatim: item.event.calendarTitle).font(.caption).foregroundStyle(.secondary)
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
        let items = model.items(on: day)
        List {
            Section(JapaneseDateDisplay.monthDayWithWeekday(day)) {
                if items.isEmpty { Text("個人予定はありません。").foregroundStyle(.secondary) }
                ForEach(items, id: \.self) { PersonalEventRow(item: $0, showsDetail: true) }
            }
            RegisteredCalendarNotes(model: model.registered, complete: model.registeredComplete)
        }
        .navigationTitle("個人予定")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } }
    }
}

/// What a day shows below its date, together one button for the whole day. All-day events are boxes. While the layer
/// is off, a timed event follows as a color dot and its start time; while it is on, it is a box over the lessons.
struct PersonalEventHeader: View {
    let day: SchoolDate
    let items: [PersonalEventDay.Item]
    let showsBoxes: Bool
    let open: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shown = showsBoxes ? items.filter { $0.minutes == nil } : items
        if !shown.isEmpty {
            Button(action: open) {
                VStack(spacing: 2) {
                    ForEach(shown, id: \.self) { item in
                        if let minutes = item.minutes {
                            HStack(spacing: 3) {
                                Circle().fill(PersonalEventStyle.color(item.event.color)).frame(width: 6, height: 6)
                                Text(verbatim: PersonalEventBoxText.clock(minutes.lowerBound)).monospacedDigit()
                            }
                        } else {
                            Text(verbatim: item.event.title).fontWeight(.semibold)
                                .padding(.horizontal, 1).padding(.vertical, 1)
                                .frame(maxWidth: .infinity)
                                .background(PersonalEventStyle.fill(item.event.color, in: scheme), in: RoundedRectangle(cornerRadius: 5))
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(PersonalEventStyle.color(item.event.color)))
                        }
                    }
                }
                .font(.caption2)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 2).padding(.bottom, 3)
            .accessibilityLabel(String(localized: "\(JapaneseDateDisplay.monthDay(day))の個人予定、\(items.count)件", comment: "VoiceOver for a day's personal events. Arguments are the date and the number of events."))
            .accessibilityIdentifier("personal-events-\(day.iso8601)")
        }
    }
}

/// What a box can show: nothing when its name does not fit the height, otherwise the name and below it the
/// whole time range on one line, the range on three lines, only the start, or no time.
@MainActor
struct PersonalEventBoxText {
    let showsName: Bool
    let time: [String]
    let timeSize: CGFloat

    /// The sizes of a lesson card's subject and time (TimetableView.gridCard).
    static let nameSize: CGFloat = 11, clockSize: CGFloat = 8.5
    static let spacing: CGFloat = 1

    init(_ item: PersonalEventDay.Item, width: CGFloat, height: CGFloat, scale: CGFloat) {
        let measurements = ApplicationData.shared.textMeasurements
        let name = Self.nameFont(scale), clock = UIFont.systemFont(ofSize: Self.clockSize * scale)
        showsName = name.lineHeight <= height + 0.5
        guard showsName, let minutes = item.minutes else { time = []; timeSize = clock.pointSize; return }
        let start = Self.clock(minutes.lowerBound), end = Self.clock(minutes.upperBound)
        let separator = JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? "–" : "〜"
        func fits(_ lines: [String], below nameHeight: CGFloat, shrink: CGFloat = 1) -> Bool {
            nameHeight + CGFloat(lines.count) * (clock.lineHeight + Self.spacing) <= height
                && lines.allSatisfy { measurements.fits($0, font: clock, width: width / shrink, lines: 1) }
        }
        let whole = measurements.height(item.event.title, font: name, width: width)
        // As on a lesson card, and shrunk a little like there before the range is split.
        let range = Self.cardClock(minutes.lowerBound) + separator + Self.cardClock(minutes.upperBound)
        var size = clock.pointSize
        if minutes.isEmpty { time = fits([start], below: name.lineHeight) ? [start] : [] }
        else if fits([range], below: name.lineHeight, shrink: Self.smallestShrink) {
            time = [range]
            let available = width - 2 * scale
            if !measurements.fits(range, font: clock, width: available, lines: 1) {
                size *= max(Self.smallestShrink, available / max(1, (range as NSString).size(withAttributes: [.font: clock]).width))
            }
        } else if fits([start, separator, end], below: whole) { time = [start, separator, end] }
        else { time = fits([start], below: whole) ? [start] : [] }
        timeSize = size
    }

    private static let smallestShrink: CGFloat = 0.85

    static func nameFont(_ scale: CGFloat) -> UIFont { .systemFont(ofSize: nameSize * scale, weight: .semibold) }

    /// Without a leading zero, as a narrow box has no room for one. The end of a day is 24:00.
    static func clock(_ minute: Int) -> String { String(format: "%d:%02d", minute / 60, minute % 60) }

    /// With the leading zero of a lesson card's time.
    private static func cardClock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
}

/// A box with a taller area for touches, because the box of a short event is only as high as its time.
private struct PersonalEventTouchArea: Shape {
    let height: CGFloat

    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: min(0, (rect.height - height) / 2))) }
}

/// The timed events of one day over its lessons, which stay where they are.
struct PersonalEventBoxes: View {
    let day: SchoolDate
    let boxes: [PersonalEventGrid.Box]
    let width: CGFloat
    let scale: CGFloat
    let open: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var nameFont: UIFont { PersonalEventBoxText.nameFont(scale) }
    /// The corners of a lesson card (TimetableView.gridCard).
    private static let cardRadius: CGFloat = 10

    var body: some View {
        ForEach(Array(boxes.enumerated()), id: \.offset) { _, box in
            switch box.style {
            case .filled(let lane, let lanes): filled(box, lane: lane, lanes: lanes)
            case .frame(let index, let count): frame(box, index: index, count: count)
            case .outline(let index):
                // In place of the lesson card's own line. The event's start is shown below the date.
                // One point wide, with one point between two of them.
                let inset = CGFloat(index) * 2
                RoundedRectangle(cornerRadius: max(0, Self.cardRadius - inset))
                    .strokeBorder(PersonalEventStyle.color(box.item.event.color), lineWidth: 1)
                    .frame(width: max(0, width - inset * 2), height: max(0, box.height - inset * 2))
                    .offset(x: inset, y: box.y + inset)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    private func filled(_ box: PersonalEventGrid.Box, lane: Int, lanes: Int) -> some View {
        let laneWidth = width / CGFloat(lanes)
        let text = PersonalEventBoxText(box.item, width: laneWidth - 4, height: box.height, scale: scale)
        let clockFont = UIFont.systemFont(ofSize: text.timeSize)
        let nameHeight = box.height - CGFloat(text.time.count) * (clockFont.lineHeight + PersonalEventBoxText.spacing)
        // A lesson card's corners, as far as the height allows.
        let shape = RoundedRectangle(cornerRadius: min(Self.cardRadius, box.height / 2))
        return button(box.item) {
            VStack(spacing: PersonalEventBoxText.spacing) {
                if text.showsName {
                    Text(verbatim: box.item.event.title)
                        .font(Font(nameFont))
                        .lineLimit(max(1, Int(nameHeight / nameFont.lineHeight)))
                }
                ForEach(Array(text.time.enumerated()), id: \.offset) { _, line in
                    // Lighter than the name, but darker than a lesson's gray, to be read on the calendar's color.
                    Text(verbatim: line).font(Font(clockFont)).foregroundStyle(Color.primary.opacity(0.75)).lineLimit(1)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 2)
            .frame(width: laneWidth, height: box.height, alignment: .center)
            .background(PersonalEventStyle.fill(box.item.event.color, in: scheme), in: shape)
            .overlay(shape.strokeBorder(PersonalEventStyle.color(box.item.event.color)))
            .clipShape(shape)
            .contentShape(PersonalEventTouchArea(height: 24))
        }
        .offset(x: CGFloat(lane) * laneWidth, y: box.y)
    }

    /// Only the name takes touches; the lesson inside the frame keeps its own.
    @ViewBuilder private func frame(_ box: PersonalEventGrid.Box, index: Int, count: Int) -> some View {
        let color = PersonalEventStyle.color(box.item.event.color)
        let line: CGFloat = count > 2 ? 1.5 : 2, step: CGFloat = count > 2 ? 1.5 : 2.5
        // The names lie half a point under the innermost line, so that no gap shows between them.
        let inset = CGFloat(index) * step, inner = CGFloat(count - 1) * step + line - 0.5
        // The last strip that fits inside the frame also names the events that have none.
        let strips = max(1, Int((box.height - inner * 2 + scale) / (15 * scale)))
        if index < strips {
            let title = index == strips - 1 && count > strips
                ? frameTitles(at: box.y).dropFirst(index).joined(separator: "、") : box.item.event.title
            let height = 14 * scale, top = inner + CGFloat(index) * 15 * scale
            // Around the same centers as the frame's own corners; straight below, except close to the frame's lower end.
            let corner = max(0, Self.cardRadius - inner)
            let upper = max(0, corner - (top - inner)), lower = max(0, corner - (box.height - inner - top - height))
            button(box.item, title: title) {
                Text(verbatim: title).font(Font(nameFont)).lineLimit(1)
                    .frame(width: max(0, width - inner * 2), height: height)
                    .background(PersonalEventStyle.fill(box.item.event.color, in: scheme),
                                in: UnevenRoundedRectangle(topLeadingRadius: upper, bottomLeadingRadius: lower,
                                                           bottomTrailingRadius: lower, topTrailingRadius: upper))
                    .contentShape(Rectangle())
            }
            .offset(x: inner, y: box.y + top)
        }
        RoundedRectangle(cornerRadius: max(0, Self.cardRadius - inset)).strokeBorder(color, lineWidth: line)
            .frame(width: max(0, width - inset * 2), height: max(0, box.height - inset * 2))
            .offset(x: inset, y: box.y + inset)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The names of the nested frames at one height, from the outer one in.
    private func frameTitles(at y: CGFloat) -> [String] {
        boxes.compactMap { box -> (index: Int, title: String)? in
            guard box.y == y, case .frame(let index, _) = box.style else { return nil }
            return (index, box.item.event.title)
        }
        .sorted { $0.index < $1.index }.map(\.title)
    }

    private func button(_ item: PersonalEventDay.Item, title: String? = nil, @ViewBuilder label: () -> some View) -> some View {
        Button(action: open, label: label)
            .buttonStyle(.plain)
            .foregroundStyle(Color.primary)
            .accessibilityLabel(Text(verbatim: title ?? item.event.title))
            .accessibilityValue(Text(verbatim: PersonalEventRow.time(item)))
            .accessibilityIdentifier("personal-event-box-\(day.iso8601)")
    }
}

extension PersonalEventDay {
    /// VoiceOver for a lesson that a box covers or frames.
    static func overlapValue(_ items: [Item], lesson: [Range<Int>]) -> String {
        let titles = items.filter { overlaps($0, lesson) }.map(\.event.title)
        return titles.isEmpty ? "" : String(localized: "重なる個人予定、\(titles.joined(separator: "、"))", comment: "VoiceOver for a lesson that overlaps the user's calendar events. Argument is their titles.")
    }
}
