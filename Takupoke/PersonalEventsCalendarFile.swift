import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// #265: an iCalendar file (RFC 5545) as calendar services publish it. Events which cannot be read are counted,
/// not guessed. The rules are those of the Windows app, and both use the same comparison data.
struct CalendarFile: Sendable {
    enum Failure: LocalizedError, Equatable {
        case tooLarge, tooManyEvents, encoding, notCalendar, cutOff, unreadable

        var errorDescription: String? {
            switch self {
            case .tooLarge: return NSLocalizedString("カレンダーのサイズが上限（10MB）を超えています。", comment: "Error for a calendar file or shared address.")
            case .tooManyEvents: return NSLocalizedString("カレンダーの予定が多すぎます（上限は3万件）。", comment: "Error for a calendar file or shared address.")
            case .encoding: return NSLocalizedString("カレンダーの文字コードを確認できません。UTF-8の.ics形式で書き出してください。", comment: "Error for a calendar file or shared address.")
            case .notCalendar: return NSLocalizedString("カレンダー（.ics形式）として読み取れません。", comment: "Error for a calendar file or shared address.")
            case .unreadable: return NSLocalizedString("カレンダーの予定を1件も読み取れません。", comment: "Error for a calendar file or shared address whose events all have an unknown format.")
            case .cutOff: return NSLocalizedString("カレンダーが途中で切れています。", comment: "Error for a calendar file or shared address.")
            }
        }
    }

    static let maximumBytes = 10 * 1024 * 1024
    static let maximumEvents = 30_000
    /// The most events one reading of some weeks returns.
    static let maximumListed = 3_000
    private static let maximumTitle = 200
    /// A place can hold the address of a meeting, which is only of use as a whole.
    private static let maximumLocation = 4_000
    private static let maximumZoneChanges = 20_000

    private struct Broken: Error {}

    private struct Property {
        let name: String
        let parameters: [String: String]
        var value: String
    }

    private final class Component {
        let name: String
        var properties: [Property] = []
        var children: [Component] = []
        init(_ name: String) { self.name = name }
        func first(_ name: String) -> Property? { properties.first { $0.name == name } }
        func all(_ name: String) -> [Property] { properties.filter { $0.name == name } }
    }

    private struct Moment: Sendable {
        var local: CalendarLocalTime
        var isDate: Bool
        var zone: CalendarZone
        var instant: Int { zone.moment(local) }

        /// The day in the zone of an all-day event: its exceptions can be given in UTC.
        func wholeDay(in zone: CalendarZone) -> Self {
            isDate ? self : Self(local: CalendarLocalTime(day: zone.local(at: instant).day), isDate: true, zone: zone)
        }

        func isSame(as other: Self) -> Bool {
            // Some programs name a start by its day only, also for an event with a time.
            isDate || other.isDate ? local.day == other.local.day : instant == other.instant
        }
    }

    /// Either days on the calendar or seconds, or days followed by seconds.
    private struct Length: Sendable {
        var days = 0
        var seconds = 0
        var longest: Int { days * 86_400 + seconds }
    }

    private struct Entry: Sendable {
        let uid: String
        let title: String
        /// The title as the calendar writes it, when it is shown differently.
        let name: String?
        let location: String?
        let start: Moment
        let length: Length
        let cancelled: Bool
        let sequence: Int
        var replaces: Moment?
        /// Whether it also replaces every later one, in a way that is not known.
        var replacesLater: Bool
        let rule: CalendarRecurrence?
        /// The last start of the repetition, when it has an end.
        let end: End?
        var extra: [(start: Moment, length: Length)] = []
        var excluded: [Moment] = []
        var replaced: [Moment] = []
        /// The repetition is only known before this start.
        var known: Moment?

        enum End: Sendable {
            case day(CalendarDay)
            case instant(Int)
        }

        func ended(_ local: CalendarLocalTime) -> Bool {
            switch end {
            case nil: return false
            case .day(let last): return local.day > last
            case .instant(let last): return start.zone.moment(local) > last
            }
        }
    }

    private var entries: [Entry] = []
    private(set) var name: String?
    private(set) var color: PersonalEventColor?
    /// Events in the file which could not be read, or whose repetition could not.
    private(set) var unreadable = 0
    var count: Int { entries.count }

    /// `kept` receives the lines which the app uses, so that nothing else has to be saved. `address` is taken out of them:
    /// a calendar can name its own address, which gives access to it.
    init(_ data: Data, without address: OwnCalendarAddress? = nil, kept: ((Data) -> Void)? = nil, check: () throws -> Void = {}) throws {
        guard data.count <= Self.maximumBytes else { throw Failure.tooLarge }
        var used = Data()
        let calendars = try Self.components(data, without: address, check: check) { if kept != nil { used.append(contentsOf: $0 + [13, 10]) } }
        // An address is no name.
        name = calendars.lazy.map { Self.line(($0.first("X-WR-CALNAME") ?? $0.first("NAME"))?.value, maximum: 60) }.first { !$0.isEmpty && !$0.contains("://") }
        color = calendars.lazy.compactMap { Self.color($0.first("X-APPLE-CALENDAR-COLOR")?.value) }.first
        // Unreadable ones count too, so the order of the events does not matter.
        guard calendars.reduce(0, { $0 + $1.children.filter { $0.name == "VEVENT" }.count }) <= Self.maximumEvents else { throw Failure.tooManyEvents }
        for calendar in calendars { try read(calendar, check: check) }
        guard unreadable == 0 || !entries.allSatisfy(\.cancelled) else { throw Failure.unreadable }
        // Line ends can make it longer. What is saved has to be readable again.
        guard used.count <= Self.maximumBytes else { throw Failure.tooLarge }
        kept?(used)
    }

    /// The events which touch the days from `first` to the one before `end`. `complete` is false when some are missing.
    func events(calendar: String, title: String, color: PersonalEventColor?, from first: SchoolDate, to end: SchoolDate,
                check: () throws -> Void = {}) throws -> (events: [PersonalEvent], complete: Bool) {
        guard let opening = CalendarDay(year: first.year, month: first.month, day: first.day),
              let closing = CalendarDay(year: end.year, month: end.month, day: end.day) else { return ([], true) }
        let from = CalendarZone.japan.moment(CalendarLocalTime(day: opening)), to = CalendarZone.japan.moment(CalendarLocalTime(day: closing))
        var result: [PersonalEvent] = [], complete = true
        func add(_ entry: Entry, _ start: Moment, _ length: Length) {
            let span: PersonalEvent.Span, key: String
            if start.isDate {
                let day = start.local.day, last = day.adding(max(1, length.days) - 1)
                guard last >= opening, day < closing, let from = day.schoolDate, let to = last.schoolDate else { return }
                span = .allDay(first: from, last: to)
                key = from.iso8601
            } else {
                let begins = start.instant
                let ends = (length.days == 0 ? begins : start.zone.moment(start.local.adding(seconds: length.days * 86_400))) + length.seconds
                guard ends >= from, begins < to, ends >= begins else { return }
                span = .timed(start: Date(timeIntervalSince1970: Double(begins)), end: Date(timeIntervalSince1970: Double(ends)))
                key = String(begins)
            }
            guard result.count < Self.maximumListed else { complete = false; return }
            result.append(PersonalEvent(id: "\(calendar)|\(entry.uid)|\(key)", title: entry.title, calendarTitle: title,
                                        location: entry.location, span: span, color: color, name: entry.name))
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        for (index, entry) in entries.enumerated() {
            if index % 256 == 0 {
                try check()
                // A file made to take forever only loses its own events.
                if ProcessInfo.processInfo.systemUptime > deadline { return (result, false) }
            }
            if entry.cancelled { continue }
            func skipped(_ start: Moment) -> Bool {
                if let known = entry.known, known.isDate || start.isDate ? start.local.day >= known.local.day : start.instant >= known.instant { return true }
                return entry.excluded.contains { $0.isSame(as: start) } || entry.replaced.contains { $0.isSame(as: start) }
            }
            if entry.rule == nil && entry.extra.isEmpty {
                if !skipped(entry.start) { add(entry, entry.start, entry.length) }
                continue
            }
            // Two days on each side cover every time zone.
            let earliest = CalendarLocalTime(seconds: from - entry.length.longest - 2 * 86_400), latest = CalendarLocalTime(seconds: to + 2 * 86_400)
            let starts: [CalendarLocalTime]
            do {
                starts = try entry.rule?.starts(entry.start.local, from: earliest, to: latest, ended: entry.ended) {
                    try check()
                    if ProcessInfo.processInfo.systemUptime > deadline { throw CalendarRecurrence.Failure.tooLong }
                } ?? [entry.start.local]
            } catch is CalendarRecurrence.Failure {
                complete = false
                continue
            }
            var seen = Set<Int>()
            // Another start can have its own length, which also counts when the rule gives the same start.
            let all = entry.extra + starts.map { (Moment(local: $0, isDate: entry.start.isDate, zone: entry.start.zone), entry.length) }
            var found: [(start: Moment, length: Length)] = []
            for (start, length) in all where start.local <= latest {
                guard seen.insert(start.isDate ? start.local.seconds : start.instant).inserted,
                      start.local.adding(seconds: length.longest).seconds >= from - 2 * 86_400, !skipped(start) else { continue }
                found.append((start, length))
            }
            for (start, length) in found.sorted(by: { $0.start.local < $1.start.local }) { add(entry, start, length) }
        }
        return (result, complete)
    }

    // MARK: Events

    private mutating func read(_ calendar: Component, check: () throws -> Void) throws {
        // The message that cancels an invitation names the events without saying it in each of them.
        if calendar.first("METHOD")?.value.trimmingCharacters(in: .whitespaces).uppercased() == "CANCEL" {
            for event in calendar.children where event.name == "VEVENT" {
                event.properties.removeAll { $0.name == "STATUS" }
                event.properties.append(Property(name: "STATUS", parameters: [:], value: "CANCELLED"))
            }
        }
        var described: [String: Component] = [:]
        for zone in calendar.children where zone.name == "VTIMEZONE" {
            described[zone.first("TZID")?.value.trimmingCharacters(in: .whitespaces) ?? ""] = zone
        }
        var zones: [String: CalendarZone?] = [:]
        func zone(_ id: String) throws -> CalendarZone {
            if let found = zones[id] {
                guard let found else { throw Broken() }
                return found
            }
            // As in the Windows app, a known place comes first: services often describe it only roughly, such as with today's rules.
            let found = try CalendarZone.known(id) ?? described[id].flatMap { component in
                do { return try Self.described(component, check: check) } catch is Broken { return nil } catch is CalendarRecurrence.Failure { return nil }
            }
            zones[id] = .some(found)
            guard let found else { throw Broken() }
            return found
        }
        struct Change: Hashable { let uid: String; let day: Int }
        var masters: [String: Entry] = [:], changes: [Entry] = [], order: [String] = []
        for (index, component) in calendar.children.enumerated() where component.name == "VEVENT" {
            if index % 256 == 0 { try check() }
            let entry: Entry
            do { entry = try event(component, zone: zone, fallback: "#\(index)") } catch is Broken {
                // One that replaces another start still ends that one: it was cancelled, or moved to an unknown time.
                // A cancellation of the whole event can also leave out its start.
                let withdrawn = withdrawal(component, zone: zone)
                if withdrawn == nil || !Self.isCancelled(component) { unreadable += 1 }
                guard let withdrawn else { continue }
                entry = withdrawn
            }
            // A file can hold more than one version of the same event.
            if entry.replaces != nil {
                changes.append(entry)
            } else if let other = masters[entry.uid] {
                if other.sequence <= entry.sequence { masters[entry.uid] = entry }
            } else {
                masters[entry.uid] = entry
                order.append(entry.uid)
            }
        }
        // The repetition can follow its changes in the file, and tells how their starts are compared.
        var latest: [Entry?] = [], sameDay: [Change: [Int]] = [:]
        for var change in changes {
            guard var replaced = change.replaces else { continue }
            if let master = masters[change.uid] {
                // Cancelling the whole repetition also ends what was moved before.
                if master.cancelled && master.sequence >= change.sequence { continue }
                if master.start.isDate { replaced = replaced.wholeDay(in: master.start.zone) }
            }
            change.replaces = replaced
            let key = Change(uid: change.uid, day: replaced.wholeDay(in: masters[change.uid]?.start.zone ?? .japan).local.day.number)
            // A start can be named by its day only, also for an event with a time.
            let same = (sameDay[key] ?? []).filter { index in
                latest[index]?.replaces.map { $0.isDate || replaced.isDate || $0.instant == replaced.instant } ?? false
            }
            // Another version of this one start does not bring back the later ones.
            if same.contains(where: { latest[$0].map { $0.sequence > change.sequence } ?? false }) {
                if change.replacesLater { for index in same { latest[index]?.replacesLater = true } }
                continue
            }
            if same.contains(where: { latest[$0]?.replacesLater == true }) { change.replacesLater = true }
            for index in same { latest[index] = nil }
            sameDay[key, default: []].append(latest.count)
            latest.append(change)
        }
        for change in latest {
            guard let change, let moved = change.replaces else { continue }
            masters[change.uid]?.replaced.append(moved)
            if change.replacesLater, masters[change.uid]?.known.map({ moved.instant < $0.instant }) ?? true { masters[change.uid]?.known = moved }
        }
        entries += order.compactMap { masters[$0] } + latest.compactMap { $0 }
    }

    private static func isCancelled(_ component: Component) -> Bool {
        component.first("STATUS")?.value.trimmingCharacters(in: .whitespaces).uppercased() == "CANCELLED"
    }

    /// Takes the start that an unreadable event replaces out of its repetition, or ends a cancelled event without a readable start.
    private func withdrawal(_ component: Component, zone: (String) throws -> CalendarZone) -> Entry? {
        guard let uid = component.first("UID")?.value.trimmingCharacters(in: .whitespaces), !uid.isEmpty else { return nil }
        guard let property = component.first("RECURRENCE-ID") else {
            guard Self.isCancelled(component) else { return nil }
            return Entry(uid: uid, title: "", name: nil, location: nil, start: Moment(local: CalendarLocalTime(seconds: 0), isDate: false, zone: .japan),
                         length: Length(), cancelled: true, sequence: Self.sequence(component), replaces: nil, replacesLater: false, rule: nil, end: nil)
        }
        guard let replaced = try? Self.time(property, zone: zone) else { return nil }
        return Entry(uid: uid, title: "", name: nil, location: nil, start: replaced, length: Length(), cancelled: true,
                     sequence: Self.sequence(component), replaces: replaced,
                     replacesLater: property.parameters["RANGE"]?.uppercased() == "THISANDFUTURE", rule: nil, end: nil)
    }

    private static func sequence(_ component: Component) -> Int {
        component.first("SEQUENCE").flatMap { Int($0.value.trimmingCharacters(in: .whitespaces)) } ?? 0
    }

    private mutating func event(_ component: Component, zone: (String) throws -> CalendarZone, fallback: String) throws -> Entry {
        guard let startProperty = component.first("DTSTART") else { throw Broken() }
        var start = try Self.time(startProperty, zone: zone)
        var length: Length
        if let endProperty = component.first("DTEND") {
            var end = try Self.time(endProperty, zone: zone)
            guard end.isDate == start.isDate else { throw Broken() }
            // Outlook can mark a whole day given as midnight to midnight.
            if !start.isDate, component.first("X-MICROSOFT-CDO-ALLDAYEVENT")?.value.trimmingCharacters(in: .whitespaces).uppercased() == "TRUE",
               start.local.secondOfDay == 0, end.local.secondOfDay == 0, end.local > start.local {
                start.isDate = true
                end.isDate = true
            }
            length = start.isDate ? Length(days: end.local.day.number - start.local.day.number) : Length(seconds: end.instant - start.instant)
        } else if let duration = component.first("DURATION") {
            length = try Self.duration(duration.value)
        } else {
            length = Length(days: start.isDate ? 1 : 0)
        }
        guard length.days >= 0, length.seconds >= 0, !start.isDate || length.seconds == 0 else { throw Broken() }

        let uid = component.first("UID")?.value.trimmingCharacters(in: .whitespaces) ?? ""
        var rule: CalendarRecurrence?, end: Entry.End?
        // Which starts a rule of exceptions removes is not read, so only the first one is shown.
        let hasUnknownExceptions = component.first("EXRULE") != nil
        var incomplete = hasUnknownExceptions
        let rules = component.all("RRULE")
        let replaces = try component.first("RECURRENCE-ID").map { try Self.time($0, zone: zone) }
        // A cancellation from one start on is complete: nothing of it has to be shown at another time.
        if component.first("RECURRENCE-ID")?.parameters["RANGE"] != nil, !Self.isCancelled(component) { incomplete = true }
        if replaces == nil && !rules.isEmpty && !hasUnknownExceptions {
            do {
                guard rules.count == 1 else { throw Broken() }
                let parsed = try CalendarRecurrence(rules[0].value, start: start.local)
                if let until = parsed.until {
                    var last = try Self.time(until, utc: .utc, local: start.zone)
                    if start.isDate { last = last.wholeDay(in: start.zone) }
                    // An end given as a day includes that whole day.
                    end = last.isDate || start.isDate ? .day(last.local.day) : .instant(last.instant)
                }
                rule = parsed
            } catch {
                // The first one is still certain.
                rule = nil
                incomplete = true
            }
        }
        let title = Self.line(component.first("SUMMARY")?.value, maximum: Self.maximumTitle), name = Self.unescaped(component.first("SUMMARY")?.value)
        let mark = component.first("SUMMARY")?.parameters[OwnCalendarAddress.markParameter].map { OwnCalendarAddress.markPrefix + $0 }
        let location = Self.line(component.first("LOCATION")?.value, maximum: Self.maximumLocation)
        var entry = Entry(uid: uid.isEmpty ? fallback : uid,
                          title: title.isEmpty ? NSLocalizedString("（タイトルなし）", comment: "Shown for a calendar event without a title.") : title,
                          name: mark ?? (title.isEmpty ? "" : name == title ? nil : name), location: location.isEmpty ? nil : location, start: start, length: length,
                          cancelled: Self.isCancelled(component), sequence: Self.sequence(component),
                          replaces: replaces,
                          replacesLater: component.first("RECURRENCE-ID")?.parameters["RANGE"]?.uppercased() == "THISANDFUTURE", rule: rule, end: end)
        if replaces == nil {
            func values(_ name: String) -> [Property] {
                component.all(name).flatMap { property in
                    property.value.components(separatedBy: ",").map { Property(name: name, parameters: property.parameters, value: $0) }
                }
            }
            entry.excluded = try values("EXDATE").map {
                let excluded = try Self.time($0, zone: zone)
                return start.isDate ? excluded.wholeDay(in: start.zone) : excluded
            }
            for property in hasUnknownExceptions || (rule == nil && !rules.isEmpty) ? [] : values("RDATE") {
                let parts = property.value.components(separatedBy: "/")
                func time(_ text: String) throws -> Moment { try Self.time(Property(name: "RDATE", parameters: property.parameters, value: text), zone: zone) }
                var begins = try time(parts[0])
                // The whole days of Outlook are given as midnights.
                if start.isDate, parts.count == 1 { begins = begins.wholeDay(in: start.zone) }
                guard begins.isDate == start.isDate, parts.count <= 2 else { throw Broken() }
                var own = length
                if parts.count == 2 {
                    own = parts[1].drop { $0 == "+" }.hasPrefix("P") ? try Self.duration(parts[1]) : Length(seconds: try time(parts[1]).instant - begins.instant)
                    guard own.days >= 0, own.seconds >= 0 else { throw Broken() }
                }
                entry.extra.append((begins, own))
            }
        }
        if incomplete { unreadable += 1 }
        return entry
    }

    // MARK: Values

    private static func described(_ zone: Component, check: () throws -> Void) throws -> CalendarZone {
        var changes: [CalendarZone.Change] = []
        let latest = CalendarLocalTime(day: CalendarDay(validYear: 2200, month: 1, day: 1))
        for part in zone.children where part.name == "STANDARD" || part.name == "DAYLIGHT" {
            func local(_ text: String) throws -> CalendarLocalTime { try time(text, utc: .utc, local: .utc).local }
            let start = try local(part.first("DTSTART")?.value ?? "")
            let from = try offset(part.first("TZOFFSETFROM")?.value), to = try offset(part.first("TZOFFSETTO")?.value)
            var starts = [start]
            if let text = part.first("RRULE")?.value {
                let rule = try CalendarRecurrence(text, start: start)
                var limit: CalendarLocalTime?
                if let until = rule.until {
                    let last = try time(until, utc: .utc, local: .utc)
                    // The end is in UTC, and the clock still shows the offset before the change.
                    limit = last.isDate ? last.local.adding(seconds: 86_400) : until.hasSuffix("Z") ? last.local.adding(seconds: from) : last.local
                }
                starts = try rule.starts(start, from: start, to: latest, ended: { value in limit.map { value > $0 } ?? false }, check: check)
            }
            for property in part.all("RDATE") {
                starts += try property.value.components(separatedBy: ",").map { try local($0.components(separatedBy: "/")[0]) }
            }
            guard changes.count + starts.count <= maximumZoneChanges else { throw Broken() }
            changes += starts.map { CalendarZone.Change(local: $0, from: from, to: to) }
        }
        guard !changes.isEmpty else { throw Broken() }
        return .described(changes.sorted { $0.local < $1.local })
    }

    private static func offset(_ text: String?) throws -> Int {
        let bytes = Array((text ?? "").trimmingCharacters(in: .whitespaces).utf8)
        guard bytes.count == 5 || bytes.count == 7, bytes[0] == UInt8(ascii: "+") || bytes[0] == UInt8(ascii: "-"),
              let digits = digits(bytes[1...]) else { throw Broken() }
        func pair(_ index: Int) -> Int { index + 1 < digits.count ? digits[index] * 10 + digits[index + 1] : 0 }
        let value = pair(0) * 3600 + pair(2) * 60 + pair(4)
        guard value <= 86_400 else { throw Broken() }
        return bytes[0] == UInt8(ascii: "-") ? -value : value
    }

    private static func digits(_ bytes: ArraySlice<UInt8>) -> [Int]? {
        var result: [Int] = []
        for byte in bytes {
            guard (48...57).contains(byte) else { return nil }
            result.append(Int(byte) - 48)
        }
        return result
    }

    private static func time(_ property: Property, zone: (String) throws -> CalendarZone) throws -> Moment {
        let value = property.value.trimmingCharacters(in: .whitespaces)
        guard value.utf8.count > 8, !value.hasSuffix("Z"), let id = property.parameters["TZID"] else { return try time(value, utc: .utc, local: .japan) }
        return try time(value, utc: .utc, local: zone(id.trimmingCharacters(in: .whitespaces)))
    }

    private static func time(_ text: String, utc: CalendarZone, local: CalendarZone) throws -> Moment {
        var bytes = Array(text.trimmingCharacters(in: .whitespaces).utf8)
        let ends = bytes.last == UInt8(ascii: "Z")
        if ends { bytes.removeLast() }
        guard bytes.count == 8 || bytes.count == 15, let date = digits(bytes[0..<8]) else { throw Broken() }
        func number(_ digits: ArraySlice<Int>) -> Int { digits.reduce(0) { $0 * 10 + $1 } }
        guard let day = CalendarDay(year: number(date[0..<4]), month: number(date[4..<6]), day: number(date[6..<8])) else { throw Broken() }
        if bytes.count == 8 {
            guard !ends else { throw Broken() }
            return Moment(local: CalendarLocalTime(day: day), isDate: true, zone: .japan)
        }
        guard bytes[8] == UInt8(ascii: "T"), let clock = digits(bytes[9..<15]) else { throw Broken() }
        let hour = number(clock[0..<2]), minute = number(clock[2..<4])
        // A leap second belongs to the minute before it.
        let second = number(clock[4..<6]) == 60 ? 59 : number(clock[4..<6])
        guard hour < 24, minute < 60, second < 60 else { throw Broken() }
        return Moment(local: CalendarLocalTime(day: day, secondOfDay: hour * 3600 + minute * 60 + second), isDate: false, zone: ends ? utc : local)
    }

    private static func duration(_ value: String) throws -> Length {
        var text = Substring(value.trimmingCharacters(in: .whitespaces))
        let negative = text.hasPrefix("-")
        text = text.drop { $0 == "+" || $0 == "-" }
        guard text.hasPrefix("P"), text.count >= 3 else { throw Broken() }
        var length = Length(), clock = false, number = ""
        for letter in text.dropFirst() {
            if letter.isASCII && letter.isNumber {
                number.append(letter)
                guard number.count <= 8 else { throw Broken() }
                continue
            }
            if letter == "T" && !clock && number.isEmpty { clock = true; continue }
            guard let amount = Int(number) else { throw Broken() }
            number = ""
            switch (letter, clock) {
            case ("W", false): length.days += amount * 7
            case ("D", false): length.days += amount
            case ("H", true): length.seconds += amount * 3600
            case ("M", true): length.seconds += amount * 60
            case ("S", true): length.seconds += amount
            default: throw Broken()
            }
        }
        guard number.isEmpty, length.days <= 100_000, length.seconds <= 100_000 * 86_400 else { throw Broken() }
        return negative ? Length(days: -length.days, seconds: -length.seconds) : length
    }

    // MARK: Lines

    private static let kept: [String: Set<String>] = [
        "VCALENDAR": ["METHOD", "X-WR-CALNAME", "NAME", "X-APPLE-CALENDAR-COLOR"],
        "VEVENT": ["DTSTART", "DTEND", "DURATION", "UID", "SUMMARY", "LOCATION", "STATUS", "SEQUENCE", "RRULE", "EXRULE", "RDATE", "EXDATE",
                   "RECURRENCE-ID", "X-MICROSOFT-CDO-ALLDAYEVENT"],
        "VTIMEZONE": ["TZID"],
        "STANDARD": ["DTSTART", "TZOFFSETFROM", "TZOFFSETTO", "RRULE", "RDATE"],
        "DAYLIGHT": ["DTSTART", "TZOFFSETFROM", "TZOFFSETTO", "RRULE", "RDATE"]
    ]

    private static func components(_ data: Data, without address: OwnCalendarAddress?, check: () throws -> Void, used: ([UInt8]) -> Void) throws -> [Component] {
        // A long line can be folded inside one character, so lines are joined before the text is decoded.
        let bytes = [UInt8](data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data)
        var calendars: [Component] = [], open: [Component] = [], line: [UInt8] = [], lines = 0
        func finish() throws {
            defer { line.removeAll(keepingCapacity: true) }
            lines += 1
            if lines % 4096 == 0 { try check() }
            guard line.contains(where: { $0 != 32 && $0 != 9 }) else { return }
            guard String(bytes: line, encoding: .utf8) != nil else { throw Failure.encoding }
            if let address, isUsed(line, in: open.last?.name) { line = address.removed(from: line) }
            guard let property = property(line, in: open.last?.name) else {
                if open.isEmpty { throw Failure.notCalendar }
                return
            }
            switch property.name {
            case "BEGIN":
                let component = Component(property.value.trimmingCharacters(in: .whitespaces).uppercased())
                guard open.isEmpty ? component.name == "VCALENDAR" : open.count < 8 else { throw Failure.notCalendar }
                if let parent = open.last { parent.children.append(component) } else { calendars.append(component) }
                open.append(component)
                used(line)
            case "END":
                guard open.popLast()?.name == property.value.trimmingCharacters(in: .whitespaces).uppercased() else { throw Failure.notCalendar }
                used(line)
            default:
                guard let component = open.last else { throw Failure.notCalendar }
                if kept[component.name]?.contains(property.name) == true { component.properties.append(property); used(line) }
            }
        }
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            guard byte == 10 || byte == 13 else { line.append(byte); index += 1; continue }
            index += byte == 13 && index + 1 < bytes.count && bytes[index + 1] == 10 ? 2 : 1
            if index < bytes.count, bytes[index] == 32 || bytes[index] == 9 { index += 1; continue }
            try finish()
        }
        try finish()
        guard !calendars.isEmpty else { throw Failure.notCalendar }
        guard open.isEmpty else { throw Failure.cutOff }
        return calendars
    }

    private static func isUsed(_ line: [UInt8], in component: String?) -> Bool {
        guard let component, let names = kept[component], let end = line.firstIndex(where: { $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: ";") }) else { return false }
        return names.contains(String(decoding: line[..<end], as: UTF8.self).trimmingCharacters(in: .whitespaces).uppercased())
    }

    /// Values which the app does not use are not decoded.
    private static func property(_ line: [UInt8], in component: String?) -> Property? {
        let colon = UInt8(ascii: ":"), semicolon = UInt8(ascii: ";"), quote = UInt8(ascii: "\"")
        guard var index = line.firstIndex(where: { $0 == colon || $0 == semicolon }), index > 0 else { return nil }
        let name = String(decoding: line[..<index], as: UTF8.self).trimmingCharacters(in: .whitespaces).uppercased()
        let used = name == "BEGIN" || name == "END" || component.flatMap { kept[$0]?.contains(name) } == true
        guard used else { return Property(name: name, parameters: [:], value: "") }
        var parameters: [String: String] = [:]
        while index < line.count, line[index] == semicolon {
            guard let equals = line[index...].firstIndex(of: UInt8(ascii: "=")) else { return nil }
            let key = String(decoding: line[(index + 1)..<equals], as: UTF8.self).trimmingCharacters(in: .whitespaces).uppercased()
            var value: [UInt8] = [], quoted = false
            index = equals + 1
            while index < line.count, quoted || (line[index] != semicolon && line[index] != colon) {
                if line[index] == quote { quoted.toggle() } else { value.append(line[index]) }
                index += 1
            }
            if parameters[key] == nil { parameters[key] = String(decoding: value, as: UTF8.self) }
        }
        guard index < line.count else { return nil }
        return Property(name: name, parameters: parameters, value: String(decoding: line[(index + 1)...], as: UTF8.self))
    }

    /// The text as other calendars hold it, to find the same event there.
    fileprivate static func unescaped(_ value: String?) -> String {
        var text = String.UnicodeScalarView(), escaped = false
        for scalar in (value ?? "").unicodeScalars {
            if escaped { text.append(scalar == "n" || scalar == "N" ? "\n" : scalar); escaped = false }
            else if scalar == "\\" { escaped = true } else { text.append(scalar) }
        }
        return String(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One line of display text without escapes or control characters.
    private static func line(_ value: String?, maximum: Int) -> String {
        guard let value else { return "" }
        var text = String.UnicodeScalarView(), escaped = false, last: Unicode.Scalar?
        for scalar in value.unicodeScalars {
            var letter = scalar
            if escaped {
                escaped = false
                if letter == "n" || letter == "N" { letter = " " }
            } else if letter == "\\" { escaped = true; continue }
            if letter.properties.generalCategory == .control { letter = " " }
            // Direction marks could reorder the text around the title.
            if [0x200E, 0x200F].contains(letter.value) || (0x202A...0x202E).contains(letter.value) || (0x2066...0x2069).contains(letter.value) { continue }
            if letter == " " && (last == nil || last == " ") { continue }
            text.append(letter)
            last = letter
        }
        let result = String(text).trimmingCharacters(in: .whitespacesAndNewlines)
        return result.count > maximum ? String(result.prefix(maximum - 1)) + "…" : result
    }

    private static func color(_ text: String?) -> PersonalEventColor? {
        let text = (text ?? "").trimmingCharacters(in: .whitespaces)
        guard text.count == 7 || text.count == 9, text.hasPrefix("#"), let rgb = UInt32(text.dropFirst().prefix(6), radix: 16) else { return nil }
        return PersonalEventColor(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

/// The address of a registered calendar, which gives access to it and belongs in the Keychain only. In the texts of the
/// calendar, every address of its site is shortened to the name of the site, and so is one of another site that holds one.
struct OwnCalendarAddress: Sendable {
    private let host: String
    /// Parts of the address which nobody writes by chance, such as a key. They are taken out without an address as well.
    private let keys: [String]
    /// An address ends at a Japanese comma or full stop, unless the calendar's own one has them.
    private let endsAtMarks: Bool

    /// In place of the whole name of an event, so that the same event of another calendar is still found.
    static let markPrefix = "sha256:", markParameter = "X-TAKUPOKE-NAME"
    static func mark(_ name: String) -> String { markPrefix + SHA256.hash(data: Data(name.precomposedStringWithCanonicalMapping.utf8)).hexadecimal }

    private static let scheme = "[A-Za-z][A-Za-z0-9+.-]*://"
    private static let marks = "、。"

    init?(_ url: URL) {
        guard let host = url.host, url.path.count > 1 || url.query != nil, let separator = url.absoluteString.range(of: "://") else { return nil }
        let tail = url.absoluteString[separator.upperBound...].drop { $0 != "/" && $0 != "?" }
        self.host = host.lowercased()
        endsAtMarks = !Self.read(String(tail)).contains(where: Self.marks.contains)
        keys = tail.split { "/?&=#".contains($0) }.map { Self.read(String($0)) }.filter { key in
            key.count >= 16 && key.utf8.allSatisfy { $0 < 128 } && (key.count >= 24 || key.contains { $0.isNumber || $0 == "@" })
        }
    }

    /// The text as it is meant, however often it was encoded for another address. A percent sign of its own stays.
    private static func read(_ text: String) -> String {
        var bytes = Array(text.utf8)
        func digit(_ index: Int) -> UInt8? { index < bytes.count ? Character(Unicode.Scalar(bytes[index])).hexDigitValue.map(UInt8.init) : nil }
        for _ in 0..<8 where bytes.contains(UInt8(ascii: "%")) {
            var decoded: [UInt8] = [], index = 0
            while index < bytes.count {
                if bytes[index] == UInt8(ascii: "%"), let high = digit(index + 1), let low = digit(index + 2) {
                    decoded.append(high << 4 | low)
                    index += 3
                } else {
                    decoded.append(bytes[index])
                    index += 1
                }
            }
            if decoded.count == bytes.count { break }
            bytes = decoded
        }
        return String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "\\", with: "").lowercased().precomposedStringWithCanonicalMapping
    }

    /// Shortens the addresses in one line. The other lines hold times, zones and rules.
    func removed(from line: [UInt8]) -> [UInt8] {
        guard let first = line.firstIndex(where: { $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: ";") }),
              case let name = String(decoding: line[..<first], as: UTF8.self).trimmingCharacters(in: .whitespaces).uppercased(),
              ["SUMMARY", "LOCATION", "UID", "NAME", "X-WR-CALNAME"].contains(name)
        else { return line }
        // The value starts at the first colon outside quotes. The app uses no parameter of these lines, which can hold an address too.
        var quoted = false, colon = first
        while colon < line.count, quoted || line[colon] != UInt8(ascii: ":") {
            if line[colon] == UInt8(ascii: "\"") { quoted.toggle() }
            colon += 1
        }
        guard colon < line.count else { return line }
        let value = String(decoding: line[(colon + 1)...], as: UTF8.self)
        var kept = shortened(value)
        // Events with the same identifier must keep the same one, and others their own, but it must not tell the address.
        if name == "UID", kept != value { kept = SHA256.hash(data: Data(value.trimmingCharacters(in: .whitespaces).utf8)).hexadecimal }
        let mark = name == "SUMMARY" && kept != value ? ";\(Self.markParameter)=" + Self.mark(CalendarFile.unescaped(value)).dropFirst(Self.markPrefix.count) : ""
        return Array((name + mark + ":" + kept).utf8)
    }

    func shortened(_ value: String) -> String {
        var result = "", word = String.UnicodeScalarView(), escaped = false
        func end() {
            result += shortened(word: String(word))
            word.removeAll()
        }
        for scalar in value.unicodeScalars {
            if escaped, scalar == "n" || scalar == "N" {
                word.removeLast()
                end()
                result += "\\n"
            } else if scalar.properties.isWhitespace || scalar.properties.generalCategory == .control || "\"<>".unicodeScalars.contains(scalar)
                        || (endsAtMarks && Self.marks.unicodeScalars.contains(scalar)) {
                end()
                result.unicodeScalars.append(scalar)
            } else { word.append(scalar) }
            escaped = scalar == "\\" && !escaped
        }
        end()
        return result
    }

    /// A word without spaces, which can hold several addresses.
    private func shortened(word: String) -> String {
        guard word.utf8.count >= min(host.utf8.count, keys.map(\.utf8.count).min() ?? .max) else { return word }
        var result = word
        if leadsToSite(word) {
            var starts = [word.startIndex], rest = word.startIndex..<word.endIndex
            while let found = word.range(of: Self.scheme, options: .regularExpression, range: rest) {
                // Behind one of these it is a part of the address before it; behind a comma or Japanese text it is the next one.
                if found.lowerBound > word.startIndex, !"=/?&#:%".unicodeScalars.contains(word.unicodeScalars[word.unicodeScalars.index(before: found.lowerBound)]) { starts.append(found.lowerBound) }
                rest = found.upperBound..<word.endIndex
            }
            result = zip(starts, starts.dropFirst() + [word.endIndex]).map { start, end in
                let part = String(word[start..<end]), short = shortened(part: part)
                return short == part || end == word.endIndex ? short : short + " "
            }.joined()
        }
        guard case let text = Self.read(result), keys.contains(where: text.contains) else { return result }
        var kept = String.UnicodeScalarView(), run = String.UnicodeScalarView()
        func end() {
            let text = Self.read(String(run)), isAddress = text.contains("://") || String(kept).contains("://")
            // Other sites name the user's account by the e-mail address that also names a calendar.
            if !keys.contains(where: { text.contains($0) && !(isAddress && $0.contains("@")) }) { kept.append(contentsOf: run) }
            run.removeAll()
        }
        for scalar in result.unicodeScalars {
            if scalar.isASCII { run.append(scalar) } else { end(); kept.append(scalar) }
        }
        end()
        return String(kept)
    }

    /// The text up to the first address, and the name of its site in place of the rest.
    private func shortened(part: String) -> String {
        guard leadsToSite(part) else { return part }
        var start = part.unicodeScalars.firstIndex(where: \.isASCII) ?? part.startIndex, name = host
        if let scheme = part.range(of: Self.scheme, options: .regularExpression) {
            start = scheme.lowerBound
            let site = part[scheme.upperBound...].prefix { !"/?#\\".contains($0) }.split(separator: "@").last?.prefix { $0 != ":" } ?? ""
            if !site.isEmpty, site.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }) { name = String(site) }
        } else if let bare = part.range(of: sitePattern, options: [.regularExpression, .caseInsensitive]) { start = bare.lowerBound }
        guard !leadsToSite(String(part[..<start])) else { return host }
        return String(part[..<start]) + name
    }

    /// The name of the site alone is no address, and the end of a longer name is another site.
    private var sitePattern: String { "(?<![A-Za-z0-9.-])" + NSRegularExpression.escapedPattern(for: host) + "\\]?\\.?(:[0-9]*)?[/?#]" }

    private func leadsToSite(_ text: String) -> Bool {
        let text = Self.read(text)
        return text.contains(host) && text.range(of: sitePattern, options: .regularExpression) != nil
    }
}
