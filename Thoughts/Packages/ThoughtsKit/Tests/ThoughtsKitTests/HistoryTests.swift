import XCTest
@testable import ThoughtsKit

final class HistoryTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testUndoAndRedo() {
        var history = History<String>()
        var value = "a"
        history.record(value, now: start); value = "ab"
        history.record(value, now: start.addingTimeInterval(10)); value = "abc"
        XCTAssertTrue(history.canUndo)
        value = history.undo(value)!
        XCTAssertEqual(value, "ab")
        value = history.undo(value)!
        XCTAssertEqual(value, "a")
        XCTAssertNil(history.undo(value))
        value = history.redo(value)!
        XCTAssertEqual(value, "ab")
        value = history.redo(value)!
        XCTAssertEqual(value, "abc")
        XCTAssertFalse(history.canRedo)
    }

    func testTypingJoinsIntoOneStep() {
        var history = History<String>()
        var value = ""
        for (i, letter) in "hello".enumerated() {
            history.record(value, key: "block", now: start.addingTimeInterval(Double(i) * 0.3))
            value.append(letter)
        }
        XCTAssertEqual(history.undoStack.count, 1)
        XCTAssertEqual(history.undo(value), "")
    }

    func testPauseOrNewKeyStartsNewStep() {
        var history = History<String>()
        history.record("", key: "a", now: start)
        history.record("x", key: "a", now: start.addingTimeInterval(5))
        history.record("xy", key: "b", now: start.addingTimeInterval(5.1))
        history.record("xyz", key: nil, now: start.addingTimeInterval(5.2))
        history.record("xyz!", key: nil, now: start.addingTimeInterval(5.3))
        XCTAssertEqual(history.undoStack, ["", "x", "xy", "xyz", "xyz!"])
    }

    func testNewChangeClearsRedoAndUndoBreaksTheGroup() {
        var history = History<String>()
        history.record("", key: "a", now: start)
        _ = history.undo("ab")
        XCTAssertTrue(history.canRedo)
        history.record("", key: "a", now: start.addingTimeInterval(0.1))
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.undoStack.count, 1, "After an undo, typing again is a new step")
    }

    func testLimit() {
        var history = History<Int>(limit: 3)
        for i in 0..<5 { history.record(i, now: start.addingTimeInterval(Double(i) * 10)) }
        XCTAssertEqual(history.undoStack, [2, 3, 4])
    }
}
