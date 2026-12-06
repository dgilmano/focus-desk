import Foundation

enum DeskBoardLane: String, CaseIterable {
    case inProgress, todo, inReview

    func orderedTasks(in tasks: [FocusTask]) -> [FocusTask] {
        tasks.filter { $0.completedAt == nil && $0.boardLane == self }.sorted {
            let left = $0.boardOrder ?? Int.max
            let right = $1.boardOrder ?? Int.max
            if left != right { return left < right }
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
}

extension FocusTask {
    var boardLane: DeskBoardLane { boardLaneRaw.flatMap(DeskBoardLane.init(rawValue:)) ?? .todo }
}
