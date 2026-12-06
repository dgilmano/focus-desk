import Foundation

/// The slider edits today's total. Recorded intervals stay exact; only the manual estimate changes.
public struct TaskDailyProgress {
    public static let increment = 5
    public static let defaultGoal = 60
    public static let maximumMinutes = 24 * 60
    /// nil keeps the legacy one-hour goal; zero explicitly turns the goal off.
    public static let noGoal = 0

    public static func isValidGoal(_ minutes: Int) -> Bool {
        minutes == noGoal || (increment...maximumMinutes).contains(minutes) && minutes.isMultiple(of: increment)
    }

    public let goal: Int
    public let timer: TimeInterval
    public let manualMinutes: Int

    public init(goal: Int?, timer: TimeInterval, manualMinutes: Int) {
        self.goal = goal ?? Self.defaultGoal
        self.timer = max(0, timer)
        self.manualMinutes = manualMinutes
    }

    public var seconds: TimeInterval { timer + Double(manualMinutes) * 60 }
    public var hasGoal: Bool { goal > 0 }
    public var isDone: Bool { hasGoal && seconds >= Double(goal) * 60 }
    public var fraction: Double? { hasGoal ? min(1, max(0, seconds / (Double(goal) * 60))) : nil }
    public var sliderMaximumMinutes: Int { hasGoal ? goal : Self.maximumMinutes }
    public var sliderMinutes: Double { min(Double(sliderMaximumMinutes), seconds / 60) }

    public func manualMinutes(forSliderMinutes minutes: Double) -> Int {
        let tick = Int((minutes / Double(Self.increment)).rounded()) * Self.increment
        return max(0, min(sliderMaximumMinutes, tick) - Int(timer / 60))
    }
}
