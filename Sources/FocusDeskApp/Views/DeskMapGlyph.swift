#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

struct DeskMapGlyph: View {
    enum Kind { case sparkles, branch }

    let kind: Kind
    let size: CGFloat
    let completed: Bool

    init(kind: Kind, size: CGFloat, completed: Bool = false) {
        self.kind = kind
        self.size = size
        self.completed = completed
    }

    private static let badgeRing = FocusDeskStyle.adaptiveColor(light: 0xFFFFFF, dark: 0x262628)
    private static let check = FocusDeskStyle.adaptiveColor(light: 0xBEE1C8, dark: 0xD7F2DF)

    var body: some View {
        Canvas { context, bounds in
            context.scaleBy(x: bounds.width / 32, y: bounds.height / 32)
            let ink = GraphicsContext.Shading.color(DeskFlowStyle.ink)
            switch kind {
            case .sparkles:
                context.stroke(Self.sparkle(center: CGPoint(x: 15.1, y: 16.5), radius: 4.9),
                               with: ink, style: StrokeStyle(lineWidth: 1.12, lineJoin: .round))
                context.fill(Self.sparkle(center: CGPoint(x: 20.5, y: 11.1), radius: 1.9), with: ink)
                context.fill(Self.sparkle(center: CGPoint(x: 21.2, y: 19.1), radius: 1), with: ink)
            case .branch:
                context.stroke(Self.branch, with: ink,
                               style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .background(DeskFlowStyle.neutralTile,
                    in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if completed {
                Canvas { context, bounds in
                    context.scaleBy(x: bounds.width / 20, y: bounds.height / 20)
                    context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 20, height: 20)), with: .color(Self.badgeRing))
                    context.fill(Path(ellipseIn: CGRect(x: 1.6, y: 1.6, width: 16.8, height: 16.8)), with: .color(DeskFlowStyle.mint))
                    var check = Path()
                    check.move(to: CGPoint(x: 7.2, y: 10.1))
                    check.addLine(to: CGPoint(x: 9.2, y: 12.0))
                    check.addLine(to: CGPoint(x: 13, y: 8.1))
                    context.stroke(check, with: .color(Self.check),
                                   style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
                .frame(width: size * 0.60, height: size * 0.60)
                .offset(x: size * 0.22, y: -size * 0.215)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static func sparkle(center: CGPoint, radius: CGFloat) -> Path {
        let x = center.x, y = center.y, shoulder = radius * 0.20
        var path = Path()
        path.move(to: CGPoint(x: x, y: y - radius))
        path.addQuadCurve(to: CGPoint(x: x + radius, y: y), control: CGPoint(x: x + shoulder, y: y - shoulder))
        path.addQuadCurve(to: CGPoint(x: x, y: y + radius), control: CGPoint(x: x + shoulder, y: y + shoulder))
        path.addQuadCurve(to: CGPoint(x: x - radius, y: y), control: CGPoint(x: x - shoulder, y: y + shoulder))
        path.addQuadCurve(to: CGPoint(x: x, y: y - radius), control: CGPoint(x: x - shoulder, y: y - shoulder))
        path.closeSubpath()
        return path
    }

    private static var branch: Path {
        var path = Path()
        path.move(to: CGPoint(x: 12, y: 9.8))
        path.addLine(to: CGPoint(x: 12, y: 17.7))
        path.move(to: CGPoint(x: 12, y: 17.7))
        path.addQuadCurve(to: CGPoint(x: 17.9, y: 11.8), control: CGPoint(x: 12.1, y: 12.1))
        path.addEllipse(in: CGRect(x: 10, y: 17.7, width: 4, height: 4))
        path.addEllipse(in: CGRect(x: 17.9, y: 9.8, width: 4, height: 4))
        return path
    }
}
#endif
