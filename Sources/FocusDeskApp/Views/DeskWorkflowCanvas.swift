#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

enum DeskFlowStyle {
    static let board = FocusDeskStyle.adaptiveColor(light: 0xEBECEE, dark: 0x202023)
    static let dots = FocusDeskStyle.adaptiveColor(light: 0xD1D1D3, dark: 0x39393E)
    static let card = FocusDeskStyle.adaptiveColor(light: 0xFFFFFF, dark: 0x2D2D30)
    static let border = FocusDeskStyle.adaptiveColor(light: 0xD4D4D8, dark: 0x444449)
    static let portRing = FocusDeskStyle.adaptiveColor(light: 0xD4D4D8, dark: 0x717178)
    static let ink = FocusDeskStyle.adaptiveColor(light: 0x18181B, dark: 0xF4F4F5)
    static let wire = FocusDeskStyle.adaptiveColor(light: 0xD1D3D8, dark: 0x55565C)
    static let selectedWire = FocusDeskStyle.adaptiveColor(light: 0x94B2F3, dark: 0x8FAEF2)
    static let focus = FocusDeskStyle.adaptiveColor(light: 0x9AB8F5, dark: 0x8BA6DB)
    static let selectedCard = FocusDeskStyle.adaptiveColor(light: 0xF2F6FF, dark: 0x263448)
    static let neutralTile = FocusDeskStyle.adaptiveColor(light: 0xE7E7E8, dark: 0x3C3C40)
    static let violet = FocusDeskStyle.adaptiveColor(light: 0x5847C9, dark: 0xB6A9FF)
    static let mint = FocusDeskStyle.adaptiveColor(light: 0x12A150, dark: 0x4FBE7E)

    static let radius: CGFloat = 14
    static let borderWidth: CGFloat = 0.75
    static let selectedBorderWidth: CGFloat = 1
    static let titleSize: CGFloat = 12
    static let subtitleSize: CGFloat = 11

    static func surface(selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape.fill(selected ? selectedCard : card)
            .overlay { shape.strokeBorder(selected ? focus : border, lineWidth: selected ? selectedBorderWidth : borderWidth) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    static func tile(_ symbol: String, tint: Color, size: CGFloat = 28, background: Color = neutralTile) -> some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome).font(.system(size: size * 0.44, weight: .regular))
            .foregroundStyle(tint).frame(width: size, height: size)
            .background(background, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct DeskFlowGrid: View {
    let scale: CGFloat
    let origin: CGPoint
    var body: some View {
        Canvas { context, size in
            var dots = Path()
            var spacing = 14.5 * scale
            while spacing < 9 { spacing *= 2 }
            func phase(_ offset: CGFloat) -> CGFloat {
                let value = (offset + spacing / 2).truncatingRemainder(dividingBy: spacing)
                return value < 0 ? value + spacing : value
            }
            for y in stride(from: phase(origin.y), to: size.height, by: spacing) {
                for x in stride(from: phase(origin.x), to: size.width, by: spacing) {
                    dots.addEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                }
            }
            context.fill(dots, with: .color(DeskFlowStyle.dots))
        }
        .background(DeskFlowStyle.board).accessibilityHidden(true).allowsHitTesting(false)
    }
}

enum DeskFlowNode: Hashable {
    case desk(String), task(UUID), step(StepRow)
}

/// Endpoints sit on the actual card edges. Only the two Bézier handles are spring animated.
struct DeskFlowLink: Identifiable {
    private struct Outlet: Hashable {
        let node: DeskFlowNode
        let edge: NSRectEdge
    }
    private let outlet: Outlet
    private let edgeLength: CGFloat
    var from: DeskFlowNode { outlet.node }
    let id: DeskFlowNode
    private(set) var start: CGPoint
    let end: CGPoint
    private(set) var handle1: CGPoint
    let handle2: CGPoint
    var preview = false

    init(from: DeskFlowNode, to: DeskFlowNode, source: CGRect, target: CGRect,
         horizontal: Bool, stepInlet: Bool = false, preview: Bool = false) {
        id = to
        self.preview = preview
        let dx = target.midX - source.midX
        let dy = target.midY - source.midY
        let sideGap = abs(dx) - (source.width + target.width) / 2
        let verticalGap = abs(dy) - (source.height + target.height) / 2
        let sideways = sideGap >= 0 && (horizontal || verticalGap < 0)
        let sx: CGFloat = dx < 0 ? -1 : 1
        let sy: CGFloat = dy < 0 ? -1 : 1
        let sameRow = stepInlet && !horizontal && abs(dy) < max(source.height, target.height) && sideGap >= 0
        let sameColumn = stepInlet && horizontal && abs(dx) < max(source.width, target.width) / 2 && verticalGap >= 0
        let out = sameColumn ? CGVector(dx: -1, dy: 0) : sameRow ? CGVector(dx: 0, dy: -1) : sideways ? CGVector(dx: sx, dy: 0) : CGVector(dx: 0, dy: sy)
        let inlet = stepInlet ? (horizontal ? CGVector(dx: -1, dy: 0) : CGVector(dx: 0, dy: -1))
                              : CGVector(dx: -out.dx, dy: -out.dy)
        let edge: NSRectEdge = out.dx == 0 ? (out.dy < 0 ? .minY : .maxY) : (out.dx < 0 ? .minX : .maxX)
        outlet = Outlet(node: from, edge: edge)
        edgeLength = out.dx == 0 ? source.width : source.height
        start = CGPoint(x: source.midX + out.dx * source.width / 2, y: source.midY + out.dy * source.height / 2)
        end = CGPoint(x: target.midX + inlet.dx * target.width / 2, y: target.midY + inlet.dy * target.height / 2)
        let reach = min(95, max(sameRow ? 24 : 8, hypot(end.x - start.x, end.y - start.y) * 0.42))
        handle1 = CGPoint(x: start.x + out.dx * reach, y: start.y + out.dy * reach)
        handle2 = CGPoint(x: end.x + inlet.dx * reach, y: end.y + inlet.dy * reach)
    }

    var path: Path {
        Path {
            $0.move(to: start)
            $0.addCurve(to: end, control1: handle1, control2: handle2)
        }
    }

    static func spreadingBranches(_ links: [Self]) -> [Self] {
        var spread = links
        let outlets = Dictionary(grouping: links.indices.filter { !links[$0].preview }) { links[$0].outlet }
        for (outlet, indices) in outlets where indices.count > 1 {
            let axis: WritableKeyPath<CGPoint, CGFloat> = outlet.edge == .minX || outlet.edge == .maxX ? \.y : \.x
            let ordered = indices.sorted { links[$0].end[keyPath: axis] < links[$1].end[keyPath: axis] }
            // Keep attachments on the straight part of the rounded card, in the order of their children.
            let span = max(0, links[ordered[0]].edgeLength - 2 * (DeskFlowStyle.radius + 1))
            let gaps = CGFloat(ordered.count - 1)
            let spacing = min(8, span / gaps)
            for (rank, index) in ordered.enumerated() {
                let offset = (CGFloat(rank) - gaps / 2) * spacing
                spread[index].start[keyPath: axis] += offset
                spread[index].handle1[keyPath: axis] += offset
            }
        }
        return spread
    }
}

private struct DeskFlowCable: View, Animatable {
    let link: DeskFlowLink
    nonisolated var first: CGPoint
    nonisolated var second: CGPoint
    let highlighted: Bool
    let signalStart: Date?

    nonisolated var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
        get { AnimatablePair(first.animatableData, second.animatableData) }
        set { first.animatableData = newValue.first; second.animatableData = newValue.second }
    }

    var body: some View {
        let path = Path {
            $0.move(to: link.start)
            $0.addCurve(to: link.end, control1: first, control2: second)
        }
        let ink = link.preview ? DeskFlowStyle.violet : highlighted ? DeskFlowStyle.selectedWire : DeskFlowStyle.wire
        path.stroke(ink, style: StrokeStyle(lineWidth: highlighted || link.preview ? 0.85 : 0.6, lineCap: .round))
            .overlay(alignment: .topLeading) {
                if let signalStart {
                    TimelineView(.animation(minimumInterval: 1.0 / 45)) { clock in
                        let progress = min(1, max(0, clock.date.timeIntervalSince(signalStart) / DeskWorkflowWires.travelTime))
                        let point = path.trimmedPath(from: 0, to: progress).currentPoint ?? link.start
                        Circle().fill(DeskFlowStyle.selectedWire)
                            .frame(width: 4.5, height: 4.5).position(point)
                    }
                }
            }
    }
}

struct DeskWorkflowWires: View {
    let links: [DeskFlowLink]
    let selected: Set<DeskFlowNode>
    let running: DeskFlowNode?
    let dragging: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var signal: (node: DeskFlowNode, start: Date)?
    static let travelTime = 0.46

    private struct Playback: Equatable {
        let node: DeskFlowNode?
        let repeatTimer: Bool
    }

    var body: some View {
        let animatedLink = !reduceMotion && selected.count == 1
            ? links.first { !$0.preview && selected.contains($0.id) }?.id : nil
        let playback = Playback(node: animatedLink, repeatTimer: animatedLink != nil && animatedLink == running)
        ZStack(alignment: .topLeading) {
            ForEach(links) { link in
                let highlighted = selected.contains(link.id)
                DeskFlowCable(link: link, first: link.handle1, second: link.handle2,
                              highlighted: highlighted,
                              signalStart: highlighted && signal?.node == link.id ? signal?.start : nil)
                    .zIndex(highlighted || link.preview ? 1 : 0)
                    .animation(!reduceMotion && dragging ? .interactiveSpring(response: 0.27, dampingFraction: 0.68) : nil,
                               value: [link.handle1, link.handle2])
            }
        }
        .task(id: playback) {
            signal = nil
            guard let node = playback.node else { return }
            do {
                repeat {
                    try Task.checkCancellation()
                    signal = (node, Date())
                    try await Task.sleep(for: .seconds(Self.travelTime))
                    signal = nil
                    if playback.repeatTimer { try await Task.sleep(for: .seconds(1.2)) }
                } while playback.repeatTimer
            } catch { /* A new selection or a closed map cancels this playback. */ }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A separate foreground layer lets each ring straddle the card border without intercepting drags.
struct DeskFlowPorts: View {
    let links: [DeskFlowLink]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(links) { link in
                Circle().fill(DeskFlowStyle.card)
                    .overlay { Circle().stroke(DeskFlowStyle.portRing, lineWidth: 1.5) }
                    .frame(width: 5.5, height: 5.5)
                    .position(link.end)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
