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
        let deadline = ProcessInfo.processInfo.systemUptime + 120
        do {
            while ProcessInfo.processInfo.systemUptime < deadline {
                try ticket.check()
                ticket.progress()  // The app itself gives up after 60 s without progress.
                Thread.sleep(forTimeInterval: 0.05)
            }
        } catch {
            // Simulate a provider whose worker takes time to return after the
            // app has cancelled it. No source or result is written while held.
            // The check creates this file once it has seen the waiting state: on a loaded runner each
            // screen query took about 6 s, and a fixed time was missed (2026-12-22, iOS 26).
            let release = ProcessInfo.processInfo.environment["TKPK_FILE_RELEASE"]
            let end = ProcessInfo.processInfo.systemUptime + 120
            while ProcessInfo.processInfo.systemUptime < end,
                  release.map({ !FileManager.default.fileExists(atPath: $0) }) ?? true {
                Thread.sleep(forTimeInterval: 0.1)
            }
            // Removing the file tells the check that it was seen; after the time limit it stays.
            if ProcessInfo.processInfo.systemUptime < end, let release { try? FileManager.default.removeItem(atPath: release) }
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
