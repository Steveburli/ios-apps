import XCTest
@testable import LittlesKit

final class FamilyStoreTests: XCTestCase {
    private var folder: URL!
    private var store: FamilyStore!
    private let start = Date(timeIntervalSince1970: 1_766_577_600)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("FamilyStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        store = FamilyStore(folder: folder)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func day(_ offset: Int) -> Date {
        Dates.calendar.date(byAdding: .day, value: offset, to: start)!
    }

    private func family(_ name: String) -> FamilyState {
        FamilyState(kids: [Kid(id: "a", name: name, birthday: "2025-01-01", color: 0)], onboarded: true)
    }

    private func damage() throws -> Data {
        let whole = try Data(contentsOf: store.fileURL)
        let cut = whole.prefix(whole.count / 2)
        try cut.write(to: store.fileURL)
        return Data(cut)
    }

    func testNothingSavedIsAFirstLaunch() {
        guard case .firstLaunch = store.load(now: start) else { return XCTFail("expected a first launch") }
    }

    func testSavedFamilyLoads() throws {
        try store.save(family("One"), now: start)
        guard case .ready(let state) = store.load(now: start) else { return XCTFail("expected the saved family") }
        XCTAssertEqual(state.kids.map(\.name), ["One"])
        XCTAssertTrue(store.damagedFiles.isEmpty)
    }

    func testDamagedFileIsSetAsideAndTheNewestCopyComesBack() throws {
        try store.save(family("One"), now: day(0))
        try store.save(family("Two"), now: day(1))
        try store.save(family("Three"), now: day(2))
        let cut = try damage()

        guard case .restored(let state, let restoredDay) = store.load(now: day(2)) else { return XCTFail("expected a daily copy") }
        XCTAssertEqual(state.kids.map(\.name), ["Two"])
        XCTAssertEqual(restoredDay, Dates.key(day(2)))
        XCTAssertEqual(store.damagedFiles.count, 1)
        XCTAssertEqual(try Data(contentsOf: store.damagedFiles[0]), cut)

        // Saving afterwards leaves the damaged file alone, and the next launch is normal.
        try store.save(family("Four"), now: day(2))
        XCTAssertEqual(try Data(contentsOf: store.damagedFiles[0]), cut)
        guard case .ready(let next) = store.load(now: day(2)) else { return XCTFail("expected the saved family") }
        XCTAssertEqual(next.kids.map(\.name), ["Four"])
    }

    func testDamagedCopyIsSkipped() throws {
        try store.save(family("One"), now: day(0))
        try store.save(family("Two"), now: day(1))
        try store.save(family("Three"), now: day(2))
        _ = try damage()
        try Data("{".utf8).write(to: store.backupsFolder.appendingPathComponent("family-\(Dates.key(day(2))).json"))

        guard case .restored(let state, let restoredDay) = store.load(now: day(2)) else { return XCTFail("expected an older copy") }
        XCTAssertEqual(state.kids.map(\.name), ["One"])
        XCTAssertEqual(restoredDay, Dates.key(day(1)))
    }

    func testDamagedFileWithNoCopyStartsOverButIsKept() throws {
        try store.save(family("One"), now: start)
        let cut = try damage()
        guard case .startedOver = store.load(now: start) else { return XCTFail("expected to start over") }
        try store.save(family("New"), now: start)
        XCTAssertEqual(store.damagedFiles.count, 1)
        XCTAssertEqual(try Data(contentsOf: store.damagedFiles[0]), cut)
    }

    func testMissingFileComesBackFromACopy() throws {
        try store.save(family("One"), now: day(0))
        _ = store.load(now: day(1))
        try FileManager.default.removeItem(at: store.fileURL)
        guard case .restored(let state, _) = store.load(now: day(1)) else { return XCTFail("expected a daily copy") }
        XCTAssertEqual(state.kids.map(\.name), ["One"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    /// A file that is there but won't open must be left exactly where it is.
    func testFileThatWontOpenIsLeftAlone() throws {
        try FileManager.default.createDirectory(at: store.fileURL, withIntermediateDirectories: true)
        guard case .locked = store.load(now: start) else { return XCTFail("expected locked") }
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL.path))
        XCTAssertTrue(store.damagedFiles.isEmpty)
    }

    func testKeepsSevenDailyCopies() throws {
        for offset in 0..<12 { try store.save(family("Day \(offset)"), now: day(offset)) }
        XCTAssertEqual(store.backupDays, (5..<12).map { Dates.key(day($0)) })
    }

    func testOneCopyADayFromBeforeTheFirstSave() throws {
        try store.save(family("Yesterday"), now: day(0))
        try store.save(family("Morning"), now: day(1))
        try store.save(family("Evening"), now: day(1))
        let copy = try Data(contentsOf: store.backupsFolder.appendingPathComponent("family-\(Dates.key(day(1))).json"))
        XCTAssertEqual(try JSONDecoder().decode(FamilyState.self, from: copy).kids.map(\.name), ["Yesterday"])
    }
}
