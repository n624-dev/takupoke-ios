import Foundation

extension MappingRules {
    /// No name data: used to read a 教室変更 row before the mapping is installed.
    static let empty: MappingRules = {
        // swiftlint:disable:next force_try
        try! JSONDecoder().decode(MappingRules.self, from: Data(#"{"subjects":[],"teachers":[],"rooms":[]}"#.utf8))
    }()

    /// The caller passes only the field text. The 教室変更 colon form 「架空科目A：架空教室B」 (#258) is read
    /// as such; a parenthesis is left to `separatingChangeField`, which confirms it with the name data.
    func isInternationalStudentChangeField(_ source: String, className: String, schoolYear: Int?) -> Bool {
        let lesson = source.contains(where: { $0 == "：" || $0 == ":" })
            ? separatingRoomChange(source, className: className, schoolYear: schoolYear)
            : separatingChangeField(source, className: className, schoolYear: schoolYear)
        return isInternationalStudentSubject(lesson.subject, className: className)
    }

    private func presenting(_ names: TimetableLessonNames, className: String,
                            schoolYear: Int?) -> TimetableLessonNames {
        let standard = applying(to: names, className: className)
        return TimetableLessonNames(subject: names.subject, teacher: names.teacher, room: names.room,
            subjectFullName: standard.subjectFullName,
            teacherFullName: metadataName(names.teacher, in: .teacher, contextual: {
                contextualTeacher($0, subject: names.subject, className: className, schoolYear: schoolYear)
            }) ?? standard.teacherFullName,
            roomFullName: standard.roomFullName)
    }

    /// Split only trailing metadata confirmed by the installed mapping. A
    /// subject component such as 「架空科目X（分野A）」 remains part of the subject.
    /// The last parenthesis of a field, full- or half-width: 「架空科目A（架空教員A）」 → (架空科目A, 架空教員A).
    private static func suffix(_ value: String) -> (subject: String, token: String)? {
        guard let closing = value.last, closing == ")" || closing == "）" else { return nil }
        let opening: Character = closing == ")" ? "(" : "（"
        var depth = 0
        for index in value.indices.reversed() {
            if value[index] == closing { depth += 1 }
            else if value[index] == opening {
                depth -= 1
                if depth == 0 {
                    return (String(value[..<index]).trimmingCharacters(in: .whitespacesAndNewlines),
                        String(value[value.index(after: index)..<value.index(before: value.endIndex)]).trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        }
        return nil
    }

    /// A 教室変更 row writes the new room in 「科目（担当教員）」 (#258), in one of two forms:
    /// 「架空科目A：架空教室B」 (no teacher), or 「架空科目A（架空教員A）（架空教室B）」, where the last
    /// parenthesis is the room and the one before it the teacher (it may be half-width). With a
    /// single parenthesis the name data decides; a token that is not a known teacher is the room.
    func separatingRoomChange(_ source: String, className: String? = nil,
                              schoolYear: Int? = nil) -> TimetableLessonNames {
        let value = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if let colon = value.firstIndex(where: { $0 == "：" || $0 == ":" }) {
            let lesson = separatingChangeField(String(value[..<colon]), className: className, schoolYear: schoolYear)
            let room = String(value[value.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return TimetableLessonNames(subject: lesson.subject, teacher: lesson.teacher, room: room)
        }
        guard let last = Self.suffix(value) else { return TimetableLessonNames(subject: value) }
        if let previous = Self.suffix(last.subject) {
            return TimetableLessonNames(subject: previous.subject, teacher: previous.token, room: last.token)
        }
        let isTeacher = confirmsMetadata(last.token, in: .teacher, contextual: { alias in
            className.flatMap { contextualTeacher(alias, subject: last.subject, className: $0, schoolYear: schoolYear) }
        })
        if isTeacher && !confirmsMetadata(last.token, in: .room) {
            return TimetableLessonNames(subject: last.subject, teacher: last.token)
        }
        return TimetableLessonNames(subject: last.subject, room: last.token)
    }

    func separatingChangeField(_ source: String, className: String? = nil,
                               schoolYear: Int? = nil) -> TimetableLessonNames {
        func suffix(_ value: String) -> (subject: String, token: String)? { Self.suffix(value) }
        func contextualSubject(_ subject: String) -> String {
            guard let className, canonicalSubject(subject, className: className) == nil,
                  let tail = suffix(subject), confirmsMetadata(tail.token, in: .room),
                  !confirmsMetadata(tail.token, in: .teacher, contextual: {
                      contextualTeacher($0, subject: tail.subject, className: className, schoolYear: schoolYear)
                  }), canonicalSubject(tail.subject, className: className) != nil else { return subject }
            return tail.subject
        }
        var remaining = source.trimmingCharacters(in: .whitespacesAndNewlines)
        var teacher = ""
        var room = ""
        while let tail = suffix(remaining) {
            let token = tail.token
            let subject = tail.subject
            let isTeacher = confirmsMetadata(token, in: .teacher, contextual: { alias in
                className.flatMap { contextualTeacher(alias, subject: contextualSubject(subject),
                    className: $0, schoolYear: schoolYear) }
            })
            let isRoom = confirmsMetadata(token, in: .room)
            guard isTeacher != isRoom else { break }
            if isTeacher {
                guard teacher.isEmpty else { break }
                teacher = token
            } else {
                guard room.isEmpty else { break }
                room = token
            }
            remaining = subject
        }
        return TimetableLessonNames(subject: remaining, teacher: teacher, room: room)
    }

    func presenting(_ change: ScheduleChange) -> ChangePresentation {
        let className = change.displayClassName
        let schoolYear = SchoolDate(iso8601: change.change_date)?.schoolYear
        let before = separatingChangeField(change.before_subject, className: className, schoolYear: schoolYear)
        let inlineAfter = change.isRoomChange
            ? separatingRoomChange(change.after_subject, className: className, schoolYear: schoolYear)
            : separatingChangeField(change.after_subject, className: className, schoolYear: schoolYear)
        let teacherConflict = !change.teacher.isEmpty && !inlineAfter.teacher.isEmpty &&
            change.teacher != inlineAfter.teacher
        let roomConflict = !change.room.isEmpty && !inlineAfter.room.isEmpty &&
            change.room != inlineAfter.room
        // A rare disagreement between two explicit source fields is left in
        // source form; the app must not silently discard either value.
        let after: TimetableLessonNames
        if teacherConflict || roomConflict {
            after = TimetableLessonNames(subject: change.after_subject,
                teacher: change.teacher, room: change.room)
        } else {
            after = TimetableLessonNames(subject: inlineAfter.subject,
                teacher: change.teacher.isEmpty ? inlineAfter.teacher : change.teacher,
                room: change.room.isEmpty ? inlineAfter.room : change.room)
        }
        return ChangePresentation(before: presenting(before, className: className, schoolYear: schoolYear),
                                  after: presenting(after, className: className, schoolYear: schoolYear))
    }
}
