#if DEBUG || FOCUS_DESK_PERSONAL
import FocusDeskCore
import SwiftUI

/// Daily effort is separate from the task's optional, all-time estimate.
struct DeskFlowTaskCard<Actions: View>: View {
    let task: FocusTask
    let prerequisite: String?
    let progress: TaskDailyProgress
    let recorded: TaskRecordedTime
    let now: Date
    let selected: Bool
    let select: () -> Void
    let openDetails: () -> Void
    let addSubtask: () -> Void
    @ViewBuilder let actions: () -> Actions

    @Environment(TaskStore.self) private var store
    @Environment(ActivityStore.self) private var activity
    @State private var editor: Editor?
    @State private var failure: String?
    @State private var manualDay = ""
    @State private var manualMinutes = 0

    private enum Editor: String, Identifiable {
        case goal, manual, estimate
        var id: Self { self }
    }

    private var running: Bool { activity.activeInterval?.taskID == task.id }
    private var nextStep: String? {
        NextStepChecklist(task.nextStep ?? "").items.first { !$0.isCompleted }?.text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 7) {
                Button(action: select) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(3).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 18, alignment: .topLeading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(task.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                Menu { menu } label: {
                    Image(systemName: "ellipsis").font(.system(size: 12))
                        .foregroundStyle(.secondary).frame(width: 18, height: 18)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .frame(width: 18)
                .accessibilityLabel("Действия: " + task.title)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 3) {
                Label("Следующий шаг", systemImage: "arrow.turn.down.right")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                if let nextStep {
                    Text(nextStep).font(.system(size: 12)).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true).help(nextStep)
                } else {
                    Button("Добавить следующий шаг", action: openDetails)
                        .buttonStyle(.plain).font(.system(size: 12))
                        .foregroundStyle(FocusDeskStyle.navigationAccent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.top, DeskFlowCardMetrics.sectionGap)

            dailyProgress.padding(.top, DeskFlowCardMetrics.sectionGap)
            if let prerequisite {
                Label("После: " + prerequisite, systemImage: "lock")
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    .help("После: " + prerequisite)
            }
            Spacer(minLength: DeskFlowCardMetrics.sectionGap)
            HStack(spacing: 6) {
                timerButton
                Button(action: addSubtask) {
                    Image(systemName: "plus")
                }
                .buttonStyle(DeskIconButtonStyle(variant: .outline, size: DeskFlowCardMetrics.buttonHeight))
                .help("Добавить подзадачу")
                .accessibilityLabel("Добавить подзадачу в " + task.title)
            }
        }
        .padding(DeskFlowCardMetrics.padding)
        .accessibilityElement(children: .contain)
        .contextMenu { menu }
        .popover(item: $editor) { editor in
            switch editor {
            case .goal:
                DeskDailyGoalEditor(goal: progress.goal, setGoal: { store.setDailyGoal($0, for: task) }) {
                    self.editor = nil
                }
            case .manual:
                FlowManualTimeEditor(day: manualDay, minutes: manualMinutes) {
                    activity.setManualMinutes($0, for: task.id, day: manualDay)
                }
            case .estimate:
                FlowEstimateEditor(minutes: task.estimateMinutes) { store.setEstimate($0, for: task) }
            }
        }
        .alert("Не удалось сохранить время", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(failure ?? "") }
    }

    private var timerButton: some View {
        Button(action: toggleTimer) {
            Label(timerTitle, systemImage: running ? "pause.fill" : "play")
                .font(.system(size: 12, weight: .medium)).monospacedDigit()
                .frame(maxWidth: .infinity).frame(height: DeskFlowCardMetrics.buttonHeight)
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected && !running ? Color.white : DeskFlowStyle.ink)
        .background(running ? FocusDeskStyle.selectedBackground : selected ? FocusDeskStyle.newTaskBlue : FocusDeskStyle.groupedBackground,
                    in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(selected || running ? DeskFlowStyle.focus : DeskFlowStyle.border, lineWidth: 0.8)
                .allowsHitTesting(false)
        }
        .accessibilityLabel((running ? "Пауза: " : "Начать работу: ") + task.title)
    }

    private var dailyProgress: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text("Сегодня " + duration(progress.seconds))
                    .fontWeight(.medium)
                if progress.hasGoal {
                    Button { editor = .goal } label: {
                        Text("/ " + duration(Double(progress.goal) * 60))
                    }
                    .buttonStyle(.plain).help("Изменить дневную цель")
                    .accessibilityLabel("Дневная цель").accessibilityValue("\(progress.goal) мин")
                    Spacer(minLength: 0)
                    if progress.isDone {
                        Label("100%", systemImage: "checkmark")
                            .foregroundStyle(DeskFlowStyle.mint)
                            .help("Цель на сегодня выполнена")
                            .accessibilityLabel("Цель на сегодня выполнена")
                    } else {
                        Text("\(Int(((progress.fraction ?? 0) * 100).rounded(.down)))%")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Spacer(minLength: 0)
                    Button("Задать цель") { editor = .goal }
                        .buttonStyle(.plain).foregroundStyle(FocusDeskStyle.navigationAccent)
                }
            }
            .font(.system(size: 11)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if let fraction = progress.fraction {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DeskFlowStyle.neutralTile)
                        Capsule().fill(DeskFlowStyle.mint).frame(width: geometry.size.width * fraction)
                    }
                }
                .frame(height: 4).accessibilityLabel("Дневной прогресс")
                .accessibilityValue(duration(progress.seconds) + " из " + duration(Double(progress.goal) * 60))
            }
            HStack(spacing: 10) {
                Label(duration(progress.timer), systemImage: "timer")
                    .help("Время по таймеру")
                if progress.manualMinutes > 0 {
                    Label("\(progress.manualMinutes) мин", systemImage: "pencil")
                        .help("Добавлено вручную")
                }
            }
            .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(height: DeskFlowCardMetrics.progressHeight, alignment: .top)
    }

    @ViewBuilder private var menu: some View {
        Button("Дневная цель…", systemImage: "target") { editor = .goal }
        Button("Время вручную…", systemImage: "pencil") {
            manualDay = ManualTaskTime.dayKey(for: now)
            manualMinutes = activity.manualMinutesByDay[manualDay]?[task.id] ?? 0
            editor = .manual
        }
        Button("Общая оценка длительности…", systemImage: "hourglass") { editor = .estimate }
        if let minutes = task.estimateMinutes {
            Text("Всего: " + ActivityTimeText.duration(recorded.seconds(at: now)) + " / " + TaskEstimate.label(for: minutes))
        }
        Divider()
        actions()
    }

    private func duration(_ seconds: TimeInterval) -> String { "\(Int(max(0, seconds) / 60)) мин" }

    private var timerTitle: String {
        guard running, let start = activity.activeInterval?.startedAt else { return "Начать работу" }
        let seconds = Int(max(0, now.timeIntervalSince(start)))
        return String(format: "Пауза · %02d:%02d", seconds / 60, seconds % 60)
    }

    private func toggleTimer() {
        select()
        if running {
            if !activity.pauseTask(task.id) { failure = activity.errorMessage ?? "Не удалось сохранить время." }
            return
        }
        let paused = activity.category(activity.pausedTaskCategories[task.id])
        let categories = activity.availableCategories
        let preferred = paused ?? activity.activeCategory
            ?? categories.first { $0.name.caseInsensitiveCompare("Work") == .orderedSame } ?? categories.first
        guard let category = preferred else {
            failure = "Добавьте активность в Day tracker, чтобы запустить таймер."
            return
        }
        if !activity.startTask(task.id, title: task.title, categoryID: category.id) {
            failure = activity.errorMessage ?? "Не удалось сохранить время."
        }
    }
}

private struct FlowManualTimeEditor: View {
    let day: String
    let save: (Int) -> Bool
    @State private var input: String
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(day: String, minutes: Int, save: @escaping (Int) -> Bool) {
        self.day = day
        self.save = save
        _input = State(initialValue: String(minutes))
    }

    private var minutes: Int? {
        guard let value = Int(input), (0...TaskDailyProgress.maximumMinutes).contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Время вручную").font(.headline)
            Text(day).font(.caption).foregroundStyle(.secondary)
            TextField("Минут за день", text: $input).textFieldStyle(.roundedBorder)
                .accessibilityLabel("Минут вручную").onSubmit(commit)
            Text("Записанное таймером время сохраняется отдельно.")
                .font(.caption).foregroundStyle(.secondary)
            if saveFailed { Text("Не удалось сохранить. Попробуйте ещё раз.").font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Сохранить", action: commit).keyboardShortcut(.defaultAction).disabled(minutes == nil)
            }
        }
        .padding(14).frame(width: 260)
    }

    private func commit() {
        guard let minutes else { return }
        if save(minutes) { dismiss() } else { saveFailed = true }
    }
}

private struct FlowEstimateEditor: View {
    let save: (Int?) -> Bool
    let canClear: Bool
    @State private var input: String
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    init(minutes: Int?, save: @escaping (Int?) -> Bool) {
        self.save = save
        canClear = minutes != nil
        _input = State(initialValue: minutes.map(TaskEstimate.label) ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Time estimate").font(.headline)
            TextField("20m, 1h, 1d", text: $input)
                .textFieldStyle(.roundedBorder).focused($focused)
                .onSubmit { if let value = TaskEstimate.minutes(from: input) { commit(value) } }
            HStack {
                ForEach(["20m", "1h", "1d"], id: \.self) { value in
                    Button(value) { if let minutes = TaskEstimate.minutes(from: value) { commit(minutes) } }
                        .controlSize(.small)
                }
                Spacer()
                Text("1d = 24h").font(.caption).foregroundStyle(.secondary)
            }
            if !input.isEmpty, TaskEstimate.minutes(from: input) == nil {
                Text("Enter a duration such as 20m or 1h 30m.").font(.caption).foregroundStyle(.secondary)
            }
            if saveFailed { Text("Couldn’t save the estimate. Try again.").font(.caption).foregroundStyle(.red) }
            HStack {
                if canClear { Button("Clear") { commit(nil) } }
                Spacer()
                Button("Save") {
                    if let value = TaskEstimate.minutes(from: input) { commit(value) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(TaskEstimate.minutes(from: input) == nil)
            }
        }
        .padding(12).frame(width: 228)
        .onAppear { focused = true }
    }

    private func commit(_ minutes: Int?) {
        if save(minutes) { dismiss() } else { saveFailed = true }
    }
}
#endif
