import FocusDeskCore
import SwiftData
import XCTest
@testable import FocusDesk

@MainActor
final class StepDependencyTests: XCTestCase {
    func testChainAcrossSubtaskDuplicateLabelsCompletionAndJournalReturn() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        let store = TaskStore(context: context)
        let parent = FocusTask(title: "Prepare", sortOrder: 0, nextStep: "Check\nCheck")
        let child = FocusTask(title: "Deploy", sortOrder: 1, nextStep: "Ship\nVerify")
        XCTAssertTrue(store.create(parent))
        XCTAssertTrue(store.create(child, under: parent.id))
        let prerequisite = StepRow(task: parent.id, index: 1)
        let ship = StepRow(task: child.id, index: 0)
        let verify = StepRow(task: child.id, index: 1)
        func link(_ row: StepRow, _ target: StepRow) throws {
            try store.linkStep(row, from: (row.task == parent.id ? parent : child).nextStep!,
                               to: target, targetSource: (target.task == parent.id ? parent : child).nextStep)
        }
        try link(ship, prerequisite)
        try link(verify, ship)
        XCTAssertThrowsError(try link(prerequisite, verify))
        XCTAssertThrowsError(try link(ship, ship))
        XCTAssertThrowsError(try store.linkStep(ship, from: "old", to: prerequisite, targetSource: parent.nextStep))
        XCTAssertFalse(store.completeNextStep(0, in: child, from: child.nextStep!))
        XCTAssertTrue(store.setCompleted(parent, true))
        XCTAssertFalse(store.completeNextStep(0, in: child, from: child.nextStep!))
        XCTAssertTrue(store.setCompleted(parent, false))
        XCTAssertThrowsError(try store.editStepText("[x] Ship\nVerify", in: child))
        XCTAssertEqual(child.nextStep, "Ship\nVerify")
        XCTAssertTrue(store.completeNextStep(0, in: parent, from: parent.nextStep!))
        XCTAssertFalse(store.completeNextStep(0, in: child, from: child.nextStep!))
        try store.renameNextStep(0, in: parent.id, from: parent.nextStep!, to: "Inspect")
        XCTAssertEqual(StepDependencies([parent, child]).blocker(of: ship), "Inspect")
        XCTAssertTrue(store.completeNextStep(0, in: parent, from: parent.nextStep!))
        XCTAssertFalse(store.completeNextStep(1, in: child, from: child.nextStep!))
        let done = try XCTUnwrap(parent.entries.first { $0.note == "Done: Inspect" })
        XCTAssertTrue(store.moveJournalEntryToNextStep(done.id, in: parent))
        XCTAssertFalse(store.completeNextStep(0, in: child, from: child.nextStep!))
        XCTAssertTrue(store.completeNextStep(0, in: parent, from: parent.nextStep!))
        XCTAssertTrue(store.completeNextStep(0, in: child, from: child.nextStep!))
        XCTAssertTrue(store.completeNextStep(0, in: child, from: child.nextStep!))
        XCTAssertEqual(Set(child.entries.map(\.note)), ["Done: Ship", "Done: Verify"])
    }

    func testPersistenceBackupReorderRetargetAndDeletionUndo() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("steps.store")
        let (aID, bID) = try { () -> (UUID, UUID) in
            let c = try PersistenceController.makeModelContainer(at: url)
            let store = TaskStore(context: c.mainContext)
            let a = FocusTask(title: "One", sortOrder: 0, nextStep: "One\nTwo\nThree")
            let b = FocusTask(title: "Two", sortOrder: 1, nextStep: "Final")
            XCTAssertTrue(store.create(a)); XCTAssertTrue(store.create(b))
            let final = StepRow(task: b.id, index: 0)
            try store.linkStep(final, from: "Final", to: StepRow(task: a.id, index: 0), targetSource: a.nextStep)
            try store.linkStep(final, from: "Final", to: StepRow(task: a.id, index: 1), targetSource: a.nextStep)
            try store.editStepText("Three\nOne\nTwo", in: a)
            XCTAssertTrue(store.save())
            return (a.id, b.id)
        }()
        let c = try PersistenceController.makeModelContainer(at: url)
        let source = try WorkspaceBackup.capture(from: c.mainContext)
        let backup = try WorkspaceBackup.decode(source.encoded())
        let restored = try PersistenceController.makeModelContainer(inMemory: true)
        let context = restored.mainContext
        try backup.apply(to: context)
        try context.save()
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let a = try XCTUnwrap(tasks.first { $0.id == aID })
        let b = try XCTUnwrap(tasks.first { $0.id == bID })
        let final = StepRow(task: bID, index: 0)
        let store = TaskStore(context: context)
        XCTAssertEqual(StepDependencies(tasks).predecessor(of: final)?.row, StepRow(task: aID, index: 2))
        XCTAssertTrue(store.delete(a))
        XCTAssertNil(StepDependencies(try context.fetch(FetchDescriptor<FocusTask>())).blocker(of: final))
        XCTAssertTrue(store.undoDeletion())
        XCTAssertFalse(store.completeNextStep(0, in: b, from: "Final"))
        try store.linkStep(final, from: "Final", to: nil)
        XCTAssertTrue(store.completeNextStep(0, in: b, from: "Final"))
        var invalid = backup
        let index = try XCTUnwrap(invalid.tasks.firstIndex { $0.id == bID })
        let id = try XCTUnwrap(invalid.tasks[index].stepRecords?.first?.id)
        invalid.tasks[index].stepRecords?[0].predecessor = id
        XCTAssertThrowsError(try invalid.validated())
    }

    func testFailedLinkAndCompletionRestoreVisibleAndStoredRecords() throws {
        let c = try PersistenceController.makeModelContainer(inMemory: true)
        var fail = false
        let store = TaskStore(context: c.mainContext, persist: { context in
            if fail { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        })
        let a = FocusTask(title: "A", sortOrder: 0, nextStep: "First")
        let b = FocusTask(title: "B", sortOrder: 1, nextStep: "Second")
        XCTAssertTrue(store.create(a)); XCTAssertTrue(store.create(b))
        func attach() throws {
            try store.linkStep(StepRow(task: b.id, index: 0), from: "Second",
                               to: StepRow(task: a.id, index: 0), targetSource: "First")
        }
        fail = true
        XCTAssertThrowsError(try attach())
        XCTAssertNil(a.stepRecords); XCTAssertNil(b.stepRecords)
        fail = false
        try attach()
        let before = try WorkspaceBackup.capture(from: ModelContext(c))
        fail = true
        XCTAssertFalse(store.completeNextStep(0, in: a, from: "First"))
        XCTAssertTrue(a.entries.isEmpty)
        XCTAssertEqual(StepDependencies([a,b]).blocker(of: StepRow(task: b.id, index: 0)), "First")
        XCTAssertEqual(try WorkspaceBackup.capture(from: ModelContext(c)).tasks.sorted { $0.id < $1.id },
                       before.tasks.sorted { $0.id < $1.id })
    }
}
