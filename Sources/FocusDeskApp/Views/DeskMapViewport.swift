#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

/// The center is in map points. Panning and zooming never modify node placements.
struct DeskMapCamera: Equatable, Codable {
    var scale: CGFloat
    var center: CGPoint
    static let maximumScale: CGFloat = 3

    static func working(centerY: CGFloat?, in size: CGSize) -> Self {
        // At actual size the canvas width equals the viewport width, including the steps column.
        Self(scale: 1, center: CGPoint(x: size.width / 2, y: centerY ?? size.height / 2))
    }

    static func working(selected frame: CGRect?, in size: CGSize) -> Self {
        let camera = working(centerY: frame?.midY, in: size)
        return frame.map { camera.revealing($0, in: size) } ?? camera
    }

    func revealing(_ frame: CGRect, in size: CGSize) -> Self {
        let visible = CGRect(origin: worldPoint(.zero, in: size),
                             size: CGSize(width: size.width / scale, height: size.height / scale))
        guard !visible.contains(frame) else { return self }
        let x = frame.width > visible.width ? frame.midX :
            min(max(center.x, frame.maxX - visible.width / 2), frame.minX + visible.width / 2)
        let y = visible.minY <= frame.minY && frame.maxY <= visible.maxY ? center.y : frame.midY
        return Self(scale: scale, center: CGPoint(x: x, y: y))
    }

    static func fit(_ bounds: CGRect, in size: CGSize) -> Self {
        let width = max(1, size.width - 32)
        let height = max(1, size.height - 32)
        let scale = min(1, width / max(1, bounds.width), height / max(1, bounds.height))
        return Self(scale: scale, center: CGPoint(x: bounds.midX, y: bounds.midY))
    }

    func origin(in size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 - center.x * scale, y: size.height / 2 - center.y * scale)
    }

    func worldPoint(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let origin = origin(in: size)
        return CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale)
    }

    func panned(_ delta: CGSize) -> Self {
        Self(scale: scale, center: CGPoint(x: center.x - delta.width / scale, y: center.y - delta.height / scale))
    }

    func scrolled(by delta: CGSize, precise: Bool, modifiers: NSEvent.ModifierFlags,
                  at point: CGPoint, in size: CGSize, minimum: CGFloat) -> Self {
        if modifiers.contains(.command) {
            guard delta.height != 0 else { return self }
            let exponent = delta.height * (precise ? 0.012 : 0.12)
            return zoomed(to: scale * exp(max(-0.5, min(0.5, exponent))), at: point, in: size, minimum: minimum)
        }
        if precise { return panned(delta) }
        // A wheel reports lines, whereas a trackpad reports points on both axes.
        let pointsPerLine: CGFloat = 14
        if modifiers.contains(.shift), delta.width == 0 {
            return panned(CGSize(width: delta.height * pointsPerLine, height: 0))
        }
        return panned(CGSize(width: delta.width * pointsPerLine, height: delta.height * pointsPerLine))
    }

    func zoomed(to requested: CGFloat, at point: CGPoint, in size: CGSize, minimum: CGFloat) -> Self {
        let next = min(Self.maximumScale, max(minimum, requested))
        let anchor = worldPoint(point, in: size)
        return Self(scale: next, center: CGPoint(x: anchor.x - (point.x - size.width / 2) / next,
                                                 y: anchor.y - (point.y - size.height / 2) / next))
    }
}

struct DeskMapViewport<Content: View>: View {
    private enum CameraMode {
        case working(center: CGPoint?)
        case manual(DeskMapCamera)
        case overview
    }

    let size: CGSize
    let bounds: CGRect
    let selectedID: UUID?
    let selectedFrame: CGRect?
    let movingNodes: Bool
    let editing: Bool
    @Binding var marquee: CGRect?
    let finishSelection: (CGRect?) -> Void
    @ViewBuilder let content: () -> Content

    @State private var cameraMode = CameraMode.working(center: nil)
    @State private var hand = false
    @State private var settledBounds: CGRect?
    @GestureState private var pan: CGSize = .zero
    @GestureState private var pinch: MagnifyGesture.Value?
    @State private var boxSelecting: Bool?
    @Namespace private var viewportSpace

    var body: some View {
        let fit = DeskMapCamera.fit(settledBounds ?? bounds, in: size)
        let minimum = min(0.2, fit.scale)
        let initial = DeskMapCamera.working(selected: selectedFrame, in: size)
        let base: DeskMapCamera = switch cameraMode {
        case .working(let center): center.map { DeskMapCamera(scale: 1, center: $0) } ?? initial
        case .manual(let camera): camera
        case .overview: fit
        }
        let pinched = pinch.map { magnified($0, base: base, minimum: minimum) } ?? base
        let camera = pinched.panned(pan)
        let origin = camera.origin(in: size)
        let shape = RoundedRectangle(cornerRadius: 10)
        ZStack(alignment: .topLeading) {
            FocusDeskStyle.groupedBackground.accessibilityHidden(true).allowsHitTesting(false)
            gestureSurface(camera: base, minimum: minimum)
            content()
                .scaleEffect(camera.scale, anchor: .topLeading)
                .offset(x: origin.x, y: origin.y)
            if hand && !editing { gestureSurface(camera: base, minimum: minimum) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .clipShape(shape)
        .overlay { shape.strokeBorder(DeskFlowStyle.border).allowsHitTesting(false) }
        .background {
            DeskMapScrollSurface(hand: hand && !editing, panning: pan != .zero) { event, point in
                // Several wheel events can arrive before SwiftUI renders the next frame.
                let current: DeskMapCamera = if case .manual(let latest) = cameraMode { latest } else { base }
                let next = current.scrolled(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY),
                                            precise: event.hasPreciseScrollingDeltas, modifiers: event.modifierFlags,
                                            at: point, in: size, minimum: minimum)
                if next != current { save(next) }
            }
        }
        .coordinateSpace(name: viewportSpace)
        .simultaneousGesture(MagnifyGesture()
            .updating($pinch) { value, state, _ in state = value }
            .onEnded { save(magnified($0, base: base, minimum: minimum)) })
        .onChange(of: bounds, initial: true) { _, next in if !movingNodes { settledBounds = next } }
        .onChange(of: movingNodes) { _, moving in if !moving { settledBounds = bounds } }
        .onChange(of: selectedFrame != nil, initial: true) {
            // Anchor once. Dragging the selected card must move the card, not its camera.
            if case .working(nil) = cameraMode, selectedFrame != nil {
                cameraMode = .working(center: initial.center)
            }
        }
        .onChange(of: size.width) {
            if case .working = cameraMode, !movingNodes { cameraMode = .working(center: initial.center) }
        }
        .onChange(of: selectedID) {
            guard !movingNodes, let selectedFrame else { return }
            let next = base.revealing(selectedFrame, in: size)
            guard next != base else { return }
            switch cameraMode {
            case .working: cameraMode = .working(center: next.center)
            case .manual: save(next)
            case .overview: break
            }
        }
        .onDisappear {
            cameraMode = .working(center: nil)
            marquee = nil
            boxSelecting = nil
        }
    }

    private func gestureSurface(camera: DeskMapCamera, minimum: CGFloat) -> some View {
        Color.clear.contentShape(Rectangle())
            .frame(width: size.width, height: size.height)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(viewportSpace))
                .updating($pan) { value, state, transaction in
                    transaction.animation = nil
                    if !(boxSelecting ?? selectingWithShift) { state = value.translation }
                }
                .onChanged { value in
                    if boxSelecting == nil { boxSelecting = selectingWithShift }
                    if boxSelecting == true { marquee = rectangle(value, camera: camera) }
                }
                .onEnded { value in
                    if boxSelecting ?? selectingWithShift {
                        finishSelection(rectangle(value, camera: camera))
                    } else if hypot(value.translation.width, value.translation.height) >= 3 {
                        save(camera.panned(value.translation))
                    } else { finishSelection(nil) }
                    marquee = nil
                    boxSelecting = nil
                })
            .contextMenu { cameraActions(camera: camera, minimum: minimum) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Map background")
            .accessibilityActions { cameraActions(camera: camera, minimum: minimum) }
    }

    private var selectingWithShift: Bool { !hand && NSEvent.modifierFlags.contains(.shift) }

    private func rectangle(_ value: DragGesture.Value, camera: DeskMapCamera) -> CGRect? {
        guard hypot(value.translation.width, value.translation.height) >= 3 else { return nil }
        let a = camera.worldPoint(value.startLocation, in: size)
        let b = camera.worldPoint(value.location, in: size)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    private func magnified(_ value: MagnifyGesture.Value, base: DeskMapCamera, minimum: CGFloat) -> DeskMapCamera {
        let anchor = CGPoint(x: size.width * value.startAnchor.x, y: size.height * value.startAnchor.y)
        return base.zoomed(to: base.scale * value.magnification, at: anchor, in: size, minimum: minimum)
    }

    private func zoom(_ scale: CGFloat, _ base: DeskMapCamera, _ minimum: CGFloat) {
        save(base.zoomed(to: scale, at: CGPoint(x: size.width / 2, y: size.height / 2), in: size, minimum: minimum))
    }

    private func save(_ camera: DeskMapCamera) {
        cameraMode = .manual(camera)
    }

    @ViewBuilder
    private func cameraActions(camera: DeskMapCamera, minimum: CGFloat) -> some View {
        Button("Fit map") { cameraMode = .overview }
        Button("Actual size") { zoom(1, camera, minimum) }
        Button("Zoom in") { zoom(camera.scale * 1.25, camera, minimum) }
            .disabled(camera.scale >= DeskMapCamera.maximumScale)
        Button("Zoom out") { zoom(camera.scale / 1.25, camera, minimum) }
            .disabled(camera.scale <= minimum)
        Button(hand ? "Turn off pan tool" : "Turn on pan tool") { hand.toggle() }
    }
}

/// Keep the gesture and its momentum with the surface on which the gesture started.
struct DeskMapScrollSession {
    private var beganInside: Bool?

    mutating func handles(_ point: CGPoint, bounds: CGRect, visibleRect: CGRect,
                          phase: NSEvent.Phase, momentum: NSEvent.Phase) -> Bool {
        // In a SwiftUI ScrollView, AppKit's visibleRect can extend beyond the map's bounds.
        let inside = bounds.contains(point) && visibleRect.contains(point)
        if phase.isEmpty && momentum.isEmpty {
            beganInside = nil
            return inside
        }
        if beganInside == nil || phase.contains(.began) || phase.contains(.mayBegin) { beganInside = inside }
        let handles = beganInside == true
        if phase.contains(.cancelled) || momentum.contains(.ended) || momentum.contains(.cancelled) { beganInside = nil }
        return handles
    }
}

private struct DeskMapScrollSurface: NSViewRepresentable {
    let hand: Bool
    let panning: Bool
    let scroll: (NSEvent, CGPoint) -> Void

    final class Surface: NSView {
        var scroll: ((NSEvent, CGPoint) -> Void)?
        private var session = DeskMapScrollSession()
        var monitor: Any?
        var cursor: NSCursor? {
            didSet { if cursor !== oldValue { window?.invalidateCursorRects(for: self) } }
        }

        override func resetCursorRects() {
            super.resetCursorRects()
            if let cursor { addCursorRect(visibleRect, cursor: cursor) }
        }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let scroll = self.scroll, let window = self.window,
                      event.window === window, window.attachedSheet == nil, !self.isHiddenOrHasHiddenAncestor else { return event }
                let point = self.convert(event.locationInWindow, from: nil)
                guard self.session.handles(point, bounds: self.bounds, visibleRect: self.visibleRect, phase: event.phase,
                                           momentum: event.momentumPhase) else { return event }
                scroll(event, point)
                return nil
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            session = DeskMapScrollSession()
        }
    }

    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ view: Surface, context: Context) {
        view.scroll = context.environment.isEnabled ? scroll : nil
        view.cursor = panning ? .closedHand : hand ? .openHand : nil
    }
    static func dismantleNSView(_ view: Surface, coordinator: ()) { view.stop() }
}
#endif
