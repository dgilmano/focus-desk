import SwiftUI

enum FocusDeskStyle {
    static let workspaceInsets = EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
    static let deskPanelSpacing: CGFloat = 18
    static let deskInsets = EdgeInsets(top: 0, leading: deskPanelSpacing, bottom: 0, trailing: deskPanelSpacing)
    static let panelPadding: CGFloat = 16
    static let workspaceColumnSpacing: CGFloat = 49
    static let workspaceCompactBreakpoint: CGFloat = 650
    static let workspaceSectionFont = Font.system(size: 17, weight: .semibold)
    static let workspaceBodyFont = Font.system(size: 12)

    static let appBackground = adaptiveColor(light: 0xEFF3F6, dark: 0x19212B)
    static let groupedBackground = adaptiveColor(light: 0xFFFFFF, dark: 0x232E3B)
    static let focusSurface = adaptiveColor(light: 0xF1F4F7, dark: 0x2B3745)
    static let focusDivider = adaptiveColor(light: 0xCBD4DE, dark: 0x475668)
    static let sectionHeadingForeground = adaptiveColor(light: 0x536478, dark: 0xACBBCC)

    static let sidebarBackground = adaptiveColor(light: 0xF9F9FA, dark: 0x222B36)
    static let sidebarActiveFill = adaptiveColor(light: 0xFFFFFF, dark: 0x364251)
    static let sidebarMuted = adaptiveColor(light: 0x767981, dark: 0xA5B0BE)
    static let sidebarSecondary = adaptiveColor(light: 0x75767E, dark: 0xACB6C4)

    static let deskActionBlue = adaptiveColor(light: 0x496F97, dark: 0x4D7299)
    static let newTaskBlue = Color(red: 41 / 255, green: 84 / 255, blue: 237 / 255)
    static let navigationAccent = adaptiveColor(light: 0x436B92, dark: 0x9FC2E4)
    static let deskAccent = adaptiveColor(light: 0x6C5B97, dark: 0xC5B6EB)
    static let selectedBackground = adaptiveColor(light: 0xE6EDF4, dark: 0x33465B)
    static let selectedInk = adaptiveColor(light: 0x304153, dark: 0xD9E4EF)

    static func workspaceContentWidth(for width: CGFloat, insets: EdgeInsets = workspaceInsets) -> CGFloat {
        max(0, width - insets.leading - insets.trailing)
    }

    static var hairline: Color {
        Color(nsColor: .separatorColor).opacity(0.55)
    }

    static func adaptiveColor(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((rgb >> 16) & 0xff) / 255,
                           green: CGFloat((rgb >> 8) & 0xff) / 255,
                           blue: CGFloat(rgb & 0xff) / 255, alpha: 1)
        })
    }
}

struct FocusDeskIcon: View {
    var systemName: String
    var filled: Bool = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: filled ? 17 : 13, weight: filled ? .medium : .regular))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(.primary)
            .frame(width: filled ? 24 : 18, height: filled ? 24 : 18)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(.secondary.opacity(0.22))
                }
            }
    }
}

private struct DeskDetailSymbol: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .medium))
            .frame(width: 23, height: 23)
            .foregroundStyle(tint)
            .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}

struct DeskDetailHeading: View {
    let title: String
    let symbol: String
    var tint = FocusDeskStyle.navigationAccent

    var body: some View {
        HStack(spacing: 7) {
            DeskDetailSymbol(symbol: symbol, tint: tint)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
        }
    }
}

struct DeskDetailEditButton: View {
    let isEditing: Bool
    let section: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                DeskDetailSymbol(symbol: isEditing ? "checkmark" : "square.and.pencil",
                                 tint: isEditing ? FocusDeskStyle.deskAccent : FocusDeskStyle.navigationAccent)
                Text(isEditing ? "Done" : "Edit")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(isEditing ? FocusDeskStyle.deskAccent : Color.primary.opacity(0.8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isEditing ? "Finish editing " + section : "Edit " + section)
        .help(isEditing ? "Finish editing " + section : "Edit " + section)
    }
}

extension View {
    func workspacePanel(fillHeight: Bool = false) -> some View {
        padding(FocusDeskStyle.panelPadding)
            .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
            .background(FocusDeskStyle.groupedBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct FocusDeskSidebarSection<Content: View>: View {
    var title: String
    var isExpanded: Binding<Bool>?
    @ViewBuilder var content: () -> Content

    init(
        title: String,
        isExpanded: Binding<Bool>? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.isExpanded = isExpanded
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionHeader

            if isSectionExpanded {
                VStack(spacing: 1) {
                    content()
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var sectionHeader: some View {
        HStack(spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .medium))
                .tracking(0.6)
                .foregroundStyle(FocusDeskStyle.sidebarMuted)

            Spacer(minLength: 0)

            if let isExpanded {
                Button {
                    withAnimation(.smooth(duration: 0.16)) {
                        isExpanded.wrappedValue.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(FocusDeskStyle.sidebarMuted)
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isExpanded.wrappedValue ? "Collapse \(title)" : "Expand \(title)")
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .frame(height: 18)
        .contentShape(Rectangle())
        .onTapGesture {
            guard let isExpanded else {
                return
            }

            withAnimation(.smooth(duration: 0.16)) {
                isExpanded.wrappedValue.toggle()
            }
        }
    }

    private var isSectionExpanded: Bool {
        isExpanded?.wrappedValue ?? true
    }
}

struct FocusDeskSidebarButton: View {
    enum Icon {
        case symbol(String)
        case tag(fill: Color, border: Color)
        case account(configured: Bool)
    }

    var collapsedHeight: CGFloat?
    var title: String
    var icon: Icon
    var isSelected: Bool
    var count: Int?
    var action: () -> Void
    @State private var isHovered = false

    private static let label = FocusDeskStyle.adaptiveColor(light: 0x50525A, dark: 0xC6CDD6)
    private static let activeLabel = FocusDeskStyle.adaptiveColor(light: 0x18191B, dark: 0xF9FAFB)
    private static let activeBorder = FocusDeskStyle.adaptiveColor(light: 0xDFE1E5, dark: 0x475464)
    private static let hoverFill = FocusDeskStyle.adaptiveColor(light: 0xEFEFF1, dark: 0x2C3743)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: collapsedHeight == nil ? 7.5 : 9.5, style: .continuous)
        Button(action: action) {
            Group {
                if let collapsedHeight {
                    sidebarIcon
                        .frame(width: 37, height: collapsedHeight)
                        .accessibilityLabel(title)
                        .help(title)
                } else {
                    expandedLabel
                }
            }
            .foregroundStyle(isSelected ? Self.activeLabel : Self.label)
            .background {
                if isSelected {
                    shape.fill(FocusDeskStyle.sidebarActiveFill)
                        .shadow(color: .black.opacity(0.05), radius: 1.5, y: 1)
                        .overlay { shape.strokeBorder(Self.activeBorder, lineWidth: 0.7) }
                } else if isHovered {
                    shape.fill(Self.hoverFill)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var expandedLabel: some View {
        HStack(spacing: 4) {
            sidebarIcon
                .frame(width: 16, height: 16)
                .padding(.trailing, 4)

            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.86)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let count {
                Text("\(count)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(FocusDeskStyle.sidebarMuted)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 10)
        .frame(height: 28)
    }

    @ViewBuilder private var sidebarIcon: some View {
        let small = (collapsedHeight ?? 0) < 30
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: collapsedHeight == nil ? 12.5 : (small ? 13.5 : 15)))
                .symbolRenderingMode(.monochrome)
        case .tag(let fill, let border):
            let diameter: CGFloat = collapsedHeight == nil ? 10 : 11
            Circle()
                .fill(fill)
                .overlay {
                    Circle().stroke(border.opacity(collapsedHeight == nil ? 0.44 : 0.54),
                                    lineWidth: collapsedHeight == nil ? 0.8 : 0.9)
                }
                .frame(width: diameter, height: diameter)
        case .account(let configured):
            let diameter: CGFloat = small ? 25 : 29
            Image(systemName: configured ? "person.crop.circle.fill" : "person.crop.circle")
                .font(.system(size: small ? 17 : 19))
                .foregroundStyle(FocusDeskStyle.sidebarSecondary)
                .frame(width: diameter, height: diameter)
                .background(Color.secondary.opacity(0.14), in: Circle())
        }
    }
}

struct SidebarEmptyLabel: View {
    var title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: 24, alignment: .leading)
    }
}

struct FocusDeskGroupedPanel<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FocusDeskStyle.groupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct FocusDeskActionRow: View {
    var title: String
    var systemImage: String
    var showsChevron: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                FocusDeskIcon(systemName: systemImage, filled: true)

                Text(title)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.primary)

                Spacer()

                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct FocusDeskPillSegment<Selection: Hashable>: View {
    var title: String
    var systemImage: String
    var value: Selection
    @Binding var selection: Selection

    private var isSelected: Bool {
        selection == value
    }

    var body: some View {
        Button {
            selection = value
        } label: {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))

                Text(title)
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(FocusDeskStyle.selectedBackground)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
