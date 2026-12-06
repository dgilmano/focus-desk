#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

enum DeskTaskViewMode: String, CaseIterable, Identifiable {
    case flow, board, map

    var id: Self { self }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .flow: "arrow.triangle.branch"
        case .board: "rectangle.split.3x1"
        case .map: "point.3.connected.trianglepath.dotted"
        }
    }
}

struct DeskTaskViewsHeader: View {
    let project: String?
    let projectNames: [String]
    let activeCount: Int
    let completedCount: Int
    let mode: DeskTaskViewMode
    let chooseProject: (String?) -> Void
    let chooseMode: (DeskTaskViewMode) -> Void
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { projectControl; Spacer(minLength: 0); switcher }
            VStack(alignment: .leading, spacing: 10) { projectControl; switcher }
        }
    }

    private var projectControl: some View {
        HStack(spacing: 9) {
            Image(systemName: "folder")
                .font(.system(size: 15))
                .frame(width: 32, height: 32)
                .background(FocusDeskStyle.adaptiveColor(light: 0xF4F4F5, dark: 0x333438),
                            in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Menu {
                    projectItem(nil)
                    if !projectNames.isEmpty { Divider() }
                    ForEach(projectNames, id: \.self) { name in projectItem(name) }
                } label: {
                    Text(projectTitle(project)).lineLimit(1)
                }
                .font(.system(size: 14, weight: .semibold))
                .menuStyle(.borderlessButton)
                .frame(maxWidth: 245, alignment: .leading)
                .help("Choose a project")
                Text("\(activeCount) open \(activeCount == 1 ? "task" : "tasks") · \(completedCount) completed")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private func projectTitle(_ name: String?) -> String {
        guard let name else { return "All projects" }
        return name.isEmpty ? "Unassigned tasks" : name
    }

    private func projectItem(_ name: String?) -> some View {
        Button { chooseProject(name) } label: {
            if name == project { Label(projectTitle(name), systemImage: "checkmark") }
            else { Text(projectTitle(name)) }
        }
    }

    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach(DeskTaskViewMode.allCases) { option in
                Button { chooseMode(option) } label: {
                    Label(option.title, systemImage: option.symbol)
                        .font(.system(size: 12, weight: mode == option ? .medium : .regular))
                        .foregroundStyle(mode == option ? Color.primary : Color.secondary)
                        .frame(width: 73, height: 27)
                        .background {
                            if mode == option {
                                Capsule()
                                    .fill(FocusDeskStyle.adaptiveColor(light: 0xFFFFFF, dark: 0x494A50))
                                    .matchedGeometryEffect(id: "selectedMode", in: selection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == option ? .isSelected : [])
            }
        }
        .padding(3)
        .background(FocusDeskStyle.adaptiveColor(light: 0xF1F1F2, dark: 0x303135), in: Capsule())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.19), value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Task view")
    }
}
#endif
