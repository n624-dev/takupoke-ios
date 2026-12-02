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
