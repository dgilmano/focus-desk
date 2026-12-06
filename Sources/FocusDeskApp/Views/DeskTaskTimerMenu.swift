#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

struct DeskTaskTimerMenu: View {
    let task: FocusTask
    var canStart = true
    var flowControls = false
    var displayedDuration: TimeInterval?
    @Environment(ActivityStore.self) private var activity

    var body: some View {
        let running = activity.activeInterval?.taskID == task.id
        let pausedCategory = activity.pausedTaskCategories[task.id]
        if !flowControls {
            Text("Today · \(ActivityTimeText.duration(displayedDuration ?? todaysDuration(at: Date())))")
        }
        if running {
            Button(flowControls ? "Pause" : "Pause timer", systemImage: "pause") { activity.pauseTask(task.id) }
            Button(flowControls ? "Finish" : "Stop timer", systemImage: "stop") { activity.stopTask(task.id) }
        } else if canStart {
            let categories = activity.availableCategories
            let preferred = activity.category(pausedCategory) ?? activity.activeCategory
                ?? categories.first(where: { $0.name.caseInsensitiveCompare("Work") == .orderedSame }) ?? categories.first
            let start = activity.activeTrackingSession == nil ? "Start day and timer" : "Start timer"
            let action = pausedCategory == nil ? start : "Resume timer"
            if let preferred {
                let title = flowControls ? (pausedCategory == nil ? "Start" : "Resume") : "\(action) · \(preferred.name)"
                Button(title, systemImage: "play") {
                    activity.startTask(task.id, title: task.title, categoryID: preferred.id)
                }
                if categories.count > 1 {
                    Menu("Track as…") {
                        ForEach(categories) { category in
                            Button(category.name, systemImage: category.symbol) {
                                activity.startTask(task.id, title: task.title, categoryID: category.id)
                            }
                        }
                    }
                }
            } else {
                Text("Add an activity in Day tracker to start a timer")
            }
        }
        if !running, pausedCategory != nil {
            Button(flowControls ? "Finish" : "Stop timer", systemImage: "stop") { activity.stopTask(task.id) }
        }
    }

    private func todaysDuration(at now: Date) -> TimeInterval {
        let tracked = activity.taskDurationsToday(at: now)[task.id, default: 0]
        let manual = activity.manualMinutesByDay[ManualTaskTime.dayKey(for: now)]?[task.id] ?? 0
        return tracked + TimeInterval(manual * 60)
    }
}
#endif
