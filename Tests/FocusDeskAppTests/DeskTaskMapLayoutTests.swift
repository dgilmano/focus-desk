#if DEBUG
import AppKit
import FocusDeskCore
import XCTest
@testable import FocusDesk

final class DeskTaskMapLayoutTests: XCTestCase {
    @MainActor func testInlineNameEditorStaysCompactAndFitsAtEveryEdge() {
        for width: CGFloat in [160, 320, 900] {
            let canvas = CGSize(width: width, height: 220)
            let bounds = CGRect(origin: .zero, size: canvas)
            for anchor in [CGPoint.zero, CGPoint(x: width / 2, y: 110), CGPoint(x: width, y: 220)] {
                let frame = DeskMapNameEditor.frame(at: anchor, in: canvas)
                XCTAssertTrue(bounds.contains(frame))
                XCTAssertEqual(frame.width, min(190, width))
                XCTAssertEqual(frame.height, 32)
                if anchor.x == width / 2 {
                    XCTAssertEqual(frame.midX, anchor.x)
                    XCTAssertEqual(frame.midY, anchor.y)
                }
            }
        }
    }

    func testRepeatedTagsShareOneClusterAndNodesKeepListOrder() {
        let tags: [String?] = ["Design", "Build", "design", nil, "BUILD", nil]
        let items = tags.map(item)
        let layout = DeskTaskMapLayout(items: items, width: 700)
        XCTAssertEqual(layout.groups.map(\.indices), [[0, 2], [1, 4], [3, 5]])
        XCTAssertEqual(layout.groups.last?.name, "Untagged")
        XCTAssertLessThan(layout.nodes[0].center.x, layout.nodes[1].center.x)
        XCTAssertGreaterThan(layout.nodes[3].center.y, layout.nodes[1].center.y)
    }

    func testLongLabelsRemainSelectableWithUnevenGroupsAndNarrowWindows() {
        let tags: [String?] = Array(repeating: "Build", count: 12) + [nil, "Design", "Work", "Study", "Other", "Life"]
        let items = tags.map(item)
        for width: CGFloat in [320, 380, 760, 1200] {
            let layout = DeskTaskMapLayout(items: items, width: width)
            let bounds = CGRect(x: 0, y: 0, width: width, height: layout.mapHeight)
            var previous: [CGRect] = []
            for node in layout.nodes {
                let button = node.chipBounds
                XCTAssertTrue(bounds.contains(button))
                XCTAssertFalse(previous.contains { $0.intersects(button) })
                previous.append(button)
            }
        }
    }

    func testProjectMembershipUsesEveryEnabledTagAndIncludesCompletedTasks() throws {
        let layout = DeskTaskMapLayout(items: ["My Project", nil, "Untagged"].map(item), width: 700)
        let project = try XCTUnwrap(layout.groups.first { $0.tag == "My Project" })
        let untagged = try XCTUnwrap(layout.groups.first { $0.tag == nil })
        let namedUntagged = try XCTUnwrap(layout.groups.first { $0.tag == "Untagged" })
        let task = FocusTask(title: "Review", sortOrder: 0, completedAt: Date())
        task.tagRecords = [.init(name: "Design"), .init(name: " my PROJECT ", sortOrder: 1)]
        XCTAssertTrue(project.includes(task))
        XCTAssertFalse(untagged.includes(task))

        task.tagRecords = [.init(name: "My Project", isEnabled: false), .init(name: " ")]
        XCTAssertFalse(project.includes(task))
        XCTAssertTrue(untagged.includes(task))
        task.tagRecords = [.init(name: "Untagged")]
        XCTAssertTrue(namedUntagged.includes(task))
        XCTAssertFalse(untagged.includes(task))
    }

    func testBranchesStartAtTheirVisibleParentCardsBeforeAndDuringDrags() throws {
        let tasks = ["Design", "Design", "Design"].map(item)
        let root = tasks[0].id, child = tasks[1].id, sibling = tasks[2].id
        let rows = TaskOutline([
            .init(id: root, parentID: nil, title: "Parent", project: "Design"),
            .init(id: child, parentID: root, title: "Child", project: "Design"),
            .init(id: sibling, parentID: nil, title: "Sibling", project: "Design")
        ]).rows()
        let desk = DeskTaskMapLayout.Group.id(for: "Design")
        for width: CGFloat in [400, 960] {
            let layout = DeskTaskMapLayout(items: tasks, width: width)
            let movedDesk = layout.moving(.init(target: .label(desk), translation: .init(width: 7, height: 14)), items: tasks)
            let movedTask = movedDesk.moving(.init(target: .task(root), translation: .init(width: -18, height: 20)), items: tasks)
            func links(in placed: DeskTaskMapLayout) -> [DeskFlowLink] {
                let frames = Dictionary(uniqueKeysWithValues: placed.visibleTaskIndices.map { (rows[$0].id, placed.nodes[$0].chipBounds) })
                return DeskFlowLink.spreadingBranches(placed.taskLinks(rows: rows, frames: frames, horizontal: width >= DeskTaskMapLayout.horizontalBreakpoint))
            }
            func isOnEdge(_ point: CGPoint, of frame: CGRect) -> Bool {
                frame.insetBy(dx: -0.001, dy: -0.001).contains(point) && !frame.insetBy(dx: 0.001, dy: 0.001).contains(point)
            }
            for placed in [layout, movedDesk, movedTask] {
                let edges = links(in: placed)
                XCTAssertEqual(edges.count, 3)
                let roots = edges.filter { $0.from == .desk(desk) }
                XCTAssertEqual(Set(roots.map(\.id)), [.task(root), .task(sibling)])
                XCTAssertTrue(roots.allSatisfy { isOnEdge($0.start, of: placed.groups[0].labelBounds) })
                XCTAssertNotEqual(roots.first?.start, roots.last?.start)
                let subtask = try XCTUnwrap(edges.first { $0.id == .task(child) })
                XCTAssertEqual(subtask.from, .task(root))
                XCTAssertTrue(isOnEdge(subtask.start, of: placed.nodes[0].chipBounds))
            }
            let collapsed = DeskTaskMapLayout(items: tasks, width: width, clouds: [desk: .init(isCollapsed: true)])
            XCTAssertTrue(links(in: collapsed).isEmpty)
        }
    }

    func testGroupDragKeepsMembersTogetherAfterIndividualDragAndReload() throws {
        let items = ["Design", "Design", "Build"].map(item)
        let base = DeskTaskMapLayout(items: items, width: 700)
        let task = DeskMapDrag.Target.task(items[1].id)
        let individual = base.moving(.init(target: task, translation: CGSize(width: 27, height: 14)), items: items)
        XCTAssertEqual(individual.nodes[1].center.x - base.nodes[1].center.x, 27)
        XCTAssertEqual(individual.nodes[0].center, base.nodes[0].center)

        var saved = DeskMapArrangement()
        saved.remember(task, in: individual, items: items, width: 700)
        let group = DeskMapDrag.Target.group(base.groups[0].id)
        let moved = base.placing(saved, items: items, width: 700)
            .moving(.init(target: group, translation: CGSize(width: 40, height: 15)), items: items)
        for i in [0, 1] {
            XCTAssertEqual(moved.nodes[i].center.x - individual.nodes[i].center.x, 40, accuracy: 0.001)
            XCTAssertEqual(moved.nodes[i].center.y - individual.nodes[i].center.y, 15, accuracy: 0.001)
        }
        XCTAssertEqual(moved.nodes[2].center, base.nodes[2].center)
        saved.remember(group, in: moved, items: items, width: 700)
        let persisted = try JSONDecoder().decode(DeskMapArrangement.self, from: JSONEncoder().encode(saved))
        let reloaded = base.placing(persisted, items: items, width: 700)
        XCTAssertEqual(reloaded.groups[0].label.x, moved.groups[0].label.x, accuracy: 0.001)
        for i in items.indices {
            XCTAssertEqual(reloaded.nodes[i].center.x, moved.nodes[i].center.x, accuracy: 0.001)
            XCTAssertEqual(reloaded.nodes[i].center.y, moved.nodes[i].center.y, accuracy: 0.001)
        }
    }

    func testParentAndDeskCanCrossOriginalBoundsAndKeepTheirPositionsAfterReopening() throws {
        let items = [nil, "Untagged", nil].map(item)
        let width: CGFloat = 900
        let layout = DeskTaskMapLayout(items: items, width: width)
        XCTAssertNotEqual(layout.groups[0].id, layout.groups[1].id)
        let desk = DeskMapDrag.Target.group(layout.groups[0].id)
        let parent = DeskMapDrag.Target.task(items[0].id)
        let delta = CGSize(width: width, height: -layout.mapHeight)
        let movedDesk = layout.moving(.init(target: desk, translation: delta), items: items)
        XCTAssertEqual(movedDesk.groups[0].labelBounds, layout.groups[0].labelBounds.offsetBy(dx: delta.width, dy: delta.height))
        XCTAssertEqual(movedDesk.nodes[0].chipBounds, layout.nodes[0].chipBounds.offsetBy(dx: delta.width, dy: delta.height))
        XCTAssertEqual(movedDesk.nodes[1].center, layout.nodes[1].center)
        var saved = DeskMapArrangement()
        saved.remember(desk, in: movedDesk, items: items, width: width)
        let moved = movedDesk.moving(.init(target: parent, translation: delta), items: items)
        saved.remember(parent, in: moved, items: items, width: width)
        let persisted = try JSONDecoder().decode(DeskMapArrangement.self, from: JSONEncoder().encode(saved))
        for newWidth: CGFloat in [width, 320] {
            let reopened = DeskTaskMapLayout(items: items, width: newWidth).placing(persisted, items: items, width: newWidth)
            let point = reopened.nodes[0].center
            XCTAssertEqual(point.x / newWidth, moved.nodes[0].center.x / width, accuracy: 0.0001)
            XCTAssertEqual(point.y / reopened.mapHeight, moved.nodes[0].center.y / layout.mapHeight, accuracy: 0.0001)
            XCTAssertLessThan(reopened.groups[0].labelBounds.maxY, 0)
            XCTAssertLessThan(point.y, reopened.groups[0].label.y)
            let viewport = CGSize(width: newWidth, height: 220)
            let camera = DeskMapCamera.working(selected: reopened.nodes[0].chipBounds, in: viewport)
            XCTAssertTrue(CGRect(origin: camera.worldPoint(.zero, in: viewport), size: viewport)
                .insetBy(dx: -0.001, dy: -0.001).contains(reopened.nodes[0].chipBounds))
        }
    }

    func testLabelDragPersistsRelativeToTheCloudThroughGroupDragRenameAndResize() throws {
        let items = ["Learning", "Learning", "Sport"].map(item)
        let base = DeskTaskMapLayout(items: items, width: 720)
        let group = base.groups[0]
        let label = DeskMapDrag.Target.label(group.id)
        let moved = base.moving(.init(target: label, translation: CGSize(width: 28, height: 25)), items: items)
        XCTAssertEqual(moved.groups[0].label, CGPoint(x: group.label.x + 28, y: group.label.y + 25))
        XCTAssertEqual(moved.groups[0].center, group.center)
        XCTAssertEqual(moved.nodes.map(\.center), base.nodes.map(\.center))
        XCTAssertEqual(moved.groups[1].label, base.groups[1].label)
        var saved = DeskMapArrangement()
        saved.remember(label, in: moved, items: items, width: 720)
        let cloud = DeskMapDrag.Target.group(group.id)
        let both = base.placing(saved, items: items, width: 720)
            .moving(.init(target: cloud, translation: CGSize(width: 20, height: 12)), items: items)
        saved.remember(cloud, in: both, items: items, width: 720)
        let restored = base.placing(saved, items: items, width: 720)
        XCTAssertEqual(restored.groups[0].center.y, both.groups[0].center.y, accuracy: 0.0001)
        XCTAssertEqual(restored.groups[0].label.x, both.groups[0].label.x, accuracy: 0.0001)
        XCTAssertEqual(restored.groups[0].label.y, both.groups[0].label.y, accuracy: 0.0001)
        saved.renameGroup(from: group.id, to: "tag:reading")
        XCTAssertNil(saved.groups[group.id])
        XCTAssertNil(saved.labels[group.id])
        XCTAssertNotNil(saved.groups["tag:reading"])
        XCTAssertNotNil(saved.labels["tag:reading"])

        let delta = CGSize(width: -220, height: -280)
        let free = base.moving(.init(target: label, translation: delta), items: items)
        XCTAssertEqual(free.groups[0].labelBounds, group.labelBounds.offsetBy(dx: delta.width, dy: delta.height))
        XCTAssertEqual(free.groups[0].haloBounds, group.haloBounds.offsetBy(dx: delta.width, dy: delta.height))
        XCTAssertEqual(free.nodes.map(\.center), base.nodes.map(\.center))
        var positions = DeskMapArrangement()
        positions.remember(label, in: free, items: items, width: 720)
        let restoredLabel = base.placing(positions, items: items, width: 720).groups[0].label
        XCTAssertEqual(restoredLabel.x, free.groups[0].label.x, accuracy: 0.0001)
        XCTAssertEqual(restoredLabel.y, free.groups[0].label.y, accuracy: 0.0001)
        let drop = DeskMapDrag(target: .task(items[2].id), translation: .zero, location: restoredLabel)
        XCTAssertEqual(free.dropTarget(for: drop, items: items)?.id, group.id)
    }

    func testExistingMapPreferencesWithoutLabelOffsetsStillLoad() throws {
        let items = ["Sport"].map(item)
        let base = DeskTaskMapLayout(items: items, width: 500)
        var arranged = DeskMapArrangement()
        arranged.tasks[items[0].id] = CGPoint(x: 0.2, y: 0.4)
        arranged.groups["tag:sport"] = CGPoint(x: 0.6, y: 0.3)
        let data = try JSONEncoder().encode(arranged)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacy.removeValue(forKey: "labels")
        legacy.removeValue(forKey: "stepOffsets")
        legacy.removeValue(forKey: "expandedTasks")
        legacy.removeValue(forKey: "clouds")
        let decoded = try JSONDecoder().decode(DeskMapArrangement.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertEqual(decoded, arranged)
        let restored = base.placing(decoded, items: items, width: 500)
        XCTAssertEqual(restored.groups[0].label.x, 300, accuracy: 0.001)
        XCTAssertEqual(restored.nodes[0].center.x, 100, accuracy: 0.001)
        XCTAssertEqual(restored.nodes[0].center.y, base.mapHeight * 0.4, accuracy: 0.001)
    }

    func testMapReopensWithItsExpandedTasksAndManualPositions() throws {
        let parent = UUID(), child = UUID()
        var arrangement = DeskMapArrangement(expandedTasks: [parent, child])
        arrangement.tasks[child] = CGPoint(x: 0.3, y: 0.7)
        let saved = try JSONEncoder().encode(arrangement)
        let reopened = try JSONDecoder().decode(DeskMapArrangement.self, from: saved)
        XCTAssertEqual(reopened, arrangement)
        XCTAssertEqual(DeskMapArrangement(expandedTasks: reopened.expandedTasks).expandedTasks, [parent, child])
    }

    func testDeskCardDistinguishesFoldFromSlowRenameAndIgnoresOtherDesks() {
        var clicks = DeskMapClicks()
        let study = DeskMapObject.project("Study")
        XCTAssertEqual(clicks.record(study, at: 1, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(study, at: 1.2, doubleClickInterval: 0.5), .doubleClick)
        XCTAssertEqual(clicks.record(study, at: 2, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(study, at: 2.8, doubleClickInterval: 0.5), .rename)
        XCTAssertEqual(clicks.record(study, at: 3, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(.project("Sport"), at: 3.1, doubleClickInterval: 0.5), .select)
    }

    func testFoldingCloudHidesOnlyItsTasksAndStepsAndKeepsPlacement() throws {
        var work = item("Work"), study = item("Study")
        work.steps = NextStepChecklist("Review draft").items
        study.steps = NextStepChecklist("Read chapter").items
        let items = [work, item("Work"), study]
        let plain = DeskTaskMapLayout(items: items, width: 680)
        let key = DeskTaskMapLayout.Group.projectID("Work")
        var saved = DeskMapArrangement(expandedTasks: [work.id, study.id])
        saved.tasks[work.id] = CGPoint(x: 0.2, y: 0.6)
        saved.clouds[key] = .init(isCollapsed: true, color: "purple", symbol: "briefcase")
        let folded = DeskTaskMapLayout(items: items, width: 680, clouds: saved.clouds).placing(saved, items: items, width: 680)
        XCTAssertEqual(folded.visibleTaskIndices, [2])
        XCTAssertEqual(folded.groups[0].center, plain.groups[0].center)
        XCTAssertEqual(folded.groups[0].palette, .purple)
        XCTAssertLessThan(folded.groups[0].haloBounds.width, plain.groups[0].haloBounds.width)
        XCTAssertEqual(DeskMapSteps(layout: folded, items: items, width: 680).leaves.map(\.id.task), [study.id])
        var restored = try JSONDecoder().decode(DeskMapArrangement.self, from: JSONEncoder().encode(saved))
        restored.clouds[key]?.isCollapsed = false
        let open = DeskTaskMapLayout(items: items, width: 680, clouds: restored.clouds).placing(restored, items: items, width: 680)
        XCTAssertEqual(open.visibleTaskIndices, [0, 1, 2])
        XCTAssertEqual(open.nodes[0].center, folded.nodes[0].center)
        XCTAssertEqual(DeskMapSteps(layout: open, items: items, width: 680).leaves.map(\.id.task), [work.id, study.id])
        restored.renameGroup(from: key, to: "tag:new")
        restored.resetPositions()
        XCTAssertEqual(restored.clouds["tag:new"]?.symbol, "briefcase")
        XCTAssertEqual(restored.clouds["tag:new"]?.color, "purple")
        XCTAssertNil(restored.clouds[key])
        XCTAssertEqual(restored.expandedTasks, saved.expandedTasks)
    }

    func testDropTargetsUseThePointerAndThePlacedCloudIncludingEmptyProjects() throws {
        let items = ["Learning", "Learning", nil, "Untagged"].map(item)
        let layout = DeskTaskMapLayout(items: items, width: 720, projects: ["Learning", "Sport"])
        let source = try XCTUnwrap(layout.groups.first { $0.tag == "Learning" })
        let sport = try XCTUnwrap(layout.groups.first { $0.tag == "Sport" })
        XCTAssertTrue(sport.indices.isEmpty)
        let shifted = layout.moving(.init(target: .group(sport.id), translation: CGSize(width: 48, height: 15)),
                                    items: items)
        let target = try XCTUnwrap(shifted.groups.first { $0.id == sport.id })
        func drop(at point: CGPoint) -> String? {
            shifted.dropTarget(for: .init(target: .task(items[0].id), translation: .zero, location: point), items: items)?.id
        }
        XCTAssertEqual(drop(at: target.center), sport.id)
        XCTAssertEqual(drop(at: target.label), sport.id)
        XCTAssertNil(drop(at: source.center))
        XCTAssertNil(drop(at: CGPoint(x: -20, y: -20)))
        let unassigned = try XCTUnwrap(shifted.groups.first { $0.tag == nil })
        XCTAssertEqual(drop(at: unassigned.center), "untagged")
        let named = try XCTUnwrap(shifted.groups.first { $0.tag == "Untagged" })
        XCTAssertEqual(drop(at: named.center), "tag:untagged")
        let newItems = ["Sport", "Learning", nil, "Untagged"].map(item)
        let newLayout = DeskTaskMapLayout(items: newItems, width: 720, projects: ["Sport"], groupOrder: layout.groups.map(\.id))
        XCTAssertEqual(layout.groups.map(\.id), newLayout.groups.map(\.id))
    }

    func testSubtasksAreHiddenUntilEveryAncestorIsExpanded() {
        let root = UUID(), child = UUID(), nested = UUID(), other = UUID(), orphan = UUID()
        let outline = TaskOutline([
            .init(id: nested, parentID: child, title: "Verify", project: "Build"),
            .init(id: other, parentID: root, title: "Other project", project: "Study"),
            .init(id: orphan, parentID: UUID(), title: "Open child", project: "Build"),
            .init(id: root, parentID: nil, title: "Ship", project: "BUILD"),
            .init(id: child, parentID: root, title: "Package", project: "Build")
        ])
        XCTAssertEqual(outline.rows(expanded: []).map(\.id), [other, orphan, root])
        XCTAssertEqual(outline.rows(expanded: [child]).map(\.id), [other, orphan, root])
        XCTAssertEqual(outline.rows(expanded: [root]).map(\.id), [other, orphan, root, child])
        XCTAssertEqual(outline.rows(expanded: [root, child]).map(\.depth), [0, 0, 0, 1, 2])
        XCTAssertEqual(outline.path(to: nested), "Ship › Package › Verify")
        XCTAssertEqual(outline.rows().map(\.id), [other, orphan, root, child, nested])
        let cycle = TaskOutline([.init(id: root, parentID: child, title: "A", project: ""),
                                 .init(id: child, parentID: root, title: "B", project: "")])
        XCTAssertEqual(cycle.rows().map(\.id), [root, child])
    }

    func testStepClustersRespectTaskPositionsCanvasEdgesAndOtherBranches() {
        var items = ["Work", "Home", "Work", "Home"].map(item)
        let checklist = NextStepChecklist("1. Prepare\n- [x] Check\n- [ ] Ship")
        for i in items.indices { items[i].steps = checklist.items }
        for width: CGFloat in [270, 400, 760, 1000] {
            let base = DeskTaskMapLayout(items: items, width: width)
            let drag = DeskMapDrag(target: .task(items[0].id), translation: CGSize(width: 100, height: 94))
            for layout in [base, base.moving(drag, items: items)] {
                let cluster = DeskMapSteps(layout: layout, items: items, width: width)
                let area = CGRect(x: 0, y: 0, width: width, height: cluster.height)
                var occupied = layout.nodes.map(\.chipBounds) + layout.groups.map(\.labelBounds)
                XCTAssertEqual(cluster.leaves.count, 12)
                XCTAssertEqual(Set(cluster.leaves.map(\.id)).count, 12)
                for leaf in cluster.leaves {
                    XCTAssertTrue(area.contains(leaf.frame))
                    XCTAssertFalse(occupied.contains { $0.intersects(leaf.frame) })
                    occupied.append(leaf.frame)
                    let index = items.firstIndex { $0.id == leaf.id.task }!
                    XCTAssertEqual(leaf.parent, layout.nodes[index].center)
                    XCTAssertEqual(leaf.step.text, checklist.items[leaf.id.index].text)
                }
            }
        }
    }

    func testFastAndDeliberateClicksAreExclusiveAndTargetTheSameTask() {
        var clicks = DeskMapClicks()
        let a = DeskMapObject.task(UUID()), b = DeskMapObject.project("Build")
        XCTAssertEqual(clicks.record(a, at: 1, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(a, at: 1.2, doubleClickInterval: 0.5), .doubleClick)
        XCTAssertEqual(clicks.record(a, at: 1.3, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(a, at: 2.1, doubleClickInterval: 0.5), .rename)
        XCTAssertEqual(clicks.record(a, at: 3, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(b, at: 3.2, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(b, at: 5, doubleClickInterval: 0.5), .select)
        let owner = UUID()
        let step = DeskMapObject.step(.init(task: owner, index: 0))
        XCTAssertEqual(clicks.record(.task(owner), at: 6, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(step, at: 6.8, doubleClickInterval: 0.5), .select)
        XCTAssertEqual(clicks.record(step, at: 7.6, doubleClickInterval: 0.5), .rename)
    }

    func testDraggedStepFollowsPointerAndParentAndRestoresAcrossCanvasEdges() throws {
        var task = item("Work")
        task.steps = NextStepChecklist("Prepare\nSend").items
        let width: CGFloat = 700
        let layout = DeskTaskMapLayout(items: [task], width: width)
        let base = DeskMapSteps(layout: layout, items: [task], width: width)
        let original = base.leaves[0]
        let translation = CGSize(width: -36, height: -30)
        let drag = DeskMapDrag(target: .step(original.key), translation: translation)
        let moved = base.moving(drag)
        let leaf = moved.leaves[0]
        XCTAssertEqual(leaf.frame, original.frame.offsetBy(dx: -36, dy: -30))
        XCTAssertEqual(leaf.parent, original.parent)
        XCTAssertTrue(leaf.isManuallyPlaced)
        XCTAssertEqual(moved.leaves[1].frame, base.leaves[1].frame)
        XCTAssertFalse(moved.leaves[1].isManuallyPlaced)
        XCTAssertNil(layout.dropTarget(for: drag, items: [task]))

        var arrangement = DeskMapArrangement()
        arrangement.stepOffsets[leaf.key] = leaf.offsetFromParent
        XCTAssertFalse(arrangement.isEmpty)
        let restored = try JSONDecoder().decode(DeskMapArrangement.self, from: JSONEncoder().encode(arrangement))
        let reopened = DeskMapSteps(layout: layout, items: [task], width: width, offsets: restored.stepOffsets)
        XCTAssertEqual(reopened.leaves[0].frame, leaf.frame)
        for target in [DeskMapDrag.Target.task(task.id), .group(layout.groups[0].id)] {
            let shifted = layout.moving(.init(target: target, translation: CGSize(width: 20, height: 15)), items: [task])
            let branch = DeskMapSteps(layout: shifted, items: [task], width: width, offsets: restored.stepOffsets)
            XCTAssertEqual(branch.leaves[0].frame, leaf.frame.offsetBy(dx: 20, dy: 15))
            XCTAssertEqual(branch.leaves[0].parent, shifted.nodes[0].center)
        }
        let unbounded = reopened.moving(.init(target: .step(leaf.key), translation: CGSize(width: -4000, height: 4000)))
        XCTAssertEqual(unbounded.leaves[0].frame, leaf.frame.offsetBy(dx: -4000, dy: 4000))
        let narrow = DeskTaskMapLayout(items: [task], width: 260)
        let narrowBranch = DeskMapSteps(layout: narrow, items: [task], width: 260, offsets: restored.stepOffsets)
        XCTAssertEqual(narrowBranch.leaves[0].offsetFromParent, leaf.offsetFromParent)
    }

    func testSelectedStepsAcrossTasksMoveAsAUnitBeyondCanvasEdgesAndRestore() throws {
        var work = item("Work"), study = item("Study")
        work.steps = NextStepChecklist("Build\nShip").items
        study.steps = NextStepChecklist("Approve").items
        let items = [work, study]
        let width: CGFloat = 740
        let layout = DeskTaskMapLayout(items: items, width: width)
        let base = DeskMapSteps(layout: layout, items: items, width: width)
        let a = base.leaves[0], b = base.leaves[2], other = base.leaves[1]
        let selection: Set = [a.key, b.key]
        let wholeMap = CGRect(x: 0, y: 0, width: width, height: base.height)
        XCTAssertEqual(base.keys(intersecting: a.frame), [a.key])
        XCTAssertEqual(base.keys(intersecting: wholeMap), Set(base.leaves.map(\.key)))
        let groupDrag = DeskMapDrag(target: .step(b.key), translation: CGSize(width: 8000, height: -8000))
        let moved = base.moving(groupDrag, selection: selection)
        let dx = moved.leaves[0].frame.minX - a.frame.minX
        let dy = moved.leaves[0].frame.minY - a.frame.minY
        XCTAssertEqual(moved.leaves[2].frame, b.frame.offsetBy(dx: dx, dy: dy))
        XCTAssertEqual(moved.leaves[1].frame, other.frame)
        XCTAssertEqual(dx, groupDrag.translation.width)
        XCTAssertEqual(dy, groupDrag.translation.height)
        var saved = DeskMapArrangement()
        for leaf in moved.leaves where selection.contains(leaf.key) { saved.stepOffsets[leaf.key] = leaf.offsetFromParent }
        let restored = try JSONDecoder().decode(DeskMapArrangement.self, from: JSONEncoder().encode(saved))
        let reopened = DeskMapSteps(layout: layout, items: items, width: width, offsets: restored.stepOffsets)
        XCTAssertEqual(reopened.leaves.map(\.frame), moved.leaves.map(\.frame))

        let single = base.moving(DeskMapDrag(target: .step(other.key), translation: CGSize(width: 4, height: 7)),
                                 selection: selection)
        XCTAssertEqual(single.leaves[0].frame, a.frame)
        XCTAssertEqual(single.leaves[2].frame, b.frame)
        XCTAssertEqual(single.leaves[1].frame, other.frame.offsetBy(dx: 4, dy: 7))
    }

    func testStepPlacementSurvivesReorderingAndInlineRenameWithDuplicateNames() {
        let task = UUID()
        let labels = ["Plan", "Check", "Check"]
        let keys = DeskMapSteps.PlacementKey.keys(task: task, labels: labels)
        XCTAssertNotEqual(keys[1], keys[2])
        var saved = DeskMapArrangement()
        for i in keys.indices { saved.stepOffsets[keys[i]] = CGSize(width: i * 10, height: i * 15) }
        let previous = saved.stepOffsets
        let reordered = DeskMapSteps.PlacementKey.keys(task: task, labels: ["New", "Check", "Plan", "Check"])
        XCTAssertEqual(reordered[2], keys[0])
        XCTAssertEqual(reordered[3], keys[2])
        XCTAssertNil(previous[reordered[0]])
        saved.renameStep(at: 1, in: task, labels: labels, to: "Plan")
        let renamed = DeskMapSteps.PlacementKey.keys(task: task, labels: ["Plan", "Plan", "Check"])
        for i in keys.indices { XCTAssertEqual(saved.stepOffsets[renamed[i]], previous[keys[i]]) }
        XCTAssertEqual(saved.stepOffsets.count, 3)
    }

    func testWorkingCameraOpensAtActualSizeWithBothMapColumnsVisible() {
        for size in [CGSize(width: 930, height: 440), CGSize(width: 330, height: 260)] {
            let focusY: CGFloat = 1840
            let camera = DeskMapCamera.working(centerY: focusY, in: size)
            XCTAssertEqual(camera.scale, 1)
            XCTAssertEqual(camera.worldPoint(.zero, in: size), CGPoint(x: 0, y: focusY - size.height / 2))
            XCTAssertEqual(camera.worldPoint(CGPoint(x: size.width, y: size.height / 2), in: size),
                           CGPoint(x: size.width, y: focusY))
            XCTAssertEqual(DeskMapCamera.working(centerY: nil, in: size).origin(in: size), .zero)
        }
    }

    func testRevealingAnOffscreenTaskKeepsManualZoomAndExistingHorizontalContext() {
        let size = CGSize(width: 800, height: 400)
        let base = DeskMapCamera(scale: 2, center: CGPoint(x: 300, y: 600))
        XCTAssertEqual(base.revealing(CGRect(x: 180, y: 540, width: 140, height: 40), in: size), base)
        let lower = CGRect(x: 180, y: 1200, width: 140, height: 40)
        XCTAssertEqual(base.revealing(lower, in: size), DeskMapCamera(scale: 2, center: CGPoint(x: 300, y: lower.midY)))
        let partiallyClipped = CGRect(x: 450, y: 540, width: 140, height: 40)
        let revealed = base.revealing(partiallyClipped, in: size)
        XCTAssertEqual(revealed.worldPoint(CGPoint(x: size.width, y: 0), in: size).x, partiallyClipped.maxX)
        XCTAssertEqual(revealed.center.y, base.center.y)
    }

    func testFitIncludesDistantBranchesAndKeepsPaddingInEitherWindowShape() {
        let bounds = CGRect(x: -30, y: 230, width: 820, height: 14400)
        for size in [CGSize(width: 900, height: 440), CGSize(width: 330, height: 260)] {
            let camera = DeskMapCamera.fit(bounds, in: size)
            let top = camera.worldPoint(CGPoint(x: 16, y: 16), in: size)
            let bottom = camera.worldPoint(CGPoint(x: size.width - 16, y: size.height - 16), in: size)
            XCTAssertLessThanOrEqual(top.x, bounds.minX)
            XCTAssertEqual(top.y, bounds.minY, accuracy: 0.00001)
            XCTAssertGreaterThanOrEqual(bottom.x, bounds.maxX)
            XCTAssertEqual(bottom.y, bounds.maxY, accuracy: 0.00001)
        }
    }

    func testZoomKeepsPointerAnchorAndPanUsesScreenDistanceAtEveryScale() {
        let size = CGSize(width: 720, height: 360)
        let pointer = CGPoint(x: 250, y: 60)
        let base = DeskMapCamera(scale: 0.4, center: CGPoint(x: 580, y: 995))
        for scale: CGFloat in [0.03, 0.5, 1, 2.25, 5] {
            let zoomed = base.zoomed(to: scale, at: pointer, in: size, minimum: 0.1)
            XCTAssertEqual(zoomed.scale, max(0.1, min(3, scale)))
            let anchor = base.worldPoint(pointer, in: size)
            let afterZoom = zoomed.worldPoint(pointer, in: size)
            XCTAssertEqual(anchor.x, afterZoom.x, accuracy: 0.00001)
            XCTAssertEqual(anchor.y, afterZoom.y, accuracy: 0.00001)
            let moved = zoomed.panned(CGSize(width: 60, height: -44))
            let afterPan = moved.worldPoint(CGPoint(x: pointer.x + 60, y: pointer.y - 44), in: size)
            XCTAssertEqual(anchor.x, afterPan.x, accuracy: 0.00001)
            XCTAssertEqual(anchor.y, afterPan.y, accuracy: 0.00001)
        }
    }

    func testWheelAndTrackpadPanTheCanvasWhileCommandZoomsAtThePointer() {
        let size = CGSize(width: 800, height: 400)
        let pointer = CGPoint(x: 180, y: 90)
        let camera = DeskMapCamera(scale: 2, center: CGPoint(x: 500, y: 200))
        func scroll(_ x: CGFloat, _ y: CGFloat, precise: Bool, modifiers: NSEvent.ModifierFlags = []) -> DeskMapCamera {
            camera.scrolled(by: CGSize(width: x, height: y), precise: precise, modifiers: modifiers,
                            at: pointer, in: size, minimum: 0.2)
        }
        XCTAssertEqual(scroll(3.5, -9.25, precise: true), camera.panned(CGSize(width: 3.5, height: -9.25)))
        XCTAssertEqual(scroll(0, -2, precise: false), camera.panned(CGSize(width: 0, height: -28)))
        XCTAssertEqual(scroll(0, 2, precise: false, modifiers: .shift), camera.panned(CGSize(width: 28, height: 0)))
        XCTAssertEqual(scroll(2, 0, precise: false, modifiers: .shift), camera.panned(CGSize(width: 28, height: 0)))
        let zoomed = scroll(0, -1, precise: false, modifiers: .command)
        XCTAssertLessThan(zoomed.scale, camera.scale)
        let anchor = camera.worldPoint(pointer, in: size)
        XCTAssertEqual(zoomed.worldPoint(pointer, in: size).x, anchor.x, accuracy: 0.00001)
        XCTAssertEqual(zoomed.worldPoint(pointer, in: size).y, anchor.y, accuracy: 0.00001)
    }

    func testScrollStaysWithMapOrPageUntilMomentumEnds() {
        var session = DeskMapScrollSession()
        let bounds = CGRect(x: 0, y: 0, width: 958, height: 442)
        let visible = bounds.insetBy(dx: -34, dy: -76)
        let card = CGPoint(x: 375, y: 221)
        let header = CGPoint(x: 47, y: -18)
        func handles(_ point: CGPoint, phase: NSEvent.Phase, momentum: NSEvent.Phase = []) -> Bool {
            session.handles(point, bounds: bounds, visibleRect: visible, phase: phase, momentum: momentum)
        }
        for startsInside in [true, false] {
            let start = startsInside ? card : header
            let end = startsInside ? header : card
            XCTAssertEqual(handles(start, phase: .began), startsInside)
            XCTAssertEqual(handles(end, phase: .changed), startsInside)
            XCTAssertEqual(handles(end, phase: .ended), startsInside)
            XCTAssertEqual(handles(end, phase: [], momentum: .began), startsInside)
            XCTAssertEqual(handles(end, phase: [], momentum: .ended), startsInside)
            XCTAssertEqual(handles(end, phase: []), !startsInside)
        }
        XCTAssertFalse(session.handles(card, bounds: bounds, visibleRect: CGRect(x: 0, y: 250, width: 958, height: 192),
                                       phase: [], momentum: []))
    }

    func testWorkflowSelectionHighlightsOnlyTheDirectConnectorAtTheCardPort() {
        let desk = DeskFlowNode.desk("Work")
        let id = UUID()
        let task = DeskFlowNode.task(id)
        let first = DeskFlowNode.step(.init(task: id, index: 0))
        let next = DeskFlowNode.step(.init(task: UUID(), index: 0))
        let left = CGRect(x: 20, y: 40, width: 140, height: 48)
        let right = left.offsetBy(dx: 240, dy: 0)
        let lower = right.offsetBy(dx: 14, dy: 100)
        let toTask = DeskFlowLink(from: desk, to: task, source: left, target: right, horizontal: true)
        let toStep = DeskFlowLink(from: task, to: first, source: right, target: lower, horizontal: false, stepInlet: true)
        let prerequisite = DeskFlowLink(from: first, to: next, source: lower, target: left, horizontal: true, stepInlet: true)
        XCTAssertEqual(toTask.start, CGPoint(x: left.maxX, y: left.midY))
        XCTAssertEqual(toTask.end, CGPoint(x: right.minX, y: right.midY))
        XCTAssertEqual(toStep.start, CGPoint(x: right.midX, y: right.maxY))
        XCTAssertEqual(toStep.end, CGPoint(x: lower.midX, y: lower.minY))
        XCTAssertEqual(prerequisite.end, CGPoint(x: left.minX, y: left.midY))
        XCTAssertEqual(prerequisite.from, first)
        let links = [toTask, toStep, prerequisite]
        func highlighted(_ selection: Set<DeskFlowNode>) -> [DeskFlowNode] {
            links.filter { selection.contains($0.id) }.map(\.id)
        }
        XCTAssertTrue(highlighted([desk]).isEmpty)
        XCTAssertEqual(highlighted([task]), [task])
        XCTAssertEqual(highlighted([first]), [first])
        XCTAssertEqual(highlighted([next]), [next])
        XCTAssertEqual(highlighted([first, next]), [first, next])
        XCTAssertTrue(highlighted([]).isEmpty)
    }

    private func item(_ tag: String?) -> DeskTaskMapLayout.Item {
        .init(id: UUID(), title: "A long task title", tag: tag, palette: .gray)
    }
}
#endif
