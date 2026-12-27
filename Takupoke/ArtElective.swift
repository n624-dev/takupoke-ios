import Foundation

/// The art elective a first-year student takes. Until it is chosen every option is shown.
enum ArtElective: String, CaseIterable, Codable, Sendable {
    case music = "音楽", art = "美術", calligraphy = "書道"

    static let storageKey = "timetableArtElective"
    static let subject = "芸術"

    /// The name shown in the settings.
    var title: String {
        switch self {
        case .music: return NSLocalizedString("音楽", comment: "Art elective of the first year.")
        case .art: return NSLocalizedString("美術", comment: "Art elective of the first year.")
        case .calligraphy: return NSLocalizedString("書道", comment: "Art elective of the first year.")
        }
    }

    /// Only the first year of the main course has it, not the advanced course.
    static func applies(to className: String) -> Bool { className.hasPrefix("1_") }

    /// The options a subject names: nil when it is not the art elective, empty for a plain 「芸術」 or for a
    /// parenthesis that names something else, such as the teacher.
    static func options(in source: String) -> [ArtElective]? {
        let text = PDFSchoolParser.key(source)
        guard text.hasPrefix(subject) else { return nil }
        let rest = text.dropFirst(subject.count)
        guard rest.first == "(", let close = rest.firstIndex(of: ")") else {
            return rest.isEmpty || rest.first == ":" ? [] : nil
        }
        let names = rest[rest.index(after: rest.startIndex)..<close].split(whereSeparator: { "・,、/".contains($0) }).map(String.init)
        let options = names.compactMap(ArtElective.init(rawValue:))
        return options.count == names.count ? options : []
    }

    /// 「芸術（音楽・美術・書道）」, or the chosen one alone.
    static func title(_ options: [String]) -> String { subject + "（" + options.joined(separator: "・") + "）" }
}

/// Which lessons of a class are shown. A plain `true` or `false` is the setting for lessons of
/// international students without an art elective.
struct LessonVisibility: Hashable, Sendable, ExpressibleByBooleanLiteral {
    var international: Bool
    /// The chosen elective and the user's own classes it applies to; other classes always show every option.
    var art: ArtElective? = nil
    var artClasses: Set<String> = []

    init(booleanLiteral value: Bool) { international = value }

    init(international: Bool, art: ArtElective? = nil, ownClasses: [String] = []) {
        self.international = international
        let classes = Set(ownClasses.filter(ArtElective.applies))
        guard let art, !classes.isEmpty else { return }
        self.art = art; artClasses = classes
    }

    init(defaults: UserDefaults) {
        self.init(international: defaults.bool(forKey: "timetableInternationalStudent"),
                  art: ArtElective(rawValue: defaults.string(forKey: ArtElective.storageKey) ?? ""),
                  ownClasses: (defaults.string(forKey: "timetableSelectedClasses") ?? "").split(separator: "|").map(String.init))
    }

    func art(for className: String) -> ArtElective? { artClasses.contains(className) ? art : nil }

    /// Whether the subjects of one lesson or change belong only to electives the user does not take.
    func hidesElective(_ subjects: [String], className: String) -> Bool {
        guard let art = art(for: className) else { return false }
        let named = subjects.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !named.isEmpty && named.allSatisfy { subject in
            guard let options = ArtElective.options(in: subject), !options.isEmpty else { return false }
            return !options.contains(art)
        }
    }

    /// Distinguishes saved evidence and prepared pages made for another choice; nil while none applies.
    var artRevision: String? { art.map { $0.rawValue + "|" + artClasses.sorted().joined(separator: ",") } }
    var revision: String { ([String(international)] + (artRevision.map { [$0] } ?? [])).joined(separator: "|") }
}
