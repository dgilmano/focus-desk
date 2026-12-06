import XCTest
import FocusDeskCore

final class TaskEstimateTests: XCTestCase {
    func testUnitsAndInvalidInputs() {
        for (text, minutes) in [("20m", 20), (" 1H ", 60), ("1d", 1440), ("1h 15m", 75), ("2d3h", 3060)] {
            XCTAssertEqual(TaskEstimate.minutes(from: text), minutes)
            XCTAssertEqual(TaskEstimate.minutes(from: TaskEstimate.label(for: minutes)), minutes)
        }
        for text in ["", "0m", "-5m", "1h?", "1", "d", "2weeks", "\(Int.max)d", "\(Int.max)m 1m"] {
            XCTAssertNil(TaskEstimate.minutes(from: text))
        }
    }

    func testProgressCountsOnlyRecordedSessionsAcrossDaysAndCapsTheBar() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let tomorrow = start.addingTimeInterval(86400)
        var time = TaskRecordedTime()
        time.include(start: start, end: start.addingTimeInterval(600))
        XCTAssertEqual(time.seconds(at: tomorrow), 600)
        time.include(start: tomorrow, end: nil)
        XCTAssertEqual(time.firstStart, start)
        let now = tomorrow.addingTimeInterval(240)
        XCTAssertEqual(time.seconds(at: now), 840)
        XCTAssertEqual(time.fraction(at: now, estimateMinutes: 20), 0.7)
        XCTAssertNil(time.fraction(at: now, estimateMinutes: nil))
        XCTAssertEqual(time.fraction(at: tomorrow.addingTimeInterval(3600), estimateMinutes: 20), 1)
    }
}
