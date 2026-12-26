import Foundation

/// Reads the originals of the registered calendars. UI tests replace it, so that no test reaches a service.
protocol CalendarFeed: Sendable {
    /// The current content, or the saved one with a new date when the service says that nothing has changed.
    func download(_ address: URL, saved: SavedCalendar?) async throws -> SavedCalendar
    /// The file's content, and a new bookmark when the saved one is out of date.
    func read(bookmark: Data) async throws -> (content: Data, renewed: Data?)
    func isSameFile(_ first: Data, _ second: Data) -> Bool
}

/// #265: keeps the registered calendars, what was read of them, and their addresses in step. All file work and
/// parsing happens here, away from the main thread.
actor RegisteredCalendarLibrary {
    /// What is known of one calendar's content.
    struct Status: Equatable, Sendable {
        /// When the shown content was read; nil when there is none.
        var updatedAt: Date?
        /// Why the last attempt did not work.
        var failure: String?
        var events = 0
        var unreadable = 0
        /// The color that the calendar names itself.
        var ownColor: PersonalEventColor?
    }

    struct Snapshot: Equatable, Sendable {
        /// Grows with every change, so that an older snapshot never replaces a newer one.
        var revision = 0
        /// Grows when the events can differ from before.
        var contentRevision = 0
        var calendars: [RegisteredCalendar] = []
        var statuses: [UUID: Status] = [:]
        var isOpen = false
        /// The registrations exist, but cannot be read.
        var failed = false
        /// Something of a removed calendar is still on the device. It is deleted when the library opens again.
        var cleanupFailed = false
    }

    enum Original: Sendable {
        case address(URL)
        case file(name: String, content: Data, bookmark: Data)

        var address: URL? { if case .address(let url) = self { return url } else { return nil } }
    }

    private let store: RegisteredCalendarStore
    private let secrets: any CalendarSecrets
    private let feed: any CalendarFeed
    private let now: @Sendable () -> Date
    private var state = Snapshot()
    private var files: [UUID: CalendarFile] = [:]
    private var updating: Set<UUID> = []

    init(store: RegisteredCalendarStore, secrets: any CalendarSecrets, feed: any CalendarFeed, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.secrets = secrets
        self.feed = feed
        self.now = now
    }

    func open() async -> Snapshot {
        if state.isOpen {
            if state.cleanupFailed {
                cleanUp()
                if !state.cleanupFailed { state.revision += 1 }
            }
            return state
        }
        let calendars: [RegisteredCalendar]
        do { calendars = try store.load() } catch {
            if !state.failed { state.failed = true; state.revision += 1 }
            return state
        }
        var read: [UUID: (CalendarFile, Date)] = [:]
        for calendar in calendars {
            guard let saved = store.content(of: calendar.id), let file = try? await Self.parse(saved.content).file else { continue }
            read[calendar.id] = (file, saved.fetchedAt)
        }
        // Another call can have opened it while the contents were parsed.
        guard !state.isOpen else { return state }
        state.isOpen = true
        state.failed = false
        state.calendars = calendars
        for (id, (file, date)) in read { keep(file, of: id, at: date) }
        cleanUp()
        state.revision += 1
        return state
    }

    /// Deletes registrations which cannot be read, after the user has agreed.
    func reset() throws -> Snapshot {
        guard !state.isOpen else { return state }
        try store.removeAll()
        state.isOpen = true
        state.failed = false
        cleanUp()
        state.revision += 1
        return state
    }

    /// The events of each shown calendar which touch the days from `first` to the one before `end`.
    func events(from first: SchoolDate, to end: SchoolDate) throws -> (sources: [[PersonalEvent]], complete: Bool) {
        var complete = true
        let sources = try state.calendars.filter(\.shown).compactMap { calendar -> [PersonalEvent]? in
            guard let file = files[calendar.id] else { return nil }
            let found = try file.events(calendar: calendar.id.uuidString, title: calendar.name, color: Self.color(of: calendar, in: file),
                                        from: first, to: end, check: { try Task.checkCancellation() })
            if !found.complete { complete = false }
            return found.events
        }
        return (sources, complete)
    }

    /// Reads the calendar first and registers it only when that works.
    func add(_ original: Original, name: String) async throws -> Snapshot {
        try requireNew(original)
        var content: SavedCalendar
        switch original {
        case .address(let url): content = try await feed.download(url, saved: nil)
        case .file(_, let data, _): content = SavedCalendar(fetchedAt: now(), content: data)
        }
        let file: CalendarFile
        (file, content.content) = try await Self.parse(content.content, from: original.address)
        try Task.checkCancellation()
        // The same calendar can have been added while this one was read.
        try requireNew(original)
        let id = UUID(), source: String, fallback: String, bookmark: Data?
        switch original {
        case .address(let url): (source, fallback, bookmark) = (url.host ?? "", url.host ?? "", nil)
        case .file(let fileName, _, let data): (source, fallback, bookmark) = (fileName, (fileName as NSString).deletingPathExtension, data)
        }
        let chosen = RegisteredCalendar.name(name) ?? file.name.flatMap(RegisteredCalendar.name) ?? RegisteredCalendar.name(fallback)
        let calendar = RegisteredCalendar(id: id, name: chosen ?? NSLocalizedString("カレンダー", comment: "Name of a registered calendar without a name."),
                                          source: source, bookmark: bookmark,
                                          color: file.color == nil ? RegisteredCalendar.nextColor(after: state.calendars) : RegisteredCalendar.ownColor)
        do {
            if case .address(let url) = original { try secrets.save(url.absoluteString, for: id) }
            try store.save(content, of: id)
            try store.save(state.calendars + [calendar])
        } catch {
            cleanUp()
            throw CalendarSourceFailure.storage
        }
        state.calendars.append(calendar)
        keep(file, of: id, at: content.fetchedAt)
        state.revision += 1
        state.contentRevision += 1
        return state
    }

    /// Changes the name, the color or whether the calendar is shown.
    func edit(_ id: UUID, name: String? = nil, color: String? = nil, shown: Bool? = nil) throws -> Snapshot {
        guard let index = state.calendars.firstIndex(where: { $0.id == id }) else { return state }
        var calendars = state.calendars
        if let name = name.flatMap(RegisteredCalendar.name) { calendars[index].name = name }
        if let color { calendars[index].color = color }
        if let shown { calendars[index].shown = shown }
        try replace(calendars)
        return state
    }

    func remove(_ id: UUID) throws -> Snapshot {
        try replace(state.calendars.filter { $0.id != id })
        cleanUp()
        return state
    }

    /// Reads a shown calendar again. What was read before stays when that does not work.
    func update(_ id: UUID) async -> Snapshot {
        guard state.isOpen, let calendar = state.calendars.first(where: { $0.id == id }), calendar.shown,
              updating.insert(id).inserted else { return state }
        defer { updating.remove(id) }
        do {
            // Without readable events there is nothing that an unchanged answer could keep.
            let previous = files[id] == nil ? nil : store.content(of: id)
            var saved: SavedCalendar, renewed: Data?, source: URL?
            if let bookmark = calendar.bookmark {
                let read = try await feed.read(bookmark: bookmark)
                (saved, renewed) = (SavedCalendar(fetchedAt: now(), content: read.content), read.renewed)
            } else {
                let address: String?
                do { address = try secrets.address(for: id) } catch { throw CalendarSourceFailure.addressUnavailable }
                guard let address, let url = try? CalendarAddress.read(address) else { throw CalendarSourceFailure.addressLost }
                source = url
                saved = try await feed.download(url, saved: previous)
            }
            let file: CalendarFile
            if previous?.content == saved.content, let kept = files[id] { file = kept } else {
                (file, saved.content) = try await Self.parse(saved.content, from: source)
            }
            // Only what the app uses is saved and compared.
            let changed = previous?.content != saved.content
            try Task.checkCancellation()
            // The calendar can have been removed while it was read.
            guard let index = state.calendars.firstIndex(where: { $0.id == id }) else { return state }
            do { try store.save(saved, of: id) } catch { throw CalendarSourceFailure.storage }
            if let renewed {
                var calendars = state.calendars
                calendars[index].bookmark = renewed
                // The old bookmark still finds the file, and the next reading renews it again.
                if (try? store.save(calendars)) != nil { state.calendars = calendars }
            }
            keep(file, of: id, at: saved.fetchedAt)
            if changed { state.contentRevision += 1 }
        } catch is CancellationError {
            return state
        } catch {
            guard state.calendars.contains(where: { $0.id == id }) else { return state }
            state.statuses[id, default: Status()].failure = (error as? LocalizedError)?.errorDescription ?? CalendarSourceFailure.service.errorDescription
        }
        state.revision += 1
        return state
    }

    private func replace(_ calendars: [RegisteredCalendar]) throws {
        guard calendars != state.calendars else { return }
        do { try store.save(calendars) } catch { throw CalendarSourceFailure.storage }
        state.calendars = calendars
        let ids = Set(calendars.map(\.id))
        files = files.filter { ids.contains($0.key) }
        state.statuses = state.statuses.filter { ids.contains($0.key) }
        state.revision += 1
        state.contentRevision += 1
    }

    /// Also deletes what an earlier attempt or an earlier installation of the app has left.
    private func cleanUp() {
        // One that fails does not keep the other from being deleted.
        let contents = Result { try store.keepOnly(Set(state.calendars.map(\.id))) }
        let addresses = Result { try secrets.keepOnly(Set(state.calendars.filter { !$0.isFile }.map(\.id))) }
        if case .success = contents, case .success = addresses { state.cleanupFailed = false } else { state.cleanupFailed = true }
    }

    private func requireNew(_ original: Original) throws {
        guard state.isOpen else { throw CalendarSourceFailure.storage }
        let known = state.calendars.contains { calendar in
            switch original {
            case .address(let url): return !calendar.isFile && (try? secrets.address(for: calendar.id)) == url.absoluteString
            case .file(_, _, let bookmark): return calendar.bookmark.map { feed.isSameFile($0, bookmark) } ?? false
            }
        }
        if known { throw CalendarSourceFailure.duplicate }
    }

    private func keep(_ file: CalendarFile, of id: UUID, at date: Date) {
        files[id] = file
        state.statuses[id] = Status(updatedAt: date, events: file.count, unreadable: file.unreadable, ownColor: file.color)
    }

    private static func color(of calendar: RegisteredCalendar, in file: CalendarFile) -> PersonalEventColor? {
        RegisteredCalendar.color(calendar.color) ?? file.color ?? RegisteredCalendar.color(RegisteredCalendar.colors[0].key)
    }

    /// The texts which give access to the calendar: its address in the ways a service writes it, and the long parts of the
    /// address, which are no words of other addresses.
    private nonisolated static func secrets(of address: URL) -> [String] {
        guard address.path.count > 1 || address.query != nil, let separator = address.absoluteString.range(of: "://") else { return [] }
        let text = String(address.absoluteString[separator.upperBound...]), tail = String(text.drop { $0 != "/" && $0 != "?" })
        let host = String(text.prefix(text.count - tail.count)), name = address.host ?? host
        var tails = [tail]
        if tail.hasPrefix("/?") { tails.append(String(tail.dropFirst())) } else if tail.hasPrefix("?") { tails.append("/" + tail) }
        let whole = [host, name + ":443", name].flatMap { host in tails.map { host + $0 } }
        let parts = tail.components(separatedBy: CharacterSet(charactersIn: "/?&=#")).filter { $0.count >= 16 }
        let texts = whole + parts + (whole + parts).compactMap(\.removingPercentEncoding)
        // Also as iCalendar text writes them. The longest come first, because the others are parts of them.
        return Set(texts.flatMap { [$0, $0.replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: ";", with: "\\;")] })
            .sorted { ($0.count, $0) > ($1.count, $1) }
    }

    /// Outside the actor, so that the events of other calendars stay available meanwhile.
    /// Also returns the lines that the app uses, without the calendar's own address: that belongs in the Keychain only.
    private nonisolated static func parse(_ data: Data, from address: URL? = nil) async throws -> (file: CalendarFile, content: Data) {
        let secrets = address.map(Self.secrets(of:)) ?? []
        var content = Data()
        let file = try CalendarFile(data, without: secrets, kept: { content = $0 }) { try Task.checkCancellation() }
        return (file, content)
    }
}
