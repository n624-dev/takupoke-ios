import Foundation

/// The links and the syllabus the app obtains by itself, answered as the API does. All of it is fictional.
enum SimulatorDistributedDataFixture {
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }
    /// Not on the school network: the campus-only list was never obtained and is refused.
    static var outsideSchool: Bool { arguments.contains("--outside-school") }
    private static let newRevision = String(repeating: "Z", count: 43)

    static func links(_ access: LinkAccess) -> LinksPayload {
        func link(_ id: String, _ label: String, color: String, order: Int, recommended: Bool = false, note: String? = nil) -> LinkItem {
            LinkItem(id: id, categoryId: "fictional", label: label,
                     href: arguments.contains("--warning-unhandled-link") ? "jrshikoku:fictional-destination" : "https://fixture.example.test",
                     color: color, visible: true, sortOrder: order, recommended: recommended, recommendationOrder: 0,
                     searchAliases: [], searchTerms: label, note: note)
        }
        var items: [LinkItem]
        switch access {
        case .everyone:
            items = [link("fictional-link", "架空リンクA", color: "blue", order: 0, recommended: true)]
            if arguments.contains("--setup-file-list") {
                items.append(link("fictional-file-list", OneDriveSetupView.fileListLabel, color: "purple", order: 9))
            }
            if arguments.contains("--syllabus-pages") { items.append(link("fictional-link-f", "架空リンクF", color: "teal", order: 5)) }
            // #252: the iPad check needs several rows to observe the link columns.
            if arguments.contains("--link-columns") {
                items += ["B", "C", "D"].enumerated().map { index, letter in
                    link("fictional-link-" + letter.lowercased(), "架空リンク" + letter, color: "green", order: index + 1)
                }
            }
        case .campus:
            items = [link("fictional-campus-link", "架空学内リンク", color: "green", order: 10, note: "架空の説明")]
        }
        return LinksPayload(version: "v2", access: access, linksVersion: "sha256-" + String(repeating: "a", count: 64),
                            categories: [.init(id: "fictional", label: "架空カテゴリ", sortOrder: 0, buttons: items)])
    }

    /// `mapped` holds the full names of the lessons of the fixture's class, 3_IT.
    static func syllabus(schoolYear: Int, mapped: Bool) -> SyllabusData {
        let names = mapped ? "架空甲科目A" : "架空科目A"
        return SyllabusData(schemaVersion: 2, schoolId: 1, departments: [.init(departmentId: (mapped ? SchoolNameMatching.departmentIDs(className: "3_IT", schoolYear: schoolYear).first : nil) ?? "1", openingYear: mapped ? schoolYear : 2032,
            subjects: [.init(subjectCode: "F001", linkParameter: "subject_code", name: names, category: "架空区分",
                             requirement: "架空必修", grades: [mapped ? 3 : 1], quarters: ["1Q"], linkYear: 2032,
                             teachers: mapped ? ["架空教員A 甲"] : [])])])
    }

    /// Whether the syllabus the app shows is distributed. Without these arguments the API answers 404.
    private static var showsSyllabus: Bool { arguments.contains("--syllabus-pages") || arguments.contains("--syllabus-browser-fixture") }

    /// The syllabus the app shows cannot be obtained, while everything else can.
    private static var failsSyllabus: Bool { arguments.contains("--syllabus-pages-unavailable") }

    /// The syllabus of one department. `--syllabus-browser-fixture` leaves the lessons without their subject.
    static func department(_ id: String, schoolYear: Int) -> SyllabusDepartmentData {
        let empty = SyllabusDepartmentData.Table(columns: [], rows: [])
        let plan = (1...16).map { (week: Int) -> SyllabusDepartmentData.PlanRow in
            let first = week <= 8
            return .init(term: first ? "前期" : "後期", quarter: first ? "1stQ" : "3rdQ", week: "\(week)週",
                         content: "架空の内容\(week)", goal: week == 8 ? "" : "架空の目標\(week)を説明できる。")
        }
        let evaluation = SyllabusDepartmentData.Table(
            columns: ["試験", "課題", "", "合計"], rows: [.init(name: "架空の評価割合", values: ["80", "架空の一行目\n架空の二行目", "", "100"])])
        let rubric = SyllabusDepartmentData.Table(
            columns: ["標準的な到達レベル", "未到達レベル"],
            rows: [.init(name: "架空の評価項目", values: ["架空の問題を自分の言葉で説明しながら解くことができる。", "架空の問題を解けない。"])])
        let altered = ["F101": ["teachers", "overview", "plan", "goals", "notes"], "F102": ["category"]]
        func subject(_ code: String, _ name: String, grade: Int, category: String = "架空専門", requirement: String = "必修") -> SyllabusDepartmentData.Subject {
            .init(subjectCode: code, linkParameter: "subject_code", linkYear: schoolYear, name: name, category: category,
                  requirement: requirement, grades: [grade], teachers: ["架空教員A"], creditType: "履修単位", credits: 2, term: "通年",
                  weeklyHours: "", classFormat: "講義", overview: "架空の概要です。", method: "架空の進め方です。", notes: "架空の注意点です。",
                  textbook: "架空の教科書", goals: "1. 架空の目標\n2. 架空の応用",
                  plan: plan, evaluation: evaluation, rubric: code == "F101" ? rubric : empty, alteredFields: altered[code] ?? [])
        }
        let lessons = arguments.contains("--syllabus-browser-fixture") ? "架空未掲載科目" : "架空科目A"
        return SyllabusDepartmentData(schemaVersion: 3, schoolId: 1, departmentId: id, openingYear: schoolYear, subjects: [
            subject("F101", lessons, grade: 3), subject("F102", "架空科目F", grade: 3, category: "架空一般", requirement: "選択"),
            subject("F103", "架空二年科目", grade: 2), subject("F104", "架空一年科目", grade: 1),
        ].filter { $0.grades != [1] || ["49", "50", "51"].contains(id) })
    }

    static func seed(_ base: URL, schoolYear: Int) throws {
        let root = base.appendingPathComponent("LinksAPI")
        for access in [LinkAccess.everyone, .campus] {
            let store = try LinksStore(root: root, access: access)
            if access == .campus, outsideSchool {
                if FileManager.default.fileExists(atPath: store.file.path) { try FileManager.default.removeItem(at: store.file) }
                continue
            }
            var payload = links(access)
            // The other checks look only at the public links.
            if access == .campus { payload = .init(version: payload.version, access: access, linksVersion: payload.linksVersion, categories: []) }
            try store.save(.init(payload: payload, apiETag: "\"fictional\"", checkedAt: Date(), revision: String(repeating: "L", count: 43)))
        }
        if failsSyllabus { UserDefaults.standard.set("37", forKey: SyllabusLinkPolicy.storageKey) }
        let directory = base.appendingPathComponent("Syllabus")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("current.json")
        if arguments.contains("--syllabus-browser-fixture") {
            // A department is chosen in Settings, and its syllabus has no subject for the lessons.
            UserDefaults.standard.set("37", forKey: SyllabusLinkPolicy.storageKey)
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        } else {
            let data = try syllabus(schoolYear: schoolYear, mapped: arguments.contains("--mapped-names")).validated()
            try JSONEncoder().encode(SavedSyllabus(revision: String(repeating: "S", count: 43), fetchedAt: Date(), data: data)).write(to: file)
        }
        // The department itself is fetched from the fixture's API, as on a first start.
        let department = directory.appendingPathComponent("Department")
        if FileManager.default.fileExists(atPath: department.path) { try FileManager.default.removeItem(at: department) }
    }

    static func reply(to transport: URLProtocol) -> Bool {
        let request = transport.request
        guard let url = request.url, url.host == "fixture.example.test", request.httpMethod == "GET",
              request.value(forHTTPHeaderField: "Authorization") == nil else { return false }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.first == "v2" || parts.starts(with: ["v3", "syllabus"]) else { return false }
        func answer(_ status: Int, _ headers: [String: String] = [:], _ body: Data = Data()) -> Bool {
            var headers = headers
            if status != 304 { headers["Content-Length"] = String(body.count) }
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            transport.client?.urlProtocol(transport, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !body.isEmpty { transport.client?.urlProtocol(transport, didLoad: body) }
            transport.client?.urlProtocolDidFinishLoading(transport)
            return true
        }
        let path = parts.dropFirst().joined(separator: "/")
        if path.hasPrefix("links/campus"), outsideSchool {
            return answer(403, ["Content-Type": "application/json"], Data(#"{"error":{"code":"OUTSIDE_SCHOOL_NETWORK"}}"#.utf8))
        }
        let tag = "\"" + newRevision + "\"", installed = request.value(forHTTPHeaderField: "If-None-Match")
        let headers = ["Content-Type": "application/json", "ETag": tag, "X-Links-Revision": newRevision, "X-Syllabus-Revision": newRevision]
        if parts.first == "v3" {
            if failsSyllabus { return answer(503) }
            guard showsSyllabus, parts.count >= 3, !outsideSchool else { return answer(404) }
            let schoolYear = SchoolDate.today().schoolYear, year = ["X-Syllabus-Year": String(schoolYear)]
            if parts.last == "revision" { return answer(installed == tag ? 304 : 200, year.merging(["ETag": tag]) { $1 }) }
            do { return answer(200, headers.merging(year) { $1 }, try JSONEncoder().encode(department(parts[2], schoolYear: schoolYear))) }
            catch { return answer(503) }
        }
        do {
            switch path {
            case "links/public/revision", "links/campus/revision", "syllabus/revision":
                // What is installed stays current unless the check asks for newer data.
                let unchanged = installed.map { $0 == tag || !arguments.contains("--updated-revisions") } ?? false
                if arguments.contains("--only-distributed-data") {
                    print("TAKUPOKE_STATUS_FIXTURE revision=\(url.path) response=\(unchanged ? 304 : 200)")
                }
                return unchanged ? answer(304, ["ETag": installed!]) : answer(200, ["ETag": tag])
            case "links/public": return answer(200, headers, try JSONEncoder().encode(links(.everyone)))
            case "links/campus": return answer(200, headers, try JSONEncoder().encode(links(.campus)))
            case "syllabus" where !arguments.contains("--syllabus-browser-fixture"):
                return answer(200, headers, try JSONEncoder().encode(syllabus(schoolYear: 2032, mapped: false)))
            default: return false
            }
        } catch {
            transport.client?.urlProtocol(transport, didFailWithError: error)
            return true
        }
    }
}

/// The notes under the fixture's timetable, and a first-year class whose first two periods are the art elective.
enum SimulatorArtElectiveFixture {
    static var className: String? { ProcessInfo.processInfo.arguments.contains("--art-elective") ? "1_IT" : nil }

    static var lessons: [PDFLesson]? {
        guard let className else { return nil }
        return (1...5).flatMap { weekday in (1...4).map { number in
            PDFLesson(className: className, weekday: weekday, period: number,
                names: number <= 2 ? .init(subject: "芸術", teacher: "架空甲・架空乙・架空丙", room: "a・b・c")
                    : .init(subject: "架空科目B", teacher: "架空教員A", room: "架空教室A"), sourceText: "", page: 1)
        } }
    }

    static var legend: RoomLegend? {
        guard className != nil else {
            // The full names shown with `--mapped-names`; the subject and the teacher come from the syllabus.
            return ProcessInfo.processInfo.arguments.contains("--mapped-names")
                ? RoomLegend(rooms: [.init(alias: "架空教室A", name: "架空教室甲", place: nil)], electives: []) : nil
        }
        let rooms = [("a", "音楽", "架空音楽室"), ("b", "美術", "架空美術室"), ("c", "書道", "架空書道室")]
        return RoomLegend(rooms: rooms.map { .init(alias: $0.0, name: $0.2, place: nil) },
                          electives: rooms.map { .init(option: $0.1, room: $0.2) })
    }
}
