import FocusDeskCore
import XCTest

final class TaskDailyProgressTests: XCTestCase {
    func testNoGoalKeepsTimerAndManualTimeWithoutCompletingTheDay() {
        let progress = TaskDailyProgress(goal: TaskDailyProgress.noGoal, timer: 3600.5, manualMinutes: 60)
        XCTAssertFalse(progress.hasGoal)
        XCTAssertFalse(progress.isDone)
        XCTAssertNil(progress.fraction)
        XCTAssertEqual(progress.seconds, 7200.5)
        XCTAssertEqual(progress.sliderMinutes, 120 + 0.5 / 60, accuracy: 0.001)
        XCTAssertEqual(progress.sliderMaximumMinutes, 1440)
        // Editing a total still changes only the manual part, including with the goal disabled.
        XCTAssertEqual(progress.manualMinutes(forSliderMinutes: 90), 30)
        XCTAssertEqual(progress.manualMinutes(forSliderMinutes: 30), 0)
    }

    func testLegacyDefaultAndReachedGoalPreserveTimeAboveTheTarget() {
        let legacy = TaskDailyProgress(goal: nil, timer: 35 * 60, manualMinutes: 25)
        XCTAssertEqual(legacy.goal, 60)
        XCTAssertTrue(legacy.hasGoal)
        XCTAssertTrue(legacy.isDone)
        XCTAssertEqual(legacy.fraction, 1)
        let exceeded = TaskDailyProgress(goal: 60, timer: 75 * 60, manualMinutes: 20)
        XCTAssertEqual(exceeded.seconds, 95 * 60)
        XCTAssertEqual(exceeded.fraction, 1)
        XCTAssertEqual(exceeded.sliderMinutes, 60)
    }
}
