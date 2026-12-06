#if DEBUG || FOCUS_DESK_PERSONAL
import CryptoKit
import FocusDeskCore
import SwiftUI

struct DeskMapSteps {
    typealias ID = StepRow

    /// Checklist rows have no persistent ID. Identify their labels without copying note text into preferences.
    struct PlacementKey: Hashable, Codable {
        let task: UUID
        let digest: Data
        let occurrence: Int
        let copies: Int

        static func keys(task: UUID, labels: [String]) -> [Self] {
            let counts = labels.reduce(into: [:]) { $0[$1, default: 0] += 1 }
            var seen: [String: Int] = [:]
            return labels.map { label in
                let ordinal = seen[label, default: 0]
                seen[label] = ordinal + 1
                return Self(task: task, digest: Data(SHA256.hash(data: Data(label.utf8))),
                            occurrence: ordinal, copies: counts[label, default: 1])
            }
        }
    }

    struct Leaf: Identifiable {
        let id: ID
        let key: PlacementKey
        let step: NextStepChecklist.Item
        let stepCount: Int
        var frame: CGRect
        let parent: CGPoint
        let palette: TaskTagPalette
        var isManuallyPlaced = false

        let horizontal: Bool
        var connector: CGPoint {
            horizontal ? CGPoint(x: frame.minX, y: frame.midY) : CGPoint(x: frame.midX, y: frame.minY)
        }

        var offsetFromParent: CGSize {
            CGSize(width: frame.midX - parent.x, height: frame.midY - parent.y)
        }

        mutating func move(by delta: CGSize) {
            frame = frame.offsetBy(dx: delta.width, dy: delta.height)
            isManuallyPlaced = true
        }
    }

    private(set) var leaves: [Leaf]
    let height: CGFloat
    private static let cardHeight: CGFloat = 56
    static let rowHeight: CGFloat = cardHeight + 14

    private static func columns(count: Int, width: CGFloat) -> Int {
        count > 1 && width >= 360 ? 2 : 1
    }

    static func reservedHeight(count: Int, width: CGFloat) -> CGFloat {
        let columns = columns(count: count, width: width)
        return CGFloat((count + columns - 1) / columns) * rowHeight
    }

    init(layout: DeskTaskMapLayout, items: [DeskTaskMapLayout.Item], width: CGFloat,
         offsets: [PlacementKey: CGSize] = [:]) {
        var leaves: [Leaf] = []
        var occupied = layout.visibleTaskIndices.map { layout.nodes[$0].chipBounds }
        occupied.append(contentsOf: layout.groups.map(\.labelBounds))
        var height = layout.mapHeight
        for group in layout.groups {
            for i in group.visibleIndices where !items[i].steps.isEmpty {
                let item = items[i]
                let keys = PlacementKey.keys(task: item.id, labels: item.steps.map(\.text))
                let parent = layout.nodes[i].center
                let horizontal = width >= DeskTaskMapLayout.horizontalBreakpoint
                let columns = horizontal ? 1 : Self.columns(count: item.steps.count, width: group.width)
                let gap: CGFloat = 14
                let cardWidth = max(1, min(horizontal ? min(214, width * 0.225) : 206, (group.width - 20 - CGFloat(columns - 1) * gap) / CGFloat(columns)))
                let span = CGFloat(columns) * cardWidth + CGFloat(columns - 1) * gap
                let left = horizontal ? width - span - 18 : min(max(10, parent.x - span / 2), max(0, width - 10 - span))
                var y = horizontal ? parent.y - Self.cardHeight / 2 : parent.y + 47
                for start in stride(from: 0, to: item.steps.count, by: columns) {
                    let count = min(columns, item.steps.count - start)
                    let rowWidth = CGFloat(count) * cardWidth + CGFloat(count - 1) * gap
                    let x = left + (span - rowWidth) / 2
                    var row = CGRect(x: x, y: y, width: rowWidth, height: Self.cardHeight)
                    // Saved task and label positions can occupy an otherwise reserved row.
                    while let bottom = occupied.lazy.filter({ $0.insetBy(dx: -4, dy: -4).intersects(row) }).map(\.maxY).max() {
                        row.origin.y = bottom + 5
                    }
                    for column in 0..<count {
                        let step = item.steps[start + column]
                        let frame = CGRect(x: x + CGFloat(column) * (cardWidth + gap), y: row.minY, width: cardWidth, height: row.height)
                        leaves.append(Leaf(id: ID(task: item.id, index: step.id), key: keys[start + column],
                                           step: step, stepCount: item.steps.count, frame: frame,
                                           parent: parent, palette: item.palette, horizontal: horizontal))
                    }
                    occupied.append(row)
                    height = max(height, row.maxY + 10)
                    y = row.minY + Self.rowHeight
                }
            }
        }
        for i in leaves.indices {
            guard let saved = offsets[leaves[i].key] else { continue }
            let current = leaves[i].offsetFromParent
            leaves[i].move(by: CGSize(width: saved.width - current.width, height: saved.height - current.height))
        }
        self.leaves = leaves
        self.height = height
    }

    func target(at point: CGPoint) -> Leaf? {
        leaves.last { $0.frame.contains(point) }
    }

    func keys(intersecting rect: CGRect) -> Set<PlacementKey> {
        Set(leaves.lazy.filter { $0.frame.intersects(rect) }.map(\.key))
    }

    func moving(_ drag: DeskMapDrag?, selection: Set<PlacementKey> = []) -> Self {
        guard let drag, case .step(let anchor) = drag.target, leaves.contains(where: { $0.key == anchor }) else { return self }
        let keys = drag.stepKeys(in: selection)
        let indices = leaves.indices.filter { keys.contains(leaves[$0].key) }
        var moved = self
        for index in indices { moved.leaves[index].move(by: drag.translation) }
        return moved
    }
}

struct DeskMapStepLabel: View {
    let leaf: DeskMapSteps.Leaf
    let selected: Bool
    var blocker: String?

    var body: some View {
        HStack(spacing: 9) {
            DeskMapGlyph(kind: .sparkles, size: 32, completed: leaf.step.isCompleted)
            VStack(alignment: .leading, spacing: 2) {
                MarkdownText(leaf.step.text, font: .system(size: 11.5), lineLimit: 2)
                    .strikethrough(leaf.step.isCompleted)
                Text(blocker.map { "After " + $0 } ?? "Step \(leaf.id.index + 1) of \(leaf.stepCount)")
                    .font(.system(size: 10)).foregroundStyle(DeskFlowStyle.ink.opacity(0.85))
                    .lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)
        }
        .foregroundStyle(DeskFlowStyle.ink)
        .padding(.horizontal, 10)
        .frame(width: leaf.frame.width, height: leaf.frame.height, alignment: .leading)
        .background { DeskFlowStyle.surface(selected: selected) }
        .contentShape(RoundedRectangle(cornerRadius: DeskFlowStyle.radius, style: .continuous))
    }
}
#endif
