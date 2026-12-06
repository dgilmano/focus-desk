#if DEBUG || FOCUS_DESK_PERSONAL
import FocusDeskCore
import SwiftUI

/// Keep the buttons in task order in both layouts. Only their positions change.
struct DeskTaskMapLayout {
    struct Item: Identifiable {
        let id: UUID
        let title: String
        let tag: String?
        let palette: TaskTagPalette
        var hasChildren = false
        var isSubtask = false
        var nextStep: String?
        var steps: [NextStepChecklist.Item] = []
    }

    struct Group: Identifiable {
        let tag: String?
        static func projectID(_ name: String) -> String { "tag:" + DeskProject.key(for: name) }
        static func id(for tag: String?) -> String { tag.map(projectID) ?? "untagged" }
        var id: String { Self.id(for: tag) }
        var name: String { tag ?? "Untagged" }
        var radius: CGFloat { min(106, width * 0.43) }
        let palette: TaskTagPalette
        var center: CGPoint
        var label: CGPoint
        // Saved group positions in earlier versions used the original label location.
        let labelToHub: CGFloat
        var placementAnchor: CGPoint { CGPoint(x: center.x, y: center.y - labelToHub) }
        let labelWidth: CGFloat
        let width: CGFloat
        let indices: [Int]
        let cloud: DeskMapArrangement.Cloud
        var visibleIndices: [Int] { cloud.isCollapsed ? [] : indices }
        static let labelHeight: CGFloat = 52
        var labelBounds: CGRect {
            CGRect(x: label.x - labelWidth / 2, y: label.y - Self.labelHeight / 2, width: labelWidth, height: Self.labelHeight)
        }
        var haloBounds: CGRect {
            if cloud.isCollapsed {
                return labelBounds.insetBy(dx: -14, dy: -10)
            }
            return CGRect(x: label.x - radius, y: label.y + labelToHub - radius, width: radius * 2, height: radius * 2)
        }

        func includes(_ task: FocusTask) -> Bool {
            if task.projectName != nil {
                return task.deskProjectTag.map { DeskProject.key(for: $0.name) } == tag.map(DeskProject.key)
            }
            let tags = task.enabledTagRecords.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard let tag else { return tags.isEmpty }
            return tags.contains { $0.lowercased() == tag.lowercased() }
        }
    }

    struct Node {
        static let height: CGFloat = 58
        static let disclosureWidth: CGFloat = 25

        var center: CGPoint
        let maxWidth: CGFloat
        let titleWidth: CGFloat
        var chipWidth: CGFloat { maxWidth }
    }

    var groups: [Group]
    var nodes: [Node]
    let mapHeight: CGFloat
    var visibleTaskIndices: [Int] { groups.flatMap(\.visibleIndices).sorted() }

    init(items: [Item], width: CGFloat, projects: [String?] = [], groupOrder: [String] = [],
         clouds: [String: DeskMapArrangement.Cloud] = [:]) {
        // Tag IDs belong to individual tasks. Group by normalized name, as the sidebar does.
        var clusters = Dictionary(grouping: items.indices) { Group.id(for: items[$0].tag) }
            .values.sorted { $0[0] < $1[0] }
            .map { (name: items[$0[0]].tag, indices: $0) }
        var projectIDs = Set(clusters.map { Group.id(for: $0.name) })
        for project in projects where projectIDs.insert(Group.id(for: project)).inserted {
            clusters.append((name: project, indices: []))
        }
        // Keep a drop target in its column when moving the first or last member of a cloud.
        let rank = Dictionary(groupOrder.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: min)
        clusters.sort { (rank[Group.id(for: $0.name)] ?? .max) < (rank[Group.id(for: $1.name)] ?? .max) }
        var groups: [Group] = []
        var nodes = Array(repeating: Node(center: .zero, maxWidth: 0, titleWidth: 0), count: items.count)
        var top: CGFloat = 0
        var start = 0
        while start < clusters.count {
            // Wide maps read left to right. Smaller maps stack branches under their Desk.
            let horizontal = width >= Self.horizontalBreakpoint
            let paired = !horizontal && width >= 570 && start % 3 != 2 && start + 1 < clusters.count
            let count = paired ? 2 : 1
            let columnWidth = width / CGFloat(count)
            let row = clusters[start ..< start + count]
            func slotHeight(_ i: Int) -> CGFloat {
                if horizontal { return max(68, CGFloat(items[i].steps.count) * DeskMapSteps.rowHeight + 12) }
                return 68 + DeskMapSteps.reservedHeight(count: items[i].steps.count, width: columnWidth)
            }
            let tallest = row.map { $0.indices.map(slotHeight).reduce(0, +) }.max() ?? 0
            let height = max(68, tallest) + (horizontal ? 34 : 84) + (paired ? 12 : 0)
            for (column, cluster) in row.enumerated() {
                let members = cluster.indices
                let hasDetail = members.contains { items[$0].isSubtask || !items[$0].steps.isEmpty }
                let cx = horizontal ? max(100, width * (hasDetail ? 0.135 : 0.25)) : columnWidth * (CGFloat(column) + 0.5)
                let stagger: CGFloat = column == 1 ? 12 : 0
                let base = top + 32 + stagger
                let direction: CGFloat = paired && column == 0 ? -1 : 1
                let spread = min(columnWidth * 0.13, 48)
                let cloud = clouds[Group.id(for: cluster.name)] ?? .init()
                let palette = cloud.color.flatMap(TaskTagPalette.init(rawValue:)) ?? members.first.map { items[$0].palette } ?? .blue
                let name = cluster.name ?? "Untagged"
                // Keep the coordinate origin used by saved cloud and title offsets.
                let hubY = base + 39
                groups.append(Group(tag: cluster.name, palette: palette,
                                    center: CGPoint(x: cx, y: hubY),
                                    label: CGPoint(x: cx, y: base), labelToHub: hubY - base,
                                    labelWidth: Self.labelWidth(name, padding: 88, limit: min(horizontal ? 214 : columnWidth - 18, 214)),
                                    width: columnWidth, indices: members, cloud: cloud))
                var slots = members
                if paired && column == 0 && slots.count >= 2 && !slots.contains(where: { items[$0].isSubtask }) {
                    slots.swapAt(0, 1)
                }
                var y = base + (horizontal ? 17 : 86)
                var slotY: [Int: CGFloat] = [:]
                for i in slots {
                    slotY[i] = y
                    y += slotHeight(i)
                }
                for (index, item) in members.enumerated() {
                    let side: CGFloat = index.isMultiple(of: 2) ? -1 : 1
                    let dx = members.count == 1 ? 0 : side * spread * direction
                    let limit = max(1, min(286, horizontal ? width * 0.30 : columnWidth - abs(dx) * 2 - 18))
                    let x = horizontal ? width * (items[item].isSubtask ? 0.595 : hasDetail ? 0.405 : 0.66) : cx + dx
                    // Short names keep the reference card's proportions; long names can use the column.
                    let labelInset: CGFloat = items[item].hasChildren ? 88 : 63
                    let cardWidth = min(limit, max(162, Self.labelWidth(items[item].title, padding: labelInset,
                                                                       limit: limit, fontSize: DeskFlowStyle.titleSize)))
                    nodes[item] = Node(center: CGPoint(x: x, y: slotY[item] ?? base),
                                       maxWidth: cardWidth, titleWidth: Self.labelWidth(items[item].title, padding: items[item].hasChildren ? 36 : 24, limit: limit))
                }
            }
            top += height
            start += count
        }
        self.groups = groups
        self.nodes = nodes
        mapHeight = max(220, top + 10)
    }

    static let horizontalBreakpoint: CGFloat = 820

    func taskLinks(rows: [TaskOutline.Row], frames: [UUID: CGRect], horizontal: Bool) -> [DeskFlowLink] {
        var links: [DeskFlowLink] = []
        for group in groups {
            for index in group.visibleIndices {
                let row = rows[index]
                guard let target = frames[row.id] else { continue }
                if row.depth > 0, let parent = row.item.parentID, let source = frames[parent] {
                    links.append(.init(from: .task(parent), to: .task(row.id), source: source, target: target, horizontal: horizontal))
                } else {
                    links.append(.init(from: .desk(group.id), to: .task(row.id), source: group.labelBounds, target: target, horizontal: horizontal))
                }
            }
        }
        return links
    }

    func dropTarget(for drag: DeskMapDrag, items: [Item]) -> Group? {
        guard case .task(let id) = drag.target, let point = drag.location,
              let item = items.first(where: { $0.id == id }) else { return nil }
        let label = groups.last { $0.labelBounds.contains(point) }
        let hit = label ?? groups.reversed().compactMap { group -> (Group, CGFloat)? in
            let distance = hypot(point.x - group.haloBounds.midX, point.y - group.haloBounds.midY)
            return Path(ellipseIn: group.haloBounds).contains(point) ? (group, distance) : nil
        }.min { $0.1 < $1.1 }?.0
        return hit?.id == Group.id(for: item.tag) ? nil : hit
    }

    private static func labelWidth(_ title: String, padding: CGFloat, limit: CGFloat, fontSize: CGFloat = 11) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: fontSize)]
        return max(1, min(limit, ceil((title as NSString).size(withAttributes: attributes).width) + padding))
    }
}

struct DeskTaskMap: View {
    var tasks: [FocusTask]
    var completedTasks: [FocusTask]
    var projects: [DeskProject]
    var selectedID: UUID?
    var width: CGFloat
    var maximumCanvasHeight: CGFloat = 480
    var openDetails: (FocusTask) -> Void
    var onComplete: (FocusTask) -> Void
    var onTasksChanged: () -> Void
    var onDeleteTask: (UUID, String) -> Void
    var onDeleteProject: (String?) -> Void
    var onSelect: (UUID) -> Void

    @AppStorage(ActivityPreview.isActive ? "previewDeskTaskViewMode" : "deskTaskViewMode")
    private var mode: DeskTaskViewMode = .flow
    @AppStorage(ActivityPreview.isActive ? "previewDeskProjectFilter" : "deskProjectFilter")
    private var scope: String?

    @AppStorage(ActivityPreview.isActive ? "previewDeskMapArrangement" : "deskMapArrangement")
    private var storedArrangement = Data()
    @State private var arrangement = DeskMapArrangement()
    @State private var loadedArrangement = false
    @State private var selectedGroupID: String?
    @State private var editingDeskID: String?
    @State private var hoveredDeskID: String?
    @State private var newProjectDeskID: String?
    @State private var adjustingTimeID: UUID?
    @State private var draftTime: (day: String, minutes: Int)?
    @State private var timeRailBounds = CGRect.null
    @Namespace private var panelSpace
    private var expandedTasks: Set<UUID> {
        get { arrangement.expandedTasks }
        nonmutating set {
            guard newValue != arrangement.expandedTasks else { return }
            var next = arrangement
            next.expandedTasks = newValue
            save(next)
        }
    }
    @State private var clicks = DeskMapClicks()
    @State private var editingName: DeskMapRename?
    @State private var nameText = ""
    @State private var nameError: String?
    @State private var addingUnder: FocusTask?
    @State private var moveError: String?
    @Environment(TaskStore.self) private var taskStore
    @Environment(ActivityStore.self) private var activity
    @FocusState private var mapFocused: Bool
    @State private var selectedSteps: Set<DeskMapSteps.PlacementKey> = []
    @State private var selectionRect: CGRect?
    @GestureState private var drag: DeskMapDrag?
    private struct ConnectionDrag {
        let row: StepRow
        let sources: [UUID: String]
        let location: CGPoint
    }
    @GestureState private var connectionDrag: ConnectionDrag?
    @State private var connectionError: String?
    @Namespace private var mapSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var projectNames: [String] {
        let names = projects.map(\.name) + (tasks + completedTasks).compactMap { $0.deskProjectTag?.name }
        return Dictionary(grouping: names, by: DeskProject.key).values.compactMap(\.first)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func matchesScope(_ task: FocusTask) -> Bool {
        scope == nil || task.deskProjectKey == scope
    }

    private func selectFirstTaskIfNeeded(in candidates: [FocusTask]) {
        if let first = candidates.first, !candidates.contains(where: { $0.id == selectedID }) { onSelect(first.id) }
    }

    var body: some View {
        let allTasks = tasks + completedTasks
        let forest = mode == .flow ? DeskFlowForest(projects: projects, tasks: allTasks, scope: scope) : nil
        let included = { (task: FocusTask) in
            scope == nil || (forest?.projectKeys.contains(task.deskProjectKey ?? "") ?? matchesScope(task))
        }
        let active = tasks.filter(included)
        let completed = completedTasks.filter(included)
        let names = projectNames
        let includesUntagged = mode == .flow &&
            (allTasks.contains { $0.deskProjectKey == nil } || projects.contains { $0.parentDeskKey == "" })
        let choices = names + (includesUntagged ? [""] : [])
        let project = scope.flatMap { key in choices.first { DeskProject.key(for: $0) == key } }
        let openTaskID = adjustingTimeID
        return VStack(alignment: .leading, spacing: 12) {
            DeskTaskViewsHeader(project: project, projectNames: choices, activeCount: active.count,
                                completedCount: completed.count, mode: mode, chooseProject: { name in
                guard finishRename(), closeTimeRail() else { return }
                scope = name.map(DeskProject.key)
                selectedSteps.removeAll()
                selectedGroupID = nil
                if mode == .flow {
                    let scoped = DeskFlowForest(projects: projects, tasks: allTasks, scope: scope)
                    selectFirstTaskIfNeeded(in: tasks.filter { scoped.projectKeys.contains($0.deskProjectKey ?? "") })
                } else { selectFirstTaskIfNeeded(in: tasks.filter(matchesScope)) }
            }, chooseMode: { newMode in
                guard newMode != mode, finishRename(), closeTimeRail() else { return }
                clicks = DeskMapClicks()
                if mode == .flow {
                    if scope == "" { scope = nil }
                    selectFirstTaskIfNeeded(in: tasks.filter(matchesScope))
                }
                mode = newMode
            })
            Divider()
            switch mode {
            case .flow:
                if let forest {
                    DeskTaskFlow(forest: forest, tasks: allTasks, selectedID: selectedID,
                                 width: width, onSelect: onSelect, openDetails: openDetails, onComplete: onComplete, onDeleteTask: onDeleteTask,
                                 onTasksChanged: onTasksChanged)
                        .id(scope)
                }
            case .board:
                DeskKanbanBoard(tasks: active, completedTasks: completed, selectedID: selectedID, width: width,
                                defaultProject: project, onSelect: onSelect, onTasksChanged: onTasksChanged, openDetails: openDetails)
            case .map:
                TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0),
                                       by: activity.activeInterval?.taskID == nil ? 60 : 10)) { clock in
                    map(at: max(clock.date, Date()), project: project)
                }
            }
        }
        .workspacePanel()
        .onChange(of: selectedID, initial: true) { _, id in
            if let id, tasks.contains(where: { $0.id == id }), !active.contains(where: { $0.id == id }) {
                scope = nil
            }
        }
        .onChange(of: choices, initial: true) {
            if let scope, !choices.contains(where: { DeskProject.key(for: $0) == scope }) { self.scope = nil }
        }
        .contentShape(Rectangle())
        .coordinateSpace(name: panelSpace)
        .simultaneousGesture(SpatialTapGesture(coordinateSpace: .named(panelSpace)).onEnded { tap in
            guard let openTaskID, adjustingTimeID == openTaskID, !timeRailBounds.contains(tap.location) else { return }
            closeTimeRail()
        }, including: openTaskID == nil ? .subviews : .all)
    }

    private func map(at now: Date, project: String?) -> some View {
        let tasks = self.tasks.filter(matchesScope)
        let durations = activity.taskDurationsToday(at: now)
        let day = ManualTaskTime.dayKey(for: now)
        let manualMinutes = activity.manualMinutesByDay[day] ?? [:]
        let runningID = activity.activeInterval?.taskID
        let outline = TaskOutline(tasks.map(TaskOutline.Item.init))
        let byID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        let rows = outline.rows(expanded: expandedTasks)
        let displayed = rows.compactMap { byID[$0.id] }
        let directory = Dictionary(uniqueKeysWithValues: projects.map { ($0.key, $0) })
        func deskName(for name: String?) -> String? {
            guard let name, let project = directory[DeskProject.key(for: name)] else { return name }
            guard let key = project.parentDeskKey else { return project.name }
            return directory[key]?.name
        }
        let deskCounts = tasks.reduce(into: [String: Int]()) { counts, task in
            let desk = deskName(for: task.deskProjectTag?.name.trimmingCharacters(in: .whitespacesAndNewlines))
            counts[DeskTaskMapLayout.Group.id(for: desk), default: 0] += 1
        }
        let items = displayed.map { task in
            let tag = task.deskProjectTag
            let steps = NextStepChecklist(task.nextStep ?? "").items
            return DeskTaskMapLayout.Item(id: task.id, title: task.title,
                                          tag: deskName(for: tag?.name.trimmingCharacters(in: .whitespacesAndNewlines)),
                                          palette: .palette(for: tag?.colorName ?? "gray"),
                                          hasChildren: outline.children[task.id] != nil || !steps.isEmpty,
                                          isSubtask: task.parentTaskID != nil,
                                          nextStep: steps.first { !$0.isCompleted }?.text,
                                          steps: expandedTasks.contains(task.id) ? steps : [])
        }
        let desks = project.map { [deskName(for: $0)] } ?? (projects.map { deskName(for: $0.name) } + completedTasks.map { deskName(for: $0.deskProjectTag?.name) })
        let automatic = DeskTaskMapLayout(items: items, width: width, projects: desks.isEmpty && items.isEmpty ? [nil] : desks, groupOrder: arrangement.groupOrder,
                                          clouds: arrangement.clouds)
        let visible = automatic.visibleTaskIndices
        let placed = automatic.placing(arrangement, items: items, width: width)
        let layout = drag.map { placed.moving($0, items: items) } ?? placed
        let destinationID = drag.flatMap { placed.dropTarget(for: $0, items: items)?.id }
        let restingBranches = DeskMapSteps(layout: layout, items: items, width: width, offsets: arrangement.stepOffsets)
        let branches = restingBranches.moving(drag, selection: selectedSteps)
        let movingSteps = drag?.stepKeys(in: selectedSteps) ?? []
        let highlighted = selectionRect.map(branches.keys(intersecting:)) ?? (movingSteps.isEmpty ? selectedSteps : movingSteps)
        let selectedNodes = mapSelection(branches: branches, highlighted: highlighted)
        let dependencies = StepDependencies(self.tasks + completedTasks)
        let stepSources = byID.compactMapValues(\.nextStep)
        let linkTarget = connectionDrag.flatMap { branches.target(at: $0.location) }
        let onDrop = { (finished: DeskMapDrag) in
            commitDrag(finished, placed: placed, branches: restingBranches, items: items)
        }
        let openIndex = visible.first { items[$0].id == adjustingTimeID }
        let railBottom = openIndex.map { layout.nodes[$0].center.y + DeskTaskMapLayout.Node.height / 2 + DeskMapTimeRail.height } ?? 0
        let height = max(branches.height, railBottom)

        let links = workflowLinks(layout: layout, rows: rows, branches: branches, dependencies: dependencies)
        let visibleBounds = canvasBounds(layout: layout, branches: branches, links: links, openIndex: openIndex)
        let selectionFrame = selectedID.flatMap { id -> CGRect? in
            guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
            if let group = layout.groups.first(where: { $0.cloud.isCollapsed && $0.indices.contains(index) }) {
                return group.labelBounds
            }
            return layout.nodes[index].chipBounds
        }
        let mapContent = ZStack(alignment: .topLeading) {
            Group {
                backdrop(layout: layout, links: links, selected: selectedNodes, runningID: runningID, destinationID: destinationID)
                    .frame(width: width, height: branches.height)
                    .transition(.opacity)
                ForEach(layout.groups) { group in
                    cloudViews(group, taskCount: deskCounts[group.id, default: 0], selected: selectedGroupID == group.id || destinationID == group.id,
                               displayed: displayed, onDrop: onDrop)
                }
            }
            ForEach(branches.leaves) { leaf in
                let source = byID[leaf.id.task]?.nextStep ?? ""
                stepButton(leaf, source: source, selected: highlighted.contains(leaf.key), dependencies: dependencies, onDrop: onDrop)
                    .overlay {
                        if linkTarget?.id == leaf.id, let moving = connectionDrag,
                           dependencies.canAttach(moving.row, to: leaf.id) {
                            RoundedRectangle(cornerRadius: DeskFlowStyle.radius).strokeBorder(DeskFlowStyle.ink, lineWidth: 1)
                                .allowsHitTesting(false)
                        }
                    }
                    .opacity(editingName?.object == .step(leaf.id) ? 0 : 1)
                    .position(x: leaf.frame.midX, y: leaf.frame.midY)
                    .zIndex(movingSteps.contains(leaf.key) ? 6 : 2)
            }
            ForEach(branches.leaves.filter { !$0.step.isCompleted }) { leaf in
                if editingName?.object != .step(leaf.id) {
                    connectionHandle(leaf, branches: branches, sources: stepSources)
                        .position(leaf.connector)
                        .zIndex(5)
                }
            }
            ForEach(visible.map { (index: $0, item: items[$0]) }, id: \.item.id) { index, item in
                let node = layout.nodes[index]
                let elapsed = durations[item.id, default: 0]
                let running = item.id == runningID
                let pausedCategory = activity.pausedTaskCategories[item.id]
                taskNode(item, task: displayed[index], node: node, selected: selectedNodes.contains(.task(item.id)),
                         day: day, savedMinutes: manualMinutes[item.id, default: 0],
                         elapsed: elapsed, running: running, pausedCategory: pausedCategory, onDrop: onDrop)
                    .position(x: node.center.x, y: node.center.y + (adjustingTimeID == item.id ? DeskMapTimeRail.height / 2 : 0))
                    .zIndex(adjustingTimeID == item.id ? 7 : drag?.target == .task(item.id) ? 3 : 2)
            }
            Group {
                DeskFlowPorts(links: links)
                    .frame(width: width, height: height)
                    .zIndex(7.5)
            }
            if let rect = selectionRect {
                Rectangle()
                    .fill(FocusDeskStyle.navigationAccent.opacity(0.10))
                    .overlay { Rectangle().strokeBorder(FocusDeskStyle.navigationAccent.opacity(0.8)) }
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(7)
            }
            if let editingName {
                Color.clear.contentShape(Rectangle()).onTapGesture { _ = finishRename() }.zIndex(8)
                let node = editorNode(editingName.object, layout: layout, branches: branches, rows: rows, items: items)
                let frame = DeskMapNameEditor.frame(at: node.center, in: CGSize(width: width, height: height), keepInside: false)
                DeskMapNameEditor(symbol: node.symbol, tint: DeskFlowStyle.ink, label: editingName.field, text: $nameText,
                                  submit: { _ = finishRename() }, cancel: endRename)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .zIndex(9)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .coordinateSpace(name: mapSpace)

        return VStack(alignment: .leading, spacing: 6) {
            if loadedArrangement {
                DeskMapViewport(size: CGSize(width: width, height: min(maximumCanvasHeight, max(220, height))),
                                bounds: visibleBounds, selectedID: selectedID,
                                selectedFrame: selectionFrame,
                                movingNodes: drag != nil || connectionDrag != nil,
                                editing: editingName != nil, marquee: $selectionRect, finishSelection: { rect in
                    selectedSteps = rect.map(branches.keys(intersecting:)) ?? []
                    selectedGroupID = nil
                    clicks = DeskMapClicks()
                    mapFocused = true
                }) { mapContent }
            }
            if let connectionError {
                Text(connectionError).font(.caption).foregroundStyle(.red)
            }
            if let nameError {
                Text(nameError).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if let error = activity.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            HStack {
                if let runningID, let task = byID[runningID] {
                    HStack(spacing: 5) {
                        Circle().fill(DeskFlowStyle.mint).frame(width: 6, height: 6)
                        Text("Tracking · " + task.title).lineLimit(1)
                    }
                }
                Spacer()
                if scope == nil && !arrangement.isEmpty {
                    Button {
                        var next = arrangement
                        next.resetPositions()
                        save(next)
                    } label: { Image(systemName: "arrow.counterclockwise") }
                    .buttonStyle(DeskIconButtonStyle(circular: true))
                    .help("Reset map layout")
                    .accessibilityLabel("Reset map layout")
                }
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .background {
            Color.clear.contentShape(Rectangle()).onTapGesture { mapFocused = true }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($mapFocused)
        .onKeyPress(.escape) {
            guard editingName == nil, !selectedSteps.isEmpty else { return .ignored }
            selectedSteps.removeAll()
            clicks = DeskMapClicks()
            return .handled
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            guard editingName == nil, editingDeskID == nil, newProjectDeskID == nil, adjustingTimeID == nil, visible.count > 1,
                  press.modifiers.intersection([.command, .control, .option, .shift]).isEmpty else {
                return .ignored
            }
            let router = DeskRouter()
            let snapshots = visible.map { displayed[$0].snapshot }
            let neighbor = press.key == .leftArrow
                ? router.previousTask(in: snapshots, before: selectedID)
                : router.nextTask(in: snapshots, after: selectedID)
            guard let neighbor else { return .ignored }
            selectTask(neighbor.id)
            return .handled
        }
        .onAppear { mapFocused = true }
        .onChange(of: selectedID) { _, id in
            if adjustingTimeID != id { closeTimeRail() }
            if let id { expandedTasks.formUnion(outline.ancestors(of: id)) }
            if !selectedSteps.isEmpty && !selectedSteps.contains(where: { $0.task == id }) { selectedSteps.removeAll() }
            if let groupID = selectedGroupID, let group = layout.groups.first(where: { $0.id == groupID }),
               group.indices.first.map({ items[$0].id }) != id { selectedGroupID = nil }
            if clicks.ownerTask != id && selectedGroupID == nil { clicks = DeskMapClicks() }
        }
        .onChange(of: branches.leaves.map(\.key)) { _, keys in
            selectedSteps.formIntersection(keys)
        }
        .onChange(of: day) { closeTimeRail() }
        .onChange(of: visible.map { items[$0].id }) { _, visibleIDs in
            if let adjustingTimeID, !visibleIDs.contains(adjustingTimeID) { closeTimeRail() }
        }
        .sheet(item: $addingUnder, onDismiss: { mapFocused = true }) { parent in
            DeskMapCreationForm(title: "Subtask name", fieldLabel: "Subtask name", actionTitle: "Add subtask") { name in
                let child = try taskStore.createSubtask(named: name, under: parent.id)
                expandedTasks.formUnion(outline.ancestors(of: parent.id))
                expandedTasks.insert(parent.id)
                selectTask(child.id)
                onTasksChanged()
            }
            .frame(width: 340)
        }
        .alert("Could not move task", isPresented: Binding(get: { moveError != nil }, set: { if !$0 { moveError = nil } })) {
            Button("OK") { moveError = nil }
        } message: { Text(moveError ?? "") }
        .onChange(of: storedArrangement, initial: true) {
            arrangement = (try? JSONDecoder().decode(DeskMapArrangement.self, from: storedArrangement)) ?? DeskMapArrangement()
            if !loadedArrangement, let selectedID {
                expandedTasks.formUnion(outline.ancestors(of: selectedID))
            }
            loadedArrangement = true
        }
        .onChange(of: automatic.groups.map(\.id)) { _, ids in
            if let selectedGroupID, !ids.contains(selectedGroupID) { self.selectedGroupID = nil }
            if let editingDeskID, !ids.contains(editingDeskID) { self.editingDeskID = nil }
            if let newProjectDeskID, !ids.contains(newProjectDeskID) { self.newProjectDeskID = nil }
            if let hoveredDeskID, !ids.contains(hoveredDeskID) { self.hoveredDeskID = nil }
        }
    }

    private func connectionHandle(_ leaf: DeskMapSteps.Leaf, branches: DeskMapSteps, sources: [UUID: String]) -> some View {
        Color.clear
            .frame(width: 20, height: 16)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named(mapSpace))
                .updating($connectionDrag) { value, state, _ in
                    state = ConnectionDrag(row: leaf.id, sources: state?.sources ?? sources, location: value.location)
                }
                .onEnded { value in
                    guard let target = branches.target(at: value.location), target.id != leaf.id else { return }
                    let original = connectionDrag?.sources ?? sources
                    guard let source = original[leaf.id.task] else { return }
                    changeDependency(leaf.id, source: source, target: target.id, targetSource: original[target.id.task])
                })
            .help("Drag onto the step that must be completed first.")
            .accessibilityLabel("Prerequisite connector for " + leaf.step.text)
    }

    private func changeDependency(_ row: StepRow, source: String, target: StepRow?, targetSource: String? = nil) {
        do {
            try taskStore.linkStep(row, from: source, to: target, targetSource: targetSource)
            connectionError = nil
        } catch { connectionError = error.localizedDescription }
    }

    private func selectStep(_ leaf: DeskMapSteps.Leaf, extending: Bool) {
        selectedGroupID = nil
        mapFocused = true
        if extending {
            if !selectedSteps.insert(leaf.key).inserted { selectedSteps.remove(leaf.key) }
            clicks = DeskMapClicks()
        } else {
            selectedSteps = [leaf.key]
        }
        if selectedSteps.contains(leaf.key) { onSelect(leaf.id.task) }
    }

    private func stepButton(_ leaf: DeskMapSteps.Leaf, source: String, selected: Bool, dependencies: StepDependencies, onDrop: @escaping (DeskMapDrag) -> Void) -> some View {
        let object = DeskMapObject.step(leaf.id)
        let rename = { beginRename(object, title: leaf.step.text, stepSource: source) }
        let blocker = dependencies.blocker(of: leaf.id)
        return Button { selectStep(leaf, extending: false) } label: {
            DeskMapStepLabel(leaf: leaf, selected: selected, blocker: blocker)
        }
        .buttonStyle(.plain)
        .highPriorityGesture(dragGesture(.step(leaf.key), onDrop: onDrop) { time in
            let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
            let extending = !flags.intersection([.command, .shift]).isEmpty
            selectStep(leaf, extending: extending)
            if !extending, click(object, time: time) == .rename { rename() }
        })
        .accessibilityLabel("Next step: \(leaf.step.text)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: selected ? "Remove from selection" : "Add to selection") { selectStep(leaf, extending: true) }
        .accessibilityAction(named: "Rename step", rename)
        .contextMenu {
            Button("Rename…", action: rename)
            if dependencies.hasLink(leaf.id) {
                Button("Remove prerequisite") { changeDependency(leaf.id, source: source, target: nil) }
            }
        }
        .help([leaf.step.text, blocker.map { "Waiting for “\($0)”." }, "Command-click to select multiple steps. Drag the round connector to set a prerequisite."].compactMap { $0 }.joined(separator: "\n"))
    }

    private func beginRename(_ object: DeskMapObject, title: String, stepSource: String? = nil) {
        clicks = DeskMapClicks()
        closeTimeRail()
        nameError = nil
        mapFocused = false
        nameText = title
        editingName = DeskMapRename(object: object, original: title, stepSource: stepSource)
    }

    private func editorNode(_ object: DeskMapObject, layout: DeskTaskMapLayout, branches: DeskMapSteps,
                            rows: [TaskOutline.Row], items: [DeskTaskMapLayout.Item]) -> (center: CGPoint, symbol: String, tint: Color) {
        switch object {
        case .project(let tag):
            if let group = layout.groups.first(where: { $0.id == DeskTaskMapLayout.Group.id(for: tag) }) {
                return (group.label, group.cloud.symbol ?? "folder", group.palette.foreground)
            }
        case .task(let id):
            if let index = rows.firstIndex(where: { $0.id == id }) {
                let node = layout.nodes[index]
                return (node.center, items[index].isSubtask ? "arrow.turn.down.right" : "doc.text", items[index].palette.foreground)
            }
        case .step(let id):
            if let leaf = branches.leaves.first(where: { $0.id == id }) {
                return (CGPoint(x: leaf.frame.midX, y: leaf.frame.midY),
                        leaf.step.isCompleted ? "checkmark.circle" : "circle", leaf.palette.foreground)
            }
        }
        return (CGPoint(x: width / 2, y: 16), "pencil", .secondary)
    }

    private func endRename() {
        editingName = nil
        nameError = nil
        mapFocused = true
    }

    @discardableResult private func finishRename() -> Bool {
        guard let edit = editingName else { return true }
        let name = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if name != edit.original {
                switch edit.object {
                case .task(let id):
                    try taskStore.renameTask(id: id, from: edit.original, to: name)
                case .step(let id):
                    guard let source = edit.stepSource else { return false }
                    try taskStore.renameNextStep(id.index, in: id.task, from: source, to: name)
                    var next = arrangement
                    next.renameStep(at: id.index, in: id.task, labels: NextStepChecklist(source).items.map(\.text), to: name)
                    if next != arrangement { save(next) }
                case .project(let original):
                    try updateDesk(original, name: name)
                }
                onTasksChanged()
            }
            endRename()
            return true
        } catch {
            nameError = error.localizedDescription
            return false
        }
    }

    private func updateDesk(_ original: String?, name: String, appearance: DeskAppearanceEditor.Draft? = nil) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let oldID = DeskTaskMapLayout.Group.id(for: original)
        var id = oldID
        var next = arrangement
        if name != (original ?? "Untagged") {
            try taskStore.renameProject(from: original, to: name)
            if let original, scope == DeskProject.key(for: original) { scope = DeskProject.key(for: name) }
            id = DeskTaskMapLayout.Group.projectID(name)
            next.renameGroup(from: oldID, to: id)
        }
        if let appearance {
            next.clouds[id, default: .init()].color = appearance.color
            next.clouds[id, default: .init()].symbol = appearance.symbol
        }
        if next != arrangement { save(next) }
        if selectedGroupID == oldID { selectedGroupID = id }
    }

    @ViewBuilder private func cloudViews(_ group: DeskTaskMapLayout.Group, taskCount: Int, selected: Bool, displayed: [FocusTask],
                                         onDrop: @escaping (DeskMapDrag) -> Void) -> some View {
        let iconColor = group.palette == .purple ? DeskFlowStyle.ink : group.palette.foreground
        Button { selectGroup(group, in: displayed) } label: {
            Ellipse().fill(.clear)
                .frame(width: group.haloBounds.width, height: group.haloBounds.height)
                .contentShape(Ellipse())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(dragGesture(.group(group.id), onDrop: onDrop) { time in
            projectClick(group, in: displayed, time: time)
        })
        .contextMenu { projectMenu(group) }
        .position(x: group.haloBounds.midX, y: group.haloBounds.midY).accessibilityHidden(true)
        HStack(spacing: 0) {
            Button { toggleCloud(group.id) } label: {
                Group {
                    if group.cloud.symbol != nil || group.cloud.color != nil {
                        DeskFlowStyle.tile(group.cloud.symbol ?? "folder", tint: iconColor, size: 32)
                    } else {
                        DeskMapGlyph(kind: .branch, size: 32)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .highPriorityGesture(dragGesture(.group(group.id), onDrop: onDrop) { time in
                projectClick(group, in: displayed, time: time)
            })
            .contextMenu { projectMenu(group) }
            .accessibilityLabel("\(group.cloud.isCollapsed ? "Expand" : "Collapse") \(group.name) Desk")
            .help("Double-click to expand or collapse. Drag the icon to move the whole Desk.")
            .padding(.leading, 9)

            Button { selectGroup(group, in: displayed) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name).font(.system(size: DeskFlowStyle.titleSize))
                    HStack(spacing: 3) {
                        if group.cloud.isCollapsed { Image(systemName: "chevron.right") }
                        Text(taskCount == 1 ? "1 task" : "\(taskCount) tasks")
                    }
                    .font(.system(size: DeskFlowStyle.subtitleSize))
                }
                .lineLimit(1)
                .foregroundStyle(DeskFlowStyle.ink)
                .padding(.leading, 9)
                .frame(height: DeskTaskMapLayout.Group.labelHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .highPriorityGesture(dragGesture(.label(group.id), onDrop: onDrop) { time in
                projectClick(group, in: displayed, time: time)
            })
            .contextMenu { projectMenu(group) }
            .popover(isPresented: Binding(get: { editingDeskID == group.id },
                                          set: { if !$0, editingDeskID == group.id { editingDeskID = nil } })) {
                DeskAppearanceEditor(draft: .init(name: group.name, color: group.cloud.color, symbol: group.cloud.symbol)) { draft in
                    try updateDesk(group.tag, name: draft.name, appearance: draft)
                    onTasksChanged()
                }
            }
            .accessibilityLabel("\(group.name) Desk")
            .accessibilityAction(named: "New project") { newProjectDeskID = group.id }
            .accessibilityAction(named: "Edit") { editingDeskID = group.id }
            .accessibilityValue(group.cloud.isCollapsed ? "Collapsed" : "Expanded")
            .help("Double-click to expand or collapse. Click twice with a pause to rename. Drag to move the Desk title.")
            .accessibilityAddTraits(selected ? .isSelected : [])
            Button { newProjectDeskID = group.id } label: {
                Image(systemName: "plus.circle")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    .opacity(hoveredDeskID == group.id ? 1 : 0)
                    .frame(width: 16, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(hoveredDeskID == group.id)
            .accessibilityLabel("New project in \(group.name)")
            .help("New project in \(group.name)")
            .contextMenu { projectMenu(group) }
            .popover(isPresented: Binding(get: { newProjectDeskID == group.id },
                                          set: { if !$0, newProjectDeskID == group.id { newProjectDeskID = nil } })) {
                DeskMapCreationForm(title: "New project", fieldLabel: "Project name", actionTitle: "Create") { name in
                    try taskStore.createTreeProject(named: name, in: group.tag)
                    onTasksChanged()
                }
                .frame(width: 256)
            }
        }
        .frame(width: group.labelWidth, height: DeskTaskMapLayout.Group.labelHeight)
        .background { DeskFlowStyle.surface(selected: selected) }
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hoveredDeskID = group.id }
            else if hoveredDeskID == group.id { hoveredDeskID = nil }
        }
        .opacity(editingName?.object == .project(group.tag) ? 0 : 1)
        .position(group.label)
        .zIndex(4)

    }

    private func editCloud(_ id: String, _ edit: (inout DeskMapArrangement.Cloud) -> Void) {
        var next = arrangement
        edit(&next.clouds[id, default: .init()])
        save(next)
    }

    private func toggleCloud(_ id: String) { editCloud(id) { $0.isCollapsed.toggle() } }

    @ViewBuilder private func projectMenu(_ group: DeskTaskMapLayout.Group) -> some View {
        Button("Edit", systemImage: "pencil") { editingDeskID = group.id }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { onDeleteProject(group.tag) }
    }

    private func projectClick(_ group: DeskTaskMapLayout.Group, in displayed: [FocusTask], time: TimeInterval) {
        selectGroup(group, in: displayed)
        switch click(.project(group.tag), time: time) {
        case .doubleClick: toggleCloud(group.id)
        case .rename: beginRename(.project(group.tag), title: group.name)
        case .select: break
        }
    }

    private func selectGroup(_ group: DeskTaskMapLayout.Group, in displayed: [FocusTask]) {
        selectedSteps.removeAll()
        selectedGroupID = group.id
        if let first = group.indices.first { onSelect(displayed[first].id) }
        mapFocused = true
    }

    private func selectTask(_ id: UUID) {
        selectedGroupID = nil
        selectedSteps.removeAll()
        onSelect(id)
        mapFocused = true
    }

    private func dragGesture(_ target: DeskMapDrag.Target, onDrop: @escaping (DeskMapDrag) -> Void,
                             onClick: @escaping (TimeInterval) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(mapSpace))
            .updating($drag) { value, state, transaction in
                guard state != nil || hypot(value.translation.width, value.translation.height) >= 4 else { return }
                transaction.animation = nil
                state = DeskMapDrag(target: target, translation: value.translation, location: value.location)
            }
            .onEnded { value in
                if hypot(value.translation.width, value.translation.height) < 4 && drag == nil {
                    onClick(value.time.timeIntervalSinceReferenceDate)
                    return
                }
                clicks = DeskMapClicks()
                onDrop(DeskMapDrag(target: target, translation: value.translation, location: value.location))
            }
    }

    private func commitDrag(_ finished: DeskMapDrag, placed: DeskTaskMapLayout, branches: DeskMapSteps,
                            items: [DeskTaskMapLayout.Item]) {
        let target = finished.target
        var next = arrangement
        if case .step(let anchor) = target {
            guard branches.leaves.contains(where: { $0.key == anchor }) else { return }
            let moving = finished.stepKeys(in: selectedSteps)
            let moved = branches.moving(finished, selection: moving)
            let members = moved.leaves.filter { moving.contains($0.key) }
            for leaf in members { next.stepOffsets[leaf.key] = leaf.offsetFromParent }
            selectedSteps = Set(members.map(\.key))
            selectedGroupID = nil
            save(next)
            mapFocused = true
            return
        }
        if case .task(let id) = target, let destination = placed.dropTarget(for: finished, items: items),
           let task = tasks.first(where: { $0.id == id }) {
            do {
                let movedIDs = try taskStore.moveMapTask(id: id, from: task.deskProjectTag?.name, to: destination.tag)
                for moved in movedIDs { next.tasks.removeValue(forKey: moved) }
                if scope == nil { next.groupOrder = placed.groups.map(\.id) }
                selectedSteps.removeAll()
                selectedGroupID = destination.id
            } catch { moveError = error.localizedDescription; return }
        } else {
            let moved = placed.moving(finished, items: items)
            if case .group(let id) = target,
               let before = placed.groups.first(where: { $0.id == id }),
               let after = moved.groups.first(where: { $0.id == id }) {
                let visible = Set(before.indices.map { items[$0].id })
                let children = Set(projects.filter { $0.parentDeskKey == DeskProject.key(for: before.tag ?? "") }.map(\.key))
                let hidden = tasks.filter { !visible.contains($0.id) && (DeskTaskMapLayout.Group.id(for: $0.deskProjectTag?.name) == id || children.contains($0.deskProjectKey ?? "")) }
                for task in hidden {
                    guard let point = next.tasks[task.id] else { continue }
                    next.tasks[task.id] = CGPoint(x: point.x + (after.center.x - before.center.x) / width,
                                                 y: point.y + (after.center.y - before.center.y) / placed.mapHeight)
                }
            }
            next.remember(target, in: moved, items: items, width: width)
        }
        save(next)
    }

    private func save(_ next: DeskMapArrangement) {
        guard let data = try? JSONEncoder().encode(next) else { return }
        arrangement = next
        storedArrangement = data
    }

    @discardableResult
    private func closeTimeRail() -> Bool {
        if let id = adjustingTimeID, let draftTime,
           !activity.setManualMinutes(draftTime.minutes, for: id, day: draftTime.day) { return false }
        draftTime = nil
        adjustingTimeID = nil
        return true
    }

    private var expandedChipWidth: CGFloat { min(width, 248) }

    private func taskNode(_ item: DeskTaskMapLayout.Item, task: FocusTask, node: DeskTaskMapLayout.Node, selected: Bool,
                          day: String, savedMinutes: Int, elapsed: TimeInterval, running: Bool, pausedCategory: UUID?,
                          onDrop: @escaping (DeskMapDrag) -> Void) -> some View {
        let open = adjustingTimeID == item.id
        let manual = open && draftTime?.day == day ? draftTime?.minutes ?? savedMinutes : savedMinutes
        let progress = TaskDailyProgress(goal: task.dailyGoalMinutes, timer: elapsed, manualMinutes: manual)
        let disclosureWidth = item.hasChildren ? min(node.chipWidth, DeskTaskMapLayout.Node.disclosureWidth) : 0
        let bodyWidth = (open ? expandedChipWidth : node.chipWidth) - disclosureWidth
        let showTimeDetails = {
            guard closeTimeRail() else { return }
            selectTask(item.id)
            adjustingTimeID = item.id
        }
        return VStack(alignment: .leading, spacing: 0) {
            DeskMapTaskChip(title: item.title, disclosureWidth: disclosureWidth,
                            canExpand: item.hasChildren, isExpanded: expandedTasks.contains(item.id),
                            toggle: { toggleBranch(item.id) }) { hovered, editing, controlsFocused in
                let inline = !open && hovered
                ZStack(alignment: .bottomLeading) {
                    taskButton(item, width: bodyWidth, selected: selected, progress: progress, running: running,
                               paused: pausedCategory != nil, inlineTime: inline)
                        .highPriorityGesture(dragGesture(.task(item.id), onDrop: onDrop) { time in taskClick(item, time: time) })
                        .accessibilityAction(named: "Add subtask") { addingUnder = task }
                        .accessibilityActions {
                            Button("Adjust time", action: showTimeDetails)
                            Button("Rename task") { beginRename(.task(item.id), title: item.title) }
                        }
                    if !open {
                        DeskMapInlineTime(progress: progress, editing: editing, controlsFocused: controlsFocused, commit: { minutes in
                            _ = activity.setManualMinutes(minutes, for: item.id, day: day)
                        }, showDetails: showTimeDetails)
                        .id(day)
                        .opacity(inline ? 1 : 0)
                        .allowsHitTesting(inline)
                        .accessibilityHidden(!inline)
                        .padding(.leading, 53).padding(.trailing, 9).padding(.bottom, 7)
                    }
                }
                .frame(width: max(0, bodyWidth), height: DeskTaskMapLayout.Node.height)
            }
            .background {
                timeFill(width: open ? expandedChipWidth : node.chipWidth,
                         progress: progress, selected: selected, expanded: open)
            }
            .contextMenu {
                Button("Open task details…", systemImage: "doc.text") { openDetails(task) }
                Button("Adjust time…", systemImage: "slider.horizontal.3", action: showTimeDetails)
                DeskTaskTimerMenu(task: task, displayedDuration: elapsed + Double(manual * 60))
                Divider()
                Button("Add subtask…", systemImage: "plus") { addingUnder = task }
                if item.hasChildren {
                    Button(expandedTasks.contains(item.id) ? "Collapse branch" : "Expand branch") { toggleBranch(item.id) }
                }
                Button("Rename…") { beginRename(.task(item.id), title: item.title) }
                Divider()
                Button("Delete…", systemImage: "trash", role: .destructive) { onDeleteTask(item.id, item.title) }
            }
            if open {
                DeskMapTimeRail(progress: progress, setGoal: { taskStore.setDailyGoal($0, for: task) }, preview: { draftTime = (day, $0) }, commit: { minutes in
                    draftTime = activity.setManualMinutes(minutes, for: item.id, day: day) ? nil : (day, minutes)
                })
                .frame(width: expandedChipWidth, height: DeskMapTimeRail.height)
                .onGeometryChange(for: CGRect.self) { [panelSpace] proxy in
                    proxy.frame(in: .named(panelSpace))
                } action: { timeRailBounds = $0 }
                .id(day)
                .onExitCommand { closeTimeRail(); mapFocused = true }
            }
        }
        .opacity(editingName?.object == .task(item.id) ? 0 : 1)
    }

    private func timeFill(width: CGFloat, progress: TaskDailyProgress, selected: Bool, expanded: Bool) -> some View {
        let radius = DeskFlowStyle.radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: expanded ? 0 : radius,
                                           bottomTrailingRadius: expanded ? 0 : radius, topTrailingRadius: radius)
        return shape.fill(selected ? DeskFlowStyle.selectedCard : DeskFlowStyle.card)
            .overlay(alignment: .bottomLeading) {
                if let fraction = progress.fraction, !progress.isDone && progress.seconds > 0 {
                    Capsule().fill(DeskFlowStyle.mint.opacity(0.50))
                        .frame(width: min(width - 24, max(2, (width - 24) * CGFloat(fraction))), height: 1.5)
                        .padding(.leading, 12).padding(.bottom, 2)
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(selected ? DeskFlowStyle.focus : DeskFlowStyle.border,
                                   lineWidth: selected ? DeskFlowStyle.selectedBorderWidth : DeskFlowStyle.borderWidth)
            }
            .allowsHitTesting(false)
    }

    private func taskButton(_ item: DeskTaskMapLayout.Item, width: CGFloat, selected: Bool, progress: TaskDailyProgress,
                            running: Bool, paused: Bool, inlineTime: Bool) -> some View {
        let status = running ? "Timer running" : (paused ? "Timer paused" : nil)
        let time = "Today · \(ActivityTimeText.duration(progress.seconds))"
            + (progress.hasGoal ? " / \(ActivityTimeText.duration(Double(progress.goal) * 60))" : " · No daily goal")
        return Button { selectTask(item.id) } label: {
            HStack(spacing: 9) {
                DeskMapGlyph(kind: item.hasChildren || item.isSubtask ? .branch : .sparkles,
                             size: 34, completed: progress.isDone)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: DeskFlowStyle.titleSize))
                        .lineLimit(2)
                    if inlineTime {
                        Color.clear.frame(height: 15)
                    } else if let subtitle = status ?? (progress.seconds > 0
                        ? ActivityTimeText.duration(progress.seconds) + " today"
                        : item.nextStep ?? item.tag) {
                        Text(subtitle)
                            .font(.system(size: DeskFlowStyle.subtitleSize))
                            .lineLimit(1)
                    }
                }
            }
            .foregroundStyle(DeskFlowStyle.ink)
            .padding(.leading, 10).padding(.trailing, 5)
            .frame(width: width, height: DeskTaskMapLayout.Node.height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help([status, time, item.hasChildren ? "Double-click to show or hide subtasks and next steps." : nil,
               "Click twice with a pause to rename. Right-click for timer and task actions."]
            .compactMap { $0 }.joined(separator: "\n"))
        .accessibilityLabel(item.title)
        .accessibilityValue([item.tag ?? "Untagged", status, time, item.hasChildren ? (expandedTasks.contains(item.id) ? "Branch expanded" : "Branch collapsed") : nil]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func taskClick(_ item: DeskTaskMapLayout.Item, time: TimeInterval) {
        selectTask(item.id)
        switch click(.task(item.id), time: time) {
        case .doubleClick:
            if item.hasChildren { toggleBranch(item.id) }
        case .rename: beginRename(.task(item.id), title: item.title)
        case .select: break
        }
    }

    private func click(_ object: DeskMapObject, time: TimeInterval) -> DeskMapClicks.Action {
        clicks.record(object, at: time, doubleClickInterval: NSEvent.doubleClickInterval)
    }

    private func toggleBranch(_ id: UUID) {
        if !expandedTasks.insert(id).inserted { expandedTasks.remove(id) }
        selectTask(id)
    }

    private func workflowLinks(layout: DeskTaskMapLayout, rows: [TaskOutline.Row], branches: DeskMapSteps,
                               dependencies: StepDependencies) -> [DeskFlowLink] {
        let horizontal = width >= DeskTaskMapLayout.horizontalBreakpoint
        let leaves = Dictionary(uniqueKeysWithValues: branches.leaves.map { ($0.id, $0) })
        func taskFrame(_ index: Int) -> CGRect {
            let node = layout.nodes[index]
            guard adjustingTimeID == rows[index].id else { return node.chipBounds }
            return CGRect(x: node.center.x - expandedChipWidth / 2,
                          y: node.chipBounds.minY, width: expandedChipWidth, height: DeskTaskMapLayout.Node.height + DeskMapTimeRail.height)
        }
        let frames = Dictionary(uniqueKeysWithValues: layout.visibleTaskIndices.map { (rows[$0].id, taskFrame($0)) })
        var links = layout.taskLinks(rows: rows, frames: frames, horizontal: horizontal)
        for leaf in branches.leaves {
            guard var frame = frames[leaf.id.task] else { continue }
            var from = DeskFlowNode.task(leaf.id.task)
            let preview = connectionDrag?.row == leaf.id
            if preview, let drag = connectionDrag {
                if let candidate = branches.target(at: drag.location), dependencies.canAttach(leaf.id, to: candidate.id) {
                    frame = candidate.frame
                    from = .step(candidate.id)
                } else {
                    frame = CGRect(origin: drag.location, size: .zero)
                }
            } else if let previous = dependencies.predecessor(of: leaf.id), let parent = leaves[previous.row] {
                frame = parent.frame
                from = .step(parent.id)
            }
            links.append(.init(from: from, to: .step(leaf.id), source: frame, target: leaf.frame,
                               horizontal: horizontal, stepInlet: true, preview: preview))
        }
        return DeskFlowLink.spreadingBranches(links)
    }

    private func canvasBounds(layout: DeskTaskMapLayout, branches: DeskMapSteps, links: [DeskFlowLink], openIndex: Int?) -> CGRect {
        var bounds = layout.groups.reduce(CGRect.null) { $0.union($1.labelBounds) }
        for i in layout.visibleTaskIndices { bounds = bounds.union(layout.nodes[i].chipBounds) }
        for leaf in branches.leaves { bounds = bounds.union(leaf.frame) }
        for link in links { bounds = bounds.union(link.path.boundingRect) }
        if let openIndex {
            let node = layout.nodes[openIndex]
            let x = node.center.x - expandedChipWidth / 2
            bounds = bounds.union(CGRect(x: x, y: node.chipBounds.minY, width: expandedChipWidth,
                                         height: DeskTaskMapLayout.Node.height + DeskMapTimeRail.height))
        }
        return bounds.isNull ? CGRect(x: 0, y: 0, width: width, height: 220) : bounds
    }

    private func mapSelection(branches: DeskMapSteps, highlighted: Set<DeskMapSteps.PlacementKey>) -> Set<DeskFlowNode> {
        if selectionRect != nil || !highlighted.isEmpty {
            return Set(branches.leaves.compactMap { highlighted.contains($0.key) ? .step($0.id) : nil })
        }
        if let selectedGroupID { return [.desk(selectedGroupID)] }
        if let selectedID { return [.task(selectedID)] }
        return []
    }

    private func backdrop(layout: DeskTaskMapLayout, links: [DeskFlowLink], selected: Set<DeskFlowNode>,
                          runningID: UUID?, destinationID: String?) -> some View {
        ZStack(alignment: .topLeading) {
            if let group = layout.groups.first(where: { $0.id == destinationID }) {
                let halo = group.haloBounds
                Ellipse().fill(group.palette.background.opacity(0.45))
                    .overlay { Ellipse().strokeBorder(DeskFlowStyle.focus, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
                    .frame(width: halo.width, height: halo.height).position(x: halo.midX, y: halo.midY)
            }
            DeskWorkflowWires(links: links, selected: selected, running: runningID.map(DeskFlowNode.task),
                              dragging: drag != nil || connectionDrag != nil)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

}

enum DeskMapObject: Hashable {
    case project(String?)
    case task(UUID)
    case step(DeskMapSteps.ID)
}

struct DeskMapClicks {
    enum Action { case select, doubleClick, rename }
    private var previous: DeskMapObject?
    private var time: TimeInterval = 0

    var ownerTask: UUID? {
        switch previous {
        case .task(let id): return id
        case .step(let step): return step.task
        default: return nil
        }
    }

    mutating func record(_ object: DeskMapObject, at now: TimeInterval, doubleClickInterval: TimeInterval) -> Action {
        let elapsed = now - time
        if previous == object, elapsed >= 0, elapsed <= doubleClickInterval + 0.85 {
            previous = nil
            return elapsed <= doubleClickInterval ? .doubleClick : .rename
        }
        previous = object
        time = now
        return .select
    }
}

private struct DeskMapRename {
    let object: DeskMapObject
    let original: String
    let stepSource: String?
    var field: String {
        switch object {
        case .project: return "Desk name"
        case .task: return "Task name"
        case .step: return "Step name"
        }
    }
}

struct DeskMapCreationForm: View {
    let title: String
    let fieldLabel: String
    let actionTitle: String
    let save: (String) throws -> Void
    @State private var name = ""
    @State private var errorMessage: String?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField(fieldLabel, text: $name).textFieldStyle(.roundedBorder).focused($focused)
            if let errorMessage { Text(errorMessage).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(actionTitle) {
                    do {
                        try save(name)
                        dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18).onAppear { focused = true }
    }
}

private struct DeskMapTaskChip<Content: View>: View {
    let title: String
    let disclosureWidth: CGFloat?
    let canExpand: Bool
    let isExpanded: Bool
    let toggle: () -> Void
    @ViewBuilder let content: (Bool, Binding<Bool>, Binding<Bool>) -> Content
    @State private var controlsFocused = false
    @State private var editingTime = false
    @FocusState private var cardFocused: Bool
    @State private var isHovered = false
    @FocusState private var disclosureFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            content(isHovered || cardFocused || disclosureFocused || editingTime || controlsFocused, $editingTime, $controlsFocused)
            if let disclosureWidth {
                if canExpand {
                    let visible = isHovered || disclosureFocused
                    Button(action: toggle) {
                        Image(systemName: isExpanded ? "minus" : "plus").opacity(visible ? 1 : 0)
                    }
                    .buttonStyle(DeskIconButtonStyle(variant: visible ? .soft : .ghost, size: max(1, disclosureWidth - 3), circular: true))
                    .frame(width: disclosureWidth)
                    .focused($disclosureFocused)
                    .accessibilityLabel("Subtasks and next steps for \(title)")
                    .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                    .help(isExpanded ? "Collapse branch" : "Expand branch")
                } else {
                    Color.clear.frame(width: disclosureWidth, height: DeskTaskMapLayout.Node.height).allowsHitTesting(false)
                }
            }
        }
        .contentShape(Rectangle())
        .focusable(disclosureWidth != nil)
        .focused($cardFocused)
        .onHover { isHovered = $0 }
    }
}
#endif
