import XCTest
@testable import TakupokeParsing

final class ScheduleNotificationTests: XCTestCase {
    func testSpanningWithdrawalIsIssuedOnlyForConfirmedPeriods() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let spanning = ["6", "IT", day.iso8601, "1,3", "架空科目A"]
        let uncertain = ["6", "全", day.iso8601, "1", "架空科目A"]
        let confirmed = ["6", "IT", day.iso8601, "1", "架空科目A"]
        let unrelated = ["5", "IT", day.iso8601, "2", "架空科目B"]
        func reconcile(_ previous: Snapshot, _ rows: [[String]]) throws -> Snapshot {
            let result = try ChangeNormalizer.resolve([header] + rows + [unrelated], defaultYear: 2026)
            let changes = Dictionary(uniqueKeysWithValues: result.records.map { (Snapshot.Change.from($0), $0) })
            return try previous.reconciling(changes: Set(changes.keys), specials: [:],
                availability: .init(changes: .available, specials: [:]), today: day, classes: ["6_IT"],
                changesEnabled: true, specialsEnabled: false,
                scope: .init(visibility: .init(rows: changes, mapping: nil), international: false),
                unresolved: PendingChangeCoverage(result.unresolved))
        }
        let baseline = try reconcile(.init(), [spanning])
        var partial = try reconcile(baseline, [uncertain])
        let withdrawal = try XCTUnwrap(partial.pending["changes"]?.changeTargets?.first)
        XCTAssertEqual(withdrawal.period, "3")
        XCTAssertEqual(withdrawal.expectedFingerprints, [])
        XCTAssertEqual(partial.pending["changes"]?.count, 1)
        XCTAssertEqual(partial.changes?.filter { $0.className == "6_IT" }.map(\.period), ["1"])
        partial.pending.removeValue(forKey: "changes")
        let restarted = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(partial))
        XCTAssertNil(try reconcile(restarted, [uncertain]).pending["changes"])
        XCTAssertNil(try reconcile(restarted, [confirmed]).pending["changes"])
        let remainingWithdrawal = try reconcile(restarted, [])
        XCTAssertEqual(remainingWithdrawal.pending["changes"]?.changeTargets?.map(\.period), ["1"])
        let additionalPeriod = try reconcile(restarted, [spanning])
        XCTAssertEqual(additionalPeriod.pending["changes"]?.changeTargets?.map(\.period), ["1,3"])

        let priorEdit = ["6", "IT", day.iso8601, "1,3", "架空科目C"]
        let older = try reconcile(.init(), [priorEdit])
        let queued = try reconcile(older, [spanning])
        let oldDelivery = try XCTUnwrap(queued.pending["changes"]?.fingerprint)
        var held = try reconcile(queued, [uncertain])
        XCTAssertEqual(held.heldChangeTargets?.map(\.period), ["1"])
        held.pending.removeValue(forKey: "changes")
        let resumed = try reconcile(held, [confirmed])
        XCTAssertNil(resumed.heldChangeTargets)
        XCTAssertEqual(resumed.pending["changes"]?.changeTargets?.map(\.period), ["1"])
        XCTAssertEqual(resumed.pending["changes"]?.fingerprint, oldDelivery)

        let matchingSeparateRow = try reconcile(.init(), [spanning, confirmed])
        var withSeparateRow = try reconcile(matchingSeparateRow, [uncertain, confirmed])
        withSeparateRow.pending.removeValue(forKey: "changes")
        let confirmedSeparately = try reconcile(withSeparateRow, [confirmed])
        XCTAssertEqual(confirmedSeparately.pending["changes"]?.changeTargets?.map(\.period), ["1"])
    }

    func testPartialComparisonDefersUnconfirmedNoticeAndContinuesOtherUpdates() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let first = ["6", "IT", day.iso8601, "1", "架空科目A"]
        let affected = ["6", "IT", day.iso8601, "1", "架空科目B"]
        let known = ["3", "IT", day.iso8601, "2", "架空科目C"]
        let pending = ["5〜6", "全", day.iso8601, "1", "架空科目D"]
        let availability = Snapshot.Availability(changes: .available, specials: [:])
        func reconcile(_ previous: Snapshot, _ rows: [[String]], _ digest: String) throws -> Snapshot {
            let result = try ChangeNormalizer.resolve([header] + rows, defaultYear: 2026)
            let changes = Dictionary(uniqueKeysWithValues: result.records.map { (Snapshot.Change.from($0), $0) })
            return try previous.reconciling(changes: Set(changes.keys), specials: [:], availability: availability,
                today: day, classes: ["3_IT", "6_IT", "5_IT"], changesEnabled: true, specialsEnabled: false,
                changeDocument: digest, scope: .init(visibility: .init(rows: changes, mapping: nil), international: false),
                unresolved: result.unresolved.isEmpty ? nil : PendingChangeCoverage(result.unresolved))
        }
        let firstComparison = try reconcile(.init(), [first], "fictional-1")
        let waiting = try reconcile(firstComparison, [affected], "fictional-2")
        let affectedFingerprint = try XCTUnwrap(waiting.pending["changes"]?.fingerprint)
        let partial = try reconcile(waiting, [pending, known], "fictional-3")
        XCTAssertEqual(partial.pending["changes"]?.changeTargets?.map(\.className), ["3_IT", "5_IT"])
        XCTAssertEqual(partial.heldChangeTargets?.map(\.className), ["6_IT"])
        XCTAssertTrue(partial.changes?.contains(where: { $0.className == "6_IT" }) == true)
        let serialized = try JSONEncoder().encode(partial)
        var restarted = try JSONDecoder().decode(Snapshot.self, from: serialized)
        restarted.pending.removeValue(forKey: "changes")
        let stillPartial = try reconcile(restarted, [pending, known], "fictional-3")
        XCTAssertNil(stillPartial.pending["changes"])
        XCTAssertEqual(stillPartial.heldChangeTargets?.map(\.className), ["6_IT"])

        let proofOfFiveTargets = ["5", "全", day.iso8601, "1", "架空科目D"]
        var resolved = try reconcile(stillPartial, [proofOfFiveTargets, affected, known], "fictional-4")
        XCTAssertNil(resolved.heldChangeTargets)
        XCTAssertEqual(resolved.pending["changes"]?.fingerprint, affectedFingerprint)
        resolved.pending.removeValue(forKey: "changes")
        XCTAssertNil(try reconcile(resolved, [proofOfFiveTargets, affected, known], "fictional-4").pending["changes"])
        let withdrawal = try reconcile(resolved, [proofOfFiveTargets, known], "fictional-5")
        XCTAssertEqual(withdrawal.pending["changes"]?.changeTargets?.first?.className, "6_IT")
        XCTAssertEqual(withdrawal.pending["changes"]?.changeTargets?.first?.expectedFingerprints, [])

        let manualBase = try reconcile(.init(), [pending, known], "fictional-original")
        let clarified = try ChangeNormalizer.resolve([header, proofOfFiveTargets, affected, known], defaultYear: 2026)
        let manuallyResolved = try manualBase.reconciling(changes: Set(clarified.records.map(Snapshot.Change.from)),
            specials: [:], availability: availability, today: day, classes: ["6_IT"], changesEnabled: true,
            specialsEnabled: false, changeDocument: "fictional-original", personalEdit: true)
        XCTAssertNil(manuallyResolved.pending["changes"])
        XCTAssertTrue(manuallyResolved.changes?.contains(where: { $0.className == "6_IT" }) == true)
    }

    func testHeldNoticeResumesEvenWithAnotherConfirmedChangeInTheSameSlot() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let old = ["6", "IT", day.iso8601, "1", "架空科目A"]
        let held = ["6", "IT", day.iso8601, "1", "架空科目B"]
        let new = ["6", "IT", day.iso8601, "1", "架空科目C"]
        let unknown = ["6", "全", day.iso8601, "1", "架空科目D"]
        func reconcile(_ previous: Snapshot, _ rows: [[String]]) throws -> Snapshot {
            let result = try ChangeNormalizer.resolve([header] + rows, defaultYear: 2026)
            let changes = Dictionary(uniqueKeysWithValues: result.records.map { (Snapshot.Change.from($0), $0) })
            return try previous.reconciling(changes: Set(changes.keys), specials: [:],
                availability: .init(changes: .available, specials: [:]), today: day, classes: ["6_IT"],
                changesEnabled: true, specialsEnabled: false,
                scope: .init(visibility: .init(rows: changes, mapping: nil), international: false),
                unresolved: PendingChangeCoverage(result.unresolved))
        }
        let baseline = try reconcile(.init(), [old])
        let waiting = try reconcile(baseline, [held])
        let expectedID = try XCTUnwrap(waiting.pending["changes"]?.fingerprint)
        var partial = try reconcile(waiting, [unknown, new])
        XCTAssertEqual(partial.heldChangeTargets?.count, 1)
        XCTAssertEqual(partial.pending["changes"]?.count, 1)
        let separateID = try XCTUnwrap(partial.pending["changes"]?.fingerprint)

        // The separate confirmed notice has not been acknowledged in the app.
        // Either earlier write may already have reached the notification center.
        let both = try reconcile(partial, [held, new])
        XCTAssertNil(both.heldChangeTargets)
        let outgoing = try XCTUnwrap(both.pending["changes"]?.changeTargets)
        XCTAssertEqual(outgoing.count, 2)
        XCTAssertEqual(outgoing.map { $0.expectedFingerprints.count }, [2, 2])
        let resumed = both.undeliveredTargets(outgoing, acceptedRevisions: [separateID])
        XCTAssertEqual(try Snapshot.notice(resumed).fingerprint, expectedID)
        let remainingNew = both.undeliveredTargets(outgoing, acceptedRevisions: [expectedID])
        XCTAssertEqual(try Snapshot.notice(remainingNew).fingerprint, separateID)
        XCTAssertTrue(both.undeliveredTargets(outgoing, acceptedRevisions: [expectedID, separateID]).isEmpty)
        let reopened = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(both))
        let afterRelaunch = try reconcile(reopened, [held, new])
        XCTAssertEqual(afterRelaunch.pending["changes"]?.fingerprint, both.pending["changes"]?.fingerprint)

        var acceptedBeforeReplacement = partial
        acceptedBeforeReplacement.acknowledgeHeldChanges(acceptedRevisions: [expectedID])
        XCTAssertNil(acceptedBeforeReplacement.heldChangeTargets)
        let afterReplacement = try reconcile(acceptedBeforeReplacement, [held, new])
        XCTAssertEqual(afterReplacement.pending["changes"]?.fingerprint, separateID)

        partial.pending.removeValue(forKey: "changes")
        let resolved = try reconcile(partial, [held, new])
        XCTAssertNil(resolved.heldChangeTargets)
        XCTAssertEqual(resolved.pending["changes"]?.fingerprint, expectedID)
        XCTAssertEqual(resolved.pending["changes"]?.changeTargets?.first?.expectedFingerprints.count, 2)
    }

    func testRemovingExamResetsOnlyItsComparisonAndFirstReselectionIsQuiet() throws {
        var snapshot = ScheduleNotificationSnapshot()
        snapshot.specialDigests = ["exam": "exam-old", "examReturn": "return-old"]
        snapshot.pending["exam"] = .init(fingerprint: "exam-old", count: 1)
        snapshot.pending["examReturn"] = .init(fingerprint: "return-old", count: 1)
        snapshot.removeSpecialSchedule(.exam)
        let result = try snapshot.reconciling(changes: nil, specials: ["exam": "exam-new", "examReturn": "return-old"],
            availability: .init(changes: .unavailable, specials: ["exam": .available, "examReturn": .available]),
            today: .today(), classes: [], changesEnabled: true, specialsEnabled: true)
        XCTAssertNil(result.pending["exam"])
        XCTAssertEqual(result.specialDigests["exam"], "exam-new")
        XCTAssertEqual(result.pending["examReturn"], snapshot.pending["examReturn"])
        XCTAssertEqual(result.specialDigests["examReturn"], "return-old")
    }

    func testExpandedRowsStayDistinctAndAParserUpgradeOnlyRebasesTheSameDocument() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let row = ["1", "1・IT", "2026/10/16", "1", "架空科目A"]
        let unrelated = ["3", "ES", "2026/10/16", "2", "架空科目B"]
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-10-16"))
        func reconcile(_ previous: Snapshot, _ records: [ScheduleChange], _ document: String) throws -> Snapshot {
            try previous.reconciling(changes: Set(records.map(Snapshot.Change.from)), specials: [:],
                availability: .init(changes: .available, specials: [:]), today: day,
                classes: ["1_1", "1_IT"], changesEnabled: true, specialsEnabled: false, changeDocument: document)
        }
        let records = try ChangeNormalizer.parse([header, row, row], defaultYear: 2026)
        XCTAssertEqual(ScheduleChange.distinctSourceRows(records).map(\.sourceRow), [2, 3])
        let groups = ScheduleChange.sourceRowGroups(records)
        XCTAssertEqual(groups.map { $0.map(\.displayClassName) }, [["1_1", "1_IT"], ["1_1", "1_IT"]])
        XCTAssertEqual(records.first?.sourceClasses, ["1_1", "1_IT"])
        let shifted = try ChangeNormalizer.parse([header, unrelated, row, row], defaultYear: 2026)
        let baseline = try reconcile(Snapshot(), [], "old")
        let updated = try reconcile(baseline, records, "new")
        XCTAssertEqual(updated.pending["changes"]?.count, 2)
        XCTAssertEqual(updated.pending["changes"]?.changeTargets?.map(\.className), ["1_1", "1_IT"])
        var delivered = updated
        delivered.pending = [:]
        XCTAssertNil(try reconcile(delivered, shifted, "rows-moved").pending["changes"])
        XCTAssertEqual(try reconcile(delivered, [], "withdrawn").pending["changes"]?.count, 2)
        var legacy = baseline
        legacy.changeParserVersion = nil
        XCTAssertNil(try reconcile(legacy, records, "old").pending["changes"])
        XCTAssertEqual(try reconcile(legacy, records, "changed").pending["changes"]?.count, 2)
        let analysis = ChangeAnalysis(sourceDigest: "test", sourceName: "test.xlsx", defaultYear: 2026, parsedAt: Date(), records: records)
        let keys = ["1_1", "1_IT"].compactMap { name in
            TimetableSchedule.blocks(on: day, className: name, timetable: nil, changes: analysis, includesChanges: true)
                .first.flatMap(TimetableSchedule.ExpandedBlock.init)
        }
        XCTAssertEqual(keys.count, 2)
        XCTAssertEqual(Set(keys).count, 1)
    }

    func testAddingOrRemovingAnIdenticalExplicitRowAlongsideAllIsARealChange() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let all = ["2", "全", "2026/10/16", "1", "架空科目A"]
        let one = ["2", "CN", "2026/10/16", "1", "架空科目A"]
        let today = try XCTUnwrap(SchoolDate(iso8601: "2026-10-16"))
        func values(_ rows: [[String]]) throws -> Set<Snapshot.Change> {
            Set(try ChangeNormalizer.parse([header] + rows, defaultYear: 2026).map(Snapshot.Change.from))
        }
        let first = try values([all]), both = try values([all, one])
        XCTAssertEqual(both.count, 4)
        XCTAssertEqual(try values([one, all]), both)
        var baseline = Snapshot()
        baseline.changes = first
        XCTAssertEqual(baseline.changeCount(comparedWith: both, today: today, classes: ["2_CN"]), 1)
        baseline.changes = both
        XCTAssertEqual(baseline.changeCount(comparedWith: first, today: today, classes: ["2_CN"]), 1)
    }

    func testOverlappingAffiliationsCountNewPhysicalRowOnceInEitherOrder() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let first = ["1", "1・CN", "2026/10/16", "1", "架空科目A"]
        let second = ["1", "1・IT", "2026/10/16", "1", "架空科目A"]
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-10-16"))
        func values(_ rows: [[String]]) throws -> Set<Snapshot.Change> {
            Set(try ChangeNormalizer.parse([header] + rows, defaultYear: 2026).map(Snapshot.Change.from))
        }
        var baseline = Snapshot()
        baseline.changes = try values([first])
        for rows in [[first, second], [second, first]] {
            XCTAssertEqual(baseline.changeCount(comparedWith: try values(rows), today: day, classes: ["1_1", "1_IT"]), 1)
        }
    }

    func testSharedAndIndividualChangesInOneSlotRetainCountsAndLegacyPendingEvidence() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let a = ["2", "全", "2026/10/16", "1", "架空科目A"]
        let b = ["2", "全", "2026/10/16", "1", "架空科目B"]
        let c = ["2", "CN", "2026/10/16", "1", "架空科目C"]
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-10-16"))
        func values(_ rows: [[String]]) throws -> Set<Snapshot.Change> {
            Set(try ChangeNormalizer.parse([header] + rows, defaultYear: 2026).map(Snapshot.Change.from))
        }
        var snapshot = Snapshot()
        snapshot.changes = []
        XCTAssertEqual(snapshot.changeCount(comparedWith: try values([a, b, c]), today: day, classes: ["2_CN", "2_ES"]), 3)
        let old = try values([["2", "CN・ES", "2026/10/16", "1", "架空科目A"]])
        let targets = try old.map { row in
            let hash = try XCTUnwrap(row.legacyFingerprint)
            return Snapshot.ChangeTarget(date: row.date, className: row.className, period: row.period,
                expectedFingerprints: [hash], visibilityEvidence: .init(updatedRows: [hash]))
        }
        snapshot.changeDocument = "same-file"
        snapshot.pending["changes"] = try Snapshot.notice(targets.sorted { $0.key < $1.key })
        let adopted = try snapshot.reconciling(changes: old, specials: [:], availability: .init(changes: .available, specials: [:]),
            today: day, classes: ["2_CN","2_ES"], changesEnabled: true, specialsEnabled: false, changeDocument: "same-file")
        XCTAssertEqual(adopted.pending["changes"]?.fingerprint, snapshot.pending["changes"]?.fingerprint)
        XCTAssertEqual(adopted.pending["changes"]?.count, 1)
        let pending = try XCTUnwrap(adopted.pending["changes"]?.changeTargets)
        XCTAssertEqual(Set(pending.flatMap(\.expectedFingerprints)), Set(old.map(\.fingerprint)))
        for target in pending {
            XCTAssertEqual(target.visibilityEvidence?.updatedRows, target.expectedFingerprints)
        }
    }

    func testSharedRowsInOneSlotCountOnlyVisibleAdditionsAndWithdrawals() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let rows = try ChangeNormalizer.parse([header, ["2", "全", "2026/10/16", "1", "架空科目A"],
            ["2", "全", "2026/10/16", "1", "留架空科目B"]], defaultYear: 2026)
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-10-16"))
        func reconcile(_ old: Snapshot, _ records: [ScheduleChange], international: Bool) throws -> Snapshot {
            let values = Dictionary(uniqueKeysWithValues: records.map { (Snapshot.Change.from($0), $0) })
            return try old.reconciling(changes: Set(values.keys), specials: [:],
                availability: .init(changes: .available, specials: [:]), today: day, classes: ["2_CN", "2_IT"],
                changesEnabled: true, specialsEnabled: false,
                scope: .init(visibility: .init(rows: values, mapping: nil), international: international))
        }
        let empty = try reconcile(Snapshot(), [], international: true)
        let added = try reconcile(empty, rows, international: true)
        XCTAssertEqual(added.pending["changes"]?.count, 2)
        XCTAssertEqual(try reconcile(empty, rows, international: false).pending["changes"]?.count, 1)
        XCTAssertEqual(try reconcile(added, rows, international: false).pending["changes"]?.count, 1)
        let removed = try reconcile(added, [], international: true)
        XCTAssertEqual(removed.pending["changes"]?.count, 2)
        XCTAssertEqual(try reconcile(removed, [], international: false).pending["changes"]?.count, 1)
    }

    func testUnrelatedWorkbookUpdateDuringUpgradeKeepsUnchangedLegacyMembershipsQuiet() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let prior = ["1", "1・IT", "2026/10/16", "1", "架空科目A"]
        let unrelated = ["3", "ES", "2026/10/17", "1", "架空科目B"]
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-10-16"))
        func values(_ rows: [[String]]) throws -> Set<Snapshot.Change> {
            Set(try ChangeNormalizer.parse([header] + rows, defaultYear: 2026).map(Snapshot.Change.from))
        }
        var baseline = Snapshot()
        baseline.changeDocument = "before"
        func oldRows(_ row: [String]) throws -> Set<Snapshot.Change> {
            Set(try values([row]).map { old in
                Snapshot.Change(date: old.date, className: old.className, period: old.period, fingerprint: try XCTUnwrap(old.legacyFingerprint))
            })
        }
        baseline.changes = try oldRows(prior)
        func update(_ rows: [[String]], classes: Set<String> = ["1_1", "1_IT"]) throws -> Snapshot {
            try baseline.reconciling(changes: values(rows), specials: [:], availability: .init(changes: .available, specials: [:]),
                today: day, classes: classes, changesEnabled: true, specialsEnabled: false, changeDocument: "after")
        }
        XCTAssertNil(try update([unrelated, prior]).pending["changes"])
        XCTAssertEqual(try update([prior, prior, unrelated]).pending["changes"]?.count, 1)
        XCTAssertNotNil(try update([unrelated]).pending["changes"])
        let overlapping = ["1", "1・CN", "2026/10/16", "1", "架空科目A"]
        for rows in [[prior, overlapping], [overlapping, prior]] {
            XCTAssertEqual(try update(rows).pending["changes"]?.count, 1)
        }
        baseline.changes = try oldRows(overlapping)
        for rows in [[prior, overlapping], [overlapping, prior]] {
            XCTAssertEqual(try update(rows).pending["changes"]?.count, 1)
        }
        let cn: Set<String> = ["1_1", "1_CN"]
        let single = ["1", "CN", "2026/10/16", "1", "架空科目A"]
        baseline.changes = try oldRows(prior).union(values([single]))
        XCTAssertEqual(try update([prior, single, overlapping], classes: cn).pending["changes"]?.count, 1)
        baseline.changes = try oldRows(prior).union(oldRows(overlapping))
        XCTAssertNil(try update([prior, overlapping, unrelated], classes: cn).pending["changes"])
    }

    private let today = SchoolDate(iso8601: "2032-10-15")!

    private func change(_ fingerprint: String, date: String = "2032-10-15", className: String = "3_XY",
                        period: String = "1") -> ScheduleNotificationSnapshot.Change {
        .init(date: date, className: className, period: period, fingerprint: fingerprint)
    }

    /// #259: a change after the 8th period is announced like any other.
    func testChangesAfterTheEighthPeriodAreCountedAndTargeted() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let row = ScheduleChange(change_date: today.iso8601, class_name: "3_XY", period: "9,10", before_subject: "",
                                 after_subject: "架空夜間科目", teacher: "", room: "", note: "補講", raw_text: "", canonical_text: "")
        let late = Snapshot.Change.from(row)
        XCTAssertEqual(Snapshot(changes: []).changeCount(comparedWith: [late], today: today, classes: ["3_XY"]), 1)
        let availability = Snapshot.Availability(changes: .available, specials: [:])
        func reconcile(_ previous: Snapshot, _ rows: [Snapshot.Change: ScheduleChange]) throws -> Snapshot {
            try previous.reconciling(changes: Set(rows.keys), specials: [:], availability: availability, today: today,
                classes: ["3_XY"], changesEnabled: true, specialsEnabled: false,
                scope: .init(visibility: .init(rows: rows, mapping: nil), international: false))
        }
        let notice = try XCTUnwrap(reconcile(reconcile(Snapshot(), [:]), [late: row]).pending["changes"])
        XCTAssertEqual(notice.changeTargets?.map(\.period), ["9,10"])
    }

    func testNoticesUseVisibleChangedRowsAndRecheckBeforeSending() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let rules = try JSONDecoder().decode(MappingRules.self, from: JSONSerialization.data(withJSONObject: [
            "subjects": [["alias": "留 架空略号B", "fullName": "架空科目B", "classes": ["3_XY"], "internationalStudent": true]],
            "teachers": [], "rooms": [], "teacherContexts": []]))
        let mapping = try SchoolNames(rules: rules)
        let available = Snapshot.Availability(changes: .available, specials: [:])
        func row(_ subject: String, period: String = "1") -> ScheduleChange {
            .init(change_date: today.iso8601, class_name: "3_XY", period: period, before_subject: "",
                  after_subject: subject, teacher: "", room: "", note: "", raw_text: "", canonical_text: "")
        }
        func state(_ rows: [ScheduleChange], international: Bool, mapping: SchoolNames?) -> (Set<Snapshot.Change>, Snapshot.ChangeScope) {
            let values = Dictionary(uniqueKeysWithValues: rows.map { (Snapshot.Change.from($0), $0) })
            return (Set(values.keys), .init(visibility: .init(rows: values, mapping: mapping), international: international))
        }
        func reconcile(_ previous: Snapshot, _ rows: [ScheduleChange], international: Bool = false,
                       using mapping: SchoolNames? = nil) throws -> Snapshot {
            let (rows, scope) = state(rows, international: international, mapping: mapping)
            return try previous.reconciling(changes: rows, specials: [:], availability: available, today: today,
                classes: ["3_XY"], changesEnabled: true, specialsEnabled: false, scope: scope)
        }
        let ordinary = row("架空科目A")
        let prefixed = row("留架空科目C")
        let mapped = row("架空科目B", period: "2")
        let unknown = row("架空科目D", period: "未確定")
        let baseline = try reconcile(Snapshot(), [ordinary], using: mapping)
        let hidden = try reconcile(baseline, [ordinary, prefixed, mapped, unknown], using: mapping)
        XCTAssertNil(hidden.pending["changes"])
        XCTAssertEqual(hidden.changes?.count, 4)
        XCTAssertNil(try reconcile(hidden, [ordinary, prefixed, mapped, unknown], international: true, using: mapping).pending["changes"])
        XCTAssertNil(try reconcile(hidden, [ordinary, prefixed, mapped, unknown]).pending["changes"])

        let visible = try reconcile(baseline, [ordinary, prefixed, mapped, unknown], international: true, using: mapping)
        let notice = try XCTUnwrap(visible.pending["changes"])
        XCTAssertEqual(notice.changeTargets?.map(\.period), ["1", "2"])
        let (current, hiddenScope) = state([ordinary, prefixed, mapped, unknown], international: false, mapping: mapping)
        XCTAssertTrue(visible.validTargets(notice.changeTargets ?? [], in: current, today: today,
            classes: ["3_XY"], scope: hiddenScope).isEmpty)
        XCTAssertNil(try reconcile(visible, [ordinary, prefixed, mapped, unknown], using: mapping).pending["changes"])

        let removed = try reconcile(hidden, [prefixed, mapped, unknown], using: mapping)
        XCTAssertEqual(removed.pending["changes"]?.changeTargets?.map(\.period), ["1"])
        let roundTrip = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(removed))
        XCTAssertEqual(roundTrip, removed)
        let replaced = try reconcile(hidden, [row("架空科目E"), prefixed, mapped, unknown], using: mapping)
        XCTAssertEqual(replaced.pending["changes"]?.count, 1)
    }

    func testUpdateNoticeSelectsNearestCurrentDateOrMatchingRememberedDate() throws {
        let next = try XCTUnwrap(today.addingDays(2))
        let later = try XCTUnwrap(today.addingDays(4))
        let past = try XCTUnwrap(today.addingDays(-1))
        let classes: Set<String> = ["2_IT", "1_ES"]
        let digest = ScheduleUpdateNotice.digest("fictional-document")
        let notice = try XCTUnwrap(ScheduleUpdateNotice(identifier: "takupoke.changes", revision: digest,
            documentRevision: digest, classRevision: ScheduleUpdateNotice.selectedClassesRevision(classes),
            days: [later.iso8601, past.iso8601, next.iso8601, next.iso8601, "invalid"]))
        XCTAssertEqual(notice.days, [past, next, later])
        XCTAssertEqual(notice.edition(currentRevision: digest), .same)
        XCTAssertEqual(notice.date(today: today, upcoming: [today, later], edition: .same,
            selectedClasses: classes, allowsRememberedDates: true), next)
        XCTAssertEqual(notice.date(today: today, upcoming: [past, later], edition: .replaced,
            selectedClasses: classes, allowsRememberedDates: true), later)
        XCTAssertNil(notice.date(today: today, upcoming: [past], edition: .same,
            selectedClasses: ["3_IT"], allowsRememberedDates: true))
        XCTAssertNil(notice.date(today: today, upcoming: [past], edition: .same,
            selectedClasses: classes, allowsRememberedDates: false))
        XCTAssertEqual(notice.date(today: today, upcoming: [today, later], edition: .same,
            selectedClasses: classes, allowsRememberedDates: true, international: true), today)
        XCTAssertEqual(notice.date(today: today, upcoming: [today, later], edition: .same,
            selectedClasses: classes, allowsRememberedDates: true, mappingRevision: "different-rules"), today)
        XCTAssertNil(ScheduleUpdateNotice(identifier: "unrelated", revision: digest))
        for (kind, id) in [(ScheduleUpdateNotice.Kind.exam, "takupoke.exam"), (.examReturn, "takupoke.examReturn")] {
            let update = try XCTUnwrap(ScheduleUpdateNotice(identifier: id, revision: digest))
            XCTAssertEqual(update.kind, kind)
            XCTAssertEqual(update.edition(currentRevision: digest), .same)
            XCTAssertEqual(update.date(today: today, upcoming: [later, next], edition: .same,
                selectedClasses: classes, allowsRememberedDates: false), next)
        }
    }

    func testPersonalEditRebasesSameDocumentAndLaterSchoolUpdateNotifies() throws {
        let available = ScheduleNotificationSnapshot.Availability(changes: .available, specials: [:])
        let baseline = ScheduleNotificationSnapshot(changeDocument: "selection/first", changes: [change("original")])
        let personal = try baseline.reconciling(changes: [change("personal")], specials: [:], availability: available,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: false,
            changeDocument: "selection/first", personalEdit: true)
        XCTAssertNil(personal.pending["changes"])
        XCTAssertEqual(personal.changes, [change("personal")])
        let updated = try personal.reconciling(changes: [change("school")], specials: [:], availability: available,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: false,
            changeDocument: "selection/second")
        XCTAssertEqual(updated.pending["changes"]?.count, 1)
    }

    func testLegacyBaselineAdoptsDocumentOnPersonalSaveAndPreservesSchoolNotices() throws {
        let priorSchoolUpdate = change("pending school change", period: "2")
        let target = ScheduleNotificationSnapshot.ChangeTarget(date: priorSchoolUpdate.date,
            className: priorSchoolUpdate.className, period: priorSchoolUpdate.period,
            expectedFingerprints: [priorSchoolUpdate.fingerprint])
        let old = ScheduleNotificationSnapshot(changes: [change("original"), priorSchoolUpdate],
            pending: ["changes": try ScheduleNotificationSnapshot.notice([target])])
        let legacyBytes = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: legacyBytes, as: UTF8.self).contains("changeDocument"))
        let legacy = try JSONDecoder().decode(ScheduleNotificationSnapshot.self, from: legacyBytes)
        let available = ScheduleNotificationSnapshot.Availability(changes: .available, specials: [:])
        let personalRows: Set = [change("my edit"), priorSchoolUpdate]
        let adopted = try legacy.reconciling(changes: personalRows, specials: [:], availability: available,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: false,
            changeDocument: "selected/first", personalEdit: true)
        XCTAssertEqual(adopted.changes, personalRows)
        XCTAssertEqual(adopted.changeDocument, "selected/first")
        XCTAssertEqual(adopted.pending["changes"]?.changeTargets, [target])

        // A school update can also be the first operation after upgrading.
        let schoolRows: Set = [change("school revision"), priorSchoolUpdate]
        let updated = try legacy.reconciling(changes: schoolRows, specials: [:], availability: available,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: false,
            changeDocument: "selected/second")
        XCTAssertEqual(updated.pending["changes"]?.changeTargets?.map(\.period), ["1", "2"])
        // If the known source changed while a person edited it, keep the school diff.
        let changedDocument = try adopted.reconciling(changes: schoolRows, specials: [:], availability: available,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: false,
            changeDocument: "selected/second", personalEdit: true)
        XCTAssertEqual(changedDocument.pending["changes"]?.changeTargets, updated.pending["changes"]?.changeTargets)
    }

    func testFirstImportAndUnchangedContentDoNotNotify() {
        let rows: Set = [change("synthetic-fingerprint-A")]
        let first = ScheduleNotificationSnapshot()
        XCTAssertEqual(first.changeCount(comparedWith: rows, today: today, classes: ["3_XY"]), 0)
        let saved = ScheduleNotificationSnapshot(changes: rows)
        XCTAssertEqual(saved.changeCount(comparedWith: rows, today: today, classes: ["3_XY"]), 0)
        XCTAssertFalse(saved.specialChanged(kind: "exam", digest: "synthetic-digest-A"))
    }

    func testUpdatesOnlyCountSelectedClassesTodayOrLaterAndCountReplacementsOnce() {
        let before: Set = [change("old"), change("past-old", date: "2032-10-14"),
                           change("other-old", className: "4_XY")]
        let after: Set = [change("new"), change("past-new", date: "2032-10-14"),
                          change("other-new", className: "4_XY"),
                          change("future", date: "2032-10-16", period: "2,3")]
        let saved = ScheduleNotificationSnapshot(changes: before)
        XCTAssertEqual(saved.changeCount(comparedWith: after, today: today, classes: ["3_XY"]), 2)
        XCTAssertEqual(saved.changeCount(comparedWith: after, today: today, classes: []), 0)
        // A removal is also an update to the selected class's schedule.
        XCTAssertEqual(saved.changeCount(comparedWith: [], today: today, classes: ["3_XY"]), 1)
    }

    func testSelectionChangeAndReorderingDoNotBecomeDataUpdates() {
        let a = change("a"), b = change("b", className: "4_XY")
        let saved = ScheduleNotificationSnapshot(changes: [a, b])
        XCTAssertEqual(saved.changeCount(comparedWith: [b, a], today: today, classes: ["4_XY"]), 0)
    }

    func testSavedBaselineSurvivesRestartAndSeparatesExamAndReturn() throws {
        let saved = ScheduleNotificationSnapshot(changes: [change("a")],
            specialDigests: ["exam": "synthetic-exam-A", "examReturn": "synthetic-return-A"],
            pending: ["examReturn": .init(fingerprint: "synthetic-return-A", count: 1)])
        let data = try JSONEncoder().encode(saved)
        let restored = try JSONDecoder().decode(ScheduleNotificationSnapshot.self, from: data)
        XCTAssertEqual(saved, restored)
        XCTAssertEqual(restored.pending["examReturn"]?.fingerprint, "synthetic-return-A")
        XCTAssertFalse(restored.specialChanged(kind: "exam", digest: "synthetic-exam-A"))
        XCTAssertTrue(restored.specialChanged(kind: "examReturn", digest: "synthetic-return-B"))
        XCTAssertFalse(restored.specialChanged(kind: "unknown", digest: "synthetic-digest-A"))
        XCTAssertEqual(restored.changeCount(comparedWith: [change("a")], today: today, classes: ["3_XY"]), 0)
    }

    func testMalformedStoredBaselineRecoversWithoutInventingAnUpdate() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let file = root.appendingPathComponent("baseline.json")
        let malformed = Data("{\"specialDigests\":{\"exam\":\"fictional".utf8)
        try malformed.write(to:file)

        let first = try ScheduleNotificationSnapshot.load(from:file)
        XCTAssertEqual(first,ScheduleNotificationSnapshot())
        let retained = try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)
            .filter { $0.lastPathComponent.hasPrefix("baseline-malformed-") }
        XCTAssertEqual(retained.count,1)
        XCTAssertEqual(try Data(contentsOf:XCTUnwrap(retained.first)),malformed)
        XCTAssertEqual(try ScheduleNotificationSnapshot.load(from:file),first)

        let availability = ScheduleNotificationSnapshot.Availability(changes:.available,
            specials:["exam":.available,"examReturn":.available])
        let original = try first.reconciling(changes:[change("first-school-revision")],
            specials:["exam":"first-exam","examReturn":"first-return"],availability:availability,
            today:today,classes:["3_XY"],changesEnabled:true,specialsEnabled:true)
        XCTAssertTrue(original.pending.isEmpty)
        try original.save(to:file)
        let reopened = try ScheduleNotificationSnapshot.load(from:file)
        let update = try reopened.reconciling(changes:[change("next-school-revision")],
            specials:["exam":"next-exam","examReturn":"next-return"],availability:availability,
            today:today,classes:["3_XY"],changesEnabled:true,specialsEnabled:true)
        XCTAssertEqual(Set(update.pending.keys),["changes","exam","examReturn"])
        XCTAssertEqual(update.pending["changes"]?.count,1)
    }

    func testStoredBaselinePreservesUnrecognizedFormatAndDoesNotFollowSymlinks() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let file = root.appendingPathComponent("baseline.json")
        XCTAssertEqual(try ScheduleNotificationSnapshot.load(from:file),ScheduleNotificationSnapshot())
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        let unknown = Data("{\"futureVersion\": 2, \"history\": []}".utf8)
        try unknown.write(to:file)
        XCTAssertThrowsError(try ScheduleNotificationSnapshot.load(from:file))
        XCTAssertEqual(try Data(contentsOf:file),unknown)
        let target = root.appendingPathComponent("valid-snapshot.json")
        let valid = ScheduleNotificationSnapshot(changes:[change("fictional-current")])
        try valid.save(to:target)
        XCTAssertEqual(try ScheduleNotificationSnapshot.load(from:target),valid)
        let link = root.appendingPathComponent("link.json")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:target)
        XCTAssertThrowsError(try ScheduleNotificationSnapshot.load(from:link))
        XCTAssertEqual(try ScheduleNotificationSnapshot.load(from:target),valid)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath:link.path),target.path)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:root.path).sorted(),
                       ["baseline.json","link.json","valid-snapshot.json"])
    }

    func testKnownInvalidNotificationBaselineCanBeRebuiltWithoutReplayingCurrentData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("baseline.json")
        let availability = ScheduleNotificationSnapshot.Availability(changes: .available,
            specials: ["exam": .available, "examReturn": .available])
        let current = try ScheduleNotificationSnapshot().reconciling(changes: [change("current")],
            specials: ["exam": "fictional-current-exam", "examReturn": "fictional-current-return"], availability: availability,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: true)
        XCTAssertTrue(current.pending.isEmpty)

        let legacy = Data("{\"specialDigests\":{},\"pending\":{}}".utf8)
        try legacy.write(to: file)
        XCTAssertEqual(try ScheduleNotificationSnapshot.load(from: file), ScheduleNotificationSnapshot())
        XCTAssertThrowsError(try ScheduleNotificationSnapshot.restoreKnownStructure(at: file, with: current))
        XCTAssertEqual(try Data(contentsOf: file), legacy)

        let unsupported = Data("{\"formatVersion\":2,\"specialDigests\":{},\"pending\":{}}".utf8)
        try unsupported.write(to: file)
        XCTAssertThrowsError(try ScheduleNotificationSnapshot.load(from: file)) {
            XCTAssertEqual($0 as? ScheduleNotificationSnapshot.ReadError, .unsupportedFormat)
        }
        XCTAssertThrowsError(try ScheduleNotificationSnapshot.restoreKnownStructure(at: file, with: current))
        XCTAssertEqual(try Data(contentsOf: file), unsupported)

        let corrupt = [Data("{}".utf8), Data("{\"formatVersion\":1,\"pending\":[]}".utf8)]
        for bytes in corrupt {
            try bytes.write(to: file)
            XCTAssertThrowsError(try ScheduleNotificationSnapshot.load(from: file)) {
                XCTAssertEqual($0 as? ScheduleNotificationSnapshot.ReadError, .invalidStructure)
            }
            XCTAssertEqual(try Data(contentsOf: file), bytes)
            try ScheduleNotificationSnapshot.restoreKnownStructure(at: file, with: current)
            let restored = try ScheduleNotificationSnapshot.load(from: file)
            XCTAssertEqual(restored, current)
            XCTAssertTrue(restored.pending.isEmpty)
            let change = try restored.reconciling(changes: [self.change("actual-update")],
                specials: current.specialDigests, availability: availability, today: today, classes: ["3_XY"],
                changesEnabled: true, specialsEnabled: true)
            XCTAssertEqual(Set(change.pending.keys), ["changes"])
        }
        let retained = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("baseline-invalid-") }
        XCTAssertEqual(Set(try retained.map { try Data(contentsOf: $0) }), Set(corrupt))
    }

    func testFailedChangeSendCannotSurviveClassSwitchTargetExpiryOrChangedContent() throws {
        let previous: Set = [change("old")], current: Set = [change("new")]
        var baseline = ScheduleNotificationSnapshot(changes:previous)
        let targets = baseline.changeTargets(comparedWith:current,today:today,classes:["3_XY"])
        baseline.pending["changes"] = .init(fingerprint:"failed",count:1,changeTargets:targets)
        baseline.changes = current
        XCTAssertEqual(baseline.pendingChangeTargets(in:current,today:today,classes:["3_XY"]).count,1)
        XCTAssertTrue(baseline.pendingChangeTargets(in:current,today:today,classes:["4_XY"]).isEmpty)
        XCTAssertTrue(baseline.pendingChangeTargets(in:current,today:SchoolDate(iso8601:"2032-10-16")!,classes:["3_XY"]).isEmpty)
        XCTAssertTrue(baseline.validTargets(targets,in:[change("superseded")],today:today,classes:["3_XY"]).isEmpty)
        let restored = try JSONDecoder().decode(ScheduleNotificationSnapshot.self,from:JSONEncoder().encode(baseline))
        XCTAssertEqual(restored.pending["changes"]?.changeTargets,targets)
        baseline.pending["changes"] = .init(fingerprint:"legacy",count:1)
        XCTAssertTrue(baseline.pendingChangeTargets(in:current,today:today,classes:["3_XY"]).isEmpty)
    }

    func testIndexedChangesRetainAllContentsAndMergeOnlyEligiblePendingSlots() throws {
        let inside = change("unchanged-content"), removed = change("removed",period:"2")
        let pending = change("retry-content",period:"3")
        let past = change("past",date:"2032-10-14"), other = change("other",className:"4_XY")
        let before: Set = [change("old-content"),inside,removed,pending,past,other]
        let next: Set = [change("changed-content"),inside,pending,
                         change("new-past",date:past.date),change("new-other",className:other.className)]
        func target(_ row: ScheduleNotificationSnapshot.Change, _ fingerprints: [String]) -> ScheduleNotificationSnapshot.ChangeTarget {
            .init(date:row.date,className:row.className,period:row.period,expectedFingerprints:fingerprints)
        }
        let changed = target(inside,["changed-content","unchanged-content"])
        var cancellation = target(removed,[])
        cancellation.removedFingerprints = ["removed"]
        let stillPending = target(pending,["retry-content"])
        let prior = [target(past,["past"]),stillPending,target(inside,["old-content","unchanged-content"]),target(other,["other"])]
        let baseline = ScheduleNotificationSnapshot(changes:before,pending:["changes":try ScheduleNotificationSnapshot.notice(prior)])

        XCTAssertEqual(baseline.changeTargets(comparedWith:next,today:today,classes:["3_XY"]),[changed,cancellation])
        XCTAssertEqual(baseline.validTargets(prior,in:next,today:today,classes:["3_XY"]),[stillPending])
        XCTAssertEqual(baseline.pendingChangeTargets(in:next,today:today,classes:["3_XY"]),[changed,cancellation,stillPending])
        XCTAssertEqual(baseline.pendingChangeTargets(in:next,today:today,classes:[]),[])
    }

    func testFailedRemovalNoticeRemainsRelevantOnlyWhileSlotIsAbsent() {
        var baseline = ScheduleNotificationSnapshot(changes:[change("removed")])
        let targets = baseline.changeTargets(comparedWith:[],today:today,classes:["3_XY"])
        baseline.pending["changes"] = .init(fingerprint:"removed",count:1,changeTargets:targets)
        baseline.changes = []
        XCTAssertEqual(baseline.pendingChangeTargets(in:[],today:today,classes:["3_XY"]).count,1)
        XCTAssertTrue(baseline.validTargets(targets,in:[change("restored")],today:today,classes:["3_XY"]).isEmpty)
    }

    func testWithdrawalsOfDifferentChangesInOneSlotAreDifferentNotices() throws {
        func withdrawal(_ content: String) throws -> ScheduleNotificationSnapshot.Pending {
            let targets = ScheduleNotificationSnapshot(changes: [change(content)]).changeTargets(comparedWith: [], today: today, classes: ["3_XY"])
            XCTAssertEqual(targets.map(\.expectedFingerprints), [[]])
            return try ScheduleNotificationSnapshot.notice(targets)
        }
        XCTAssertNotEqual(try withdrawal("first").fingerprint, try withdrawal("second").fingerprint)
        XCTAssertEqual(try withdrawal("first").fingerprint, try withdrawal("first").fingerprint, "a retry stays the same notice")
        // One notice can hold both of them. It stays the same in any order.
        let both = try (withdrawal("first").changeTargets ?? []) + (withdrawal("second").changeTargets ?? [])
        XCTAssertEqual(both.count, 2)
        XCTAssertEqual(try ScheduleNotificationSnapshot.notice(both).fingerprint, try ScheduleNotificationSnapshot.notice(both.reversed()).fingerprint)
    }

    func testPersistedPendingSurvivesPartialStartupAndOnlyConfirmedAbsenceClearsIt() throws {
        let old: Set = [change("old")], current: Set = [change("new")]
        let loaded = ScheduleNotificationSnapshot(changes: old, specialDigests: ["exam": "old-exam", "examReturn": "old-return"])
        let ready = ScheduleNotificationSnapshot.Availability(changes: .available, specials: ["exam": .available, "examReturn": .available])
        let pending = try loaded.reconciling(changes: current, specials: ["exam": "new-exam", "examReturn": "new-return"], availability: ready,
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: true)
        XCTAssertEqual(pending.pending.count, 3)
        let reopened = try JSONDecoder().decode(ScheduleNotificationSnapshot.self, from: JSONEncoder().encode(pending))
        for kind in ["changes", "exam", "examReturn"] {
            var partial = ScheduleNotificationSnapshot.Availability(changes: .unavailable, specials: [:])
            if kind == "changes" { partial.changes = .available } else { partial.specials[kind] = .available }
            let reconciled = try reopened.reconciling(changes: current, specials: ["exam": "new-exam", "examReturn": "new-return"], availability: partial,
                today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: true)
            XCTAssertEqual(reconciled, reopened)
        }
        let removed = try reopened.reconciling(changes: nil, specials: [:], availability: .init(changes: .absent, specials: ["exam": .absent]),
            today: today, classes: ["3_XY"], changesEnabled: true, specialsEnabled: true)
        XCTAssertNil(removed.changes); XCTAssertNil(removed.pending["changes"]); XCTAssertNil(removed.pending["exam"])
        XCTAssertNotNil(removed.pending["examReturn"])
        let disabled = try reopened.reconciling(changes: nil, specials: [:], availability: .init(changes: .unavailable, specials: [:]),
            today: today, classes: [], changesEnabled: false, specialsEnabled: false)
        XCTAssertTrue(disabled.pending.isEmpty)
        let filtered = try reopened.reconciling(changes: current, specials: [:], availability: ready,
            today: today, classes: ["4_XY"], changesEnabled: true, specialsEnabled: true)
        XCTAssertNil(filtered.pending["changes"])
    }

    func testHexadecimalMatchesTheFormattedDigest() {
        let bytes = (UInt8.min...UInt8.max).map { $0 }
        XCTAssertEqual(bytes.hexadecimal, bytes.map { String(format: "%02x", $0) }.joined())
        XCTAssertEqual([UInt8]().hexadecimal, "")
    }

    func testPreparedChangesHoldTheAcceptedRowsAndMatchOnlyTheSameResult() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let resolved = try ChangeNormalizer.resolve([header, ["6", "IT", "2026-06-04", "1,3", "架空科目A"],
                                                     ["5", "IT", "2026-06-04", "2", "架空科目B"]], defaultYear: 2026)
        let parsed = Date(timeIntervalSince1970: 1_780_000_000)
        func analysis(_ records: [ScheduleChange], at date: Date) -> ChangeAnalysis {
            .init(sourceDigest: "synthetic-A", sourceName: "synthetic.xlsx", defaultYear: 2026, parsedAt: date, records: records)
        }
        let accepted = analysis(resolved.records, at: parsed)
        let prepared = Snapshot.PreparedChanges(accepted)
        XCTAssertFalse(prepared.changes.isEmpty)
        XCTAssertEqual(prepared.changes, Set(resolved.records.map(Snapshot.Change.from)))
        XCTAssertEqual(Set(prepared.rows.keys), prepared.changes)
        XCTAssertTrue(prepared.previousRows.isEmpty)
        XCTAssertTrue(prepared.matches(accepted))
        XCTAssertFalse(prepared.matches(analysis(Array(resolved.records.dropLast()), at: parsed)))
        XCTAssertFalse(prepared.matches(analysis(resolved.records, at: parsed.addingTimeInterval(1))))
    }

    func testAnUpdatedFileThatCannotBeReadIsAnnouncedOnce() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        typealias Kind = ScheduleUpdateNotice.Kind
        func note(_ previous: Snapshot, _ current: Snapshot.ReadState, changes: Bool = true, specials: Bool = true) -> Snapshot {
            var next = previous
            next.noteUnreadableUpdates(current, previous: previous, changesEnabled: changes, specialsEnabled: specials)
            return next
        }
        for kind in Kind.allCases {
            func file(_ digest: String, readable: Bool) -> Snapshot.ReadState {
                .init(files: [kind: .init(digest: digest, readable: readable)], unresolvedRows: readable && kind == .changes ? [] : nil)
            }
            XCTAssertTrue(note(.init(), file("a", readable: false)).pending.isEmpty, "The first file is not an update")
            let read = note(.init(), file("a", readable: true))
            XCTAssertTrue(note(read, file("a", readable: false)).pending.isEmpty, "Only the app changed")
            XCTAssertEqual(note(read, .init()), read, "A file that is still being read decides nothing")
            var failed = note(read, file("b", readable: false))
            XCTAssertEqual(failed.pending, [kind.unreadableKey: .init(fingerprint: "b", count: 1)])
            XCTAssertEqual(note(failed, file("b", readable: false)).pending, failed.pending, "An unsent notice stays")
            failed.pending = [:]
            failed = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(failed))
            XCTAssertTrue(note(failed, file("b", readable: false)).pending.isEmpty)
            XCTAssertEqual(note(failed, file("c", readable: false)).pending[kind.unreadableKey]?.fingerprint, "c")
            XCTAssertTrue(note(note(read, file("b", readable: false)), file("b", readable: true)).pending.isEmpty)
            let off = note(read, file("b", readable: false), changes: kind != .changes, specials: kind == .changes)
            XCTAssertTrue(off.pending.isEmpty)
            XCTAssertTrue(note(off, file("b", readable: false)).pending.isEmpty)
            let removed = note(failed, .init(absent: [kind]))
            XCTAssertTrue(note(removed, file("d", readable: false)).pending.isEmpty)
            // A record of an earlier version knows only the last file that was read.
            var earlier = Snapshot()
            if kind == .changes { earlier.changeDocument = "fictional/a" } else { earlier.specialDigests = [kind.rawValue: "a"] }
            XCTAssertTrue(note(earlier, file("a", readable: false)).pending.isEmpty)
            XCTAssertEqual(note(earlier, file("b", readable: false)).pending[kind.unreadableKey]?.fingerprint, "b")
            XCTAssertEqual(ScheduleUpdateNotice(identifier: kind.unreadableIdentifier, revision: nil)?.kind, kind)
        }
    }

    func testARowWithoutDecidedClassesIsAnnouncedOnceWhileItStaysInLaterFiles() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        func note(_ previous: Snapshot, _ digest: String, _ rows: [(String, Bool)], sent: Bool = true) -> Snapshot {
            var next = previous
            if sent { next.pending = [:] }
            next.noteUnreadableUpdates(.init(files: [.changes: .init(digest: digest, readable: true)],
                unresolvedRows: rows.map { .init(fingerprint: $0.0, concernsUser: $0.1) }),
                previous: previous, changesEnabled: true, specialsEnabled: false)
            return next
        }
        let key = ScheduleUpdateNotice.Kind.changes.unreadableKey
        let first = note(.init(), "a", [("row 1", true)])
        XCTAssertTrue(first.pending.isEmpty)
        XCTAssertTrue(note(first, "b", [("row 1", true)]).pending.isEmpty)
        XCTAssertTrue(note(first, "b", [("row 1", true), ("row 2", false)]).pending.isEmpty)
        let second = note(first, "b", [("row 1", true), ("row 2", true)])
        XCTAssertEqual(second.pending[key]?.fingerprint, "b")
        XCTAssertTrue(note(second, "c", [("row 2", true)]).pending.isEmpty)
        // A notice that could not be sent stays until its rows are decided.
        XCTAssertEqual(note(second, "b", [("row 1", true), ("row 2", true)], sent: false).pending[key]?.fingerprint, "b")
        XCTAssertEqual(note(second, "c", [("row 2", true)], sent: false).pending[key]?.fingerprint, "c")
        XCTAssertTrue(note(second, "c", [("row 3", false)], sent: false).pending.isEmpty)
        XCTAssertTrue(note(second, "c", [("row 1", true)], sent: false).pending.isEmpty, "Row 1 was in the first file")
    }

    func testAnUnsentNoticeAboutRowsStaysWhenExamFilesAreReadToo() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        func note(_ previous: Snapshot, _ digest: String, _ rows: [String]?, exams: Bool = true) throws -> Snapshot {
            var next = previous
            var files: [ScheduleUpdateNotice.Kind: Snapshot.ReadState.File] = [.changes: .init(digest: digest, readable: rows != nil)]
            for kind in [ScheduleUpdateNotice.Kind.exam, .examReturn] { files[kind] = .init(digest: "exam", readable: exams) }
            next.noteUnreadableUpdates(.init(files: files, unresolvedRows: rows?.map { .init(fingerprint: $0, concernsUser: true) }),
                                       previous: previous, changesEnabled: true, specialsEnabled: true)
            return try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(next))
        }
        let key = ScheduleUpdateNotice.Kind.changes.unreadableKey
        for exams in [true, false] {
            let first = try note(.init(), "a", [], exams: exams)
            let waiting = try note(first, "b", ["row 1"], exams: exams)
            XCTAssertEqual(waiting.pending[key]?.fingerprint, "b")
            let again = try note(waiting, "b", ["row 1"], exams: exams)
            XCTAssertEqual(again.pending[key]?.fingerprint, "b", "The notice was not sent yet")
            XCTAssertEqual(try note(again, "c", ["row 1"], exams: exams).pending[key]?.fingerprint, "c")
            XCTAssertNil(try note(again, "c", [], exams: exams).pending[key], "The row was decided")
            // An unreadable file after the notice was sent does not announce its rows a second time.
            var sent = again
            sent.pending = [:]
            XCTAssertNil(try note(sent, "b", ["row 1"], exams: exams).pending[key])
            let unreadable = try note(sent, "c", nil, exams: exams)
            XCTAssertEqual(unreadable.pending[key]?.fingerprint, "c")
            XCTAssertNil(try note(unreadable, "d", ["row 1"], exams: exams).pending[key])
            // A row whose notice was still waiting then is announced once the file can be read.
            XCTAssertEqual(try note(note(again, "c", nil, exams: exams), "d", ["row 1"], exams: exams).pending[key]?.fingerprint, "d")
        }
    }

    func testReadStateLeavesOutFilesThatAreStillBeingRead() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let today = try XCTUnwrap(SchoolDate(iso8601: "2032-05-24"))
        var state = MaterialLibraryState()
        func read(_ sources: [SpecialScheduleKind: SpecialScheduleSource] = [:], accepted: ChangeAnalysis? = nil) -> Snapshot.ReadState {
            Snapshot.readState(materialsReady: true, specialsReady: true, state: state, schoolYear: 2032, sources: sources,
                               acceptedChanges: accepted, acceptedSpecials: [:], classes: ["1_1"], today: today)
        }
        XCTAssertEqual(read(), .init(absent: [.changes, .exam, .examReturn]))
        XCTAssertEqual(Snapshot.readState(materialsReady: false, specialsReady: false, state: state, schoolYear: 2032, sources: [:],
            acceptedChanges: nil, acceptedSpecials: [:], classes: [], today: today), .init())
        state.records = [.init(kind: .changes, source: .init(grant: nil, childName: nil), originalName: "fictional.xlsx",
            storedName: "fictional.xlsx", byteCount: 10, digest: "fictional", sourceModifiedAt: nil, acquiredAt: Date())]
        var exam = SpecialScheduleSource(kind: .exam, originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 10,
                                         digest: "fictional-exam", acquiredAt: Date(), attemptParserVersion: SpecialScheduleAnalysis.parserVersion)
        XCTAssertEqual(read([.exam: exam]), .init(absent: [.examReturn]))
        for (code, settled) in [(ChangeParseError.Code.headers, true), (.cancelled, false), (.storage, false)] {
            state.changeParseAttempt = .init(date: Date(), sourceDigest: "fictional", defaultYear: 2032,
                failure: .init(code: code), parserVersion: ChangeAnalysis.parserVersion)
            XCTAssertEqual(read([.exam: exam]).files[.changes], settled ? .init(digest: "fictional", readable: false) : nil)
        }
        exam.failure = .init(code: .unsupported)
        XCTAssertEqual(read([.exam: exam]).files[.exam], .init(digest: "fictional-exam", readable: false))
        exam.attemptParserVersion = SpecialScheduleAnalysis.parserVersion - 1
        XCTAssertNil(read([.exam: exam]).files[.exam])
        let analysis = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2032, parsedAt: Date(), records: [])
        XCTAssertEqual(read(accepted: analysis).files[.changes], .init(digest: "fictional", readable: true))
        XCTAssertEqual(read(accepted: analysis).unresolvedRows, [])
    }

    func testInvalidDateCannotNotify() {
        let saved = ScheduleNotificationSnapshot(changes: [])
        XCTAssertEqual(saved.changeCount(comparedWith: [change("a", date: "invalid")], today: today, classes: ["3_XY"]), 0)
    }

    func testFailedParseCannotReplaceNotificationBaselineWithPreviousAnalysis() {
        let analysis = ChangeAnalysis(sourceDigest: "synthetic-A", sourceName: "synthetic.xlsx",
                                      defaultYear: 2032, parsedAt: Date(), records: [])
        var state = MaterialLibraryState()
        state.changeAnalysis = analysis
        XCTAssertNil(ScheduleNotificationSnapshot.acceptedChanges(in: state))
        state.records = [MaterialRecord(kind: .changes, source: MaterialSource(), originalName: "synthetic.xlsx",
            storedName: "synthetic.xlsx", byteCount: 10, digest: "synthetic-A", acquiredAt: Date())]
        XCTAssertNotNil(ScheduleNotificationSnapshot.acceptedChanges(in: state))
        state.records[0].digest = "synthetic-B"
        XCTAssertNil(ScheduleNotificationSnapshot.acceptedChanges(in: state))
        state.records[0].digest = "synthetic-A"
        state.changeAnalysis?.version = ChangeAnalysis.parserVersion - 1
        XCTAssertNil(ScheduleNotificationSnapshot.acceptedChanges(in: state))
    }
}
