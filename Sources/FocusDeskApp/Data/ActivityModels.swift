import Foundation
import SwiftData
import FocusDeskCore

@Model
final class ManualTaskTime {
    @Attribute(.unique) var key: String
    var taskID: UUID
    var day: String
    var minutes: Int

    init(taskID: UUID, day: String, minutes: Int) {
        self.key = Self.key(taskID: taskID, day: day)
        self.taskID = taskID
        self.day = day
        self.minutes = minutes
    }

    static func key(taskID: UUID, day: String) -> String { "\(day)/\(taskID.uuidString)" }

    static func dayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().format(date)
    }

    static func isValid(day: String, minutes: Int) -> Bool {
        let format = Date.ISO8601FormatStyle().year().month().day()
        guard (0...TaskDailyProgress.maximumMinutes).contains(minutes),
              day.utf8.count == 10, let date = try? format.parse(day) else { return false }
        return format.format(date) == day
    }
}

@Model
final class ActivityCategory {
    @Attribute(.unique) var id: UUID
    var name: String
    var colorName: String
    var symbol: String
    var sortOrder: Int
    var isArchived: Bool

    init(id: UUID = UUID(), name: String, colorName: String, symbol: String, sortOrder: Int) {
        self.id = id
        self.name = name
        self.colorName = colorName
        self.symbol = symbol
        self.sortOrder = sortOrder
        self.isArchived = false
    }
}

@Model
final class ActivityInterval {
    @Attribute(.unique) var id: UUID
    var categoryID: UUID
    var startedAt: Date
    var endedAt: Date?
    var lastObservedAt: Date
    var taskID: UUID?
    var taskTitle: String?

    init(id: UUID = UUID(), categoryID: UUID, start: Date, end: Date? = nil,
         taskID: UUID? = nil, taskTitle: String? = nil) {
        self.id = id
        self.categoryID = categoryID
        self.startedAt = start
        self.endedAt = end
        self.lastObservedAt = end ?? start
        self.taskID = taskID
        self.taskTitle = taskTitle
    }

    var snapshot: ActivityIntervalSnapshot {
        .init(id: id, categoryID: categoryID, start: startedAt, end: endedAt)
    }
}
