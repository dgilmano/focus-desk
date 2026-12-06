import FocusDeskCore
import SwiftData
import XCTest
@testable import FocusDesk

@MainActor
final class ManualTaskTimeTests: XCTestCase {
    func testEditingOneTaskAndDayPreservesOtherDaysAndLiveTimer() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let store = ActivityStore(container: container, observeLifecycle: false)
        let task = UUID(), other = UUID()
        let noon = try Date.ISO8601FormatStyle().parse("2026-11-23T22:00:00Z")
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/Istanbul"))
        let day = ManualTaskTime.dayKey(for: noon, timeZone: zone)
        let yesterday = ManualTaskTime.dayKey(for: noon.addingTimeInterval(-86400), timeZone: zone)
        XCTAssertEqual(day, "2026-11-24")
        XCTAssertTrue(store.setManualMinutes(10, for: task, day: yesterday))
        XCTAssertTrue(store.setManualMinutes(20, for: other, day: day))
        XCTAssertTrue(store.intervals.isEmpty)
        XCTAssertTrue(store.trackingSessions.isEmpty)
        XCTAssertTrue(store.startTask(task, title: "Test", categoryID: store.categories[0].id, at: noon))
        let now = noon.addingTimeInterval(15 * 60)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        for minutes in [25, 10, 0, 25] {
            XCTAssertTrue(store.setManualMinutes(minutes, for: task, day: day))
            XCTAssertEqual(store.manualMinutesByDay[day]?[task] ?? 0, minutes)
            XCTAssertEqual(store.taskDurationsToday(at: now, calendar: calendar)[task], 900)
            XCTAssertEqual(store.activeInterval?.taskID, task)
        }
        XCTAssertEqual(store.intervals.count, 1)
        XCTAssertTrue(store.stopTracking(at: now))
        let reopened = ActivityStore(container: container, observeLifecycle: false)
        XCTAssertEqual(reopened.manualMinutesByDay, [day: [task: 25, other: 20], yesterday: [task: 10]])
    }

    func testSaveFailurePreservesLastCommittedEstimateAndAllowsRetry() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        var fail = false
        let store = ActivityStore(container: container, observeLifecycle: false, saveChanges: { context in
            if fail { throw BackupError.invalid("Simulated disk failure") }
            try context.save()
        })
        let task = UUID(), day = "2026-11-24"
        fail = true
        XCTAssertFalse(store.setManualMinutes(5, for: task, day: day))
        XCTAssertTrue(store.manualMinutesByDay.isEmpty)
        fail = false
        XCTAssertTrue(store.setManualMinutes(25, for: task, day: day))
        fail = true
        for minutes in [60, 0] {
            XCTAssertFalse(store.setManualMinutes(minutes, for: task, day: day))
            XCTAssertEqual(store.manualMinutesByDay[day]?[task], 25)
            XCTAssertEqual(try WorkspaceBackup.capture(from: ModelContext(container)).manualTaskTimes?.first?.minutes, 25)
        }
        fail = false
        XCTAssertTrue(store.setManualMinutes(0, for: task, day: day))
        XCTAssertEqual(try WorkspaceBackup.capture(from: ModelContext(container)).manualTaskTimes, [])
    }

    func testBackupRoundTripReplacementValidationAndLegacyRestore() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = WorkspaceSession(container: container, backupDirectory: directory, observeLifecycle: false)
        let task = UUID(), day = "2026-11-24"
        XCTAssertTrue(session.activity.setManualMinutes(10, for: task, day: day))
        _ = try session.exportSnapshot()
        XCTAssertTrue(session.activity.setManualMinutes(25, for: task, day: day))
        let exported = try WorkspaceBackup.decode(session.exportSnapshot().encoded())
        let record = try XCTUnwrap(exported.manualTaskTimes?.first)
        XCTAssertEqual(record, .init(taskID: task, day: day, minutes: 25))
        for (date, minutes) in [("2026-02-30", 10), (day, 0), (day, -5), (day, 1441)] {
            var invalid = exported
            invalid.manualTaskTimes = [.init(taskID: task, day: date, minutes: minutes)]
            XCTAssertThrowsError(try session.restore(invalid))
        }
        for minutes in [6, 65] {
            var previousFormat = exported
            previousFormat.version = 6
            previousFormat.manualTaskTimes = [.init(taskID: task, day: day, minutes: minutes)]
            XCTAssertThrowsError(try previousFormat.validated())
        }
        var duplicates = exported
        duplicates.manualTaskTimes = [record, record]
        XCTAssertThrowsError(try session.restore(duplicates))
        XCTAssertTrue(session.activity.setManualMinutes(45, for: task, day: day))
        XCTAssertTrue(session.activity.setManualMinutes(60, for: UUID(), day: day))
        try session.restore(exported)
        XCTAssertEqual(session.activity.manualMinutesByDay, [day: [task: 25]])
        XCTAssertEqual(try session.exportSnapshot().manualTaskTimes, [record])
        var legacy = exported
        legacy.version = 4
        legacy.manualTaskTimes = nil
        try session.restore(WorkspaceBackup.decode(legacy.encoded()))
        XCTAssertTrue(session.activity.manualMinutesByDay.isEmpty)
    }
    func testFiveMinuteTicksCombineTimerWithManualTimeAndResetEachDay() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let taskStore = TaskStore(context: container.mainContext)
        let activity = ActivityStore(container: container, observeLifecycle: false)
        let task = FocusTask(title: "Practice", sortOrder: 0)
        XCTAssertTrue(taskStore.create(task))
        XCTAssertTrue(taskStore.setDailyGoal(125, for: task))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let now = start.addingTimeInterval(17 * 60 + 34)
        let day = ManualTaskTime.dayKey(for: now)
        XCTAssertTrue(activity.startTask(task.id, title: task.title, categoryID: activity.categories[0].id, at: start))
        XCTAssertTrue(activity.stopTracking(at: now))
        func progress(_ date: Date) -> TaskDailyProgress {
            TaskDailyProgress(goal: task.dailyGoalMinutes, timer: activity.taskDurationsToday(at: date)[task.id] ?? 0,
                              manualMinutes: activity.manualMinutesByDay[ManualTaskTime.dayKey(for: date)]?[task.id] ?? 0)
        }
        for tick in stride(from: 20, through: 125, by: 5) {
            XCTAssertTrue(activity.setManualMinutes(progress(now).manualMinutes(forSliderMinutes: Double(tick)), for: task.id, day: day))
            XCTAssertEqual(Int(progress(now).seconds / 60), tick)
            XCTAssertEqual(progress(now).isDone, tick == 125)
        }
        XCTAssertEqual(activity.taskDurationsToday(at: now)[task.id], 17 * 60 + 34)
        XCTAssertEqual(progress(now).manualMinutes(forSliderMinutes: 0), 0)
        XCTAssertNil(task.completedAt)
        XCTAssertTrue(task.entries.isEmpty)
        XCTAssertTrue(taskStore.setDailyGoal(60, for: task))
        XCTAssertEqual(Int(progress(now).seconds / 60), 125)
        XCTAssertEqual(progress(now).sliderMinutes, 60)
        let tomorrow = progress(now.addingTimeInterval(86400))
        XCTAssertEqual(tomorrow.goal, 60)
        XCTAssertEqual(tomorrow.seconds, 0)
        XCTAssertFalse(tomorrow.isDone)
    }

    func testGoalValidationSaveFailureBackupRestoreAndUndo() throws {
        let c = try PersistenceController.makeModelContainer(inMemory: true)
        let context = c.mainContext
        var fail = false
        let store = TaskStore(context: context, persist: { if fail { throw CocoaError(.fileWriteOutOfSpace) }; try $0.save() })
        let a = FocusTask(title: "Study", sortOrder: 0), b = FocusTask(title: "Work", sortOrder: 1)
        XCTAssertTrue(store.create(a)); XCTAssertTrue(store.create(b))
        XCTAssertTrue(store.setDailyGoal(5, for: a)); XCTAssertTrue(store.setDailyGoal(180, for: b))
        for invalid in [-5, 7, 1445] { XCTAssertFalse(store.setDailyGoal(invalid, for: b)) }
        fail = true
        XCTAssertFalse(store.setDailyGoal(185, for: b))
        XCTAssertEqual(b.dailyGoalMinutes, 180)
        fail = false
        let backup = try WorkspaceBackup.decode(WorkspaceBackup.capture(from: ModelContext(c)).encoded())
        XCTAssertEqual(backup.tasks.first { $0.id == b.id }?.dailyGoalMinutes, 180)
        XCTAssertTrue(store.setDailyGoal(1440, for: a))
        try backup.apply(to: context)
        try context.save()
        XCTAssertEqual(a.dailyGoalMinutes, 5)
        XCTAssertTrue(store.delete(b))
        XCTAssertTrue(store.undoDeletion())
        XCTAssertEqual(try context.fetch(FetchDescriptor<FocusTask>()).first { $0.id == b.id }?.dailyGoalMinutes, 180)
        var invalid = backup
        invalid.tasks[0].dailyGoalMinutes = 6
        XCTAssertThrowsError(try invalid.validated())
    }

    func testNoGoalSurvivesBackupAndFailedSaveWithoutChangingTimeOrLegacyDefaults() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        var fail = false
        let tasks = TaskStore(context: container.mainContext, persist: {
            if fail { throw CocoaError(.fileWriteOutOfSpace) }
            try $0.save()
        })
        let activity = ActivityStore(container: container, observeLifecycle: false)
        let task = FocusTask(title: "Open-ended research", sortOrder: 0)
        XCTAssertTrue(tasks.create(task))
        XCTAssertNil(task.dailyGoalMinutes)
        XCTAssertEqual(TaskDailyProgress(goal: task.dailyGoalMinutes, timer: 0, manualMinutes: 0).goal, 60)

        fail = true
        XCTAssertFalse(tasks.setDailyGoal(TaskDailyProgress.noGoal, for: task))
        XCTAssertNil(task.dailyGoalMinutes)
        fail = false
        XCTAssertTrue(tasks.setDailyGoal(TaskDailyProgress.noGoal, for: task))

        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: Date()))
        let start = Calendar.current.startOfDay(for: yesterday).addingTimeInterval(9 * 3600)
        let now = start.addingTimeInterval(35 * 60)
        let day = ManualTaskTime.dayKey(for: now)
        XCTAssertTrue(activity.startTask(task.id, title: task.title, categoryID: activity.categories[0].id, at: start))
        XCTAssertTrue(activity.setManualMinutes(25, for: task.id, day: day))
        let progress = TaskDailyProgress(goal: task.dailyGoalMinutes,
            timer: activity.taskDurationsToday(at: now)[task.id] ?? 0,
            manualMinutes: activity.manualMinutesByDay[day]?[task.id] ?? 0)
        XCTAssertEqual(progress.seconds, 3600)
        XCTAssertFalse(progress.isDone)
        XCTAssertNil(task.completedAt)
        XCTAssertTrue(task.entries.isEmpty)
        XCTAssertEqual(activity.activeInterval?.taskID, task.id)
        XCTAssertTrue(activity.stopTracking(at: now))

        let backup = try WorkspaceBackup.decode(WorkspaceBackup.capture(from: ModelContext(container)).encoded())
        XCTAssertEqual(backup.version, 11)
        XCTAssertEqual(backup.tasks.first?.dailyGoalMinutes, TaskDailyProgress.noGoal)
        let restored = try PersistenceController.makeModelContainer(inMemory: true)
        try backup.apply(to: restored.mainContext)
        try restored.mainContext.save()
        let restoredTask = try XCTUnwrap(restored.mainContext.fetch(FetchDescriptor<FocusTask>()).first)
        XCTAssertEqual(restoredTask.dailyGoalMinutes, TaskDailyProgress.noGoal)
        let restoredActivity = ActivityStore(container: restored, observeLifecycle: false)
        XCTAssertEqual(restoredActivity.manualMinutesByDay[day]?[task.id], 25)
        XCTAssertEqual(restoredActivity.taskDurationsToday(at: now)[task.id], 35 * 60)

        for version in 7...10 {
            var older = backup
            older.version = version
            XCTAssertThrowsError(try older.validated())
            older.tasks[0].dailyGoalMinutes = nil
            XCTAssertNoThrow(try older.validated())
            XCTAssertEqual(TaskDailyProgress(goal: older.tasks[0].dailyGoalMinutes, timer: 0, manualMinutes: 0).goal, 60)
        }

        fail = true
        XCTAssertFalse(tasks.setDailyGoal(60, for: task))
        XCTAssertEqual(task.dailyGoalMinutes, TaskDailyProgress.noGoal)
        fail = false
        XCTAssertTrue(tasks.setDailyGoal(60, for: task))
        XCTAssertEqual(task.dailyGoalMinutes, 60)
        XCTAssertEqual(activity.manualMinutesByDay[day]?[task.id], 25)
        XCTAssertEqual(activity.taskDurationsToday(at: now)[task.id], 35 * 60)
    }

}
