import SwiftData
import XCTest
@testable import FocusDesk

@MainActor
final class DeskBoardTests: XCTestCase {
    func testMovesAndFilteredSortPreserveOtherViewsAndCompletion() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        let store = TaskStore(context: context)
        let a = try XCTUnwrap(store.createBoardTask(named: " A ", project: "Work", lane: .inProgress))
        let b = try XCTUnwrap(store.createBoardTask(named: "B", project: nil, lane: .todo))
        let c = try XCTUnwrap(store.createBoardTask(named: "C", project: nil, lane: .inProgress))
        let d = try XCTUnwrap(store.createBoardTask(named: "D", project: nil, lane: .inProgress))
        let all = [a, b, c, d]
        XCTAssertEqual(a.title, "A")
        XCTAssertEqual(a.projectName, "Work")
        XCTAssertTrue(store.moveBoardTask(b, to: .inProgress, before: c))
        XCTAssertEqual(DeskBoardLane.inProgress.orderedTasks(in: all).map(\.title), ["A", "B", "C", "D"])
        XCTAssertTrue(store.orderBoardTasks([d, b], in: .inProgress))
        XCTAssertEqual(DeskBoardLane.inProgress.orderedTasks(in: all).map(\.title), ["A", "D", "C", "B"])
        XCTAssertEqual(all.map(\.sortOrder), [0, 1, 2, 3])
        XCTAssertFalse(store.moveBoardTask(b, to: .todo, before: c))
        XCTAssertFalse(store.orderBoardTasks([c, c], in: .inProgress))
        XCTAssertTrue(store.setCompleted(c, true))
        XCTAssertEqual(DeskBoardLane.inProgress.orderedTasks(in: all).map(\.title), ["A", "D", "B"])
        XCTAssertFalse(store.moveBoardTask(c, to: .inReview))
        XCTAssertTrue(store.setCompleted(c, false))
        XCTAssertTrue(store.moveBoardTask(d, to: .inReview))

        let saved = try ModelContext(container).fetch(FetchDescriptor<FocusTask>())
        XCTAssertEqual(DeskBoardLane.inProgress.orderedTasks(in: saved).map(\.title), ["A", "C", "B"])
        XCTAssertEqual(DeskBoardLane.inReview.orderedTasks(in: saved).map(\.title), ["D"])
    }

    func testFailedMoveAndCreateRestoreLiveAndPersistedState() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        let store = TaskStore(context: context)
        let a = try XCTUnwrap(store.createBoardTask(named: "A", project: nil, lane: .todo))
        let b = try XCTUnwrap(store.createBoardTask(named: "B", project: nil, lane: .inReview))
        let failing = TaskStore(context: context, persist: { _ in throw CocoaError(.fileWriteOutOfSpace) })
        XCTAssertFalse(failing.moveBoardTask(a, to: .inReview, before: b))
        XCTAssertEqual(a.boardLane, .todo)
        XCTAssertNil(a.boardOrder)
        XCTAssertNil(b.boardOrder)
        XCTAssertNil(failing.createBoardTask(named: "C", project: "New project", lane: .inProgress))
        let snapshot = try WorkspaceBackup.capture(from: ModelContext(container)).validated()
        XCTAssertEqual(snapshot.tasks.count, 2)
        XCTAssertTrue(snapshot.tasks.allSatisfy { $0.boardOrder == nil })
        XCTAssertEqual(snapshot.projects, [])
        XCTAssertTrue(store.moveBoardTask(a, to: .inReview, before: b))
        XCTAssertEqual(DeskBoardLane.inReview.orderedTasks(in: [b, a]).map(\.title), ["A", "B"])
    }

    func testBackupUndoAndImportOfPreviousFormat() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        let store = TaskStore(context: context)
        let task = try XCTUnwrap(store.createBoardTask(named: "A", project: nil, lane: .inReview))
        XCTAssertTrue(store.moveBoardTask(task, to: .inProgress))
        let backup = try WorkspaceBackup.decode(WorkspaceBackup.capture(from: context).encoded())
        XCTAssertEqual(backup.tasks.first?.boardOrder, 0)
        XCTAssertTrue(store.delete(task))
        XCTAssertTrue(store.undoDeletion())
        let restored = try XCTUnwrap(context.fetch(FetchDescriptor<FocusTask>()).first)
        XCTAssertEqual(restored.boardLane, .inProgress)
        XCTAssertEqual(restored.boardOrder, 0)

        var legacy = backup
        legacy.version = 7
        XCTAssertThrowsError(try legacy.validated())
        legacy.tasks[0].boardLaneRaw = nil
        legacy.tasks[0].boardOrder = nil
        try legacy.apply(to: context)
        XCTAssertEqual(restored.boardLane, .todo)
        XCTAssertNil(restored.boardOrder)
        try backup.apply(to: context)
        XCTAssertEqual(restored.boardLane, .inProgress)
        XCTAssertEqual(restored.boardOrder, 0)

        var invalid = backup
        invalid.tasks[0].boardLaneRaw = "unknown"
        XCTAssertThrowsError(try invalid.validated())
        invalid = backup
        invalid.tasks[0].boardOrder = -1
        XCTAssertThrowsError(try invalid.validated())
    }
}
