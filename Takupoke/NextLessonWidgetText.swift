import Foundation

/// Text of the Home Screen and Lock Screen widgets (#251). The extension compiles this file and bundles
/// the app's string catalog, so these keys are checked with the app's other strings.
enum NextLessonWidgetText {
    static var name: String {
        String(localized: "次の授業", comment: "Name of the next-lesson Home Screen widget, and its heading before the lesson starts.")
    }
    static var description: String {
        String(localized: "今日の次の授業を表示します。", comment: "Description of the next-lesson Home Screen widget in the widget gallery.")
    }
    static var upcoming: String { name }
    static var inProgress: String { String(localized: "授業中") }
    static var changed: String { String(localized: "変更あり", comment: "Widget note that the shown lesson is a timetable change.") }
    static var unconfirmedTime: String { String(localized: "時刻未確認") }
    static var finished: String { String(localized: "今日の授業は終わりました。", comment: "Widget message after the last lesson of the day.") }
    static var noLessons: String { String(localized: "授業はありません。") }
    static var unconfirmed: String {
        String(localized: "未確認の情報があります。アプリで確認してください。",
               comment: "Widget message on a day without lessons when a document is missing or a change is not confirmed.")
    }
    /// In the narrow column of a day in the week widget.
    static var unconfirmedDay: String {
        String(localized: "未確認", comment: "Mark in a narrow day column of the week widget when it is not certain that the day has no lessons.")
    }
    static var stale: String {
        String(localized: "アプリを開くと今日の予定を表示します。", comment: "Widget message when it has no data for today yet.")
    }
    static var later: String {
        String(localized: "このあと", comment: "Widget heading above the lessons after the next or current one.")
    }

    static var todayName: String { String(localized: "今日の予定") }
    static var todayDescription: String {
        String(localized: "今日の授業を順に表示します。", comment: "Description of the today's-timetable widget in the widget gallery.")
    }
    static var weekName: String {
        String(localized: "今週の時間割", comment: "Name of the week's-timetable widget. On Saturday and Sunday it shows the next week.")
    }
    static var weekDescription: String {
        String(localized: "月曜から金曜までの時間割を表示します。土曜と日曜は次の週を表示します。",
               comment: "Description of the week's-timetable widget in the widget gallery.")
    }
    static var changesName: String { String(localized: "時間割変更一覧") }
    static var changesDescription: String {
        String(localized: "今日以降の時間割変更を表示します。", comment: "Description of the timetable-changes widget in the widget gallery.")
    }
    static var noChanges: String {
        String(localized: "今日以降の時間割変更はありません。", comment: "Timetable-changes widget message when there is no change from today on.")
    }
    static var lacksChanges: String { String(localized: "時間割変更の解析結果がありません。") }
    static var lacksEvents: String { String(localized: "学校行事は未取得です。") }
    static var eventsName: String { String(localized: "学校行事") }
    static var eventsDescription: String {
        String(localized: "これからの学校行事を表示します。", comment: "Description of the school-events widget in the widget gallery.")
    }
    static var noEvents: String {
        String(localized: "これからの学校行事はありません。", comment: "School-events widget message when no saved event is upcoming.")
    }
    static var countdownName: String { String(localized: "カウントダウン") }
    static var countdownDescription: String {
        String(localized: "ホームと同じカウントダウンを最大3件表示します。", comment: "Description of the countdown widget in the widget gallery.")
    }
    static var noCountdowns: String {
        String(localized: "ホームに表示するカウントダウンはありません。", comment: "Countdown widget message when no countdown is shown on Home.")
    }
    /// The countdown phase labels are Home's (CountdownView.swift `CountdownDisplayText`).
    static func phase(_ phase: WidgetSnapshot.CountdownPhase) -> String {
        switch phase {
        case .before(let days): String(localized: "まで あと\(days)日", comment: "Number of days before a countdown event begins.")
        case .today: String(localized: "今日", comment: "A countdown event occurs today.")
        case .firstDay: String(localized: "今日から", comment: "The first day of a multi-day countdown event.")
        case .inProgress: String(localized: "期間中", comment: "A multi-day countdown event is in progress.")
        case .lastDay: String(localized: "最終日", comment: "The final day of a multi-day countdown event.")
        }
    }
    /// The days in the round Lock Screen countdown.
    static func days(_ count: Int) -> String {
        String(localized: "widget.countdown.days \(count)", comment: "Days left in the round Lock Screen countdown widget. Keep it as short as possible.")
    }
    /// The days left as the main text of the Home Screen countdown; the number is drawn larger.
    static func daysLeft(_ count: Int) -> String {
        String(localized: "widget.countdown.left \(count)", comment: "Days left in the Home Screen countdown widget. The number is drawn larger than the words.")
    }
    static func period(_ start: Int, _ end: Int) -> String {
        start == end ? String(localized: "\(start)限") : String(localized: "\(start)〜\(end)限")
    }
    /// The periods without the English word, where the full text would be cut. The Japanese text is the same.
    static func periodNumbers(_ start: Int, _ end: Int) -> String {
        start == end
            ? String(localized: "widget.period.number \(start)", comment: "One period in the small Home Screen widget where the full text does not fit. Only the number in English.")
            : String(localized: "widget.period.numbers \(start) \(end)", comment: "First and last period in the small Home Screen widget where the full text does not fit. Only the numbers in English.")
    }
    static func moreLessons(_ count: Int) -> String {
        String(localized: "ほか\(count)件", comment: "Widget note that more lessons or rows did not fit. Argument is how many.")
    }
}
