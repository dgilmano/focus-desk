#if DEBUG || FOCUS_DESK_PERSONAL
import FocusDeskCore
import SwiftUI

struct DeskMapTimeRail: View {
    static let height: CGFloat = 84

    let progress: TaskDailyProgress
    let setGoal: (Int) -> Bool
    let preview: (Int) -> Void
    let commit: (Int) -> Void

    @State private var dragging = false
    @State private var pending: Int?
    @State private var editingGoal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("Today").fontWeight(.medium)
                Spacer(minLength: 2)
                Text(ActivityTimeText.duration(progress.seconds)).fontWeight(.semibold)
                if progress.hasGoal { Text("/").foregroundStyle(.secondary) }
                Button { editingGoal = true } label: {
                    HStack(spacing: 3) {
                        Text(progress.hasGoal ? ActivityTimeText.duration(Double(progress.goal) * 60) : "Set goal")
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    }
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(FocusDeskStyle.navigationAccent.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain).foregroundStyle(FocusDeskStyle.navigationAccent)
                .accessibilityLabel("Daily goal")
                .accessibilityValue(progress.hasGoal ? "\(progress.goal) minutes" : "None")
                .help("Change this task’s daily goal")
                .popover(isPresented: $editingGoal) {
                    DeskDailyGoalEditor(goal: progress.goal, setGoal: setGoal) { editingGoal = false }
                }
            }
            Slider(value: Binding(get: { progress.sliderMinutes }, set: { value in
                let minutes = progress.manualMinutes(forSliderMinutes: value)
                if dragging {
                    pending = minutes
                    preview(minutes)
                } else {
                    commit(minutes)
                }
            }), in: 0...Double(progress.sliderMaximumMinutes), step: Double(TaskDailyProgress.increment)) { editing in
                dragging = editing
                if !editing, let pending {
                    commit(pending)
                    self.pending = nil
                }
            }
            .labelsHidden().controlSize(.small).tint(Color(nsColor: .systemGreen))
            .accessibilityLabel("Time today").accessibilityValue(ActivityTimeText.duration(progress.seconds))
            .help("Adjust today’s total in five-minute steps. Recorded timer time is kept.")
            HStack {
                Text("0")
                Spacer()
                if progress.isDone {
                    Label("Done today", systemImage: "checkmark").foregroundStyle(.green)
                } else { Text(progress.hasGoal ? "Done" : "24 h") }
            }
            .font(.system(size: 10)).foregroundStyle(.secondary)
            Text("Timer \(ActivityTimeText.duration(progress.timer)) · Manual \(progress.manualMinutes) min")
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .font(.system(size: 11)).monospacedDigit()
        .padding(.horizontal, 9).frame(maxHeight: .infinity)
        .background(FocusDeskStyle.groupedBackground, in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(FocusDeskStyle.hairline).allowsHitTesting(false) }
    }
}

struct DeskMapInlineTime: View {
    let progress: TaskDailyProgress
    @Binding var editing: Bool
    @Binding var controlsFocused: Bool
    let commit: (Int) -> Void
    let showDetails: () -> Void

    private enum Control: Hashable { case slider, details }
    @FocusState private var focus: Control?
    @State private var draftMinutes: Int?

    private var displayed: TaskDailyProgress {
        TaskDailyProgress(goal: progress.goal, timer: progress.timer, manualMinutes: draftMinutes ?? progress.manualMinutes)
    }

    var body: some View {
        let duration = ActivityTimeText.duration(displayed.seconds)
        HStack(spacing: 6) {
            Slider(value: Binding(get: { displayed.sliderMinutes }, set: { value in
                draftMinutes = progress.manualMinutes(forSliderMinutes: value)
            }), in: 0...Double(progress.sliderMaximumMinutes), onEditingChanged: { active in
                if active { editing = true } else { finishEditing() }
            })
            .labelsHidden()
            .controlSize(.mini)
            .tint(DeskFlowStyle.mint)
            .focused($focus, equals: .slider)
            .accessibilityLabel("Time today")
            .accessibilityValue(duration)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjust(by: TaskDailyProgress.increment)
                case .decrement: adjust(by: -TaskDailyProgress.increment)
                @unknown default: break
                }
            }
            .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
                adjust(by: press.key == .rightArrow ? TaskDailyProgress.increment : -TaskDailyProgress.increment)
                return .handled
            }
            Button(action: showDetails) {
                Text(duration).font(.system(size: 10)).monospacedDigit().fixedSize()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .focused($focus, equals: .details)
            .accessibilityLabel("Daily goal and time details")
            .accessibilityValue(duration)
            .help("Show daily goal and time details")
        }
        .onChange(of: focus) { _, next in controlsFocused = next != nil }
        .onDisappear {
            finishEditing()
            controlsFocused = false
        }
    }

    private func adjust(by increment: Int) {
        let minutes = progress.manualMinutes(forSliderMinutes: displayed.sliderMinutes + Double(increment))
        if minutes != progress.manualMinutes { commit(minutes) }
        draftMinutes = nil
    }

    private func finishEditing() {
        if let draftMinutes, draftMinutes != progress.manualMinutes { commit(draftMinutes) }
        draftMinutes = nil
        editing = false
    }
}

struct DeskDailyGoalEditor: View {
    private static let presets = [TaskDailyProgress.noGoal, 60, 120, 180]
    @State private var custom: Bool
    @State private var text: String
    @State private var saveError = false
    let setGoal: (Int) -> Bool
    let close: () -> Void

    init(goal: Int, setGoal: @escaping (Int) -> Bool, close: @escaping () -> Void) {
        _custom = State(initialValue: !Self.presets.contains(goal))
        _text = State(initialValue: String(goal))
        self.setGoal = setGoal
        self.close = close
    }

    private var minutes: Int? { Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Daily goal").font(.system(size: 13, weight: .semibold))
            Picker("Daily goal", selection: Binding(get: { custom ? -1 : minutes ?? -1 }, set: { choice in
                custom = choice == -1
                if !custom { text = String(choice) }
            })) {
                ForEach(Self.presets, id: \.self) { minutes in
                    Text(minutes == TaskDailyProgress.noGoal ? "None" : "\(minutes / 60) h").tag(minutes)
                }
                Text("Custom").tag(-1)
            }
            .labelsHidden().pickerStyle(.segmented)
            if custom {
                HStack {
                    Text("Minutes per day").font(.caption)
                    Spacer()
                    TextField("Minutes", text: $text).accessibilityLabel("Minutes per day")
                        .multilineTextAlignment(.trailing).frame(width: 52).onSubmit(save)
                    Stepper("Adjust minutes", value: Binding(get: {
                        min(max((minutes ?? 60) / 5 * 5, TaskDailyProgress.increment), TaskDailyProgress.maximumMinutes)
                    }, set: { text = String($0) }), in: TaskDailyProgress.increment...TaskDailyProgress.maximumMinutes,
                            step: TaskDailyProgress.increment)
                        .labelsHidden()
                }
                if minutes == nil || !TaskDailyProgress.isValidGoal(minutes ?? -1) {
                    Text("Enter 5–1440 minutes in steps of 5, or 0 for no goal.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if minutes == TaskDailyProgress.noGoal {
                Text("Time is recorded without a daily target.").font(.caption).foregroundStyle(.secondary)
            }
            if saveError {
                Text("Could not save the daily goal. Try again.").font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!TaskDailyProgress.isValidGoal(minutes ?? -1))
            }
        }
        .padding(12).frame(width: 300)
    }

    private func save() {
        guard let minutes, TaskDailyProgress.isValidGoal(minutes) else { return }
        if setGoal(minutes) { close() } else { saveError = true }
    }
}
#endif
