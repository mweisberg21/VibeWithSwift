import SwiftUI

/// A heading that rolls between strings with a staggered, per-glyph transition.
/// Apply the font, foreground style, alignment and line limit like a Text view.
public struct RollingTitle: View {
    private let title: String
    private let reverse: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.layoutDirection) private var direction

    /// Pass localized text. Set reverse to true when navigating backward.
    public init(_ title: String, reverse: Bool = false) {
        self.title = title
        self.reverse = reverse
    }

    public var body: some View {
        ZStack {
            if #available(iOS 18, *), !reduced {
                Text(verbatim: title)
                    .transition(TitleTransition(backward: reverse != (direction == .rightToLeft)))
                    .id(title)
            } else {
                Text(verbatim: title)
                    .id(title)
                    .transition(reduced ? .identity : .opacity)
            }
        }
        .animation(reduced ? nil : .linear(duration: 0.48), value: title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(.isHeader)
    }
}

@available(iOS 18, *)
private struct TitleTransition: Transition {
    let backward: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.textRenderer(RollRenderer(phase: phase.value, backward: backward))
    }
}

@available(iOS 18, *)
private struct RollRenderer: TextRenderer {
    var phase: Double
    let backward: Bool
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let slices = layout.flatMap { line in line.flatMap { $0 } }
        for (index, glyph) in slices.enumerated() {
            if phase == 0 {
                context.draw(glyph)
                continue
            }
            let fraction = Double(index) / Double(max(1, slices.count - 1))
            let rank = backward ? 1 - fraction : fraction
            let entering = phase < 0
            let elapsed = entering ? 1 + phase : phase
            let start = rank * 0.36 + (entering ? 0.23 : 0)
            let t = min(1, max(0, (elapsed - start) / 0.41))
            let amount = entering ? 1 - t : t
            guard amount < 1 else { continue }
            let angle = (entering ? 1.0 : -1.0) * (backward ? -1.0 : 1.0)
            let box = glyph.typographicBounds.rect
            var layer = context
            layer.opacity = 1 - amount
            layer.translateBy(x: box.midX, y: box.midY + box.height * amount * angle * 0.4)
            layer.rotate(by: .degrees(12 * amount * angle))
            layer.translateBy(x: -box.midX, y: -box.midY)
            if amount > 0 { layer.addFilter(.blur(radius: min(6, box.height * 0.1) * amount)) }
            layer.draw(glyph)
        }
    }
}
