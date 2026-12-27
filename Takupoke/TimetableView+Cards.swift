import SwiftUI
import UIKit

extension TimetableView {
    func gridCard(_ card: TimetableSchedule.DayCard, on day: SchoolDate,
                  days: [SchoolDate], width: CGFloat, height: CGFloat) -> some View {
        let block = card.block
        let time = cardTime(card, on: day)
        let isChange: Bool = {
            if case .change = block.content { return true }
            return false
        }()
        let isCancellation: Bool = {
            if case .change(let change) = block.content { return change.isCancellation }
            return false
        }()
        let showTime = isCancellation || block.startPeriod != block.endPeriod ||
            commonPeriodTime(block.startPeriod, days: days) == nil
        return Button {
            showDetail { switch block.content {
            case .normal(let lesson):
                selectedLesson = LessonSelection(lesson: lesson, date: day,
                                                 startPeriod: block.startPeriod, endPeriod: block.endPeriod,
                                                 classNames: card.classNames, originals: block.originals)
            case .special(let item):
                selectedSpecial = SpecialSelection(item: item, startPeriod: block.startPeriod,
                                                   endPeriod: block.endPeriod, timeRange: time,
                                                   classNames: card.classNames, originals: block.originals)
            case .change(let change):
                var selection = changeSelection(for: change)
                selection.additionalAffiliations = card.blocks.dropFirst().compactMap { member in
                    guard case .change(let change) = member.content else { return nil }
                    return changeSelection(for: change)
                }
                selectedChange = selection
            } }
        } label: {
            VStack(alignment: .center, spacing: 1) {
                switch block.content {
                case .normal(let lesson):
                    let names = mappings.names(for: lesson)
                    Text(cardSubject(names, of: lesson, width: width))
                        .font(gridFont(11, weight: .semibold)).lineLimit(2)
                    if showTime, let time {
                        cardTimeLabel(time, width: width)
                    }
                    if !names.cellTeacher.isEmpty {
                        Text(cardText(TimetableDisplayText.continuous(names.cellTeacher), fontSize: 9, width: width))
                            .font(gridFont(9)).lineLimit(1)
                    }
                    if !names.cellRoom.isEmpty {
                        Text(cardRoom(names.cellRoom, width: width)).font(gridFont(9)).lineLimit(1)
                    }
                case .special(let item):
                    Text(cardText(TimetableDisplayText.cellSubject(TimetableDisplayText.kana(item.lesson.subject)),
                                  fontSize: 11, weight: .semibold, lines: 2, width: width))
                        .font(gridFont(11, weight: .semibold)).lineLimit(2)
                    if showTime, let time {
                        cardTimeLabel(time, width: width)
                    }
                    if !item.lesson.teacher.isEmpty {
                        Text(cardText(TimetableDisplayText.kana(item.lesson.teacher), fontSize: 9, width: width))
                            .font(gridFont(9)).lineLimit(1)
                    }
                    if !item.lesson.room.isEmpty {
                        Text(cardRoom(item.lesson.room, width: width)).font(gridFont(9)).lineLimit(1)
                    }
                case .change(let change):
                    let names = mappings.names(for: change).after
                    let wrapsLabels = JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale)
                    // A 「-」 row has no kind name (#258); the card's color still marks it.
                    if !TimetableDisplayText.changeKind(change).isEmpty {
                        gridChangeBadge(TimetableDisplayText.changeKind(change), width: width, wrapsLabels: wrapsLabels)
                    }
                    if change.retainedFrom != nil {
                        Text("前回結果").font(gridFont(9)).lineLimit(wrapsLabels ? nil : 1)
                            .fixedSize(horizontal: false, vertical: wrapsLabels)
                    }
                    if !isCancellation {
                        Text(changeCardSubject(change, names: names, width: width))
                            .font(gridFont(11, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if showTime, let time {
                        cardTimeLabel(time, width: width)
                    }
                    if !names.cellTeacher.isEmpty {
                        Text(cardText(TimetableDisplayText.kana(names.cellTeacher), fontSize: 9, width: width))
                            .font(gridFont(9)).lineLimit(1)
                    }
                    if !names.cellRoom.isEmpty {
                        Text(cardRoom(names.cellRoom, width: width)).font(gridFont(9)).lineLimit(1)
                    }
                }
            }
            .padding(3)
            .frame(width: width, height: height, alignment: .center)
            .multilineTextAlignment(.center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: width, height: height)
        .foregroundStyle(isChange ? Color.orange : Color.primary)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel(gridCardAccessibilityLabel(block, on: day, classNames: card.classNames, time: time))
        .accessibilityHint("授業詳細を開きます")
    }

    @ViewBuilder
    private func gridChangeBadge(_ title: String, width: CGFloat, wrapsLabels: Bool) -> some View {
        let icon = Image(systemName: "arrow.triangle.2.circlepath").font(gridFont(8))
        let label = Text(title).font(gridFont(11, weight: .semibold))
        if wrapsLabels && changeBadgeNeedsStack(title, width: width) {
            VStack(spacing: 1) {
                icon.frame(height: gridUIFont(8).lineHeight)
                label.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack(spacing: 1) {
                icon.frame(width: wrapsLabels ? changeBadgeIconWidth : nil)
                label.fixedSize(horizontal: wrapsLabels, vertical: wrapsLabels)
            }
        }
    }

    private func gridCardAccessibilityLabel(_ block: TimetableSchedule.GridBlock, on day: SchoolDate,
                                             classNames: [String], time: String?) -> String {
        let names: TimetableLessonNames
        let kind: String?
        switch block.content {
        case .normal(let lesson): names = mappings.names(for: lesson); kind = nil
        case .special(let item):
            names = TimetableLessonNames(subject: item.lesson.subject, teacher: item.lesson.teacher,
                                         room: item.lesson.room)
            kind = nil
        case .change(let change):
            names = mappings.names(for: change).after
            let changeKind = TimetableDisplayText.changeKind(change)
            let named = changeKind.isEmpty ? String(localized: "授業・行事") : changeKind  // as in the list (#258)
            kind = change.retainedFrom == nil ? named : String(localized: "前回結果の\(named)", comment: "VoiceOver for a retained timetable change. Argument is the change kind.")
        }
        let periods = block.startPeriod == block.endPeriod ? TimetableDisplayText.periodLabel(block.startPeriod) :
            String(localized: "\(block.startPeriod)限から\(block.endPeriod)限", comment: "VoiceOver for an inclusive period range.")
        let lesson = TimetableDisplayText.lessonAccessibilityLabel(names: names, time: time, kind: kind)
        return String(localized: "\(JapaneseDateDisplay.monthDay(day))、\(TimetableDisplayText.classNames(classNames))、\(periods)、\(lesson)", comment: "VoiceOver for a grid card. Arguments are date, classes, periods, and lesson details.")
    }

    // These transformations belong to grid labels, not persisted names or matching rules.
    func cardTimeText(_ value: String) -> String {
        TimetableDisplayText.periodTime(value).replacingOccurrences(of: "\n", with: "")
    }

    func cardTimeFontSize(_ value: String, width: CGFloat) -> CGFloat {
        let size: CGFloat = 8.5
        let textWidth = (cardTimeText(value) as NSString)
            .size(withAttributes: [.font: UIFont.systemFont(ofSize: size)]).width
        return gridScale * size * min(1, max(1, width / gridScale - 10) / max(1, textWidth))
    }

    private func cardTimeLabel(_ value: String, width: CGFloat) -> some View {
        Text(cardTimeText(value))
            .font(.system(size: cardTimeFontSize(value, width: width)))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(gridScale > 1 ? 1 : 0.5)
    }

    /// The subject of a regular lesson; the art elective's options give way to the printed 「芸術」 in a narrow column.
    func cardSubject(_ names: TimetableLessonNames, of lesson: PDFLesson, width: CGFloat) -> String {
        func spelling(_ names: TimetableLessonNames) -> String {
            TimetableDisplayText.cellSubject(TimetableDisplayText.continuous(names.cellSubject))
        }
        return cardText(spelling(names), fontSize: 11, weight: .semibold, lines: 2, width: width,
                        alternatives: names.subject == lesson.names.subject ? [] : [spelling(lesson.names)])
    }

    func cardRoom(_ source: String, width: CGFloat) -> String {
        let spellings = TimetableDisplayText.roomSpellings(source)
        return cardText(spellings[0], fontSize: 9, width: width, alternatives: Array(spellings.dropFirst()))
    }

    func changeCardSubject(_ change: ScheduleChange, names: TimetableLessonNames, width: CGFloat) -> String {
        let source = TimetableDisplayText.cellSubject(TimetableDisplayText.continuous(names.cellSubject))
        guard !source.isEmpty else { return cardText(String(localized: "変更を確認", comment: "Fallback description for a change with no subject name."), fontSize: 11, weight: .semibold, lines: 2, width: width) }
        let short: String?
        if let rules = mappings.current?.rules, let lessons = timetable?.lessons {
            short = rules.shortSubject(for: change, in: lessons).map { TimetableDisplayText.cellSubject(TimetableDisplayText.kana($0)) }
        } else {
            short = nil
        }
        let font = gridUIFont(11, weight: .semibold)
        let available = width - 10
        return TimetableDisplayText.changeCardSubject(source, short: short) {
            ($0 as NSString).size(withAttributes: [.font: font]).width <= available
        }
    }

    func cardText(_ value: String, fontSize: CGFloat, weight: UIFont.Weight = .regular,
                          lines: Int = 1, width: CGFloat, alternatives: [String] = []) -> String {
        let font = gridUIFont(fontSize, weight: weight)
        let available = width - 10
        return ApplicationData.shared.textMeasurements.fit(value,alternatives:alternatives,font:font,width:available,lines:lines) {
        @MainActor func fits(_ text: String) -> Bool {
            ApplicationData.shared.textMeasurements.fits(text,font:font,width:available,lines:lines)
        }
        let primary = TimetableDisplayText.cardLine(value)
        if fits(primary) { return primary }
        let candidates = alternatives.map(TimetableDisplayText.cardLine)
        for candidate in candidates where fits(candidate) { return candidate }
        let fallback = candidates.last ?? primary
        let characters = Array(fallback)
        var lower = 0, upper = characters.count
        while lower < upper {
            let middle = (lower + upper + 1) / 2
            if fits(String(characters.prefix(middle)) + "⋯") { lower = middle }
            else { upper = middle - 1 }
        }
        return String(characters.prefix(lower)) + "⋯"
        }
    }
}
