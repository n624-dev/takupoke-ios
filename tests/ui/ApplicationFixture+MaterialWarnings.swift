import Foundation

/// Holds only an isolated file operation explicitly started by the test.
enum SimulatorMaterialWarningFixture {
    static func removeOwnedRetentionObstruction(_ root: URL) throws {
        let file = root.appendingPathComponent("school-data-period.json")
        let token = file.appendingPathComponent("fixture-retention-obstruction")
        if (try? Data(contentsOf: token)) == Data("fictional".utf8) {
            try FileManager.default.removeItem(at: file)
        }
    }

    static func prepareRetention(_ root: URL, period: SchoolDataPeriod) throws {
        let arguments = ProcessInfo.processInfo.arguments
        let file = root.appendingPathComponent("school-data-period.json")
        let manager = FileManager.default
        if arguments.contains("--warning-retention-unreadable") {
            try manager.removeItem(at: file)
            try manager.createDirectory(at: file, withIntermediateDirectories: false)
            try Data("fictional".utf8).write(to: file.appendingPathComponent("fixture-retention-obstruction"))
        }
        if arguments.contains("--warning-retention-prior-period") {
            let lastYear = SchoolDate(year: period.schoolYear - 1, month: 4, day: 3)!
            try JSONEncoder().encode(SchoolDataPeriod(day: lastYear)).write(to: file, options: .atomic)
        }
    }

    static func beforeFileRead(_ ticket: FilePipeline.Ticket) throws {
        guard ProcessInfo.processInfo.arguments.contains("--warning-file-waiting") else { return }
        ticket.enter(.acquiring)
        let deadline = ProcessInfo.processInfo.systemUptime + 45
        do {
            while ProcessInfo.processInfo.systemUptime < deadline {
                try ticket.check()
                Thread.sleep(forTimeInterval: 0.05)
            }
        } catch {
            // Simulate a provider whose worker takes time to return after the
            // app has cancelled it. No source or result is written while held.
            // 30 s, not 12 s: on a loaded runner each screen query took about 6 s, and the
            // check missed the waiting state before its screenshot (2026-12-22, iOS 26).
            Thread.sleep(forTimeInterval: 30)
            throw error
        }
        throw MaterialError.providerReadFailed
    }

    static func checkFileWrite() throws {
        if ProcessInfo.processInfo.arguments.contains("--warning-file-save") {
            throw MaterialError.invalidState
        }
    }
}
