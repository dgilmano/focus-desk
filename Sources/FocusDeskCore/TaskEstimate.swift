import Foundation

public enum TaskEstimate {
    public static func minutes(from input: String) -> Int? {
        var rest = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()[...]
        var total = 0
        while !rest.isEmpty {
            guard let match = rest.prefixMatch(of: /^([0-9]+)\h*([mhd])\h*/),
                  let count = Int(match.1) else { return nil }
            let factor = match.2 == "d" ? 1440 : (match.2 == "h" ? 60 : 1)
            guard count <= (Int.max - total) / factor else { return nil }
            total += count * factor
            rest = rest[match.range.upperBound...]
        }
        return total > 0 ? total : nil
    }

    public static func label(for minutes: Int) -> String {
        if minutes.isMultiple(of: 1440) { return "\(minutes / 1440)d" }
        if minutes.isMultiple(of: 60) { return "\(minutes / 60)h" }
        return "\(minutes)m"
    }
}

public struct TaskRecordedTime {
    public private(set) var firstStart: Date?
    public private(set) var lastEnd: Date?
    public private(set) var runningSince: Date?
    private var finishedSeconds: TimeInterval = 0

    public init() {}

    public mutating func include(start: Date, end: Date?) {
        firstStart = min(firstStart ?? start, start)
        if let end {
            lastEnd = max(lastEnd ?? end, end)
            finishedSeconds += max(0, end.timeIntervalSince(start))
        } else {
            runningSince = start
        }
    }

    public func seconds(at now: Date) -> TimeInterval {
        finishedSeconds + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    public func fraction(at now: Date, estimateMinutes: Int?) -> Double? {
        guard let minutes = estimateMinutes, minutes > 0 else { return nil }
        return min(1, seconds(at: now) / (Double(minutes) * 60))
    }
}
