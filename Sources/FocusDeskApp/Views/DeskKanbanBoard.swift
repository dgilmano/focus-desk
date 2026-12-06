#if DEBUG || FOCUS_DESK_PERSONAL
import FocusDeskCore
import SwiftUI

private enum BoardStyle {
    static let wall = FocusDeskStyle.adaptiveColor(light: 0xF7F7F8, dark: 0x202124)
    static let lane = FocusDeskStyle.adaptiveColor(light: 0xEAEAEC, dark: 0x2A2B2F)
    static let paper = FocusDeskStyle.adaptiveColor(light: 0xFFFFFF, dark: 0x242528)
    static let line = FocusDeskStyle.adaptiveColor(light: 0xDEDFE4, dark: 0x46484F)
    static let selection = FocusDeskStyle.adaptiveColor(light: 0x2866FB, dark: 0x84A9FF)
}

private extension DeskBoardLane {
    var label: String {
        switch self {
        case .inProgress: "In progress"
        case .todo: "Todo"
        case .inReview: "In review"
        }
    }

    var symbol: String {
        switch self {
        case .inProgress: "clock"
        case .todo: "circle"
        case .inReview: "arrow.right.circle"
        }
    }
}

struct DeskKanbanBoard: View {
    let tasks: [FocusTask]
    let completedTasks: [FocusTask]
    let selectedID: UUID?
    let width: CGFloat
    let defaultProject: String?
    let onSelect: (UUID) -> Void
    let onTasksChanged: () -> Void
    let openDetails: (FocusTask) -> Void

    @Environment(ActivityStore.self) private var activity
    @Environment(TaskStore.self) private var store
    @State private var showCompleted = false
    @State private var editingCompletedTask: FocusTask?
    @State private var composingLane: DeskBoardLane?
    @State private var draftTitle = ""
    @Namespace private var coordinates
    @State private var frames: [BoardElement: CGRect] = [:]
    @GestureState private var drag: BoardDrag?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { clock in
            let timers = activity.taskDurationsToday(at: clock.date)
            let manual = activity.manualMinutesByDay[ManualTaskTime.dayKey(for: clock.date)] ?? [:]
            let titles = Dictionary(uniqueKeysWithValues: (tasks + completedTasks).map { ($0.id, $0.title) })
            let destination = drag.flatMap { insertion(at: $0.point, excluding: $0.taskID) }
            let layout = width < 620 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 11))
                                     : AnyLayout(HStackLayout(alignment: .top, spacing: 11))
            VStack(alignment: .leading, spacing: 12) {
                layout {
                    ForEach([DeskBoardLane.inProgress, .todo, .inReview], id: \.self) { lane in
                        BoardColumn(lane: lane, fillColumnHeight: width >= 620, tasks: tasks, selectedID: selectedID,
                                    parentTitles: titles, timers: timers, manual: manual,
                                    runningID: activity.activeInterval?.taskID, coordinates: coordinates,
                                    draggedID: drag?.taskID, insertion: destination, cardGesture: cardGesture,
                                    composingLane: $composingLane, draftTitle: $draftTitle,
                                    onAdd: { add(to: lane) }, onSelect: onSelect,
                                    onTasksChanged: onTasksChanged, openDetails: openDetails)
                    }
                }
                if !completedTasks.isEmpty {
                    DisclosureGroup(isExpanded: $showCompleted) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 206), spacing: 7)], alignment: .leading, spacing: 7) {
                            ForEach(completedTasks) { task in
                                Button { editingCompletedTask = task } label: {
                                    BoardCard(task: task, selected: false, parentTitle: task.parentTaskID.flatMap { titles[$0] },
                                              seconds: (timers[task.id] ?? 0) + Double(manual[task.id] ?? 0) * 60, running: false)
                                }
                                .buttonStyle(.plain)
                                .help("Open completed task")
                            }
                        }.padding(.top, 6)
                    } label: {
                        Text("Completed · \(completedTasks.count)").font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                }
            }
            .padding(width < 620 ? 9 : 11)
            .overlay(alignment: .topLeading) {
                if let drag, let frame = frames[.task(drag.taskID)],
                   let task = tasks.first(where: { $0.id == drag.taskID }) {
                    BoardCard(task: task, selected: true, parentTitle: task.parentTaskID.flatMap { titles[$0] },
                              seconds: (timers[task.id] ?? 0) + Double(manual[task.id] ?? 0) * 60,
                              running: task.id == activity.activeInterval?.taskID)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX + drag.translation.width, y: frame.minY + drag.translation.height)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
        .coordinateSpace(name: coordinates)
        .onPreferenceChange(BoardFrames.self) { frames = $0 }
        .background(BoardStyle.wall, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .sheet(item: $editingCompletedTask) { task in
            TaskEditorSheet(mode: .edit(task)) { title, details, _ in
                guard task.modelContext != nil, !task.isDeleted else { return false }
                let original = (task.title, task.details, task.updatedAt)
                let saved = store.perform(rollback: { (task.title, task.details, task.updatedAt) = original }) {
                    task.title = title
                    task.details = details
                    task.updatedAt = Date()
                }
                if saved { onTasksChanged() }
                return saved
            }
        }
    }

    private func insertion(at point: CGPoint, excluding id: UUID) -> BoardInsertion? {
        let laneFrames = DeskBoardLane.allCases.compactMap { lane in frames[.lane(lane)].map { (lane, $0) } }
        let boardHeight = laneFrames.reduce(CGRect.null) { $0.union($1.1) }
        guard boardHeight.contains(point), let (lane, _) = laneFrames.first(where: { _, frame in
            width < 620 ? frame.contains(point) : (frame.minX...frame.maxX).contains(point.x)
        }) else { return nil }
        let before = lane.orderedTasks(in: tasks).first { task in
            task.id != id && frames[.task(task.id)].map { point.y < $0.midY } == true
        }
        return BoardInsertion(lane: lane, before: before?.id)
    }

    private func cardGesture(_ task: FocusTask) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinates))
            .updating($drag) { sample, state, transaction in
                guard state != nil || hypot(sample.translation.width, sample.translation.height) >= 4 else { return }
                transaction.animation = nil
                state = BoardDrag(taskID: task.id, point: sample.location, translation: sample.translation)
            }
            .onEnded { sample in
                if drag == nil && hypot(sample.translation.width, sample.translation.height) < 4 {
                    onSelect(task.id)
                    return
                }
                guard let target = insertion(at: sample.location, excluding: task.id) else { return }
                let successor = target.before.flatMap { id in tasks.first { $0.id == id } }
                if store.moveBoardTask(task, to: target.lane, before: successor) { onTasksChanged() }
            }
    }

    private func add(to lane: DeskBoardLane) {
        guard let task = store.createBoardTask(named: draftTitle, project: defaultProject, lane: lane) else { return }
        draftTitle = ""
        composingLane = nil
        onTasksChanged()
        onSelect(task.id)
    }
}

private enum BoardElement: Hashable {
    case lane(DeskBoardLane), task(UUID)
}

private struct BoardFrames: PreferenceKey {
    static let defaultValue: [BoardElement: CGRect] = [:]
    static func reduce(value: inout [BoardElement: CGRect], nextValue: () -> [BoardElement: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct BoardDrag {
    let taskID: UUID
    let point: CGPoint
    let translation: CGSize
}

private struct BoardInsertion {
    let lane: DeskBoardLane
    let before: UUID?
}

private struct BoardColumn<CardGesture: Gesture>: View {
    let lane: DeskBoardLane
    let fillColumnHeight: Bool
    let tasks: [FocusTask]
    let selectedID: UUID?
    let parentTitles: [UUID: String]
    let timers: [UUID: TimeInterval]
    let manual: [UUID: Int]
    let runningID: UUID?
    let coordinates: Namespace.ID
    let draggedID: UUID?
    let insertion: BoardInsertion?
    let cardGesture: (FocusTask) -> CardGesture
    @Binding var composingLane: DeskBoardLane?
    @Binding var draftTitle: String
    let onAdd: () -> Void
    let onSelect: (UUID) -> Void
    let onTasksChanged: () -> Void
    let openDetails: (FocusTask) -> Void

    @Environment(TaskStore.self) private var store
    @FocusState private var editingTitle: Bool

    var body: some View {
        let cards = lane.orderedTasks(in: tasks)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: lane.symbol).accessibilityHidden(true)
                Text(lane.label).fontWeight(.medium)
                Text(cards.count, format: .number).foregroundStyle(.secondary).monospacedDigit()
                Spacer(minLength: 0)
                Button(action: startComposing) {
                    Image(systemName: "plus").frame(width: 21, height: 24)
                }
                .buttonStyle(.plain)
                .help("Add card to " + lane.label)
                .accessibilityLabel("Add card to " + lane.label)
                Menu {
                    Button("Sort by title") {
                        sort(cards.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
                    }
                    Button("Recently updated first") { sort(cards.sorted { $0.updatedAt > $1.updatedAt }) }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 18, height: 24)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(cards.count < 2)
                .accessibilityLabel("Sort " + lane.label)
            }
            .font(.system(size: 13)).padding(.horizontal, 7).frame(minHeight: 33)

            ForEach(cards) { task in
                BoardCard(task: task, selected: task.id == selectedID,
                          parentTitle: task.parentTaskID.flatMap { parentTitles[$0] },
                          seconds: (timers[task.id] ?? 0) + Double(manual[task.id] ?? 0) * 60,
                          running: task.id == runningID)
                .opacity(draggedID == task.id ? 0.28 : 1)
                .contentShape(Rectangle())
                .highPriorityGesture(cardGesture(task))
                .focusable()
                .onKeyPress(keys: [.return, .space]) { _ in onSelect(task.id); return .handled }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(task.id == selectedID ? [.isButton, .isSelected] : [.isButton])
                .accessibilityAction { onSelect(task.id) }
                .contextMenu {
                    Button("Open task details…") { openDetails(task) }
                    Divider()
                    ForEach(DeskBoardLane.allCases.filter { $0 != lane }, id: \.self) { destination in
                        Button("Move to " + destination.label) { _ = move(task, to: destination) }
                    }
                    if let index = cards.firstIndex(where: { $0.id == task.id }), cards.count > 1 {
                        Divider()
                        Button("Move up") {
                            if index > 0 { _ = move(task, to: lane, before: cards[index - 1]) }
                        }.disabled(index == 0)
                        Button("Move down") {
                            let successor = cards.dropFirst(index + 2).first
                            _ = move(task, to: lane, before: successor)
                        }.disabled(index == cards.count - 1)
                    }
                }
                .background { measure(.task(task.id)) }
                .overlay(alignment: .top) {
                    if insertion?.lane == lane && insertion?.before == task.id { insertionRule }
                }
            }

            if composingLane == lane {
                VStack(alignment: .trailing, spacing: 6) {
                    TextField("Task name", text: $draftTitle).textFieldStyle(.roundedBorder)
                        .focused($editingTitle).onSubmit(submit)
                        .onExitCommand(perform: cancelComposing)
                        .onAppear { editingTitle = true }
                    HStack {
                        Button("Cancel", action: cancelComposing)
                        Button("Add card", action: submit).disabled(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }.controlSize(.small)
                }
                .padding(9).background(BoardStyle.paper, in: RoundedRectangle(cornerRadius: 12))
            } else {
                Button(action: startComposing) {
                    Label("Add card", systemImage: "plus")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 27, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add card to " + lane.label)
                .overlay(alignment: .top) {
                    if insertion?.lane == lane && insertion?.before == nil { insertionRule }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(7)
        .background(BoardStyle.lane, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            if insertion?.lane == lane {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(BoardStyle.selection, lineWidth: 1.2).allowsHitTesting(false)
            }
        }
        // Match the neighbouring drop targets while keeping the visible lane snug around its cards.
        .frame(maxHeight: fillColumnHeight ? .infinity : nil, alignment: .top)
        .background { measure(.lane(lane)) }
    }

    private func measure(_ element: BoardElement) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(key: BoardFrames.self, value: [element: proxy.frame(in: .named(coordinates))])
        }
    }

    private var insertionRule: some View {
        Capsule().fill(BoardStyle.selection).frame(height: 2).padding(.horizontal, 6)
            .offset(y: -4).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func sort(_ cards: [FocusTask]) {
        if store.orderBoardTasks(cards, in: lane) { onTasksChanged() }
    }

    private func move(_ task: FocusTask, to destination: DeskBoardLane, before successor: FocusTask? = nil) -> Bool {
        guard store.moveBoardTask(task, to: destination, before: successor) else { return false }
        onTasksChanged()
        return true
    }

    private func startComposing() {
        composingLane = lane
        editingTitle = true
    }

    private func cancelComposing() {
        composingLane = nil
        draftTitle = ""
    }

    private func submit() {
        if !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { onAdd() }
    }
}

private struct BoardCard: View {
    let task: FocusTask
    let selected: Bool
    let parentTitle: String?
    let seconds: TimeInterval
    let running: Bool
    @State private var hovered = false

    var body: some View {
        let project = task.deskProjectTag
        let tags = task.enabledTagRecords.filter { DeskProject.key(for: $0.name) != task.deskProjectKey }
        let steps = NextStepChecklist(task.nextStep ?? "").items
        let archivedIDs = Set((task.stepRecords ?? []).compactMap(\.journalEntry))
        let archivedCount = task.entries.filter { archivedIDs.contains($0.id) || $0.note.hasPrefix("Done: ") }.count
        let finished = archivedCount + steps.filter(\.isCompleted).count
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Image(systemName: task.parentTaskID == nil ? "folder" : "arrow.turn.down.right")
                    .accessibilityHidden(true)
                Text(parentTitle ?? project?.name ?? "Untagged").lineLimit(1)
                Spacer(minLength: 0)
                if running {
                    Image(systemName: "timer").foregroundStyle(DeskFlowStyle.mint)
                        .accessibilityLabel("Tracking now").help("Tracking now")
                }
            }.font(.system(size: 11.5)).foregroundStyle(.secondary)

            Text(task.title)
                .font(.system(size: 14, weight: .medium)).foregroundStyle(DeskFlowStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let next = steps.first(where: { !$0.isCompleted }), task.completedAt == nil {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(systemName: "arrow.right").font(.system(size: 10))
                    MarkdownText(next.text, font: .system(size: 12), lineLimit: 2)
                }
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .help("Next step: " + next.text)
                .accessibilityElement(children: .ignore).accessibilityLabel("Next step: " + next.text)
            }

            if !tags.isEmpty || (parentTitle != nil && project != nil) {
                HStack(spacing: 5) {
                    if parentTitle != nil, let project { chip(project) }
                    ForEach(tags.prefix(2)) { chip($0) }
                    if tags.count > 2 {
                        Text("+\(tags.count - 2)").font(.caption).foregroundStyle(.secondary)
                            .help(tags.dropFirst(2).map(\.name).joined(separator: ", "))
                    }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) {
                    Label { Text(task.updatedAt, format: .dateTime.month(.abbreviated).day()) }
                          icon: { Image(systemName: "calendar") }
                        .help("Updated " + task.updatedAt.formatted(date: .abbreviated, time: .shortened))
                        .accessibilityLabel("Updated " + task.updatedAt.formatted(date: .abbreviated, time: .omitted))
                    counters(finished: finished, total: steps.count + archivedCount)
                }.fixedSize()
                counters(finished: finished, total: steps.count + archivedCount)
            }
            .font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(13)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BoardStyle.paper, in: shape)
        .overlay { shape.strokeBorder(selected ? BoardStyle.selection : hovered ? DeskFlowStyle.focus : BoardStyle.line,
                                       lineWidth: selected ? 1.6 : 0.8).allowsHitTesting(false) }
        .contentShape(shape)
        .onHover { hovered = $0 }
    }

    private func chip(_ tag: TaskTagRecord) -> some View {
        Text(tag.name).lineLimit(1)
            .font(.system(size: 11.5)).foregroundStyle(DeskFlowStyle.ink)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(BoardStyle.lane.opacity(0.7), in: Capsule())
    }

    private func counters(finished: Int, total: Int) -> some View {
        HStack(spacing: 9) {
            Label("\(task.entries.count)", systemImage: "bubble.left")
                .help("Journal entries").accessibilityLabel("Journal entries: \(task.entries.count)")
            Label("\(finished)/\(total)", systemImage: "checkmark.circle")
                .help("Completed steps").accessibilityLabel("Completed steps: \(finished) of \(total)")
            if seconds > 0 || running {
                Label(ActivityTimeText.duration(seconds), systemImage: "clock")
                    .help("Time today").accessibilityLabel("Time today: " + ActivityTimeText.duration(seconds))
            }
        }
    }
}
#endif
