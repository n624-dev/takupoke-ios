import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// The full names shown for the timetable's short ones. They are made on the device from the user's
/// timetable files and the public syllabus. A short name that does not lead to exactly one full name
/// keeps the file's spelling.
struct SchoolNames: Equatable, Sendable {
    let rules: MappingRules
    /// Changes whenever a shown name can change.
    let revision: String
    /// Changes only when a lesson can start or stop counting as one for international students. Files are
    /// replaced often, and the notification record must not lose its evidence each time.
    let visibilityRevision: String

    /// One lesson of a file, in the file's own spelling.
    struct Lesson: Hashable, Sendable {
        let className: String
        let subject: String
        var teacher = ""
        var room = ""
    }
    /// The after or before column of a change row.
    struct ChangeField: Hashable, Sendable {
        let className: String
        let text: String
        let isRoomChange: Bool
    }
    struct Input: Equatable, Sendable {
        var schoolYear: Int
        var weekly: [Lesson] = []
        var weeklyLegend: RoomLegend? = nil
        var exam: [Lesson] = []
        var examLegend: RoomLegend? = nil
        var returned: [Lesson] = []
        var returnLegend: RoomLegend? = nil
        var changes: [ChangeField] = []
        var changeTeachers: [String] = []
        var changeRooms: [String] = []
        var syllabus: SyllabusData? = nil
    }

    init(_ input: Input, check: () throws -> Void = {}) throws {
        try self.init(rules: Builder(input).rules(check: check))
    }

    init(rules: MappingRules) throws {
        self.rules = rules
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let shown = [rules.subjects, rules.teachers, rules.rooms, rules.returnRooms]
        revision = SHA256.hash(data: try encoder.encode(shown) + encoder.encode(rules.teacherContexts)
                                 + encoder.encode(rules.electives)).hexadecimal
        visibilityRevision = SHA256.hash(data: try encoder.encode(rules.subjects.filter { $0.internationalStudent == true })).hexadecimal
    }
}

/// Matching rules. Each accepts only a single result.
enum SchoolNameMatching {
    /// A full name with the form it is compared in.
    struct Subject: Hashable, Sendable {
        let name: String
        let key: String
        init(_ name: String) { self.name = name; key = SchoolNameMatching.key(name) }
    }

    struct Teacher: Hashable, Sendable {
        let name: String
        let surname: String
        /// Names in parentheses after the full name.
        let nicknames: [String]
        let key: String
        /// The surname as written.
        let writtenSurname: String

        init(_ name: String) {
            self.name = name
            key = SchoolNameMatching.personKey(name)
            let text = name.precomposedStringWithCompatibilityMapping
            writtenSurname = text.prefix { $0 != "(" }.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            surname = SchoolNameMatching.personKey(writtenSurname)
            nicknames = text.split(separator: "(").dropFirst().map { SchoolNameMatching.personKey(String($0.prefix { $0 != ")" })) }
        }
    }

    /// Width, spaces and middle dots are ignored, and Roman numerals equal digits.
    static func key(_ value: String) -> String {
        func latin(_ character: Character?) -> Bool { character.map { $0.isASCII && $0.isLetter } ?? false }
        let text = PDFSchoolParser.key(value).filter { $0 != "・" }
        var result = "", letters = ""
        func finish() -> String {
            // 「AI」 is a word; a numeral stands alone between other characters.
            let numerals = ["I": "1", "II": "2", "III": "3", "IV": "4", "V": "5"]
            defer { letters = "" }
            return numerals[letters] ?? letters
        }
        for character in text {
            if latin(character) { letters.append(character) } else { result += finish(); result.append(character) }
        }
        return result + finish()
    }

    /// Departments whose subject lists a class can take, by the year its students entered (LinksAPI.swift).
    static func departmentIDs(className: String, schoolYear: Int) -> Set<String> {
        let parts = className.split(separator: "_", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return [] }
        if parts[0] == "AI" {
            guard let grade = Int(parts[1]), (1...2).contains(grade) else { return [] }
            return [schoolYear - grade + 1 >= 2024 ? "38" : "27"]
        }
        guard let grade = Int(parts[0]), (1...5).contains(grade) else { return [] }
        let entry = schoolYear - grade + 1
        let group = entry >= 2026 ? ["49", "50", "51"] : entry >= 2019 ? ["35", "36", "37"] : ["17", "18", "19"]
        // The first year is taught together, so its classes use the lists of every department.
        guard grade > 1, let index = ["CN", "ES", "IT"].firstIndex(of: parts[1]) else { return grade == 1 ? Set(group) : [] }
        return [group[index]]
    }

    static func isSubsequence(_ short: String, of full: String) -> Bool {
        var rest = short[...]
        for character in full where rest.first == character { rest = rest.dropFirst() }
        return rest.isEmpty
    }

    /// `strict` is for free text such as a change row, which can also name an event.
    static func subject(_ short: String, among names: Set<Subject>, className: String, strict: Bool = false) -> String? {
        var alias = key(short)
        if alias.hasPrefix("留") { alias.removeFirst() }
        guard !alias.isEmpty else { return nil }
        // The lists of several departments can space one name differently.
        func only(_ found: Set<Subject>) -> String? { Set(found.map(\.key)).count == 1 ? found.map(\.name).min() : nil }
        var found = names.filter { $0.key == alias }
        if found.isEmpty, className.hasPrefix("1_"), alias.count > 2, let suffix = ["CN", "ES", "IT"].first(where: alias.hasSuffix) {
            alias.removeLast(suffix.count)
            found = names.filter { $0.key == alias }
        }
        if !found.isEmpty { return only(found) }
        guard alias.count >= 2 else { return nil }
        let numbered = alias.last?.isNumber == true
        found = names.filter { name in
            name.key.contains(where: \.isNumber) == numbered && (!strict || name.key.first == alias.first) && isSubsequence(alias, of: name.key)
        }
        // 「工学セミナー」 of a class whose only seminar is named after its department.
        if found.isEmpty, !strict, alias.hasSuffix("セミナー") { found = names.filter { $0.key.hasSuffix("セミナー") } }
        return only(found)
    }

    static func personKey(_ value: String) -> String {
        let variants: [Character: Character] = ["﨑": "崎", "嵜": "崎", "髙": "高", "德": "徳", "濵": "浜", "濱": "浜",
            "邊": "辺", "邉": "辺", "齋": "斎", "齊": "斉", "澤": "沢"]
        return String(PDFSchoolParser.key(value).filter { $0 != "." && $0 != "・" }.map { variants[$0] ?? $0 })
    }

    /// 「架空 花子（ハナ）」 is found by its surname, the name in parentheses, or its beginning.
    static func teacher(_ short: String, among names: Set<Teacher>, minimumPrefix: Int) -> String? {
        let alias = personKey(short)
        guard !alias.isEmpty else { return nil }
        var found = names.filter { $0.surname == alias }
        if found.isEmpty { found = names.filter { $0.nicknames.contains(alias) } }
        if found.isEmpty, alias.count >= minimumPrefix { found = names.filter { $0.key.hasPrefix(alias) } }
        return Set(found.map(\.key)).count == 1 ? found.map(\.name).min() : nil
    }

    static let separators: Set<Character> = ["・", "･", "/", "／", ",", "，", "、"]

    /// Splits 「架A・架B」 at its separators outside parentheses.
    static func parts(_ value: String) -> [String] {
        var result = [""], depth = 0
        for character in value {
            if character == "(" || character == "（" { depth += 1 }
            if character == ")" || character == "）" { depth = max(0, depth - 1) }
            if depth == 0, separators.contains(character) { result.append("") } else { result[result.count - 1].append(character) }
        }
        return result.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

extension SchoolNames {
    /// Rooms of the notes; `others` holds rooms only another file's notes explain.
    private struct Rooms {
        private var named: [String: Set<String>] = [:]
        private var every: [(keys: [String], fullName: String)] = []
        private let options: [(option: String, room: String)]

        init(_ legend: RoomLegend?, others: [RoomLegend?] = []) {
            options = ([legend] + others).lazy.compactMap { $0 }.first { !$0.electives.isEmpty }?.electives.map { ($0.option, $0.room) } ?? []
            for (index, source) in ([legend] + others).enumerated() {
                let earlier = named
                for room in source?.rooms ?? [] {
                    let keys = Set([room.alias, room.name].compactMap { $0 }.map(PDFSchoolParser.key))
                    guard index == 0 || keys.allSatisfy({ earlier[$0] == nil }) else { continue }
                    for key in keys { named[key, default: []].insert(room.fullName) }
                    every.append((Array(keys), room.fullName))
                }
            }
        }

        private func single(_ token: String) -> String? {
            let key = PDFSchoolParser.key(token)
            guard !key.isEmpty else { return nil }
            if let found = named[key] { return found.count == 1 ? found.first : nil }
            // 「架空」 for 「架空教室」. A name cut after a number, such as 「第2」, could be several rooms, some of
            // which the notes leave out.
            guard key.count >= 2, key.last?.isNumber != true else { return nil }
            let found = Set(every.filter { $0.keys.contains { $0.hasPrefix(key) } }.map(\.fullName))
            return found.count == 1 ? found.first : nil
        }

        /// nil when nothing in the text is explained; a part that is not keeps its spelling.
        func fullName(_ value: String) -> String? {
            if let name = single(value) { return name }
            let parts = SchoolNameMatching.parts(value)
            guard !parts.isEmpty, parts.count > 1 || parts[0] != value.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
            if parts.count > 1, parts.count == options.count,
               zip(parts, options).allSatisfy({ part, option in option.option.hasPrefix(part) || option.room.hasPrefix(part) || single(part) != nil }) {
                return options.map(\.room).joined(separator: "・")
            }
            let names = parts.map(single)
            guard names.contains(where: { $0 != nil }) else { return nil }
            return zip(parts, names).map { $1 ?? TimetableDisplayText.kana($0) }.joined(separator: "・")
        }

        /// Everything the notes name, for a change row that writes it out.
        var entries: [(alias: String, fullName: String)] {
            every.flatMap { room in room.keys.sorted().map { ($0, room.fullName) } }
        }
    }

    private struct Builder {
        let input: Input
        private let subjects: [String: Set<SchoolNameMatching.Subject>]
        /// By class, then by the subject's full name.
        private let teachers: [String: [String: Set<SchoolNameMatching.Teacher>]]
        private let allTeachers: Set<SchoolNameMatching.Teacher>

        init(_ input: Input) {
            self.input = input
            let classes = Set((input.weekly + input.exam + input.returned).map(\.className) + input.changes.map(\.className))
            var subjects: [String: Set<SchoolNameMatching.Subject>] = [:]
            var teachers: [String: [String: Set<SchoolNameMatching.Teacher>]] = [:]
            let departments = (input.syllabus?.departments ?? []).filter { $0.openingYear == input.schoolYear }
            for name in classes {
                let ids = SchoolNameMatching.departmentIDs(className: name, schoolYear: input.schoolYear)
                guard let grade = SyllabusLookup.grade(of: name) else { continue }
                for department in departments where ids.contains(department.departmentId) {
                    for subject in department.subjects where subject.grades.contains(grade) {
                        subjects[name, default: []].insert(.init(subject.name))
                        teachers[name, default: [:]][MappingRules.comparable(subject.name), default: []].formUnion(subject.teachers.map(SchoolNameMatching.Teacher.init))
                    }
                }
            }
            self.subjects = subjects; self.teachers = teachers
            allTeachers = Set(departments.flatMap { $0.subjects.flatMap(\.teachers) }.map(SchoolNameMatching.Teacher.init))
        }

        func rules(check: () throws -> Void) throws -> MappingRules {
            let lessons = input.weekly + input.exam + input.returned
            let weeklyRooms = Rooms(input.weeklyLegend, others: [input.returnLegend, input.examLegend])
            let returnRooms = Rooms(input.returnLegend, others: [input.weeklyLegend, input.examLegend])
            // The lessons' own spellings, which also separate 「科目（教員）」 in the change rows.
            var aliases: [String: [String: String]] = [:]
            for lesson in Set(lessons) where aliases[lesson.className]?[lesson.subject] == nil {
                try check()
                let full = SchoolNameMatching.subject(lesson.subject, among: subjects[lesson.className] ?? [], className: lesson.className)
                aliases[lesson.className, default: [:]][lesson.subject] = full ?? lesson.subject
            }
            let teacherTokens = Set(lessons.map(\.teacher) + input.changeTeachers).flatMap { [$0] + SchoolNameMatching.parts($0) }
            var rooms: [String: String] = [:]
            for entry in weeklyRooms.entries { rooms[entry.alias] = entry.fullName }
            for room in Set((input.weekly + input.exam).map(\.room) + input.changeRooms) { add(room, from: weeklyRooms, to: &rooms) }
            var returned: [String: String] = [:]
            for room in Set(input.returned.map(\.room)) { add(room, from: returnRooms, to: &returned) }
            // A room only the return timetable uses is still a known room for the change rows.
            for (alias, name) in returned where rooms[alias] == nil { rooms[alias] = name }

            var contexts = contextRules(lessons, aliases: aliases)
            var rules = try make(aliases, teachers: teacherRules(teacherTokens), rooms: rooms, returned: returned, contexts: contexts)
            guard !input.changes.isEmpty else { return rules }

            // The change rows: separate each field with what is known so far, then match its subject.
            var fields = Set<Lesson>()
            for field in Set(input.changes) {
                try check()
                let names = field.isRoomChange
                    ? rules.separatingRoomChange(field.text, className: field.className, schoolYear: input.schoolYear)
                    : separating(field, rules: rules)
                guard !names.subject.isEmpty else { continue }
                fields.insert(Lesson(className: field.className, subject: names.subject, teacher: names.teacher, room: names.room))
            }
            for field in fields where aliases[field.className]?[field.subject] == nil {
                let own = aliases[field.className] ?? [:]
                let key = SchoolNameMatching.key(field.subject)
                let known = Set(own.filter { SchoolNameMatching.key($0.key) == key }.values)
                let full = known.count == 1 ? known.first
                    : SchoolNameMatching.subject(field.subject, among: subjects[field.className] ?? [], className: field.className, strict: true)
                if let full { aliases[field.className, default: [:]][field.subject] = full }
            }
            for field in fields where rooms[field.room] == nil { add(field.room, from: weeklyRooms, to: &rooms, knownOnly: true) }
            contexts = contextRules(lessons + fields, aliases: aliases)
            rules = try make(aliases, teachers: teacherRules(teacherTokens + fields.map(\.teacher)), rooms: rooms, returned: returned, contexts: contexts)
            return rules
        }

        /// 「架空科目（架A）」 where 架A is neither in the lessons nor a surname, but begins one teacher of that subject,
        /// or names one room of the notes.
        private func separating(_ field: ChangeField, rules: MappingRules) -> TimetableLessonNames {
            let names = rules.separatingChangeField(field.text, className: field.className, schoolYear: input.schoolYear)
            guard names.teacher.isEmpty, let tail = MappingRules.suffix(names.subject), !tail.subject.isEmpty,
                  let full = SchoolNameMatching.subject(tail.subject, among: subjects[field.className] ?? [], className: field.className, strict: true),
                  SchoolNameMatching.subject(names.subject, among: subjects[field.className] ?? [], className: field.className, strict: true) == nil,
                  SchoolNameMatching.teacher(tail.token, among: pool(field.className, full), minimumPrefix: 1) != nil else { return names }
            return TimetableLessonNames(subject: tail.subject, teacher: tail.token, room: names.room)
        }

        private func add(_ room: String, from source: Rooms, to rules: inout [String: String], knownOnly: Bool = false) {
            guard !room.isEmpty else { return }
            if let name = source.fullName(room) { rules[room] = name }
            else if !knownOnly, rules[room] == nil { rules[room] = room }
        }

        private func pool(_ className: String, _ subject: String) -> Set<SchoolNameMatching.Teacher> {
            teachers[className]?[MappingRules.comparable(subject)] ?? []
        }

        /// Names of the whole school. A one-letter abbreviation counts only within its own subject (`contextRules`).
        private func teacherRules(_ observed: [String]) -> [String: String] {
            var rules: [String: String] = [:]
            for teacher in allTeachers {
                for alias in [teacher.writtenSurname, teacher.name] {
                    if let full = SchoolNameMatching.teacher(alias, among: allTeachers, minimumPrefix: 2) { rules[alias] = full }
                }
            }
            for alias in observed where !alias.isEmpty && rules[alias] == nil {
                rules[alias] = SchoolNameMatching.teacher(alias, among: allTeachers, minimumPrefix: 2) ?? alias
            }
            return rules
        }

        private func contextRules(_ lessons: [Lesson], aliases: [String: [String: String]]) -> [TeacherContextRule] {
            var rules: [String: TeacherContextRule] = [:]
            func add(_ alias: String, _ subject: String, _ className: String) {
                guard !alias.isEmpty, let full = SchoolNameMatching.teacher(alias, among: pool(className, subject), minimumPrefix: 1) else { return }
                rules[[className, subject, alias].joined(separator: "\u{0}")] = TeacherContextRule(alias: alias, fullName: full,
                    subject: MappingRules.comparable(subject), className: className, schoolYear: input.schoolYear)
            }
            // A surname several teachers share is told apart by the subject, for every subject of the class.
            let surnames = Dictionary(grouping: allTeachers, by: \.surname)
            for (className, own) in teachers {
                for (subject, names) in own {
                    for teacher in names where surnames[teacher.surname, default: []].count > 1 { add(teacher.writtenSurname, subject, className) }
                }
            }
            for lesson in Set(lessons) {
                guard let subject = aliases[lesson.className]?[lesson.subject] else { continue }
                let parts = SchoolNameMatching.parts(lesson.teacher)
                for part in [lesson.teacher] + parts { add(part, subject, lesson.className) }
                if ArtElective.options(in: lesson.subject) == [] {
                    let options = input.weeklyLegend?.electives.isEmpty == false ? input.weeklyLegend!.electives.map(\.option)
                        : ArtElective.allCases.map(\.rawValue)
                    for (part, option) in zip(parts, options) where parts.count == options.count {
                        add(part, ArtElective.title([option]), lesson.className)
                    }
                    continue
                }
                // 「架A・架B」: one full name for the whole field, as `metadataName` divides only at commas.
                guard parts.count > 1, !lesson.teacher.contains(where: { ",，、".contains($0) }) else { continue }
                let names = parts.map {
                    SchoolNameMatching.teacher($0, among: pool(lesson.className, subject), minimumPrefix: 1)
                        ?? SchoolNameMatching.teacher($0, among: allTeachers, minimumPrefix: 2)
                }
                guard names.contains(where: { $0 != nil }) else { continue }
                rules[[lesson.className, subject, lesson.teacher].joined(separator: "\u{0}")] = TeacherContextRule(alias: lesson.teacher,
                    fullName: zip(parts, names).map { $1 ?? $0 }.joined(separator: "・"),
                    subject: MappingRules.comparable(subject), className: lesson.className, schoolYear: input.schoolYear)
            }
            return rules.keys.sorted().map { rules[$0]! }
        }

        private func make(_ aliases: [String: [String: String]], teachers: [String: String], rooms: [String: String],
                          returned: [String: String], contexts: [TeacherContextRule]) throws -> MappingRules {
            var result: [MappingRule] = []
            for className in Set(aliases.keys).union(subjects.keys).sorted() {
                let own = aliases[className] ?? [:]
                var international = Set<String>(), ordinary = Set<String>()
                for (alias, full) in own.sorted(by: { $0.key < $1.key }) {
                    let abroad = TimetableSchedule.isInternationalStudentSubject(alias)
                    if abroad { international.insert(full) } else { ordinary.insert(full) }
                    result.append(MappingRule(alias: alias, fullName: full, classes: [className], internationalStudent: abroad ? true : nil))
                }
                // A change row can write the full name. A subject taught only to international students keeps its mark.
                for name in (subjects[className] ?? []).map(\.name).sorted() where own[name] == nil && (ordinary.contains(name) || !international.contains(name)) {
                    result.append(MappingRule(alias: name, fullName: name, classes: [className], internationalStudent: nil))
                }
            }
            func list(_ rules: [String: String]) -> [MappingRule] {
                rules.sorted { $0.key < $1.key }.map { MappingRule(alias: $0.key, fullName: $0.value, classes: nil, internationalStudent: nil) }
            }
            return try MappingRules(subjects: result, teachers: list(teachers), rooms: list(rooms), teacherContexts: contexts,
                                    returnRooms: list(returned.filter { rooms[$0.key] != $0.value }), schoolYear: input.schoolYear,
                                    electives: input.weeklyLegend?.electives ?? [])
        }
    }
}
