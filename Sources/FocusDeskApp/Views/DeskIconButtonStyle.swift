#if DEBUG || FOCUS_DESK_PERSONAL
import SwiftUI

/// Icon-only actions in the Desk header and map share pointer, keyboard and motion states.
struct DeskIconButtonStyle: ButtonStyle {
    enum Variant { case solid, outline, ghost, soft }
    var variant: Variant = .ghost
    var size: CGFloat = 28
    var circular = false
    var indicator = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, style: self)
    }

    private struct Face: View {
        let configuration: Configuration
        let style: DeskIconButtonStyle
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.colorScheme) private var scheme
        @State private var hover = false

        var body: some View {
            let solid = style.variant == .solid
            let shape = RoundedRectangle(cornerRadius: style.circular ? style.size / 2 : style.size * 0.34, style: .continuous)
            let ink: Color = solid ? .white : (style.variant == .ghost && !hover ? .secondary : .primary)
            let fill: Color = switch style.variant {
            case .solid: FocusDeskStyle.newTaskBlue
            case .soft: FocusDeskStyle.focusSurface
            case .outline: scheme == .dark ? .clear : DeskFlowStyle.card
            case .ghost: .clear
            }
            configuration.label
                .symbolRenderingMode(.monochrome)
                .font(.system(size: style.size <= 28 ? 14 : 17, weight: .medium))
                .foregroundStyle(ink)
                .frame(width: style.size, height: style.size)
                .background {
                    shape.fill(fill)
                    shape.fill(ink.opacity(configuration.isPressed ? 0.13 : hover && enabled ? 0.07 : 0))
                    if style.variant == .outline { shape.strokeBorder(DeskFlowStyle.border, lineWidth: 1) }
                }
                .overlay(alignment: .topTrailing) {
                    if style.indicator {
                        Circle().fill(.red).frame(width: 8, height: 8)
                            .overlay { Circle().stroke(DeskFlowStyle.card, lineWidth: 1.5) }
                            .padding(2).transition(reduceMotion ? .opacity : .scale)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(shape)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.92 : 1)
                .animation(reduceMotion ? nil : .spring(duration: 0.23, bounce: 0.14), value: configuration.isPressed)
                .animation(reduceMotion ? nil : .spring(duration: 0.26, bounce: 0.22), value: style.indicator)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hover)
                .opacity(enabled ? 1 : 0.45)
                .onHover { hover = $0 }
        }
    }
}
#endif
