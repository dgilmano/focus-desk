#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

struct DeskAppearanceEditor: View {
    struct Draft {
        var name: String
        var color: String?
        var symbol: String?
    }

    @State var draft: Draft
    let save: (Draft) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var showIcons = false
    @State private var showLibrary = false
    @State private var error: String?

    private let quickSymbols = ["briefcase", "folder", "book", "terminal", "laptopcomputer",
                                "dumbbell", "headphones", "house", "leaf", "star"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Edit").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 5) {
                let palette = draft.color.flatMap(TaskTagPalette.init(rawValue:)) ?? .gray
                Button { showIcons.toggle() } label: {
                    Image(systemName: draft.symbol ?? "folder")
                        .foregroundStyle(palette.foreground)
                        .frame(width: 30, height: 28)
                        .background(palette.background, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose icon")
                .help("Choose icon")
                TextField("Desk name", text: $draft.name)
                    .textFieldStyle(.plain).focused($nameFocused)
                    .padding(.horizontal, 8).frame(height: 28)
                    .background(FocusDeskStyle.focusSurface, in: RoundedRectangle(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(FocusDeskStyle.focusDivider).allowsHitTesting(false) }
                    .onSubmit(commit)
            }
            if showIcons {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6), spacing: 3) {
                    ForEach(quickSymbols, id: \.self) { symbol in
                        iconButton(symbol, label: symbol, selected: symbol == draft.symbol) { selectIcon(symbol) }
                    }
                    iconButton("nosign", label: "Remove icon") { selectIcon(nil) }
                    iconButton("ellipsis", label: "More icons") { showLibrary = true }
                        .popover(isPresented: $showLibrary) {
                            ActivitySymbolPicker(selection: Binding(get: { draft.symbol ?? "" }, set: { draft.symbol = $0 }))
                        }
                }
            }
            HStack {
                Text("Color").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Automatic") { draft.color = nil }
                    .buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
                    .accessibilityValue(draft.color == nil ? "Selected" : "")
            }
            TaskTagColorSwatches(selected: draft.color, diameter: 19, spacing: 5) { draft.color = $0 }
            if let error { Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.plain).padding(.horizontal, 6).keyboardShortcut(.cancelAction)
                Button(action: commit) {
                    Text("Save").foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 24)
                        .background(FocusDeskStyle.deskActionBlue, in: RoundedRectangle(cornerRadius: 6))
                }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14).frame(width: 268)
        .background(FocusDeskStyle.groupedBackground)
        .font(.system(size: 12))
        .onAppear { nameFocused = true }
    }

    private func iconButton(_ symbol: String, label: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(maxWidth: .infinity, minHeight: 24)
                .background(selected ? FocusDeskStyle.focusSurface : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    private func selectIcon(_ symbol: String?) {
        draft.symbol = symbol
        showIcons = false
    }

    private func commit() {
        do {
            try save(draft)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
#endif
