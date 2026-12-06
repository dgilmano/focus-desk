#if DEBUG || FOCUS_DESK_PERSONAL
import AppKit
import SwiftUI

struct DeskMapNameEditor: View {
    let symbol: String
    let tint: Color
    let label: String
    @Binding var text: String
    let submit: () -> Void
    let cancel: () -> Void

    static func frame(at anchor: CGPoint, in canvas: CGSize, keepInside: Bool = true) -> CGRect {
        let width = min(190, canvas.width)
        let height = min(32, canvas.height)
        let x = anchor.x - width / 2, y = anchor.y - height / 2
        return CGRect(x: keepInside ? min(max(0, x), canvas.width - width) : x,
                      y: keepInside ? min(max(0, y), canvas.height - height) : y,
                      width: width, height: height)
    }

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 5, style: .continuous)
        let panel = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .overlay { tile.strokeBorder(FocusDeskStyle.hairline) }
                .accessibilityHidden(true)
            DeskMapNameField(label: label, text: $text, submit: submit, cancel: cancel)
                .frame(height: 17)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(FocusDeskStyle.focusSurface, in: tile)
                .overlay { tile.strokeBorder(FocusDeskStyle.focusDivider).allowsHitTesting(false) }
        }
        .padding(4)
        .background(FocusDeskStyle.groupedBackground, in: panel)
        .overlay { panel.strokeBorder(FocusDeskStyle.hairline).allowsHitTesting(false) }
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
        .onExitCommand(perform: cancel)
    }
}

/// Select the existing name as soon as the inline field is installed in the map's window.
private struct DeskMapNameField: NSViewRepresentable {
    let label: String
    @Binding var text: String
    let submit: () -> Void
    let cancel: () -> Void

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12)
        field.usesSingleLineMode = true
        field.delegate = context.coordinator
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        context.coordinator.editor = self
        if field.stringValue != text { field.stringValue = text }
        field.setAccessibilityLabel(label)
    }

    func makeCoordinator() -> Coordinator { Coordinator(editor: self) }

    final class Field: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let window, window.makeFirstResponder(self) else { return }
                selectText(nil)
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var editor: DeskMapNameField
        init(editor: DeskMapNameField) { self.editor = editor }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { editor.text = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                editor.submit()
            case #selector(NSResponder.cancelOperation(_:)):
                editor.cancel()
            default:
                return false
            }
            return true
        }
    }
}
#endif
