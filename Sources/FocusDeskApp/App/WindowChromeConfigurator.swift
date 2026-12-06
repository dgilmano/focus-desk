import AppKit
import SwiftUI

struct WindowChromeConfigurator: NSViewRepresentable {
    #if DEBUG
    @MainActor private static let sizedPreviewWindows = NSHashTable<NSWindow>.weakObjects()
    #endif

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        configureSoon(from: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configureSoon(from: nsView)
    }

    private func configureSoon(from view: NSView) {
        DispatchQueue.main.async {
            guard let window = view.window else {
                return
            }

            window.styleMask.insert(.fullSizeContentView)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.toolbar = nil
            window.isMovableByWindowBackground = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView?.wantsLayer = true
            window.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
            #if DEBUG
            if FlowPreview.isActive, !Self.sizedPreviewWindows.contains(window) {
                Self.sizedPreviewWindows.add(window)
                let compact = ProcessInfo.processInfo.arguments.contains("--flow-preview-compact")
                let desired = NSSize(width: compact ? 920 : 1248, height: compact ? 620 : 680)
                let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
                let size = NSSize(width: min(desired.width, visible?.width ?? desired.width),
                                  height: min(desired.height, visible?.height ?? desired.height))
                window.setFrame(NSRect(origin: window.frame.origin, size: size), display: true)
                window.center()
            }
            #endif
        }
    }
}
