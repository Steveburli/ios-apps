import XCTest
@testable import DoThisNowKit

/// A file that won't open is never saved over.
final class SaveFileTests: XCTestCase {
    private var folder: URL!
    private var url: URL { folder.appendingPathComponent("planner.json") }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func planner(_ titles: String...) -> PlannerState {
        var state = PlannerState()
        state.tasks = titles.map { makeTask($0) }
        return state
    }

    private func titles(_ outcome: SaveFile<PlannerState>.Outcome) -> [String]? {
        switch outcome {
        case .loaded(let state), .restored(let state): return state.tasks.map(\.title)
        default: return nil
        }
    }

    func testAFirstLaunchStartsEmptyAndCanSave() throws {
        var file = SaveFile<PlannerState>(url: url)
        guard case .empty = file.load(giveUp: false) else { return XCTFail("expected empty") }
        try file.save(planner("Dishes"))
        var again = SaveFile<PlannerState>(url: url)
        let outcome = again.load(giveUp: false)
        guard case .loaded = outcome else { return XCTFail("expected loaded") }
        XCTAssertEqual(titles(outcome), ["Dishes"])
    }

    func testADamagedFileIsKeptAndTheBackupIsUsed() throws {
        var file = SaveFile<PlannerState>(url: url)
        _ = file.load(giveUp: false)
        try file.save(planner("Dishes", "Laundry"))
        let damaged = Data("{\"tasks\": [{\"id\":".utf8)
        try damaged.write(to: url)

        var again = SaveFile<PlannerState>(url: url)
        let outcome = again.load(giveUp: false)
        guard case .restored = outcome else { return XCTFail("expected the backup") }
        XCTAssertEqual(titles(outcome), ["Dishes", "Laundry"])
        XCTAssertEqual(again.keptAside.count, 1)

        // Saving afterwards leaves the damaged file as it was.
        try again.save(planner("New"))
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(again.keptAside.first)), damaged)
    }

    func testADamagedFileWithNoBackupIsKept() throws {
        let damaged = Data("not json".utf8)
        try damaged.write(to: url)
        var file = SaveFile<PlannerState>(url: url)
        guard case .damaged = file.load(giveUp: false) else { return XCTFail("expected damaged") }
        try file.save(PlannerState())
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(file.keptAside.first)), damaged)
    }

    func testADamagedBackupIsKeptToo() throws {
        try Data("bad".utf8).write(to: url)
        var file = SaveFile<PlannerState>(url: url)
        try Data("also bad".utf8).write(to: file.backupURL)
        guard case .damaged = file.load(giveUp: false) else { return XCTFail("expected damaged") }
        XCTAssertEqual(file.keptAside.count, 2)
    }

    /// A folder in the file's place can't be read as a file, like a locked iPhone's.
    func testAFileThatCannotBeReadIsLeftAloneUntilLater() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var file = SaveFile<PlannerState>(url: url)
        guard case .unavailable = file.load(giveUp: false) else { return XCTFail("expected unavailable") }
        XCTAssertFalse(file.canSave)
        XCTAssertThrowsError(try file.save(PlannerState()))
        XCTAssertTrue(file.keptAside.isEmpty)

        // It can be read later.
        try FileManager.default.removeItem(at: url)
        try JSONEncoder().encode(planner("Dishes")).write(to: url)
        XCTAssertEqual(titles(file.load(giveUp: false)), ["Dishes"])
        XCTAssertTrue(file.canSave)
    }

    func testGivingUpOnAnUnreadableFileKeepsIt() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var file = SaveFile<PlannerState>(url: url)
        guard case .damaged = file.load(giveUp: true) else { return XCTFail("expected damaged") }
        XCTAssertEqual(file.keptAside.count, 1)
        XCTAssertTrue(file.canSave)
    }

    func testAMissingFileComesBackFromTheBackup() throws {
        var file = SaveFile<PlannerState>(url: url)
        _ = file.load(giveUp: false)
        try file.save(planner("Dishes"))
        try FileManager.default.removeItem(at: url)
        var again = SaveFile<PlannerState>(url: url)
        let outcome = again.load(giveUp: false)
        guard case .restored = outcome else { return XCTFail("expected the backup") }
        XCTAssertEqual(titles(outcome), ["Dishes"])
    }

    func testTheBackupIsRefreshedEveryTenMinutes() throws {
        var file = SaveFile<PlannerState>(url: url)
        let start = wednesday10am
        _ = file.load(giveUp: false, now: start)
        try file.save(planner("One"), now: start)
        try file.save(planner("Two"), now: start.addingTimeInterval(60))
        func backup() throws -> [String] {
            try JSONDecoder().decode(PlannerState.self, from: Data(contentsOf: file.backupURL)).tasks.map(\.title)
        }
        XCTAssertEqual(try backup(), ["One"])
        try file.save(planner("Three"), now: start.addingTimeInterval(601))
        XCTAssertEqual(try backup(), ["Three"])
    }

    func testEraseEverythingLeavesNoCopies() throws {
        try Data("bad".utf8).write(to: url)
        var file = SaveFile<PlannerState>(url: url)
        _ = file.load(giveUp: false)
        try file.save(planner("Secret"))
        file.deleteCopies()
        try file.save(PlannerState())
        XCTAssertTrue(file.keptAside.isEmpty)
        let backup = try JSONDecoder().decode(PlannerState.self, from: Data(contentsOf: file.backupURL))
        XCTAssertTrue(backup.tasks.isEmpty)
    }
}
