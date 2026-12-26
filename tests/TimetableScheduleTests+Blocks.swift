import XCTest
@testable import TakupokeParsing

extension TimetableScheduleTests {
    func testSharedXLSXRowIsAppliedOnceToTheSameLogicalLessonPerPeriod() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更前", "変更後", "教室"]
        let homeroom = "1_1", department = "1_IT"
        let first = PDFLesson(className: homeroom, weekday: day.schoolWeekday, period: 1,
                              names: .init(subject: "架空科目A"), sourceText: "架空科目A", page: 1)
        var second = first
        second.className = department
        second.page = 2
        let sharedSecondPeriod = [first, second].map { lesson -> PDFLesson in
            var copy = lesson
            copy.period = 2
            return copy
        }
        let pdf = PDFAnalysis(kind: .timetable, sourceDigest: "fictional-pdf", sourceName: "架空資料.pdf",
                              parsedAt: Date(), schoolYear: 2026, term: "前期", lessons: [first, second] + sharedSecondPeriod, events: [], notices: [])
        for kind in ["休講", "補講", "変更", "教室変更"] {
            let row = ["1", "全", day.iso8601, "1〜2", kind, "架空科目A", "架空科目B", "架空教室A"]
            let resolution = try ChangeNormalizer.resolve([header, row], defaultYear: 2026)
            let analysis = ChangeAnalysis(sourceDigest: "fictional-book", sourceName: "架空資料.xlsx",
                                          defaultYear: 2026, parsedAt: Date(), resolution: resolution)
            let schedule = TimetableDaySchedule(timetable: pdf, changes: analysis, events: nil, specials: [], includesChanges: true)
            for classes in [[homeroom], [department], [homeroom, department]] {
                let plan = schedule.changePlan(on: day, classes: classes, international: false)
                XCTAssertEqual(plan.applications.map(\.period), [1, 2], kind)
                XCTAssertEqual(plan.applications.map { Set($0.memberships.keys) }, [Set(classes), Set(classes)], kind)
                for name in classes {
                    let blocks = plan.blocks(for: name, isInternationalStudent: false)
                    XCTAssertEqual(blocks.map(\.endPeriod), [2], kind)
                    guard case .change(let change)? = blocks.first?.content else { return XCTFail(kind) }
                    XCTAssertEqual(change.change_kind, kind)
                    XCTAssertEqual(change.sourceRow, 2)
                }
            }
        }
    }

    func testDifferentLessonsAndDifferentOriginalRowsRetainSeparateApplications() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更前", "変更後"]
        let homeroom = "1_1", department = "1_IT"
        let normal = [PDFLesson(className: homeroom, weekday: day.schoolWeekday, period: 1,
                                names: .init(subject: "架空科目A"), sourceText: "架空科目A", page: 1),
                      PDFLesson(className: department, weekday: day.schoolWeekday, period: 1,
                                names: .init(subject: "架空科目B"), sourceText: "架空科目B", page: 2)]
        let pdf = PDFAnalysis(kind: .timetable, sourceDigest: "fictional-pdf", sourceName: "架空資料.pdf",
                              parsedAt: Date(), schoolYear: 2026, term: "前期", lessons: normal, events: [], notices: [])
        let shared = ["1", "全", day.iso8601, "1", "休講", "架空科目A", ""]
        let explicit = ["1", "IT", day.iso8601, "2", "補講", "", "架空科目C"]
        let resolution = try ChangeNormalizer.resolve([header, shared, shared, explicit], defaultYear: 2026)
        let analysis = ChangeAnalysis(sourceDigest: "fictional-book", sourceName: "架空資料.xlsx",
                                      defaultYear: 2026, parsedAt: Date(), resolution: resolution)
        let schedule = TimetableDaySchedule(timetable: pdf, changes: analysis, events: nil, specials: [], includesChanges: true)
        let plan = schedule.changePlan(on: day, classes: [homeroom, department], international: false)
        XCTAssertEqual(plan.applications.map(\.period), [1, 1, 2])
        XCTAssertEqual(plan.applications.compactMap { $0.memberships.values.first?.sourceRow }, [3, 3])
        XCTAssertEqual(plan.applications[2].memberships.keys.sorted(), [department])
        let sourceRows = ScheduleChange.sourceRowGroups(resolution.records).compactMap { $0.first?.sourceRow }
        XCTAssertEqual(sourceRows, [2, 3])
        // The two original rows remain in detail even though the last one wins.
        let slot = schedule.sourceIndex.slot(on: day, period: 1, className: department, includesChanges: true)
        XCTAssertEqual(slot.changes.compactMap(\.sourceRow), [2, 3])
    }

    func testSharedLessonInParallelSlotsStillLeavesEachDistinctEffect() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更内容"]
        let result = try ChangeNormalizer.resolve([header, ["1", "全", day.iso8601, "1", "休講"]], defaultYear: 2026)
        let change = ChangeAnalysis(sourceDigest: "fictional-book", sourceName: "架空資料.xlsx",
                                    defaultYear: 2026, parsedAt: Date(), resolution: result)
        func lesson(_ name: String, _ subject: String, teacher: String) -> PDFLesson {
            .init(className: name, weekday: day.schoolWeekday, period: 1,
                names: .init(subject: subject, teacher: teacher, room: "架空教室A"), sourceText: subject, page: 1)
        }
        let home = "1_1", department = "1_IT"
        let timetable = PDFAnalysis(kind: .timetable, sourceDigest: "fictional-pdf", sourceName: "架空資料.pdf",
            parsedAt: Date(), schoolYear: 2026, term: "前期", lessons: [
                lesson(home, "架空科目A", teacher: "架空教員A"), lesson(home, "架空科目B", teacher: "架空教員B"),
                lesson(department, "架空科目A", teacher: "架空教員A"), lesson(department, "架空科目B", teacher: "架空教員C"),
            ], events: [], notices: [])
        let agenda = TimetableDaySchedule(timetable: timetable, changes: change, events: nil, specials: [], includesChanges: true)
        let plan = agenda.changePlan(on: day, classes: [home, department], international: false)
        XCTAssertEqual(plan.applications.count, 3)
        XCTAssertEqual(plan.applications.map { Set($0.memberships.keys) }, [[home, department], [home], [department]])
        XCTAssertEqual(plan.applications[0].affectedLesson,
            .normal(subject: "架空科目A", teacher: "架空教員A", room: "架空教室A"))
    }

    func testConfirmedDepartmentChangeSupersedesOnlyTheIdenticalRetainedHomeroomLesson() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-06-04"))
        let home = "1_1", department = "1_IT"
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更前", "変更後"]
        let otherHome = "1_2"
        let old = try ChangeNormalizer.resolve([header, ["1", "1", day.iso8601, "1", "休講", "架空科目A", ""],
            ["1", "2", day.iso8601, "1", "休講", "架空科目A", ""]], defaultYear: 2032)
        let current = try ChangeNormalizer.resolve([header, ["1", "全", day.iso8601, "1", "変更", "", "架空科目B"],
            ["1", "IT", day.iso8601, "1", "変更", "架空科目A", "架空科目C"]], defaultYear: 2032)
        let previous = ChangeAnalysis(sourceDigest: "fictional-previous", sourceName: "架空前回.xlsx",
            defaultYear: 2032, parsedAt: Date(), resolution: old)
        var accepted = ChangeAnalysis(sourceDigest: "fictional-current", sourceName: "架空今回.xlsx",
            defaultYear: 2032, parsedAt: Date(), resolution: current)
        try accepted.retainLastKnown(from: previous, check: {})
        func lesson(_ name: String, teacher: String) -> PDFLesson {
            .init(className: name, weekday: day.schoolWeekday, period: 1,
                names: .init(subject: "架空科目A", teacher: teacher, room: "架空教室A"), sourceText: "架空科目A", page: 1)
        }
        let matching = lesson(home, teacher: "架空教員A")
        let parallel = lesson(home, teacher: "架空教員B")
        let counterpart = lesson(department, teacher: "架空教員A")
        let unselected = lesson(otherHome, teacher: "架空教員A")
        func agenda(_ lessons: [PDFLesson]) -> TimetableDaySchedule {
            let timetable = PDFAnalysis(kind: .timetable, sourceDigest: "fictional-pdf", sourceName: "架空資料.pdf",
                parsedAt: Date(), schoolYear: 2032, term: "前期", lessons: lessons + [unselected], events: [], notices: [])
            return TimetableDaySchedule(timetable: timetable, changes: accepted, events: nil, specials: [], includesChanges: true)
        }
        let single = agenda([matching, counterpart])
        let plan = single.changePlan(on: day, classes: [home, department], international: false)
        XCTAssertEqual(plan.applications.count, 1)
        XCTAssertEqual(plan.applications.first?.memberships[department]?.after_subject, "架空科目C")
        XCTAssertNil(plan.applications.first?.memberships[home])
        let confirmed = try XCTUnwrap(plan.applications.first?.memberships[department])
        XCTAssertEqual(single.relatedChanges(for: confirmed, on: day, classes: [home, department]).map(\.displayClassName), [home])
        XCTAssertTrue(single.relatedChanges(for: confirmed, on: day, classes: [department]).isEmpty)
        XCTAssertEqual(plan.blocks(for: home, isInternationalStudent: false).map(\.content), [])
        XCTAssertEqual(TimetableSchedule.positioned(plan.blocks(for: department, isInternationalStudent: false))
            .map(\.block.content), [.change(confirmed)])
        XCTAssertEqual(single.sourceIndex.slot(on: day, period: 1, className: home, includesChanges: true)
            .changes.first?.retainedFrom?.sourceDigest, previous.sourceDigest)

        let simultaneous = agenda([matching, parallel, counterpart]).changePlan(on: day,
            classes: [department, home], international: false)
        XCTAssertEqual(simultaneous.applications.count, 2)
        let retained = simultaneous.applications.filter { $0.memberships[home]?.retainedFrom != nil }
        XCTAssertEqual(retained.map(\.affectedLesson), [.normal(subject: "架空科目A", teacher: "架空教員B", room: "架空教室A")])
        let previousChange = try XCTUnwrap(retained.first?.memberships[home])
        XCTAssertEqual(simultaneous.blocks(for: home, isInternationalStudent: false).map(\.content), [.change(previousChange)])
        XCTAssertEqual(TimetableSchedule.positioned(simultaneous.blocks(for: department, isInternationalStudent: false))
            .map(\.block.content), [.change(confirmed)])
        XCTAssertEqual(agenda([matching, parallel, counterpart]).changePlan(on: day, classes: [home], international: false)
            .blocks(for: home, isInternationalStudent: false).map(\.content), [.change(previousChange)])
    }

    func testMatchingAdjacentNormalAndExamLessonsBecomeSpanningCards() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        var normal = timetable(term: "前期")
        normal.lessons[0].names = TimetableLessonNames(subject: "架空科目A", teacher: "架空教員A", room: "架空教室A")
        var next = normal.lessons[0]
        next.period = 2
        normal.lessons.append(next)
        let merged = TimetableSchedule.blocks(on: day, className: "1_A", timetable: normal,
                                               changes: nil, includesChanges: false)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].startPeriod, 1)
        XCTAssertEqual(merged[0].endPeriod, 2)
        normal.lessons[1].names = TimetableLessonNames(subject: "架空科目A", teacher: "架空教員B", room: "架空教室A")
        XCTAssertEqual(TimetableSchedule.blocks(on: day, className: "1_A", timetable: normal,
                                                 changes: nil, includesChanges: false).count, 2)

        func exam(_ period: Int) -> SpecialScheduleLesson {
            SpecialScheduleLesson(date: day.iso8601, className: "1_A", period: period,
                                  spanStart: period, spanEnd: period, timeRange: "09:00〜09:45",
                                  lines: ["架空科目B", "架空教員B", "架空教室B"], page: 1)
        }
        let special = SpecialScheduleAnalysis(kind: .exam, sourceDigest: "fictional", sourceName: "fictional.pdf",
                                              parsedAt: Date(timeIntervalSince1970: 0), schoolYear: 2032,
                                              coveredDates: [day.iso8601], coveredClasses: ["1_A"],
                                              periodTimes: [1: "09:00〜09:45", 2: "10:00〜10:45"],
                                              lessons: [exam(1), exam(2)])
        let examCards = TimetableSchedule.blocks(on: day, className: "1_A", timetable: normal,
                                                  changes: nil, includesChanges: false, specials: [special])
        XCTAssertEqual(examCards.count, 1)
        XCTAssertEqual(examCards[0].endPeriod, 2)

        let returned = SpecialScheduleAnalysis(kind: .examReturn, sourceDigest: "fictional",
                                                sourceName: "fictional.pdf", parsedAt: Date(timeIntervalSince1970: 0),
                                                schoolYear: 2032, coveredDates: [day.iso8601], coveredClasses: ["1_A"],
                                                periodTimes: [1: "09:00〜09:45", 2: "10:00〜10:45"],
                                                lessons: [exam(1), exam(2)])
        let returnCards = TimetableSchedule.blocks(on: day, className: "1_A", timetable: normal,
                                                    changes: nil, includesChanges: false, specials: [returned])
        XCTAssertEqual(returnCards.count, 1)
        XCTAssertEqual(returnCards[0].endPeriod, 2)
        let combined = TimetableSchedule.blocks(on: day, className: "1_A", timetable: normal,
                                                 changes: nil, includesChanges: false, specials: [special, returned])
        XCTAssertEqual(combined.count, 2)
        XCTAssertEqual(combined.map(\.endPeriod), [2, 2])
    }

    func testSpecialDocumentsMergeBySlotAndChangesRetainBothOriginals() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        func special(_ kind: SpecialScheduleKind, _ period: Int, _ subject: String) -> SpecialScheduleAnalysis {
            SpecialScheduleAnalysis(kind: kind, sourceDigest: "fictional", sourceName: "fictional.pdf",
                                    parsedAt: Date(timeIntervalSince1970: 0), schoolYear: 2032,
                                    coveredDates: [day.iso8601], coveredClasses: ["1_A"],
                                    periodTimes: [1: "08:50〜09:35", 2: "09:50〜10:35"],
                                    lessons: [SpecialScheduleLesson(date: day.iso8601, className: "1_A",
                                                                    period: period, spanStart: period,
                                                                    spanEnd: period,
                                                                    timeRange: "08:50〜09:35",
                                                                    lines: [subject], page: 1)])
        }
        let exam = special(.exam, 1, "架空科目B")
        let returned = special(.examReturn, 1, "架空科目C")
        let base = TimetableSchedule.slot(on: day, period: 1, className: "1_A",
                                          timetable: timetable(term: "前期"), changes: nil,
                                          includesChanges: false, specials: [exam, returned])
        XCTAssertTrue(base.displayedLessons.isEmpty)
        XCTAssertEqual(Set(base.displayedSpecialLessons.map(\.lesson.subject)), ["架空科目B", "架空科目C"])
        XCTAssertEqual(Set(base.displayedSpecialLessons.compactMap(\.timeRange)), ["08:50〜09:35"])
        let blank = TimetableSchedule.slot(on: day, period: 2, className: "1_A",
                                           timetable: timetable(term: "前期"), changes: nil,
                                           includesChanges: false, specials: [exam, returned])
        XCTAssertTrue(blank.displayedLessons.isEmpty)
        let change = ScheduleChange(change_date: day.iso8601, class_name: "1_A", period: "1",
                                    before_subject: "架空科目B", after_subject: "架空科目D",
                                    teacher: "", room: "", note: "", raw_text: "", canonical_text: "")
        let analysis = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx",
                                      defaultYear: nil, parsedAt: Date(timeIntervalSince1970: 0), records: [change])
        let merged = TimetableSchedule.slot(on: day, period: 1, className: "1_A",
                                            timetable: timetable(term: "前期"), changes: analysis,
                                            includesChanges: true, specials: [exam, returned])
        XCTAssertTrue(merged.displayedSpecialLessons.isEmpty)
        XCTAssertEqual(merged.changes.map(\.after_subject), ["架空科目D"])
        XCTAssertEqual(merged.specialLessons.count, 2)
    }
}

extension TimetableScheduleTests {
    func testSharedDayUsesOnlyTheLanesNeededByVisibleRectangles() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let home = "1_1", department = "1_IT"
        var normal = timetable(term: "前期")
        func lesson(_ period: Int, _ membership: String, _ subject: String) -> PDFLesson {
            PDFLesson(className: membership, weekday: day.schoolWeekday, period: period,
                      names: .init(subject: subject), sourceText: subject, page: 1)
        }
        normal.lessons = [
            lesson(1, home, "架空科目A"), lesson(2, home, "架空科目A"),
            lesson(2, department, "留学生向け架空科目B"), lesson(3, department, "留学生向け架空科目B"),
            lesson(3, home, "架空科目C"), lesson(4, home, "架空科目C"),
            lesson(3, department, "架空科目D"), lesson(5, home, "架空科目E"),
            lesson(6, department, "留学生向け架空科目F"),
        ]
        func layout(international: Bool) -> TimetableSchedule.DayLayout {
            TimetableSchedule.dayLayout(on: day, classes: [home, department], timetable: normal,
                changes: nil, includesChanges: true, events: nil, specials: [], isInternationalStudent: international)
        }
        let visible = layout(international: true)
        XCTAssertEqual(visible.laneCount, 3)
        XCTAssertEqual(visible.emptyPeriods, [7, 8])
        func placement(_ name: String, in layout: TimetableSchedule.DayLayout) throws -> TimetableSchedule.DayPlacement {
            try XCTUnwrap(layout.placements.first {
                guard case .normal(let lesson) = $0.card.block.content else { return false }
                return lesson.names.subject == name
            })
        }
        let a = try placement("架空科目A", in: visible)
        let b = try placement("留学生向け架空科目B", in: visible)
        let c = try placement("架空科目C", in: visible)
        let d = try placement("架空科目D", in: visible)
        XCTAssertEqual([a.card.block.startPeriod, a.card.block.endPeriod], [1, 2])
        XCTAssertEqual([b.card.block.startPeriod, b.card.block.endPeriod], [2, 3])
        XCTAssertEqual([c.card.block.startPeriod, c.card.block.endPeriod], [3, 4])
        XCTAssertLessThan(a.lane, b.lane)
        XCTAssertLessThan(c.lane, b.lane)
        XCTAssertLessThan(d.lane, b.lane)
        XCTAssertEqual(try placement("架空科目E", in: visible).laneSpan, 3)
        XCTAssertEqual(try placement("留学生向け架空科目F", in: visible).laneSpan, 3)
        for (index, first) in visible.placements.enumerated() {
            for second in visible.placements.dropFirst(index + 1) {
                let a = first.card.block, b = second.card.block
                if (a.startPeriod...a.endPeriod).overlaps(b.startPeriod...b.endPeriod) {
                    XCTAssertFalse(first.horizontalRange.overlaps(second.horizontalRange))
                }
            }
        }
        XCTAssertEqual(layout(international: true), visible)
        let hidden = layout(international: false)
        XCTAssertEqual(hidden.laneCount, 2)
        XCTAssertEqual(hidden.emptyPeriods, [6, 7, 8])
        XCTAssertEqual(try placement("架空科目A", in: hidden).laneSpan, 2)
        normal.lessons.removeAll { $0.names.subject == "架空科目D" }
        XCTAssertEqual(layout(international: false).laneCount, 1)
        XCTAssertTrue(layout(international: false).placements.allSatisfy { $0.lane == 0 && $0.laneSpan == 1 })
    }

    func testInternationalCardsStayRightAcrossStaggeredSpanningOverlaps() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let ordinaryA = "架空科目A", ordinaryB = "架空科目B"
        let internationalC = "留学生向け架空科目C", internationalD = "留学生向け架空科目D"
        let spans = [(ordinaryA, 1...4), (ordinaryB, 3...4), (internationalC, 1...2), (internationalD, 2...3)]
        var normal = timetable(term: "前期")
        normal.lessons = spans.flatMap { subject, periods in
            periods.map { period in
                PDFLesson(className: "1_1", weekday: day.schoolWeekday, period: period,
                          names: .init(subject: subject), sourceText: subject, page: 1)
            }
        }
        func layout(international: Bool) -> TimetableSchedule.DayLayout {
            TimetableSchedule.dayLayout(on: day, classes: ["1_1"], timetable: normal,
                changes: nil, includesChanges: false, events: nil, specials: [], isInternationalStudent: international)
        }
        let visible = layout(international: true)
        XCTAssertEqual(visible.laneCount, 3)
        XCTAssertEqual(visible.emptyPeriods, [5, 6, 7, 8])
        XCTAssertEqual(visible.placements.count, 4)
        var bySubject: [String: TimetableSchedule.DayPlacement] = [:]
        for entry in visible.placements {
            guard case .normal(let lesson) = entry.card.block.content else { return XCTFail("Expected a normal card") }
            bySubject[lesson.names.subject] = entry
        }
        for (subject, expected) in spans {
            let actual = try XCTUnwrap(bySubject[subject]).card.block
            XCTAssertEqual(actual.startPeriod...actual.endPeriod, expected)
        }
        let generalA = try XCTUnwrap(bySubject[ordinaryA])
        let generalB = try XCTUnwrap(bySubject[ordinaryB])
        let foreignC = try XCTUnwrap(bySubject[internationalC])
        let foreignD = try XCTUnwrap(bySubject[internationalD])
        XCTAssertLessThanOrEqual(generalA.horizontalRange.upperBound, foreignC.horizontalRange.lowerBound)
        XCTAssertLessThanOrEqual(generalA.horizontalRange.upperBound, foreignD.horizontalRange.lowerBound)
        XCTAssertLessThanOrEqual(generalB.horizontalRange.upperBound, foreignD.horizontalRange.lowerBound)
        XCTAssertFalse(foreignC.horizontalRange.overlaps(foreignD.horizontalRange))
        XCTAssertEqual(layout(international: true), visible)
        XCTAssertEqual(layout(international: false).laneCount, 2)
    }

    /// Two classes on one day: ordinary lessons, lessons for international students, and changes that overlap both.
    func testInternationalLessonsKeepTheRightSideBesideChangesOfTwoClasses() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let home = "1_2", department = "1_ES"
        var normal = timetable(term: "前期")
        normal.lessons = [(home, 1...2, "架空科目A"), (department, 2...3, "留学生向け架空科目B"),
                          (home, 5...6, "架空科目C"), (department, 5...6, "架空科目D"),
                          (home, 7...8, "架空科目E"), (department, 7...8, "留学生向け架空科目F")].flatMap { name, periods, subject in
            periods.map { period in
                PDFLesson(className: name, weekday: day.schoolWeekday, period: period,
                          names: .init(subject: subject), sourceText: subject, page: 1)
            }
        }
        func change(_ row: Int, _ name: String, _ period: String, _ before: String, _ after: String, targets: [String]) -> ScheduleChange {
            var value = ScheduleChange(change_date: day.iso8601, class_name: name, period: period,
                before_subject: before, after_subject: after, teacher: "", room: "",
                note: "変更", raw_text: "架空の変更\(row)", canonical_text: name)
            value.sourceRow = row
            value.explicitTargets = targets
            return value
        }
        let both = [home, department]
        let changes = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: nil,
            parsedAt: Date(timeIntervalSince1970: 0), records: [
                change(10, home, "1,2", "架空科目A", "架空変更A", targets: [home]),
                change(11, home, "5,6", "架空科目C", "架空共通変更", targets: both),
                change(11, department, "5,6", "架空科目C", "架空共通変更", targets: both),
                change(12, department, "7,8", "留学生向け架空科目F", "留学生向け架空変更F", targets: [department]),
            ])
        func layout(international: Bool, classes: [String] = [home, department]) -> TimetableSchedule.DayLayout {
            TimetableSchedule.dayLayout(on: day, classes: classes, timetable: normal, changes: changes,
                includesChanges: true, events: nil, specials: [], isInternationalStudent: international)
        }
        func cards(_ layout: TimetableSchedule.DayLayout) -> [String: [TimetableSchedule.DayPlacement]] {
            Dictionary(grouping: layout.placements) { entry in
                switch entry.card.block.content {
                case .normal(let lesson): lesson.names.subject
                case .change(let change): change.after_subject
                case .special(let item): item.lesson.subject
                }
            }
        }
        let visible = layout(international: true), shown = cards(visible)
        XCTAssertEqual(Set(shown.keys), ["架空変更A", "留学生向け架空科目B", "架空共通変更", "架空科目E", "留学生向け架空変更F"])
        XCTAssertTrue(shown.values.allSatisfy { $0.count == 1 }, "Nothing is shown twice")
        func card(_ name: String) throws -> TimetableSchedule.DayPlacement { try XCTUnwrap(shown[name]?.first) }
        XCTAssertEqual(visible.laneCount, 2)
        XCTAssertEqual(visible.emptyPeriods, [4])
        // Each pair shares the day's width: the ordinary card or change on the left, international students on the right.
        for (left, right) in [("架空変更A", "留学生向け架空科目B"), ("架空科目E", "留学生向け架空変更F")] {
            XCTAssertEqual(try card(left).horizontalRange, 0..<1, left)
            XCTAssertEqual(try card(right).horizontalRange, 1..<2, right)
        }
        let common = try card("架空共通変更")
        XCTAssertEqual(common.horizontalRange, 0..<2)
        XCTAssertEqual(common.card.classNames, both)
        XCTAssertEqual([common.card.block.startPeriod, common.card.block.endPeriod], [5, 6])

        // The other order of the classes puts the department first, so only the rule keeps its change on the right.
        let reversed = cards(layout(international: true, classes: [department, home]))
        XCTAssertEqual(Set(reversed.keys), Set(shown.keys))
        for (name, entries) in reversed {
            XCTAssertEqual(entries.map(\.horizontalRange), [try card(name).horizontalRange], name)
        }

        let hidden = layout(international: false)
        XCTAssertEqual(Set(cards(hidden).keys), ["架空変更A", "架空共通変更", "架空科目E"])
        XCTAssertEqual(hidden.laneCount, 1)
        XCTAssertEqual(hidden.emptyPeriods, [3, 4])
    }

    func testTwoCardsUseEqualWidthsWhereTheirFullRectanglesClearTheThirdLane() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        var normal = timetable(term: "前期")
        normal.lessons = [(1, "A"), (1, "B"), (1, "C"), (3, "D"), (3, "E"), (4, "D")].map { period, id in
            PDFLesson(className: "1_1", weekday: day.schoolWeekday, period: period,
                      names: .init(subject: "架空科目" + id), sourceText: "架空科目" + id, page: 1)
        }
        let layout = TimetableSchedule.dayLayout(on: day, classes: ["1_1"], timetable: normal, changes: nil,
            includesChanges: false, events: nil, specials: [], isInternationalStudent: false)
        XCTAssertEqual(layout.laneCount, 3)
        let pair = layout.placements.filter { $0.card.block.startPeriod == 3 }
        XCTAssertEqual(pair.map(\.startLane), [0, 1.5])
        XCTAssertEqual(pair.map(\.laneSpan), [1.5, 1.5])
        XCTAssertEqual(pair.map(\.card.block.endPeriod), [4, 3])
    }

    func testSharedDayRequiresProvenanceAndRetainsBothSelectedMemberships() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let home = "1_2", department = "1_ES"
        var normal = timetable(term: "前期")
        var first = PDFLesson(className: home, weekday: day.schoolWeekday, period: 1,
            names: .init(subject: "架空科目A", teacher: "架空教員A", room: "架空教室A"),
            sourceText: "架空科目A・架空教員A・架空教室A", page: 1)
        var second = first
        second.className = department
        func layout(changes: ChangeAnalysis? = nil) -> TimetableSchedule.DayLayout {
            TimetableSchedule.dayLayout(on: day, classes: [home, department], timetable: normal, changes: changes,
                includesChanges: true, events: nil, specials: [], isInternationalStudent: false)
        }
        normal.lessons = [first, second]
        XCTAssertEqual(layout().laneCount, 2, "Matching fields in different source cells preserve distinct lessons")
        second.sourceClassName = home
        normal.lessons = [first, second]
        let common = try XCTUnwrap(layout().placements.first)
        XCTAssertEqual(layout().laneCount, 1)
        XCTAssertEqual(common.card.classNames, [home, department])
        XCTAssertEqual(common.card.blocks.map(\.content), [.normal(first), .normal(second)])
        normal.lessons = [first, first, second]
        XCTAssertEqual(layout().laneCount, 3, "Ambiguous duplicated origin cannot identify a unique shared record")

        first.period = 2
        normal.lessons = [first, second]
        let raw = "架空の共通補講"
        var changeA = ScheduleChange(change_date: day.iso8601, class_name: home, period: "1,2",
            before_subject: "架空記載科目A", after_subject: "架空科目B", teacher: "", room: "",
            note: "補講", raw_text: raw, canonical_text: home)
        changeA.sourceRow = 10
        changeA.explicitTargets = [home, department, "1_CN"]
        var changeB = changeA
        changeB.class_name = department
        changeB.canonical_text = department
        var changes = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: nil,
                                     parsedAt: Date(timeIntervalSince1970: 0), records: [changeA, changeB])
        let merged = try XCTUnwrap(layout(changes: changes).placements.first)
        XCTAssertEqual(layout(changes: changes).laneCount, 1)
        XCTAssertEqual(merged.card.classNames, [home, department])
        XCTAssertEqual(merged.card.blocks.map(\.content), [.change(changeA), .change(changeB)])
        XCTAssertEqual(merged.card.block.span, 2)
        changeB.sourceRow = 11
        changes.records[1] = changeB
        XCTAssertEqual(layout(changes: changes).laneCount, 2, "Identical text on a different source row remains separate")
    }

    func testWeekIssuesAggregateNonconsecutiveDatesAndPreserveClassCoverage() throws {
        let start = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let dates = try (0..<5).map { try XCTUnwrap(start.addingDays($0)) }
        let classes = ["1_1", "1_IT"]
        func event(_ day: SchoolDate, tag: String, override: Int? = nil) -> PDFSchoolEvent {
            PDFSchoolEvent(date: day.iso8601, scope: "全クラス", title: "架空行事", page: 1,
                classification: override.map { .init(type: .weekdayOverride, scheduleDay: $0) }, apiTag: tag)
        }
        var events = timetable(term: "前期")
        events.events = [
            event(dates[0], tag: "テスト"), event(dates[2], tag: "テスト"), event(dates[4], tag: "テスト"),
            event(dates[2], tag: "テスト返却"), event(dates[4], tag: "テスト返却"),
            event(dates[0], tag: "曜日振替", override: 2), event(dates[0], tag: "曜日振替", override: 3)
        ]
        var normal = timetable(term: "前期")
        normal.lessons = []
        normal.strictTimetableSlots = classes.map { PDFTimetableSlot(className: $0, weekday: 2, period: 1) }
        let exam = SpecialScheduleAnalysis(kind: .exam, sourceDigest: "fictional", sourceName: "fictional.pdf",
            parsedAt: Date(timeIntervalSince1970: 0), schoolYear: 2032, coveredDates: [dates[2].iso8601],
            coveredClasses: [classes[1]], periodTimes: [:], lessons: [])
        let schedule = TimetableDaySchedule(timetable: normal, changes: nil, events: events,
            specials: [exam], includesChanges: false)
        let issues = schedule.weekIssues(on: dates, classes: classes)
        XCTAssertEqual(issues.map(\.issue), [.weekdayOverride, .special(.exam), .special(.examReturn)])
        XCTAssertEqual(issues[1].scopes.map(\.dates), [[dates[0], dates[4]], [dates[2]]])
        XCTAssertEqual(issues[1].scopes.map(\.classes), [classes, [classes[0]]])
        XCTAssertEqual(issues[1].scopeLabel, "4月5日、4月9日（1-1・1-IT）、4月7日（1-1）")
        XCTAssertEqual(issues[2].scopes.map(\.dates), [[dates[2], dates[4]]])
        XCTAssertTrue(schedule.missingDocuments(on: dates[1], className: classes[0]).isEmpty)
        XCTAssertEqual(schedule.missingDocuments(on: dates[2], className: classes[1]).map(\.document), [.special(.examReturn)])
    }

    func testTimetableNoticesDistinguishFailuresCancellationAndConfirmedEmptyAnalysis() {
        typealias Notice = TimetableDaySchedule.DocumentNotice
        let now = Date(timeIntervalSince1970: 0)
        var state = MaterialLibraryState()
        func documentNotice(_ state: MaterialLibraryState) -> Notice? {
            Notice.material(state, kind: .timetable, changeSchoolYear: 2032)
        }
        XCTAssertEqual(documentNotice(state)?.cause, .unselected)
        XCTAssertFalse(documentNotice(state)?.showsWarning ?? true)
        state.attempts[MaterialKind.timetable.rawValue] = AcquisitionAttempt(date: now, failure: "架空取得失敗")
        XCTAssertEqual(documentNotice(state)?.cause, .acquisitionFailure)
        state.attempts[MaterialKind.timetable.rawValue]?.cancelled = true
        XCTAssertEqual(documentNotice(state)?.cause, .cancelled)
        XCTAssertFalse(documentNotice(state)?.showsWarning ?? true)
        state.attempts.removeAll()
        let source = MaterialRecord(kind: .timetable, source: .init(grant: nil, childName: nil),
            originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 10,
            digest: "fictional", sourceModifiedAt: nil, acquiredAt: now)
        state.records = [source]
        XCTAssertEqual(documentNotice(state)?.cause, .pending)
        state.pdfParseAttempts = [MaterialKind.timetable.rawValue: PDFParseAttempt(date: now, sourceDigest: source.digest,
                                                                                   failure: PDFParseError(code: .unsupported))]
        XCTAssertEqual(documentNotice(state)?.cause, .analysisFailure)
        var analysis = timetable(term: "前期")
        analysis.lessons = []
        analysis.sourceDigest = "previous-fictional"
        state.pdfAnalyses = [MaterialKind.timetable.rawValue: analysis]
        XCTAssertEqual(documentNotice(state), Notice(cause: .analysisFailure, hasPrevious: true))
        state.pdfParseAttempts = nil
        XCTAssertEqual(documentNotice(state), Notice(cause: .previous, hasPrevious: true))
        analysis.sourceDigest = source.digest
        state.pdfAnalyses = [MaterialKind.timetable.rawValue: analysis]
        XCTAssertNil(documentNotice(state))
    }
}

extension TimetableScheduleTests {
    func testAllWeekdaysAndEveryPermittedFirstYearPairAvoidUnusedLanes() throws {
        let monday = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let homerooms = SchoolClassCatalog.firstYearHomerooms
        let departments = SchoolClassCatalog.departmentClasses[0]
        var normal = timetable(term: "前期")
        normal.lessons = (1...5).flatMap { weekday in
            SchoolClassCatalog.selectable.map { className in
                PDFLesson(className: className, weekday: weekday, period: homerooms.contains(className) ? 1 : 2,
                    names: .init(subject: "架空科目", teacher: "架空教員"),
                    sourceText: "架空の独立した授業", page: 1)
            }
        }
        let index = TimetableSchedule.SourceIndex(timetable: normal, changes: nil, events: nil, specials: [])
        for offset in 0..<5 {
            let day = try XCTUnwrap(monday.addingDays(offset))
            for className in SchoolClassCatalog.selectable {
                let layout = TimetableSchedule.dayLayout(on: day, classes: [className], timetable: normal,
                    changes: nil, includesChanges: false, events: nil, specials: [],
                    isInternationalStudent: false, sourceIndex: index)
                XCTAssertEqual(layout.laneCount, 1, "\(offset), \(className)")
                XCTAssertEqual(layout.placements.flatMap(\.card.classNames), [className])
            }
            for home in homerooms {
                for department in departments {
                    for classes in [[home, department], [department, home]] {
                        let layout = TimetableSchedule.dayLayout(on: day, classes: classes, timetable: normal,
                            changes: nil, includesChanges: false, events: nil, specials: [],
                            isInternationalStudent: false, sourceIndex: index)
                        XCTAssertEqual(layout.laneCount, 1, "\(offset), \(classes)")
                        XCTAssertEqual(layout.placements.count, classes.count)
                        XCTAssertEqual(Set(layout.placements.flatMap(\.card.classNames)), Set(classes))
                        XCTAssertTrue(layout.placements.allSatisfy { $0.horizontalRange == 0..<1 })
                    }
                }
            }
        }
    }

    func testExamAndReturnUseTheSameRectangleRulesAndKeepTheirClockSources() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let className = "4_IT"
        var normal = timetable(term: "前期")
        normal.lessons = (1...8).map { period in
            PDFLesson(className: className, weekday: day.schoolWeekday, period: period,
                      names: .init(subject: "架空通常科目"), sourceText: "架空通常科目", page: 1)
        }
        let examLessons = [(1, 1, 3, "架空試験A"), (2, 1, 3, "架空試験A"), (3, 1, 3, "架空試験A"),
                           (2, 2, 2, "架空試験B"), (2, 2, 2, "留学生向け架空試験C")]
        let returnLessons = [(5, 5, 5, "架空返却D")]
        func analysis(_ kind: SpecialScheduleKind, _ lessons: [(Int, Int, Int, String)]) -> SpecialScheduleAnalysis {
            let clock = kind == .exam ? "09:00〜09:45" : "12:50〜13:35"
            return SpecialScheduleAnalysis(kind: kind, sourceDigest: "fictional-\(kind.rawValue)",
                sourceName: "fictional.pdf", parsedAt: Date(timeIntervalSince1970: 0), schoolYear: 2032,
                coveredDates: [day.iso8601], coveredClasses: [className], periodTimes: [5: clock],
                lessons: lessons.map { period, first, last, subject in
                    .init(date: day.iso8601, className: className, period: period, spanStart: first, spanEnd: last,
                          timeRange: clock, lines: [subject], page: 1)
                }, dedicatedTimeDate: kind == .examReturn ? day.iso8601 : nil)
        }
        let specials = [analysis(.exam, examLessons), analysis(.examReturn, returnLessons)]
        let dayLayout = TimetableSchedule.dayLayout(on: day, classes: [className], timetable: normal,
            changes: nil, includesChanges: false, events: nil, specials: specials, isInternationalStudent: true)
        XCTAssertEqual(dayLayout.laneCount, 3)
        XCTAssertEqual(dayLayout.emptyPeriods, [4, 6, 7, 8])
        let examsAtTwo = dayLayout.placements.filter { $0.card.block.startPeriod <= 2 && 2 <= $0.card.block.endPeriod }
        XCTAssertEqual(examsAtTwo.map(\.laneSpan), [1, 1, 1])
        XCTAssertEqual(examsAtTwo.last?.card.isInternational, true)
        XCTAssertEqual(examsAtTwo.first?.card.block.span, 3)
        let returnCard = try XCTUnwrap(dayLayout.placements.last)
        XCTAssertEqual(returnCard.horizontalRange, 0..<3)
        guard case .special(let returned) = returnCard.card.block.content else {
            return XCTFail("A special document must not be replaced by the ordinary timetable")
        }
        XCTAssertEqual(returned.kind, .examReturn)
        XCTAssertEqual(returned.timeRange, "12:50〜13:35")
    }
}

extension TimetableScheduleTests {
    func testDayLayoutKeepsPreviousEditionDistinctAndMarksOnlyPendingPeriods() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let next = try XCTUnwrap(day.addingDays(1))
        let home = "1_1", department = "1_IT"
        let classes = [home, department]
        let savedAt = Date(timeIntervalSince1970: 0)
        let scope = ChangeUnresolvedTargets.Scope(schoolYear: 2032, grades: ["1"], reason: .undefinedSchoolYear)
        let targets = [(day, "1,2"), (next, "架空時限未確認")].enumerated().map { offset, target in
            ChangeUnresolvedTargets(sourceRow: 8 + offset, date: target.0.iso8601, period: target.1, scope: scope,
                confirmed: [], catalogVersion: nil, original: "架空の要確認元行", readableOriginal: "架空の要確認元行")
        }
        var confirmed = ScheduleChange(change_date: day.iso8601, class_name: home, period: "1,2",
            before_subject: "架空科目A", after_subject: "架空科目B", teacher: "架空教員A", room: "",
            note: "補講", raw_text: "架空の共通補講", canonical_text: home, sourceRow: 7, explicitTargets: classes)
        var previous = confirmed
        previous.class_name = department
        previous.canonical_text = department
        var changes = ChangeAnalysis(sourceDigest: "fictional-current", sourceName: "fictional.xlsx",
            defaultYear: 2032, parsedAt: savedAt, records: [confirmed], unresolvedTargets: targets,
            retainedEditions: [.init(sourceDigest: "fictional-previous", sourceName: "fictional-previous.xlsx",
                parserVersion: ChangeAnalysis.parserVersion, defaultYear: 2032, parsedAt: savedAt,
                sourceModifiedAt: nil, records: [previous])])
        func layout() -> TimetableSchedule.DayLayout {
            TimetableSchedule.dayLayout(on: day, classes: classes, timetable: nil, changes: changes,
                includesChanges: true, events: nil, specials: [], isInternationalStudent: false)
        }
        let separated = layout()
        XCTAssertEqual(separated.laneCount, 2)
        XCTAssertEqual(separated.placements.map(\.card.classNames), [[home], [department]])
        guard case .change(let prior) = separated.placements[1].card.block.content else {
            return XCTFail("Previous evidence should still appear in its own placement")
        }
        XCTAssertEqual(prior.retainedFrom?.sourceDigest, "fictional-previous")

        confirmed.class_name = department
        confirmed.canonical_text = department
        confirmed.period = "1"
        confirmed.note = "変更"
        confirmed.after_subject = "架空最新科目C"
        changes.records.append(confirmed)
        let changed = layout()
        let departmentCards = changed.placements.filter { $0.card.classNames == [department] }
        XCTAssertEqual(departmentCards.map(\.card.block.startPeriod), [1, 2])
        guard case .change(let current) = departmentCards[0].card.block.content,
              case .change(let retained) = departmentCards[1].card.block.content else {
            return XCTFail("The current and remaining previous effects should both be visible")
        }
        XCTAssertEqual(current.after_subject, "架空最新科目C")
        XCTAssertNil(current.retainedFrom)
        XCTAssertEqual(retained.retainedFrom?.sourceDigest, "fictional-previous")

        var schedule = TimetableDaySchedule(timetable: nil, changes: changes, events: nil, specials: [], includesChanges: true)
        XCTAssertEqual(schedule.pendingChangePeriods(on: day, classes: classes), [1, 2])
        XCTAssertEqual(schedule.pendingChangePeriods(on: day, classes: ["2_IT"]), [])
        XCTAssertEqual(schedule.pendingChangePeriods(on: next, classes: classes), Set(1...8))
        schedule = TimetableDaySchedule(timetable: nil, changes: changes, events: nil, specials: [], includesChanges: false)
        XCTAssertTrue(schedule.pendingChangePeriods(on: day, classes: classes).isEmpty)
    }

    func testChangesAfterTheEighthPeriodAddRowsOnlyWhereNeeded() throws {
        // #259: at least 8 rows; a make-up lesson in the 9th period adds a row, without a made-up time.
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-06"))
        let className = "1_A"
        var normal = timetable(term: "前期")
        normal.lessons = [PDFLesson(className: className, weekday: day.schoolWeekday, period: 1,
                                    names: .init(subject: "架空通常科目"), sourceText: "架空通常科目", page: 1)]
        let makeUp = ScheduleChange(change_date: day.iso8601, class_name: className, period: "8,9",
                                    before_subject: "", after_subject: "架空補講科目A", teacher: "架空教員A",
                                    room: "架空教室A", note: "補講", raw_text: "", canonical_text: "")
        let changes = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: nil,
                                     parsedAt: Date(timeIntervalSince1970: 0), records: [makeUp])
        let layout = TimetableSchedule.dayLayout(on: day, classes: [className], timetable: normal, changes: changes,
            includesChanges: true, events: nil, specials: [], isInternationalStudent: false)
        XCTAssertEqual(layout.periodCount, 9)
        XCTAssertTrue(layout.placements.contains { $0.card.block.startPeriod == 8 && $0.card.block.endPeriod == 9 })
        XCTAssertFalse(layout.emptyPeriods.contains(9))
        let plain = TimetableSchedule.dayLayout(on: day, classes: [className], timetable: normal, changes: nil,
            includesChanges: false, events: nil, specials: [], isInternationalStudent: false)
        XCTAssertEqual(plain.periodCount, 8)
        XCTAssertEqual(plain.emptyPeriods(upTo: 9), Array(2...9), "a shorter day of the week shows the added row as empty")
        XCTAssertEqual(TimetablePeriods.shown(upTo: [3]), 1...8)
        XCTAssertEqual(TimetablePeriods.shown(upTo: [10]), 1...10)
        XCTAssertEqual(TimetablePeriods.shown(upTo: [40]), 1...12)
        XCTAssertEqual(TimetableSchedule.normalPeriodTime(8), "15:15〜16:00")
        XCTAssertNil(TimetableSchedule.normalPeriodTime(9), "no standard time is made up for the 9th period")
    }

    func testMergedPeriodsKeepEachPrintedText() {
        func content(_ text: String, _ period: Int) -> TimetableSchedule.GridBlock.Content {
            .normal(PDFLesson(className: "3_IT", weekday: 1, period: period, names: .init(subject: "架空科目A"), sourceText: text, page: 1))
        }
        func block(_ texts: [String]) -> TimetableSchedule.GridBlock {
            var value = TimetableSchedule.GridBlock(startPeriod: 2, endPeriod: 1 + texts.count, content: content(texts[0], 2))
            value.continuation = texts.indices.dropFirst().map { content(texts[$0], 2 + $0) }
            return value
        }
        XCTAssertEqual(block(["架空科目A", "架空科目A"]).originals, [.init(startPeriod: 2, endPeriod: 3, text: "架空科目A")])
        XCTAssertEqual(block(["架空科目A", "架空科目A", "架空科目A 架空の注記"]).originals,
                       [.init(startPeriod: 2, endPeriod: 3, text: "架空科目A"), .init(startPeriod: 4, endPeriod: 4, text: "架空科目A 架空の注記")])
    }
}
