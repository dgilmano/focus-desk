#if DEBUG || FOCUS_DESK_PERSONAL
import AppKit
import FocusDeskCore

/// A read-only hierarchy. Checklist text stays on its owning task.
struct DeskFlowForest {
    enum ID: Hashable {
        case project(String)
        case task(UUID)
    }

    struct Node: Identifiable {
        let id: ID
        let title: String
        let parent: ID?
        var hasPrerequisite = false
        var nextStep: String?
    }

    let roots: [ID]
    let nodes: [Node]
    let children: [ID: [ID]]
    let projectKeys: Set<String>
    let parentProjectKeys: [String: String]

    let pendingSteps: [UUID: String]

    func canStartTimer(on node: Node) -> Bool {
        switch node.id {
        case .task: true
        case .project: false
        }
    }

    init(projects: [DeskProject], tasks: [FocusTask], scope: String? = nil) {
        var names: [String: String] = [:]
        var parents: [String: String] = [:]
        for project in projects {
            let key = DeskProject.key(for: project.name)
            guard !key.isEmpty, names[key] == nil else { continue }
            names[key] = project.name
            if let parent = project.parentDeskKey { parents[key] = DeskProject.key(for: parent) }
        }

        var seenTasks = Set<UUID>()
        let openTasks = tasks.filter { $0.completedAt == nil && seenTasks.insert($0.id).inserted }
        let items = openTasks.map(TaskOutline.Item.init)
        for task in tasks {
            let name = task.deskProjectTag?.name ?? ""
            let key = DeskProject.key(for: name)
            if names[key] == nil { names[key] = key.isEmpty ? "Untagged" : name }
        }
        if parents.values.contains("") { names[""] = "Untagged" }

        let keys = names.keys.sorted { lhs, rhs in
            if lhs.isEmpty || rhs.isEmpty { return !lhs.isEmpty && rhs.isEmpty }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
        parents = parents.filter { names[$0.value] != nil }
        // A damaged parent link must not hide an entire project branch.
        var checked = Set<String>()
        for start in keys where !checked.contains(start) {
            var key = start
            var path = Set<String>()
            while let parent = parents[key], !checked.contains(key) {
                guard path.insert(key).inserted else { parents.removeValue(forKey: key); break }
                key = parent
            }
            checked.formUnion(path)
        }

        var projectsByParent: [String: [String]] = [:]
        for key in keys {
            if let parent = parents[key] { projectsByParent[parent, default: []].append(key) }
        }
        let rootKeys: [String]
        if let scope {
            let key = DeskProject.key(for: scope)
            rootKeys = names[key] == nil ? [] : [key]
        } else {
            rootKeys = keys.filter { parents[$0] == nil }
        }
        var included = Set<String>()
        var pending = rootKeys
        while let key = pending.popLast() {
            included.insert(key)
            if let children = projectsByParent[key] { pending.append(contentsOf: children) }
        }
        projectKeys = included
        parentProjectKeys = parents

        let dependencies = StepDependencies(tasks)
        let dependentIDs = Set(openTasks.filter { task in
            if task.predecessorID != nil { return true }
            guard let step = NextStepChecklist(task.nextStep ?? "").items.first(where: { !$0.isCompleted }) else { return false }
            return dependencies.blocker(of: StepRow(task: task.id, index: step.id)) != nil
        }.map { ID.task($0.id) })
        var titles: [ID: String] = [:]
        var branches: [ID: [ID]] = [:]
        for key in keys where included.contains(key) {
            titles[.project(key)] = names[key]
            if let children = projectsByParent[key] {
                branches[.project(key)] = children.map(ID.project)
            }
        }
        let outline = TaskOutline(items.filter { included.contains(DeskProject.key(for: $0.project)) })
        for id in outline.roots {
            if let item = outline.items[id] {
                branches[.project(DeskProject.key(for: item.project)), default: []].append(.task(id))
            }
        }
        var pendingSteps: [UUID: String] = [:]
        var nextSteps: [ID: String] = [:]
        for task in openTasks where outline.items[task.id] != nil {
            let id = ID.task(task.id)
            titles[id] = task.title
            if let children = outline.children[task.id], !children.isEmpty {
                branches[id] = children.map(ID.task)
            }
            if let source = task.nextStep,
               let step = NextStepChecklist(source).items.first(where: { !$0.isCompleted }) {
                pendingSteps[task.id] = source
                nextSteps[id] = step.text
            }
        }
        self.pendingSteps = pendingSteps

        roots = rootKeys.map(ID.project)
        children = branches
        var result: [Node] = []
        var stack = roots.reversed().map { (id: $0, parent: ID?.none) }
        while let (id, parent) = stack.popLast() {
            guard let title = titles[id] else { continue }
            result.append(Node(id: id, title: title, parent: parent,
                               hasPrerequisite: dependentIDs.contains(id), nextStep: nextSteps[id]))
            if let children = branches[id] {
                stack.append(contentsOf: children.reversed().map { (id: $0, parent: id) })
            }
        }
        nodes = result
    }
}

/// Measure subtrees from the leaves up, then place them in source order from the roots down.
struct DeskFlowForestLayout {
    typealias ID = DeskFlowForest.ID
    let frames: [ID: CGRect]
    let size: CGSize

    private struct Branch {
        let width: CGFloat
        let center: CGFloat
        let childrenLeading: CGFloat
        let card: CGSize
    }

    init(forest: DeskFlowForest, width: CGFloat) {
        let inset: CGFloat = 18
        let treeGap: CGFloat = 36
        let siblingGap: CGFloat = 14
        let levelGap: CGFloat = 24
        let available = max(1, width.isFinite ? width : 1)

        var measured: [ID: Branch] = [:]
        for node in forest.nodes.reversed() {
            let card = Self.cardSize(for: node)
            let children = (forest.children[node.id] ?? []).compactMap { measured[$0] }
            guard let first = children.first, let last = children.last else {
                measured[node.id] = Branch(width: card.width, center: card.width / 2, childrenLeading: 0, card: card)
                continue
            }
            let span = children.reduce(0) { $0 + $1.width } + siblingGap * CGFloat(children.count - 1)
            let center = (first.center + span - last.width + last.center) / 2
            let left = min(0, center - card.width / 2)
            let right = max(span, center + card.width / 2)
            measured[node.id] = Branch(width: right - left, center: center - left, childrenLeading: -left, card: card)
        }

        let span = forest.roots.compactMap { measured[$0]?.width }.reduce(0, +)
            + treeGap * CGFloat(max(0, forest.roots.count - 1))
        let contentWidth = max(available, span + 2 * inset)
        var x = (contentWidth - span) / 2
        var level: [(id: ID, left: CGFloat, top: CGFloat)] = []
        for root in forest.roots {
            if let branch = measured[root] {
                level.append((root, x, inset))
                x += branch.width + treeGap
            }
        }
        var frames: [ID: CGRect] = [:]
        var bottom = inset
        while !level.isEmpty {
            var nextLevel: [(id: ID, left: CGFloat, top: CGFloat)] = []
            for (id, left, top) in level {
                guard let branch = measured[id] else { continue }
                let frame = CGRect(x: left + branch.center - branch.card.width / 2, y: top,
                                   width: branch.card.width, height: branch.card.height)
                frames[id] = frame
                bottom = max(bottom, frame.maxY)
                var childLeft = left + branch.childrenLeading
                for child in forest.children[id] ?? [] {
                    if let childBranch = measured[child] {
                        // Each subtree has its own horizontal space. A tall leaf in a
                        // neighbouring branch must not push these children down.
                        nextLevel.append((child, childLeft, frame.maxY + levelGap))
                        childLeft += childBranch.width + siblingGap
                    }
                }
            }
            level = nextLevel
        }
        self.frames = frames
        size = CGSize(width: contentWidth, height: bottom + inset)
    }

    private static func cardSize(for node: DeskFlowForest.Node) -> CGSize {
        if case .task = node.id {
            return CGSize(width: DeskFlowCardMetrics.width,
                          height: DeskFlowCardMetrics.height(title: node.title, nextStep: node.nextStep)
                            + (node.hasPrerequisite ? 18 : 0))
        }
        // Leave room for the folder, the add control and the horizontal padding.
        let inset: CGFloat = 70
        let text = node.title as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium)]
        let width = min(244, max(164, ceil(text.size(withAttributes: attributes).width) + inset))
        let bounds = text.boundingRect(with: CGSize(width: width - inset, height: 80),
                                       options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
        return CGSize(width: width, height: min(68, max(42, ceil(bounds.height) + 14)))
    }
}

/// Shared with the SwiftUI card so short tasks do not reserve three empty lines.
enum DeskFlowCardMetrics {
    static let width: CGFloat = 224
    static let padding: CGFloat = 12
    static let sectionGap: CGFloat = 8
    static let buttonHeight: CGFloat = 28
    static let progressHeight: CGFloat = 40

    static func height(title: String, nextStep: String?) -> CGFloat {
        let titleHeight = max(18, textHeight(title, width: width - 2 * padding - 25,
                                           font: .systemFont(ofSize: 13, weight: .medium)))
        let stepHeight = max(15, textHeight(nextStep ?? "Добавить следующий шаг", width: width - 2 * padding,
                                          font: .systemFont(ofSize: 12)))
        return ceil(2 * padding + titleHeight + sectionGap + 13 + 3 + stepHeight
                    + sectionGap + progressHeight + sectionGap + buttonHeight + 4)
    }

    private static func textHeight(_ text: String, width: CGFloat, font: NSFont) -> CGFloat {
        let line = ceil(font.ascender - font.descender + font.leading)
        let bounds = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
        return min(3 * line, ceil(bounds.height))
    }
}
#endif
