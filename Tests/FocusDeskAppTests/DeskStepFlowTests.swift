#if DEBUG
import XCTest
import SwiftData
@testable import FocusDesk

@MainActor
final class DeskFlowForestTests: XCTestCase {
    func testTaskBranchesAndPendingStepsRetainOwnershipAndOrder() throws {
        let work = DeskProject(name: "Work")
        let nokia = task("Nokia Networks", in: "Work", order: 0)
        let junos = task("Junos", in: "Work", order: 1)
        let first = task("Обновить сертификат", in: "work", under: nokia, order: 2)
        let second = task("Проверить соединение", in: "Work", under: nokia, order: 3)
        let other = task("Проверить соединение", in: "Work", under: junos, order: 4)
        first.nextStep = "- [ ] Сверить параметры\n- [x] Подготовить стенд\n- [ ] Сверить параметры"
        other.nextStep = "Сверить параметры"

        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        let tasks = [nokia, junos, first, second, other]
        context.insert(work)
        for task in tasks { context.insert(task) }
        try context.save()
        let store = TaskStore(context: context)
        let initial = DeskFlowForest(projects: [work], tasks: tasks)
        try store.promoteFlowSteps(initial.pendingSteps)
        try store.promoteFlowSteps(initial.pendingSteps)
        let all = try context.fetch(FetchDescriptor<FocusTask>(sortBy: [SortDescriptor(\.sortOrder)]))
        let forest = DeskFlowForest(projects: [work], tasks: all)
        XCTAssertEqual(forest.roots, [.project("work")])
        XCTAssertEqual(forest.children[.project("work")], [.task(nokia.id), .task(junos.id)])
        XCTAssertEqual(forest.children[.task(nokia.id)], [.task(first.id), .task(second.id)])
        XCTAssertEqual(forest.children[.task(junos.id)], [.task(other.id)])
        XCTAssertEqual(all.count, tasks.count + 3)
        let newChildren = all.filter { $0.parentTaskID == first.id }
        XCTAssertEqual(newChildren.count, 2)
        XCTAssertEqual(forest.children[.task(first.id)], newChildren.map { .task($0.id) })
        XCTAssertEqual(forest.children[.task(other.id)]?.count, 1)
        XCTAssertTrue(forest.pendingSteps.isEmpty)
        XCTAssertEqual(first.nextStep?.trimmingCharacters(in: .newlines), "- [x] Подготовить стенд")
        XCTAssertEqual(forest.nodes.filter { $0.title == "Сверить параметры" }.count, 3)
        XCTAssertFalse(forest.nodes.contains { $0.title == "Подготовить стенд" })
        XCTAssertEqual(Set(forest.nodes.map(\.id)).count, forest.nodes.count)
    }

    func testCreatingSubtaskInSectionPreservesRunningParentAndKeepsTimeSeparate() throws {
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        let store = TaskStore(context: context)
        let activity = ActivityStore(container: container, observeLifecycle: false)
        let project = DeskProject(name: "Focus Desk")
        context.insert(project)
        try context.save()
        try store.createTreeProject(named: "Интерфейс", in: project.name)
        try store.createTreeTask(named: "Подготовить бету", project: "Интерфейс", in: project.name)
        let parent = try XCTUnwrap(context.fetch(FetchDescriptor<FocusTask>()).first)
        let start = Date(timeIntervalSince1970: 1_700_010_000)
        let category = try XCTUnwrap(activity.availableCategories.first)
        XCTAssertTrue(store.setDailyGoal(45, for: parent))
        XCTAssertTrue(store.recordJournal(for: parent, draft: "Проверил форму", at: start))
        let entryID = try XCTUnwrap(parent.entries.first).id
        XCTAssertTrue(activity.startTask(parent.id, title: parent.title, categoryID: category.id, at: start))
        let parentInterval = try XCTUnwrap(activity.activeInterval).id

        let child = try store.createSubtask(named: "Проверить создание первой задачи", under: parent.id)
        XCTAssertEqual(activity.activeInterval?.id, parentInterval)
        XCTAssertEqual(activity.activeInterval?.taskID, parent.id)
        let saved = ModelContext(container)
        let tasks = try saved.fetch(FetchDescriptor<FocusTask>())
        let projects = try saved.fetch(FetchDescriptor<DeskProject>())
        let savedParent = try XCTUnwrap(tasks.first { $0.id == parent.id })
        let savedChild = try XCTUnwrap(tasks.first { $0.id == child.id })
        XCTAssertEqual(savedParent.dailyGoalMinutes, 45)
        XCTAssertEqual(savedParent.entries.map(\.id), [entryID])
        XCTAssertEqual(savedParent.entries.first?.note, "Проверил форму")
        XCTAssertTrue(savedChild.entries.isEmpty)
        let sectionID = DeskFlowForest.ID.project(DeskProject.key(for: "Интерфейс"))
        for scope in [nil, project.key, DeskProject.key(for: "Интерфейс")] {
            let forest = DeskFlowForest(projects: projects, tasks: tasks, scope: scope)
            if scope == nil || scope == project.key {
                XCTAssertEqual(forest.children[.project(project.key)], [sectionID])
            } else {
                XCTAssertEqual(forest.roots, [sectionID])
            }
            XCTAssertEqual(forest.children[sectionID], [.task(parent.id)])
            XCTAssertEqual(forest.children[.task(parent.id)], [.task(child.id)])
            for node in forest.nodes {
                switch node.id {
                case .task: XCTAssertTrue(forest.canStartTimer(on: node))
                case .project: XCTAssertFalse(forest.canStartTimer(on: node))
                }
            }
        }

        let change = start.addingTimeInterval(20 * 60)
        let end = change.addingTimeInterval(10 * 60)
        XCTAssertTrue(activity.startTask(child.id, title: child.title, categoryID: category.id, at: change))
        XCTAssertTrue(activity.pauseTask(child.id, at: end))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        XCTAssertEqual(activity.taskDurationsToday(at: end, calendar: calendar), [parent.id: 1200, child.id: 600])
        XCTAssertEqual(activity.recordedTimeByTask[parent.id]?.seconds(at: end), 1200)
        XCTAssertEqual(activity.recordedTimeByTask[child.id]?.seconds(at: end), 600)
    }

    func testAllProjectsAndScopeKeepNestedAndEmptyProjects() {
        let work = DeskProject(name: "Work")
        let nokia = DeskProject(name: "Nokia Networks", parentDeskKey: work.key)
        let junos = DeskProject(name: "Junos", parentDeskKey: work.key)
        let sport = DeskProject(name: "Sport")
        let brief = task("Подготовить бриф", in: "Work", order: 0)
        let deploy = task("Обновить сеть", in: "Nokia Networks", order: 1)
        let archived = task("Закрытая задача", in: "Nokia Networks", order: 2)
        archived.completedAt = Date()
        let projects = [work, nokia, junos, sport]

        func forest(_ scope: String? = nil) -> DeskFlowForest {
            DeskFlowForest(projects: projects, tasks: [brief, deploy, archived], scope: scope)
        }
        let all = forest()
        XCTAssertEqual(Set(all.roots), [.project("work"), .project("sport")])
        XCTAssertFalse(all.nodes.contains { $0.id == .task(archived.id) })
        let scoped = forest(work.key)
        XCTAssertEqual(scoped.roots, [.project("work")])
        XCTAssertEqual(scoped.projectKeys, [work.key, nokia.key, junos.key])
        XCTAssertEqual(Set(scoped.children[.project("work")] ?? []), [.project(junos.key), .project(nokia.key), .task(brief.id)])
        XCTAssertEqual(scoped.children[.project(nokia.key)], [.task(deploy.id)])
        XCTAssertFalse(scoped.nodes.contains { $0.id == .project(sport.key) })
        XCTAssertEqual(forest(nokia.key).nodes.map(\.id), [.project(nokia.key), .task(deploy.id)])
        XCTAssertEqual(forest(junos.key).nodes.map(\.id), [.project(junos.key)])
    }

    func testLegacyAndUnassignedProjectsDoNotLoseOrDuplicateTasks() {
        let tagged = task("План", in: nil, order: 0)
        tagged.tagRecords = [.init(name: "Learning")]
        let unassigned = task("План", in: nil, order: 1)
        let childProject = DeskProject(name: "Inbox", parentDeskKey: "")
        let named = task("План", in: "Untagged", order: 2)
        unassigned.parentTaskID = named.id
        named.parentTaskID = UUID()
        let a = task("A", in: "Learning", order: 3)
        let b = task("B", in: "Learning", under: a, order: 4)
        a.parentTaskID = b.id

        let tasks = [tagged, unassigned, named, a, b]
        let forest = DeskFlowForest(projects: [childProject], tasks: tasks)
        let parents = Dictionary(uniqueKeysWithValues: forest.nodes.compactMap { node in node.parent.map { (node.id, $0) } })
        XCTAssertEqual(Set(forest.roots), [.project("learning"), .project(""), .project("untagged")])
        XCTAssertEqual(parents[.project(childProject.key)], .project(""))
        XCTAssertEqual(parents[.task(unassigned.id)], .project(""))
        XCTAssertEqual(parents[.task(named.id)], .project("untagged"))
        XCTAssertEqual(parents[.task(tagged.id)], .project("learning"))
        for task in tasks {
            XCTAssertEqual(forest.nodes.filter { $0.id == .task(task.id) }.count, 1)
        }
        XCTAssertEqual(forest.children[.project("learning")]?.count, 2)
    }

    func testTwentyTasksInFourProjectsKeepTreeDepthAndHorizontalSpaceAtEveryWindowWidth() throws {
        let projects = ["Работа", "Учёба", "Спорт", "Документация"].map { DeskProject(name: $0) }
        var tasks: [FocusTask] = []
        for project in projects {
            let parent = task("Подготовить подробный план следующего этапа работ", in: project.name, order: tasks.count)
            tasks.append(parent)
            for index in 1...4 {
                let child = task("Проверить конфигурацию резервного стенда для этапа \(index)",
                                 in: project.name, under: parent, order: tasks.count)
                tasks.append(child)
                for title in ["Сверить список изменённых параметров", "Согласовать результаты проверки"] {
                    tasks.append(task(title, in: project.name, under: child, order: tasks.count))
                }
            }
        }
        let forest = DeskFlowForest(projects: projects, tasks: tasks)
        XCTAssertEqual(forest.nodes.count, 4 + 20 + 32)

        for width: CGFloat in [340, 960, 1450] {
            let layout = DeskFlowForestLayout(forest: forest, width: width)
            let canvas = CGRect(origin: .zero, size: layout.size)
            XCTAssertGreaterThan(layout.size.width, width)
            XCTAssertEqual(layout.frames.count, forest.nodes.count)
            let roots = try forest.roots.map { try XCTUnwrap(layout.frames[$0]) }
            XCTAssertEqual(Set(roots.map(\.minY)).count, 1)
            for (left, right) in zip(roots, roots.dropFirst()) { XCTAssertLessThan(left.maxX, right.minX) }
            for (index, node) in forest.nodes.enumerated() {
                let frame = try XCTUnwrap(layout.frames[node.id])
                XCTAssertTrue(canvas.contains(frame), node.title)
                for other in forest.nodes.dropFirst(index + 1) {
                    let second = try XCTUnwrap(layout.frames[other.id])
                    XCTAssertFalse(frame.intersects(second), "\(node.title) / \(other.title)")
                }
                let children = try (forest.children[node.id] ?? []).map { try XCTUnwrap(layout.frames[$0]) }
                guard let first = children.first, let last = children.last else { continue }
                XCTAssertTrue(children.allSatisfy { $0.minY > frame.maxY && $0.minY == first.minY })
                for (left, right) in zip(children, children.dropFirst()) { XCTAssertLessThan(left.maxX, right.minX) }
                XCTAssertEqual(frame.midX, (first.midX + last.midX) / 2, accuracy: 0.5)
            }
        }
    }

    func testChildStaysNearItsParentBesideATallLeafWithoutChangingTasks() throws {
        let project = DeskProject(name: "Учёба")
        let parent = task("Книга", in: project.name, order: 0)
        let child = task("Прочитать следующую главу", in: project.name, under: parent, order: 1)
        child.nextStep = "- [ ] Записать основные мысли после чтения"
        let sibling = task("Подготовить подробный план следующего этапа обучения и проверить все оставшиеся вопросы",
                           in: project.name, order: 2)
        sibling.nextStep = "- [ ] Сверить список изменённых параметров и записать оставшиеся вопросы для совместного обсуждения"
        let tasks = [parent, child, sibling]
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        context.autosaveEnabled = false
        context.insert(project)
        for item in tasks { context.insert(item) }
        try context.save()

        let titles = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.title) })
        let steps = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.nextStep) })
        let parents = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.parentTaskID) })

        for width: CGFloat in [340, 720, 1248] {
            let forest = DeskFlowForest(projects: [project], tasks: tasks)
            let layout = DeskFlowForestLayout(forest: forest, width: width)
            let parentFrame = try XCTUnwrap(layout.frames[.task(parent.id)])
            let childFrame = try XCTUnwrap(layout.frames[.task(child.id)])
            let siblingFrame = try XCTUnwrap(layout.frames[.task(sibling.id)])
            XCTAssertEqual(parentFrame.minY, siblingFrame.minY)
            XCTAssertGreaterThan(childFrame.minY, parentFrame.maxY)
            XCTAssertLessThan(childFrame.minY, siblingFrame.maxY,
                              "A tall leaf must not push down the neighbouring branch's child.")
            let frames = Array(layout.frames.values)
            for (index, frame) in frames.enumerated() {
                for other in frames.dropFirst(index + 1) { XCTAssertFalse(frame.intersects(other)) }
            }

            let stored = try context.fetch(FetchDescriptor<FocusTask>())
            XCTAssertEqual(Set(stored.map(\.id)), Set(tasks.map(\.id)))
            XCTAssertFalse(context.hasChanges)
            for item in stored {
                XCTAssertEqual(item.title, titles[item.id])
                XCTAssertEqual(item.nextStep, steps[item.id]!)
                XCTAssertEqual(item.parentTaskID, parents[item.id]!)
            }
        }
    }

    func testTwentyLeafTasksKeepInlineStepsAndJournalWhenReopeningAndResizingFlow() throws {
        let projects = ["Учёба и чтение", "Focus Desk", "Работа с клиентами", "Личные дела"]
            .map { DeskProject(name: $0) }
        let container = try PersistenceController.makeModelContainer(inMemory: true)
        let context = container.mainContext
        context.autosaveEnabled = false
        var tasks: [FocusTask] = []
        let timestamp = Date(timeIntervalSince1970: 1_800_000_000)
        for project in projects {
            context.insert(project)
            for number in 1...5 {
                let item = task("Подготовить подробный план следующего этапа работы над проектом «\(project.name)», часть \(number)",
                                in: project.name, order: tasks.count)
                item.nextStep = "- [ ] Сверить список изменённых параметров и записать оставшиеся вопросы\n"
                    + "- [x] Подготовить материалы для совместного обсуждения\n"
                    + "- [ ] Согласовать результаты проверки с участниками проекта"
                let entry = ProgressEntry(note: "**Результат:** подготовлены материалы для следующего этапа.",
                                          timestamp: timestamp, task: item)
                let first = StepRecord()
                item.stepRecords = [first, StepRecord(), StepRecord(predecessor: first.id),
                                    StepRecord(journalEntry: entry.id)]
                item.entries = [entry]
                context.insert(item)
                tasks.append(item)
            }
        }
        tasks[1].predecessorID = tasks[0].id
        try context.save()

        let taskIDs = Set(tasks.map(\.id))
        let sources = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.nextStep) })
        let records = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.stepRecords) })
        let journalIDs = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.entries.map(\.id)) })
        let notes = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.entries.map(\.note)) })

        for width: CGFloat in [340, 720, 920, 1248, 720] {
            let forest = DeskFlowForest(projects: projects, tasks: tasks)
            let layout = DeskFlowForestLayout(forest: forest, width: width)
            let canvas = CGRect(origin: .zero, size: layout.size)
            XCTAssertEqual(forest.roots.count, 4)
            XCTAssertEqual(forest.nodes.count, 24)
            XCTAssertEqual(Set(forest.nodes.map(\.id)).count, 24)
            XCTAssertEqual(forest.pendingSteps.count, 20)
            for project in projects {
                let root = try XCTUnwrap(layout.frames[.project(project.key)])
                let children = try XCTUnwrap(forest.children[.project(project.key)])
                XCTAssertEqual(children.count, 5)
                for child in children {
                    let node = try XCTUnwrap(forest.nodes.first { $0.id == child })
                    let frame = try XCTUnwrap(layout.frames[child])
                    XCTAssertTrue(forest.canStartTimer(on: node))
                    XCTAssertNil(forest.children[child])
                    XCTAssertGreaterThan(frame.minY, root.maxY)
                    XCTAssertGreaterThanOrEqual(frame.height, 150)
                    XCTAssertLessThanOrEqual(frame.height, 250)
                    XCTAssertTrue(canvas.contains(frame))
                }
            }
            let frames = Array(layout.frames.values)
            for (index, frame) in frames.enumerated() {
                for other in frames.dropFirst(index + 1) { XCTAssertFalse(frame.intersects(other)) }
            }

            let stored = try context.fetch(FetchDescriptor<FocusTask>())
            XCTAssertEqual(stored.count, 20)
            XCTAssertEqual(Set(stored.map(\.id)), taskIDs)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<ProgressEntry>()), 20)
            XCTAssertFalse(context.hasChanges)
            for item in stored {
                XCTAssertNil(item.parentTaskID)
                XCTAssertEqual(item.nextStep, sources[item.id]!)
                XCTAssertEqual(item.stepRecords, records[item.id]!)
                XCTAssertEqual(item.entries.map(\.id), journalIDs[item.id])
                XCTAssertEqual(item.entries.map(\.note), notes[item.id])
                XCTAssertEqual(item.entries.first?.timestamp, timestamp)
                XCTAssertEqual(item.entries.first?.task?.id, item.id)
            }
        }
    }

    private func task(_ title: String, in project: String?, under parent: FocusTask? = nil, order: Int) -> FocusTask {
        let task = FocusTask(title: title, sortOrder: order)
        task.projectName = project
        task.parentTaskID = parent?.id
        return task
    }
}
#endif
