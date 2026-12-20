import Foundation

/// Text of the "next class" widget (#250 prototype). The extension compiles this file and bundles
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
    static var stale: String {
        String(localized: "アプリを開くと今日の予定を表示します。", comment: "Widget message when it has no data for today yet.")
    }
}
