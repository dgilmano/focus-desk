import Foundation
import FocusDeskCore
import Observation
import SwiftData

@MainActor
@Observable
final class TaskStore {
    private(set) var errorMessage: String?
    private(set) var deletionMessage: String?
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let persist: (ModelContext) throws -> Void
    @ObservationIgnored private let didSave: () -> Void
    @ObservationIgnored private let beforeDeletion: () throws -> Void
    @ObservationIgnored private var deletions: [DeletedRecord] = []

    private enum DeletedRecord {
        case task(WorkspaceBackup.TaskRecord, [WorkspaceBackup.JournalRecord], children: [UUID])
        case entry(WorkspaceBackup.JournalRecord)
        case project(DeletedProject)
    }

    private struct DeletedProject {
        let projects: [(name: String, parent: String?)]
        let tasks: [WorkspaceBackup.TaskRecord]
        let entries: [WorkspaceBackup.JournalRecord]
        let detachedParents: [UUID: UUID]
    }

    init(context: ModelContext, persist: @escaping (ModelContext) throws -> Void = { try $0.save() },
         didSave: @escaping () -> Void = {}, beforeDeletion: @escaping () throws -> Void = {}) {
        self.context = context
        self.persist = persist
        self.didSave = didSave
        self.beforeDeletion = beforeDeletion
        context.autosaveEnabled = false
    }

    /// Keep bound edits in memory on failure so retry never discards the user's text.
    @discardableResult func save() -> Bool {
        do {
            if context.hasChanges { try persist(context); didSave() }
            errorMessage = nil
            return true
        } catch {
            errorMessage = "Changes could not be saved. Your text is still here. Retry before closing Focus Desk. \(error.localizedDescription)"
            return false
        }
    }

    /// Save pending edits first. Only the new operation can then be rolled back.
    @discardableResult func perform(rollback restoreVisibleState: () -> Void = {}, _ mutation: () throws -> Void) -> Bool {
        guard save() else { return false }
        do {
            try mutation()
            try persist(context)
            errorMessage = nil
            didSave()
            return true
        } catch {
            // Remove inverse references before discarding inserts. SwiftUI may still hold these models.
            for entry in context.insertedModelsArray.compactMap({ $0 as? ProgressEntry }) { entry.task = nil }
            restoreVisibleState()
            context.rollback()
            errorMessage = "The operation was not saved. Your previous data is unchanged. \(error.localizedDescription)"
            return false
        }
    }

    func setEstimate(_ minutes: Int?, for task: FocusTask) -> Bool {
        guard task.modelContext === context, !task.isDeleted, minutes.map({ $0 > 0 }) ?? true else { return false }
        let previous = task.estimateMinutes
        guard minutes != previous else { return true }
        return perform(rollback: { task.estimateMinutes = previous }) { task.estimateMinutes = minutes }
    }

    func setDailyGoal(_ minutes: Int, for task: FocusTask) -> Bool {
        guard task.modelContext === context, !task.isDeleted, TaskDailyProgress.isValidGoal(minutes) else { return false }
        let original = task.dailyGoalMinutes
        // Keep nil's legacy default intact. Zero is a deliberate choice to track without a target.
        guard minutes != (original ?? TaskDailyProgress.defaultGoal) else { return true }
        return perform(rollback: { task.dailyGoalMinutes = original }) {
            task.dailyGoalMinutes = minutes
        }
    }

    func create(_ task: FocusTask, under parentID: UUID? = nil) -> Bool {
        let previousProject = task.projectName
        let previousParent = task.parentTaskID
        return perform(rollback: {
            task.projectName = previousProject
            task.parentTaskID = previousParent
        }) {
            if let parentID {
                let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { $0.id == parentID })
                guard let parent = try context.fetch(descriptor).first, parent.completedAt == nil else {
                    throw DeskMapError(message: "This parent task is no longer open. Choose another parent.")
                }
                let name = parent.deskProjectTag?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let key = DeskProject.key(for: name)
                if !key.isEmpty, try context.fetchCount(FetchDescriptor<DeskProject>(predicate: #Predicate { $0.key == key })) == 0 {
                    context.insert(DeskProject(name: name))
                }
                task.projectName = name
                task.parentTaskID = parentID
            }
            context.insert(task)
        }
    }

    func createBoardTask(named input: String, project: String?, lane: DeskBoardLane) -> FocusTask? {
        let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        var created: FocusTask?
        let saved = perform {
            var last = FetchDescriptor<FocusTask>(sortBy: [SortDescriptor(\.sortOrder, order: .reverse)])
            last.fetchLimit = 1
            let order = try context.fetch(last).first?.sortOrder ?? -1
            let task = FocusTask(title: title, sortOrder: order == Int.max ? order : order + 1)
            let name = project?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !name.isEmpty {
                let key = DeskProject.key(for: name)
                let matching = FetchDescriptor<DeskProject>(predicate: #Predicate { $0.key == key })
                if let existing = try context.fetch(matching).first {
                    task.projectName = existing.name
                } else {
                    // A Desk derived from a legacy tag may not have its own project record yet.
                    context.insert(DeskProject(name: name))
                    task.projectName = name
                }
            }
            task.boardLaneRaw = lane == .todo ? nil : lane.rawValue
            context.insert(task)
            created = task
        }
        return saved ? created : nil
    }

    @discardableResult
    func moveBoardTask(_ task: FocusTask, to lane: DeskBoardLane, before successor: FocusTask? = nil) -> Bool {
        guard task.modelContext === context, !task.isDeleted, task.completedAt == nil else { return false }
        if let successor {
            guard successor.modelContext === context, !successor.isDeleted,
                  successor.completedAt == nil, successor.boardLane == lane else { return false }
            if successor.id == task.id { return true }
        }
        return updateBoardOrder(in: lane) { current in
            var ordered = current.filter { $0.id != task.id }
            if let successor {
                guard let index = ordered.firstIndex(where: { $0.id == successor.id }) else {
                    throw DeskMapError(message: "The destination card has moved.")
                }
                ordered.insert(task, at: index)
            } else {
                ordered.append(task)
            }
            return ordered
        }
    }

    @discardableResult
    func orderBoardTasks(_ ordered: [FocusTask], in lane: DeskBoardLane) -> Bool {
        let ids = Set(ordered.map(\.id))
        guard ids.count == ordered.count,
              ordered.allSatisfy({ $0.modelContext === context && !$0.isDeleted && $0.completedAt == nil && $0.boardLane == lane })
        else { return false }
        return updateBoardOrder(in: lane) { current in
            // Keep hidden cards in their current slots when sorting a filtered column.
            var iterator = ordered.makeIterator()
            return current.map { ids.contains($0.id) ? (iterator.next() ?? $0) : $0 }
        }
    }

    private func updateBoardOrder(in lane: DeskBoardLane, reorder: ([FocusTask]) throws -> [FocusTask]) -> Bool {
        var originals: [(task: FocusTask, lane: String?, position: Int?)] = []
        return perform(rollback: {
            for saved in originals {
                saved.task.boardLaneRaw = saved.lane
                saved.task.boardOrder = saved.position
            }
        }) {
            let tasks = try context.fetch(FetchDescriptor<FocusTask>(predicate: #Predicate { $0.completedAt == nil }))
            let current = lane.orderedTasks(in: tasks)
            let ordered = try reorder(current)
            guard ordered.map(\.id) != current.map(\.id) else { return }
            for (index, task) in ordered.enumerated() where task.boardLane != lane || task.boardOrder != index {
                originals.append((task, task.boardLaneRaw, task.boardOrder))
                task.boardLaneRaw = lane == .todo ? nil : lane.rawValue
                task.boardOrder = index
            }
        }
    }

    func recordJournal(for task: FocusTask, draft: String, at timestamp: Date) -> Bool {
        let note = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty, task.modelContext != nil else { return false }
        let previousDraft = task.localDraft
        let previousUpdatedAt = task.updatedAt
        let previousEntries = task.entries
        return perform(rollback: {
            task.localDraft = previousDraft
            task.updatedAt = previousUpdatedAt
            task.entries = previousEntries
        }) {
            let entry = ProgressEntry(note: note, timestamp: timestamp, task: task)
            context.insert(entry)
            // The user may have continued typing while the timestamp was being fetched.
            if task.localDraft == draft { task.localDraft = "" }
            task.updatedAt = timestamp
        }
    }

    /// Both endpoints include the Markdown seen at gesture start so a stale row cannot be relinked.
    func linkStep(_ row: StepRow, from source: String, to target: StepRow?, targetSource: String? = nil) throws {
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        func resolve(_ row: StepRow, source: String?) throws -> FocusTask {
            guard let task = tasks.first(where: { $0.id == row.task }), task.completedAt == nil,
                  let source, task.nextStep == source,
                  NextStepChecklist(source).items.indices.contains(row.index) else {
                throw DeskMapError(message: "The steps have changed. Try connecting them again.")
            }
            if let records = task.stepRecords,
               records.filter({ $0.journalEntry == nil }).count != NextStepChecklist(source).items.count {
                throw DeskMapError(message: "The checklist and its links are out of sync.")
            }
            return task
        }
        let task = try resolve(row, source: source)
        let other = try target.map { try resolve($0, source: targetSource) }
        let graph = StepDependencies(tasks)
        if let target {
            guard graph.canAttach(row, to: target) else {
                throw DeskMapError(message: "These steps would depend on each other. Choose a different prerequisite.")
            }
            guard !NextStepChecklist(source).items[row.index].isCompleted else {
                throw DeskMapError(message: "Reopen the completed step before adding a prerequisite.")
            }
        } else if !graph.hasLink(row) { return }

        let original = task.stepRecords
        let otherOriginal = other?.stepRecords
        func activeFirst(_ task: FocusTask) -> [StepRecord] {
            guard let records = task.stepRecords else { return NextStepChecklist(task.nextStep ?? "").items.map { _ in StepRecord() } }
            return records.filter { $0.journalEntry == nil } + records.filter { $0.journalEntry != nil }
        }
        guard perform(rollback: { task.stepRecords = original; other?.stepRecords = otherOriginal }, {
            var records = activeFirst(task)
            var predecessor: UUID?
            if let other, let target {
                if other.id == task.id {
                    predecessor = records[target.index].id
                } else {
                    let otherRecords = activeFirst(other)
                    predecessor = otherRecords[target.index].id
                    other.stepRecords = otherRecords
                }
            }
            records[row.index].predecessor = predecessor
            task.stepRecords = records
        }) else { throw DeskMapError(message: errorMessage ?? "Could not save the step dependency.") }
    }

    /// Apply the same completion rule when the Markdown editor or Voice note supplies checked rows.
    func editStepText(_ value: String?, in task: FocusTask) throws {
        let source = task.nextStep
        let original = task.stepRecords
        guard let original else { task.nextStep = value; return }
        let oldItems = NextStepChecklist(source ?? "").items
        let active = original.filter { $0.journalEntry == nil }
        guard active.count == oldItems.count else { throw DeskMapError(message: "The checklist and its links are out of sync.") }
        let checked = Set(zip(oldItems, active).compactMap { $0.isCompleted ? $1.id : nil })
        task.replaceStepText(value)
        do {
            let rows = zip(NextStepChecklist(value ?? "").items, (task.stepRecords ?? []).filter { $0.journalEntry == nil })
            let newlyChecked = rows.filter { $0.isCompleted && $1.predecessor != nil && !checked.contains($1.id) }
            guard !newlyChecked.isEmpty else { return }
            let graph = StepDependencies(try context.fetch(FetchDescriptor<FocusTask>()))
            for (item, _) in newlyChecked {
                if let title = graph.blocker(of: StepRow(task: task.id, index: item.id)) {
                    throw DeskMapError(message: "Complete “\(title)” first.")
                }
            }
        } catch {
            task.nextStep = source
            task.stepRecords = original
            throw error
        }
    }

    func completeNextStep(_ id: NextStepChecklist.Item.ID, in task: FocusTask, from source: String) -> Bool {
        guard task.modelContext === context, task.completedAt == nil, task.nextStep == source else { return false }
        let checklist = NextStepChecklist(source)
        guard checklist.items.indices.contains(id) else { return false }
        let records = task.stepRecords
        let activeRecords = records?.filter { $0.journalEntry == nil }
        if let activeRecords, activeRecords.count != checklist.items.count {
            errorMessage = "The checklist and its links are out of sync."
            return false
        }
        if activeRecords?[id].predecessor != nil {
            do {
                let graph = StepDependencies(try context.fetch(FetchDescriptor<FocusTask>()))
                if let title = graph.blocker(of: StepRow(task: task.id, index: id)) {
                    errorMessage = "Complete “\(title)” first."
                    return false
                }
            } catch {
                errorMessage = error.localizedDescription
                return false
            }
        }
        let remaining = checklist.removing(id)
        let previousEntries = task.entries
        let previousUpdatedAt = task.updatedAt
        return perform(rollback: {
            task.nextStep = source
            task.stepRecords = records
            task.entries = previousEntries
            task.updatedAt = previousUpdatedAt
        }) {
            let now = Date()
            let entry = ProgressEntry(note: "Done: " + checklist.items[id].text, timestamp: now, task: task)
            context.insert(entry)
            if let records {
                var active = records.filter { $0.journalEntry == nil }
                var done = active.remove(at: id)
                done.journalEntry = entry.id
                task.stepRecords = active + records.filter { $0.journalEntry != nil } + [done]
            }
            task.nextStep = remaining.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : remaining
            task.updatedAt = now
        }
    }

    func moveJournalEntryToNextStep(_ entryID: UUID, in task: FocusTask) -> Bool {
        guard task.modelContext === context, task.completedAt == nil,
              let entry = task.entries.first(where: { $0.id == entryID }) else { return false }
        let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = (note.hasPrefix("Done: ") ? String(note.dropFirst("Done: ".count)) : note)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        let previous = task.nextStep
        let records = task.stepRecords
        let updatedAt = task.updatedAt
        return perform(rollback: {
            task.nextStep = previous
            task.stepRecords = records
            task.updatedAt = updatedAt
        }) {
            try beforeDeletion()
            var steps = previous ?? ""
            if let last = steps.last, !last.isNewline { steps.append("\n") }
            // The open marker preserves literal list/checkbox prefixes in the original step text.
            steps += "- [ ] " + text
            if let records {
                let active = records.filter { $0.journalEntry == nil }
                var restored = records.first { $0.journalEntry == entryID } ?? StepRecord()
                restored.journalEntry = nil
                guard active.count == NextStepChecklist(previous ?? "").items.count else {
                    throw DeskMapError(message: "The checklist and its links are out of sync.")
                }
                let additionalLines = NextStepChecklist(steps).items.dropFirst(active.count + 1)
                task.stepRecords = active + [restored] + additionalLines.map { _ in StepRecord() }
                    + records.filter { $0.journalEntry != nil && $0.journalEntry != entryID }
            }
            task.nextStep = steps
            task.updatedAt = Date()
            context.delete(entry)
        }
    }

    func setCompleted(_ task: FocusTask, _ completed: Bool) -> Bool {
        let completedAt = task.completedAt
        let updatedAt = task.updatedAt
        return perform(rollback: {
            task.completedAt = completedAt
            task.updatedAt = updatedAt
        }) {
            if completed, task.predecessorID != nil {
                let graph = StepDependencies(try context.fetch(FetchDescriptor<FocusTask>()))
                if let title = graph.blocker(for: task) {
                    throw DeskMapError(message: "Complete “\(title)” first.")
                }
            }
            task.completedAt = completed ? Date() : nil
            task.updatedAt = Date()
        }
    }

    func delete(_ task: FocusTask) -> Bool {
        guard task.modelContext === context, !task.isDeleted else { return false }
        let id = task.id
        let record = WorkspaceBackup.TaskRecord(task)
        let entries = task.entries.map(WorkspaceBackup.JournalRecord.init)
        var children: [FocusTask] = []
        guard perform(rollback: { for child in children { child.parentTaskID = id } }, {
            try beforeDeletion()
            children = try context.fetch(FetchDescriptor<FocusTask>(predicate: #Predicate { $0.parentTaskID == id }))
            for child in children { child.parentTaskID = nil }
            context.delete(task)
        }) else { return false }
        remember(.task(record, entries, children: children.map(\.id)))
        return true
    }

    func deleteProject(named name: String?, confirmedTaskIDs: Set<UUID>, confirmedChildren: Set<String> = []) -> Bool {
        let key = name.map(DeskProject.key)
        var detached: [(child: FocusTask, parent: UUID)] = []
        var deleted: DeletedProject?
        guard perform(rollback: { for (child, parent) in detached { child.parentTaskID = parent } }, {
            let projects = try context.fetch(FetchDescriptor<DeskProject>())
            let children = projects.filter { $0.parentDeskKey == (key ?? "") }
            let childKeys = Set(children.map(\.key))
            let records = projects.filter { $0.key == key || childKeys.contains($0.key) }
            let all = try context.fetch(FetchDescriptor<FocusTask>())
            let members = all.filter { $0.deskProjectKey == key || childKeys.contains($0.deskProjectKey ?? "") }
            let ids = Set(members.map(\.id))
            guard key != "", ids == confirmedTaskIDs, childKeys == confirmedChildren, !records.isEmpty || !members.isEmpty else {
                throw DeskMapError(message: "The project has changed. Open its menu again to review the deletion.")
            }
            try beforeDeletion()
            // Older workspaces can link a task in another project to a parent being removed.
            detached = all.compactMap { task in
                guard !ids.contains(task.id), let parent = task.parentTaskID, ids.contains(parent) else { return nil }
                return (task, parent)
            }
            deleted = DeletedProject(projects: records.map { ($0.name, $0.parentDeskKey) }, tasks: members.map(WorkspaceBackup.TaskRecord.init),
                                     entries: members.flatMap { $0.entries.map(WorkspaceBackup.JournalRecord.init) },
                                     detachedParents: Dictionary(uniqueKeysWithValues: detached.map { ($0.child.id, $0.parent) }))
            for (child, _) in detached { child.parentTaskID = nil }
            for task in members { context.delete(task) }
            for project in records { context.delete(project) }
        }), let deleted else { return false }
        remember(.project(deleted))
        return true
    }

    func delete(_ entry: ProgressEntry, from task: FocusTask) -> Bool {
        let record = DeletedRecord.entry(.init(entry))
        let updatedAt = task.updatedAt
        guard perform(rollback: { task.updatedAt = updatedAt }, {
            try beforeDeletion()
            context.delete(entry)
            task.updatedAt = Date()
        }) else { return false }
        remember(record)
        return true
    }

    @discardableResult func undoDeletion() -> Bool {
        guard let record = deletions.last else { return false }
        var reattached: [FocusTask] = []
        guard perform(rollback: { for child in reattached { child.parentTaskID = nil } }, {
            switch record {
            case .project(let project):
                try restore(project, reattached: &reattached)
            case .task(let saved, let entries, let children):
                let task = saved.makeModel()
                if !children.isEmpty || task.parentTaskID != nil {
                    let others = try context.fetch(FetchDescriptor<FocusTask>())
                    if let id = task.parentTaskID, !others.contains(where: { $0.id == id && $0.deskProjectKey == task.deskProjectKey }) {
                        task.parentTaskID = nil
                    }
                    let ancestors = TaskHierarchy.branch(from: task.id, links: (others + [task]).compactMap { child in
                        child.parentTaskID.map { ($0, child.id) }
                    })
                    let ids = Set(children)
                    reattached = others.filter {
                        ids.contains($0.id) && !ancestors.contains($0.id) && $0.parentTaskID == nil && $0.deskProjectKey == task.deskProjectKey
                    }
                    for child in reattached { child.parentTaskID = task.id }
                }
                context.insert(task)
                for entry in entries {
                    context.insert(ProgressEntry(id: entry.id, note: entry.note, timestamp: entry.timestamp, task: task))
                }
            case .entry(let saved):
                guard let task = try context.fetch(FetchDescriptor<FocusTask>()).first(where: { $0.id == saved.taskID }) else {
                    throw BackupError.invalid("Restore this entry's task first.")
                }
                context.insert(ProgressEntry(id: saved.id, note: saved.note, timestamp: saved.timestamp, task: task))
            }
        }) else { return false }
        deletions.removeLast()
        updateDeletionMessage()
        return true
    }

    private func restore(_ project: DeletedProject, reattached: inout [FocusTask]) throws {
        let existing = try context.fetch(FetchDescriptor<FocusTask>())
        let restored = project.tasks.map { $0.makeModel() }
        let ids = Set(restored.map(\.id))
        guard existing.allSatisfy({ !ids.contains($0.id) }) else {
            throw DeskMapError(message: "A task with the same ID already exists.")
        }
        let existingProjects = try context.fetch(FetchDescriptor<DeskProject>())
        for record in project.projects {
            if let current = existingProjects.first(where: { $0.key == DeskProject.key(for: record.name) }) {
                guard current.parentDeskKey == record.parent else { throw DeskMapError(message: "A project with this name now belongs to another Desk.") }
            } else { context.insert(DeskProject(name: record.name, parentDeskKey: record.parent)) }
        }
        let all = existing + restored
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        for task in restored {
            if let parent = task.parentTaskID, byID[parent] == nil { task.parentTaskID = nil }
            context.insert(task)
        }
        for entry in project.entries {
            let task = entry.taskID.flatMap { byID[$0] }
            context.insert(ProgressEntry(id: entry.id, note: entry.note, timestamp: entry.timestamp, task: task))
        }
        for (childID, parentID) in project.detachedParents {
            guard let child = byID[childID], child.parentTaskID == nil else { continue }
            let descendants = TaskHierarchy.branch(from: childID, links: all.map { ($0.id, $0.parentTaskID) })
            if !descendants.contains(parentID) {
                child.parentTaskID = parentID
                reattached.append(child)
            }
        }
    }

    func clearDeletionHistory() {
        deletions.removeAll()
        updateDeletionMessage()
    }

    private func remember(_ record: DeletedRecord) {
        deletions.append(record)
        if deletions.count > 20 { deletions.removeFirst() }
        updateDeletionMessage()
    }

    private func updateDeletionMessage() {
        switch deletions.last {
        case .task: deletionMessage = "Task deleted"
        case .project: deletionMessage = "Project deleted"
        case .entry: deletionMessage = "Journal entry deleted"
        case nil: deletionMessage = nil
        }
    }
}

struct DeskMapError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

#if DEBUG || FOCUS_DESK_PERSONAL
extension TaskStore {
    func createTreeProject(named input: String, in desk: String?) throws {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = DeskProject.key(for: name)
        let deskKey = DeskProject.key(for: desk ?? "")
        let projects = try context.fetch(FetchDescriptor<DeskProject>())
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        guard !key.isEmpty else { throw DeskMapError(message: "Enter a project name.") }
        guard key != deskKey, !projects.contains(where: { $0.key == key }), !tasks.contains(where: { $0.deskProjectKey == key }) else {
            throw DeskMapError(message: "A project or Desk with this name already exists.")
        }
        let root = projects.first { $0.key == deskKey }
        guard desk == nil || (root != nil ? root?.parentDeskKey == nil : tasks.contains { $0.deskProjectKey == deskKey }) else {
            throw DeskMapError(message: "This Desk has changed. Reopen its menu.")
        }
        guard perform({
            if let desk, root == nil { context.insert(DeskProject(name: desk)) }
            context.insert(DeskProject(name: name, parentDeskKey: deskKey))
        }) else { throw DeskMapError(message: errorMessage ?? "Could not create the project.") }
    }

    @discardableResult
    func createTreeTask(named input: String, project: String?, in desk: String?) throws -> FocusTask {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw DeskMapError(message: "Enter a task name.") }
        let key = (project ?? desk).map(DeskProject.key)
        let projects = try context.fetch(FetchDescriptor<DeskProject>())
        let destination = projects.first { $0.key == key }
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        if project != nil {
            guard destination?.parentDeskKey == DeskProject.key(for: desk ?? "") else {
                throw DeskMapError(message: "This project has changed. Reopen its menu.")
            }
        } else if desk != nil {
            guard destination?.parentDeskKey == nil, destination != nil || tasks.contains(where: { $0.deskProjectKey == key }) else {
                throw DeskMapError(message: "This Desk has changed. Reopen its menu.")
            }
        }
        let task = FocusTask(title: name, sortOrder: (tasks.map(\.sortOrder).max() ?? -1) + 1)
        task.projectName = destination?.name ?? desk ?? ""
        guard perform({
            if let desk, destination == nil { context.insert(DeskProject(name: desk)) }
            context.insert(task)
        }) else { throw DeskMapError(message: errorMessage ?? "Could not create the task.") }
        return task
    }

    /// Transfer open checklist rows to ordinary child tasks in one recoverable transaction.
    /// Existing link IDs become task IDs so prerequisite chains survive the transfer.
    func promoteFlowSteps(_ sources: [UUID: String]) throws {
        guard !sources.isEmpty else { return }
        let tasks = try context.fetch(FetchDescriptor<FocusTask>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]))
        let parents = tasks.filter { task in
            guard let source = sources[task.id] else { return false }
            return task.completedAt == nil && task.nextStep == source && NextStepChecklist(source).items.contains { !$0.isCompleted }
        }
        guard !parents.isEmpty else { return }
        let previous = parents.map { ($0, $0.nextStep, $0.stepRecords) }
        var usedIDs = Set(tasks.map(\.id))
        var order = tasks.last?.sortOrder ?? -1
        guard perform(rollback: {
            for (task, source, records) in previous { task.nextStep = source; task.stepRecords = records }
        }, {
            try beforeDeletion()
            var knownProjects = Set(try context.fetch(FetchDescriptor<DeskProject>()).map(\.key))
            for parent in parents {
                let project = parent.deskProjectTag?.name ?? ""
                let key = DeskProject.key(for: project)
                if !key.isEmpty && knownProjects.insert(key).inserted {
                    context.insert(DeskProject(name: project))
                }
                let checklist = NextStepChecklist(parent.nextStep ?? "")
                let records = parent.stepRecords?.filter { $0.journalEntry == nil }
                guard records == nil || records?.count == checklist.items.count else {
                    throw DeskMapError(message: "The checklist and its links are out of sync.")
                }
                var retained: [StepRecord] = []
                var moved: Set<Int> = []
                for item in checklist.items {
                    let record = records?[item.id]
                    if item.isCompleted {
                        if let record { retained.append(record) }
                        continue
                    }
                    let id = record?.id ?? UUID()
                    guard usedIDs.insert(id).inserted, order < Int.max else {
                        throw DeskMapError(message: "Could not assign a unique task or position to this step.")
                    }
                    order += 1
                    let child = FocusTask(id: id, title: item.text, sortOrder: order)
                    child.projectName = project
                    child.parentTaskID = parent.id
                    child.predecessorID = record?.predecessor
                    context.insert(child)
                    moved.insert(item.id)
                }
                if let existing = parent.stepRecords {
                    parent.stepRecords = retained + existing.filter { $0.journalEntry != nil }
                }
                let remaining = checklist.removing(moved)
                parent.nextStep = remaining.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : remaining
            }
        }) else { throw DeskMapError(message: errorMessage ?? "Could not turn the steps into subtasks.") }
    }

    func createSubtask(named input: String, under parentID: UUID) throws -> FocusTask {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw DeskMapError(message: "Enter a subtask name.") }
        var last = FetchDescriptor<FocusTask>(sortBy: [SortDescriptor(\.sortOrder, order: .reverse)])
        last.fetchLimit = 1
        let order = try context.fetch(last).first?.sortOrder ?? -1
        let task = FocusTask(title: name, sortOrder: order + 1)
        guard create(task, under: parentID) else { throw DeskMapError(message: errorMessage ?? "Could not create the subtask.") }
        return task
    }

    func renameNextStep(_ index: Int, in taskID: UUID, from source: String, to input: String) throws {
        let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { $0.id == taskID })
        guard let task = try context.fetch(descriptor).first, task.completedAt == nil, task.nextStep == source else {
            throw DeskMapError(message: "The steps have changed. Reopen the step to edit its current name.")
        }
        guard let updated = NextStepChecklist(source).renaming(index, to: input) else {
            throw DeskMapError(message: "Enter a step name on one line.")
        }
        guard updated != source else { return }
        let previousDate = task.updatedAt
        guard perform(rollback: { task.nextStep = source; task.updatedAt = previousDate }, {
            task.nextStep = updated
            task.updatedAt = Date()
        }) else { throw DeskMapError(message: errorMessage ?? "Could not rename the step.") }
    }

    func renameTask(id: UUID, from original: String, to input: String) throws {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw DeskMapError(message: "Enter a task name.") }
        let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { $0.id == id })
        guard let task = try context.fetch(descriptor).first, task.title == original else {
            throw DeskMapError(message: "This task has changed. Reopen Edit to use its current name.")
        }
        guard name != original else { return }
        let previousDate = task.updatedAt
        guard perform(rollback: { task.title = original; task.updatedAt = previousDate }, {
            task.title = name
            task.updatedAt = Date()
        }) else { throw DeskMapError(message: errorMessage ?? "Could not rename the task.") }
    }

    func renameProject(from original: String?, to input: String, parentDeskKey: String? = nil) throws {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let oldKey = original.map(DeskProject.key)
        let newKey = DeskProject.key(for: name)
        guard !newKey.isEmpty else { throw DeskMapError(message: "Enter a Desk name.") }
        let projects = try context.fetch(FetchDescriptor<DeskProject>())
        let project = projects.first { $0.key == oldKey }
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let namedTasks = tasks.map { ($0, $0.deskProjectKey) }
        let members = namedTasks.filter { $0.1 == oldKey }.map { ($0.0, $0.0.projectName) }
        let children = projects.filter { $0.parentDeskKey == (oldKey ?? "") }
        guard project?.parentDeskKey == parentDeskKey, project != nil || !members.isEmpty || !children.isEmpty else {
            throw DeskMapError(message: "This project or Desk has changed. Reopen it on the map.")
        }
        if oldKey != newKey && (projects.contains { $0.key == newKey } || namedTasks.contains { $0.1 == newKey }) {
            throw DeskMapError(message: "A project or Desk with this name already exists.")
        }
        let previousName = project?.name
        guard perform(rollback: {
            if let project, let oldKey, let previousName { project.key = oldKey; project.name = previousName }
            for (task, previous) in members { task.projectName = previous }
            for child in children { child.parentDeskKey = oldKey ?? "" }
        }, {
            if let project {
                project.key = newKey
                project.name = name
            } else {
                context.insert(DeskProject(name: name))
            }
            // Tasks originally grouped by a tag now have an explicit project. Keep their tags and Journal intact.
            for (task, _) in members { task.projectName = name }
            for child in children { child.parentDeskKey = newKey }
        }) else { throw DeskMapError(message: errorMessage ?? "Could not rename the project.") }

        // A subsequent undo of a deleted task must use the renamed project too.
        deletions = deletions.map { deletion in
            guard case .task(var record, let entries, let children) = deletion,
                  oldKey != nil, record.makeModel().deskProjectKey == oldKey else { return deletion }
            record.projectName = name
            return .task(record, entries, children: children)
        }
    }

    /// Move the same branch that moves with its parent in the voice editor.
    func moveMapTask(id: UUID, from source: String?, to destination: String?) throws -> Set<UUID> {
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let oldKey = source.map(DeskProject.key)
        let newKey = destination.map(DeskProject.key)
        guard let task = tasks.first(where: { $0.id == id }), task.completedAt == nil, task.deskProjectKey == oldKey else {
            throw DeskMapError(message: "The task or its project changed. Try dragging it again.")
        }
        guard oldKey != newKey else { return [] }
        let projects = try context.fetch(FetchDescriptor<DeskProject>())
        let destinationProject = projects.first { $0.key == newKey }
        if let newKey, destinationProject == nil, !tasks.contains(where: { $0.deskProjectKey == newKey }) {
            throw DeskMapError(message: "The destination project is no longer available.")
        }
        let branch = TaskHierarchy.branch(from: id, links: tasks.map { ($0.id, $0.parentTaskID) })
        let members = tasks.filter { branch.contains($0.id) }.map { ($0, $0.projectName) }
        let oldParent = task.parentTaskID
        let name = destinationProject?.name ?? destination?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard perform(rollback: {
            for (member, previous) in members { member.projectName = previous }
            task.parentTaskID = oldParent
        }, {
            // Keep a tag-derived source available for a return drop even after its last task leaves.
            if let source, !projects.contains(where: { $0.key == oldKey }) { context.insert(DeskProject(name: source)) }
            if destination != nil && destinationProject == nil { context.insert(DeskProject(name: name)) }
            if let oldParent, !tasks.contains(where: { $0.id == oldParent && $0.deskProjectKey == newKey }) {
                task.parentTaskID = nil
            }
            for (member, _) in members { member.projectName = name }
        }) else { throw DeskMapError(message: errorMessage ?? "Could not move the task.") }
        return branch
    }
}
#endif

#if (DEBUG && !FOCUS_DESK_UPDATES) || FOCUS_DESK_PERSONAL
extension TaskStore {
    func saveVoiceReview(_ review: VoiceTaskReview, target: VoiceTaskContext?) throws -> FocusTask? {
        let tasks = try context.fetch(FetchDescriptor<FocusTask>(sortBy: [SortDescriptor(\.sortOrder)]))
        let projectKey = DeskProject.key(for: review.projectName)
        let project = try context.fetch(FetchDescriptor<DeskProject>(predicate: #Predicate { $0.key == projectKey })).first
        let legacyName = tasks.compactMap { $0.deskProjectTag?.name }.first { DeskProject.key(for: $0) == projectKey }
        let name = (project?.name ?? legacyName ?? review.projectName).trimmingCharacters(in: .whitespacesAndNewlines)
        let insertProject = {
            if !name.isEmpty && project == nil { self.context.insert(DeskProject(name: name)) }
        }
        if review.kind == .project {
            guard !name.isEmpty else { throw VoiceNoteError.message("Enter a project name.") }
            guard perform(insertProject) else { throw VoiceNoteError.message(errorMessage ?? "Could not save the project.") }
            return nil
        }
        let existing = target.flatMap { original in tasks.first { $0.id == original.id } }
        if let target, existing.map(VoiceTaskContext.init) != target || target.isCompleted {
            throw VoiceNoteError.message("This task changed while the note was open. Review the note again or save a new task.")
        }
        guard review.unmatchedParent == nil else { throw VoiceNoteError.message("Choose a parent task or select No parent.") }
        if let id = review.parentTaskID {
            let candidates = VoiceTaskReview.parentChoices(for: target, tasks: tasks.map(VoiceTaskContext.init))
            guard let parent = candidates.first(where: { $0.id == id }), DeskProject.key(for: parent.project) == projectKey else {
                throw VoiceNoteError.message("The parent task or its project changed. Choose the parent again.")
            }
        }
        let title = review.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw VoiceNoteError.message("Enter a task title.") }
        let task = existing ?? FocusTask(title: title, sortOrder: (tasks.last?.sortOrder ?? -1) + 1)
        let previous = existing.map(WorkspaceBackup.TaskRecord.init)
        let moving = target.map { DeskProject.key(for: $0.project) != projectKey } ?? false
        let branch = moving ? TaskHierarchy.branch(from: task.id, links: tasks.map { ($0.id, $0.parentTaskID) }) : []
        let children = tasks.filter { $0.id != task.id && branch.contains($0.id) }.map { ($0, $0.projectName) }
        let saved = perform(rollback: {
            previous?.restoreFields(on: task)
            for (child, originalProject) in children { child.projectName = originalProject }
        }) {
            insertProject()
            if existing == nil { self.context.insert(task) }
            task.title = title
            task.details = review.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let steps = review.nextStep.trimmingCharacters(in: .whitespacesAndNewlines)
            try editStepText(steps.isEmpty ? nil : steps, in: task)
            if moving || (existing == nil && !name.isEmpty) {
                task.projectName = name
            }
            for (child, _) in children { child.projectName = name }
            task.parentTaskID = review.parentTaskID
            task.updatedAt = Date()
        }
        if !saved { throw VoiceNoteError.message(errorMessage ?? "Could not save the reviewed changes.") }
        return task
    }
}
#endif
