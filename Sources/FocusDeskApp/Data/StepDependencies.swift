import Foundation
import FocusDeskCore

/// Active records follow checklist order. A completed record keeps its ID while its text lives in Journal.
struct StepRecord: Codable, Equatable, Sendable {
    var id = UUID()
    var predecessor: UUID?
    var journalEntry: UUID?
}

struct StepRow: Hashable {
    let task: UUID
    let index: Int
}

struct StepDependencies {
    struct Node {
        let row: StepRow
        let title: String
        let completed: Bool
    }

    private var openTitles: [UUID: String] = [:]
    private var ids: [StepRow: UUID] = [:]
    private var nodes: [UUID: Node] = [:]
    private var edges: [UUID: UUID] = [:]

    init(_ tasks: [FocusTask] = []) {
        for task in tasks {
            if task.completedAt == nil { openTitles[task.id] = task.title }
            edges[task.id] = task.predecessorID
            guard let records = task.stepRecords else { continue }
            let active = records.filter { $0.journalEntry == nil }
            for (item, record) in zip(NextStepChecklist(task.nextStep ?? "").items, active) {
                let row = StepRow(task: task.id, index: item.id)
                nodes[record.id] = Node(row: row, title: item.text, completed: item.isCompleted)
                ids[row] = record.id
                if !item.isCompleted { openTitles[record.id] = item.text }
            }
            for record in records { edges[record.id] = record.predecessor }
        }
    }

    func predecessor(of row: StepRow) -> Node? {
        ids[row].flatMap { edges[$0] }.flatMap { nodes[$0] }
    }

    func hasLink(_ row: StepRow) -> Bool {
        ids[row].flatMap { edges[$0] } != nil
    }

    func blocker(of row: StepRow) -> String? {
        ids[row].flatMap { edges[$0] }.flatMap { openTitles[$0] }
    }

    func blocker(for task: FocusTask) -> String? {
        task.predecessorID.flatMap { openTitles[$0] }
    }

    func canAttach(_ row: StepRow, to target: StepRow) -> Bool {
        guard row != target else { return false }
        guard let dependent = ids[row], let candidate = ids[target] else { return true }
        var cursor: UUID? = candidate
        var seen = Set<UUID>()
        while let id = cursor {
            if id == dependent || !seen.insert(id).inserted { return false }
            cursor = edges[id]
        }
        return true
    }

    static func valid(_ records: [StepRecord]) -> Bool {
        let journal = records.compactMap(\.journalEntry)
        guard Set(records.map(\.id)).count == records.count, Set(journal).count == journal.count else { return false }
        let edges = Dictionary(uniqueKeysWithValues: records.compactMap { record in record.predecessor.map { (record.id, $0) } })
        var checked = Set<UUID>()
        for start in edges.keys where !checked.contains(start) {
            var path = Set<UUID>()
            var cursor: UUID? = start
            while let id = cursor, !checked.contains(id) {
                guard path.insert(id).inserted else { return false }
                cursor = edges[id]
            }
            checked.formUnion(path)
        }
        return true
    }
}

extension FocusTask {
    /// Bulk Markdown/voice edits keep IDs for matching lines, including reordered and repeated labels.
    /// A single in-place text edit is a rename. Unmatched new lines receive fresh IDs.
    func replaceStepText(_ value: String?) {
        if let records = stepRecords {
            let old = NextStepChecklist(nextStep ?? "").items.map(\.text)
            let new = NextStepChecklist(value ?? "").items.map(\.text)
            if new != old {
                let active = records.filter { $0.journalEntry == nil }
                let archived = records.filter { $0.journalEntry != nil }
                let isRename = old.count == new.count && zip(old, new).filter { $0 != $1 }.count == 1
                if !isRename {
                    var matches = [String: [StepRecord]]()
                    for (text, record) in zip(old, active).reversed() { matches[text, default: []].append(record) }
                    stepRecords = new.map { matches[$0]?.popLast() ?? StepRecord() } + archived
                }
            }
        }
        nextStep = value
    }
}
