#if DEBUG || FOCUS_DESK_PERSONAL
import FocusDeskCore
import SwiftUI

struct DeskTaskFlow: View {
    private enum ScrollTarget: Hashable { case selection, section }

    private struct Creation: Identifiable {
        enum Kind { case section, task, subtask }
        let id = UUID()
        let kind: Kind
        let parent: DeskFlowForest.Node
    }

    let forest: DeskFlowForest
    let tasks: [FocusTask]
    let selectedID: UUID?
    let width: CGFloat
    var onSelect: (UUID) -> Void
    var openDetails: (FocusTask) -> Void
    var onComplete: (FocusTask) -> Void
    var onDeleteTask: (UUID, String) -> Void
    var onTasksChanged: () -> Void

    @Environment(TaskStore.self) private var store
    @Environment(ActivityStore.self) private var activity
    @State private var creation: Creation?
    @State private var createdSection: DeskFlowForest.ID?

    var body: some View {
        TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0),
                               by: activity.activeInterval == nil ? 60 : 1)) { clock in
            content(at: max(clock.date, Date()))
        }
    }

    @ViewBuilder private func content(at now: Date) -> some View {
        let layout = DeskFlowForestLayout(forest: forest, width: width)
        let owners = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        let recorded = activity.recordedTimeByTask
        let daily = activity.taskDurationsToday(at: now)
        let manual = activity.manualMinutesByDay[ManualTaskTime.dayKey(for: now)] ?? [:]
        let dependencies = StepDependencies(tasks)
        let height = max(310, layout.size.height)

        Group {
            if forest.roots.isEmpty {
                Text("No projects or open tasks.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: height)
            } else {
                ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    ZStack(alignment: .topLeading) {
                        // A separate one-point anchor avoids ScrollViewReader using the
                        // union of an entire positioned ForEach row as its destination.
                        if let selectedID, let frame = layout.frames[.task(selectedID)] {
                            scrollAnchor(.selection, at: frame.midX, width: layout.size.width)
                        }
                        if let createdSection, let frame = layout.frames[createdSection] {
                            scrollAnchor(.section, at: frame.midX, width: layout.size.width)
                        }
                        ForEach(forest.nodes) { node in
                            if let parent = node.parent, let source = layout.frames[parent],
                               let target = layout.frames[node.id] {
                                connector(from: source, to: target, selected: selectedID.map { node.id == .task($0) } ?? false)
                            }
                        }
                        ForEach(forest.nodes) { node in
                            if let frame = layout.frames[node.id] {
                                card(node, frame: frame, owners: owners, dependencies: dependencies, recorded: recorded, daily: daily, manual: manual, now: now)
                                    .padding(.leading, frame.minX)
                                    .padding(.top, frame.minY)
                            }
                        }
                    }
                    .frame(width: layout.size.width, height: height, alignment: .topLeading)
                }
                .defaultScrollAnchor(openingAnchor(layout))
                .scrollIndicators(.visible, axes: .horizontal)
                .accessibilityLabel("Project trees")
                .onChange(of: createdSection.flatMap { layout.frames[$0] }) { _, frame in
                    if frame != nil {
                        proxy.scrollTo(ScrollTarget.section, anchor: .center)
                        createdSection = nil
                    }
                }
                .onChange(of: width) {
                    if let selectedID, layout.frames[.task(selectedID)] != nil {
                        proxy.scrollTo(ScrollTarget.selection, anchor: .center)
                    }
                }
                .onChange(of: selectedID) { _, id in
                    if let id, layout.frames[.task(id)] != nil {
                        proxy.scrollTo(ScrollTarget.selection, anchor: .center)
                    }
                }
                }
            }
        }
        .frame(width: max(1, width))
        .background {
            DeskFlowGrid(scale: 1, origin: .zero)
                .opacity(0.47).background(FocusDeskStyle.groupedBackground)
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .sheet(item: $creation) { request in
            creationForm(request)
                .frame(minWidth: 320)
        }
    }

    private func scrollAnchor(_ target: ScrollTarget, at x: CGFloat, width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: x)
            Color.clear.frame(width: 1).id(target)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: 1)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func openingAnchor(_ layout: DeskFlowForestLayout) -> UnitPoint {
        let travel = layout.size.width - width
        guard travel > 0 else { return .topLeading }
        var root = forest.roots.first
        if let selectedID {
            // Nodes are in tree order, so the last root before the current task owns it.
            var candidate = root
            for node in forest.nodes {
                if node.parent == nil { candidate = node.id }
                if node.id == .task(selectedID) { root = candidate; break }
            }
        }
        guard let frame = selectedID.flatMap({ layout.frames[.task($0)] }) ?? root.flatMap({ layout.frames[$0] }) else { return .topLeading }
        let start = min(travel, max(0, frame.midX - width / 2))
        return UnitPoint(x: start / travel, y: 0)
    }

    @ViewBuilder
    private func card(_ node: DeskFlowForest.Node, frame: CGRect, owners: [UUID: FocusTask],
                      dependencies: StepDependencies, recorded: [UUID: TaskRecordedTime],
                      daily: [UUID: TimeInterval], manual: [UUID: Int], now: Date) -> some View {
        let isRoot = if case let .project(key) = node.id { forest.parentProjectKeys[key] == nil } else { false }
        let radius: CGFloat = isRoot ? frame.height / 2 : (forest.canStartTimer(on: node) ? 12 : 7)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let selected = selectedID.map { node.id == .task($0) } ?? false
        let tile = Group {
            if case let .task(id) = node.id, let task = owners[id] {
                DeskFlowTaskCard(task: task, prerequisite: flowPrerequisite(for: task, dependencies: dependencies),
                                 progress: TaskDailyProgress(goal: task.dailyGoalMinutes,
                                                             timer: daily[id, default: 0], manualMinutes: manual[id, default: 0]),
                                 recorded: recorded[id] ?? TaskRecordedTime(), now: now, selected: selected,
                                 select: { onSelect(id) }, openDetails: { openDetails(task) },
                                 addSubtask: { creation = Creation(kind: .subtask, parent: node) }) {
                    nodeActions(node, owners: owners, dependencies: dependencies)
                }
            } else if case let .project(key) = node.id {
                groupHeader(node, isSection: forest.parentProjectKeys[key] != nil)
            }
        }
            .frame(width: frame.width, height: frame.height)
            .foregroundStyle(isRoot ? FocusDeskStyle.groupedBackground : DeskFlowStyle.ink)
            .background(isRoot ? DeskFlowStyle.ink : selected ? DeskFlowStyle.selectedCard : FocusDeskStyle.groupedBackground, in: shape)
            .overlay {
                if !isRoot {
                    shape.strokeBorder(selected ? DeskFlowStyle.focus : DeskFlowStyle.border, lineWidth: selected ? 1.25 : 0.8)
                }
            }
            .overlay(alignment: .top) {
                if node.parent != nil { port.offset(y: -3) }
            }
            .overlay(alignment: .bottom) {
                if forest.children[node.id]?.isEmpty == false { port.offset(y: 3) }
            }
            .contentShape(shape)

        tile
            .contextMenu { nodeActions(node, owners: owners, dependencies: dependencies) }
    }

    private func flowPrerequisite(for task: FocusTask, dependencies: StepDependencies) -> String? {
        if let blocker = dependencies.blocker(for: task) { return blocker }
        guard let step = NextStepChecklist(task.nextStep ?? "").items.first(where: { !$0.isCompleted }) else { return nil }
        return dependencies.blocker(of: StepRow(task: task.id, index: step.id))
    }

    @ViewBuilder private func nodeActions(_ node: DeskFlowForest.Node, owners: [UUID: FocusTask],
                                          dependencies: StepDependencies) -> some View {
        switch node.id {
        case .project(let key):
            createTaskAction(node)
            if forest.parentProjectKeys[key] == nil { createSectionAction(node) }
            deleteChildren(of: node, owners: owners, title: "Delete task…")
        case .task(let id):
            if let task = owners[id] {
                DeskTaskTimerMenu(task: task, flowControls: true)
                Divider()
                Button("Open task details…", systemImage: "doc.text") { openDetails(task) }
                if forest.children[node.id] == nil {
                    if let prerequisite = dependencies.blocker(for: task) { Text("Waiting for " + prerequisite) }
                    Button("Mark done", systemImage: "checkmark.circle") { onComplete(task) }
                        .disabled(dependencies.blocker(for: task) != nil)
                }
                Button("Add subtask…", systemImage: "plus") { creation = Creation(kind: .subtask, parent: node) }
                deleteChildren(of: node, owners: owners, title: "Delete subtask…")
                Divider()
                Button("Delete task…", systemImage: "trash", role: .destructive) { onDeleteTask(id, task.title) }
            }
        }
    }

    @ViewBuilder private func deleteChildren(of node: DeskFlowForest.Node, owners: [UUID: FocusTask],
                                              title: String) -> some View {
        let children = (forest.children[node.id] ?? []).compactMap { id -> FocusTask? in
            guard case .task(let taskID) = id else { return nil }
            return owners[taskID]
        }
        if !children.isEmpty {
            Menu {
                ForEach(children) { child in
                    Button(child.title, role: .destructive) { onDeleteTask(child.id, child.title) }
                }
            } label: { Label(title, systemImage: "trash") }
        }
    }

    @ViewBuilder private func creationForm(_ request: Creation) -> some View {
        let node = request.parent
        switch (request.kind, node.id) {
        case (.section, .project(let key)):
            DeskMapCreationForm(title: "New section in " + node.title, fieldLabel: "Section name", actionTitle: "Add section") { name in
                try store.createTreeProject(named: name, in: key.isEmpty ? nil : node.title)
                createdSection = .project(DeskProject.key(for: name))
                onTasksChanged()
            }
        case (.task, .project(let key)):
            DeskMapCreationForm(title: "New task in " + node.title, fieldLabel: "Task name", actionTitle: "Add task") { name in
                let parent = forest.parentProjectKeys[key]
                let task = try store.createTreeTask(named: name, project: parent == nil ? nil : node.title,
                                                    in: parent ?? (key.isEmpty ? nil : node.title))
                onTasksChanged()
                onSelect(task.id)
            }
        case (.subtask, .task(let id)):
            DeskMapCreationForm(title: "New subtask in " + node.title, fieldLabel: "Subtask name", actionTitle: "Add subtask") { name in
                let child = try store.createSubtask(named: name, under: id)
                onTasksChanged()
                onSelect(child.id)
            }
        default:
            EmptyView()
        }
    }

    private func createTaskAction(_ node: DeskFlowForest.Node) -> some View {
        Button("Add task…", systemImage: "plus") { creation = Creation(kind: .task, parent: node) }
    }

    private func createSectionAction(_ node: DeskFlowForest.Node) -> some View {
        Button("Add section…", systemImage: "folder.badge.plus") { creation = Creation(kind: .section, parent: node) }
    }

    private func groupHeader(_ node: DeskFlowForest.Node, isSection: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: isSection ? "rectangle.split.3x1" : "folder").accessibilityHidden(true)
            Text(node.title).lineLimit(3).multilineTextAlignment(.leading)
                .help(node.title)
                .accessibilityLabel((isSection ? "Section: " : "Project: ") + node.title)
            Spacer(minLength: 0)
            if isSection {
                Button { creation = Creation(kind: .task, parent: node) } label: { plusGlyph }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add task to " + node.title)
                    .help("Add task")
            } else {
                Menu {
                    createTaskAction(node)
                    createSectionAction(node)
                } label: { plusGlyph.foregroundStyle(FocusDeskStyle.groupedBackground) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Add to " + node.title)
                .help("Add task or section")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 10)
    }

    private var plusGlyph: some View {
        Image(systemName: "plus.circle")
            .frame(width: 22, height: 22).contentShape(Rectangle())
    }

    private var port: some View {
        Circle()
            .fill(Color.secondary)
            .frame(width: 6, height: 6)
            .overlay(Circle().strokeBorder(FocusDeskStyle.groupedBackground, lineWidth: 1))
            .accessibilityHidden(true).allowsHitTesting(false)
    }

    // Each path only spans the gap between two levels, even for very wide trees.
    private func connector(from source: CGRect, to target: CGRect, selected: Bool) -> some View {
        let left = min(source.midX, target.midX) - 1
        let height = target.minY - source.maxY
        let start = CGPoint(x: source.midX - left, y: 0)
        let end = CGPoint(x: target.midX - left, y: height)
        return Path { path in
            path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: start.x, y: height / 2),
                          control2: CGPoint(x: end.x, y: height / 2))
        }
        .stroke(selected ? DeskFlowStyle.selectedWire : DeskFlowStyle.wire,
                style: StrokeStyle(lineWidth: selected ? 1.5 : 1.15, lineCap: .round))
        .frame(width: abs(target.midX - source.midX) + 2, height: height)
        .position(x: (source.midX + target.midX) / 2, y: source.maxY + height / 2)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
#endif
