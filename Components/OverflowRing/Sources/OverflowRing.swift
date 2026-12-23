import SwiftUI

/// A clockwise progress ring. Values above one draw another lap with a raised tip.
/// A value of 1.25, for example, places the tip at three o'clock.
public struct OverflowRing<Label: View>: View {
    private let progress: Double
    private let tint: Color
    private let label: Label
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// The center label is visual. Override the accessibility label or value on
    /// the ring to describe the actual metric to VoiceOver.
    public init(progress: Double, tint: Color = .accentColor, @ViewBuilder label: () -> Label) {
        self.progress = progress.isFinite ? max(0, progress) : 0
        self.tint = tint
        self.label = label()
    }

    /// Creates a ring with an empty center.
    public init(progress: Double, tint: Color = .accentColor) where Label == EmptyView {
        self.init(progress: progress, tint: tint) { EmptyView() }
    }

    public var body: some View {
        let amount = appeared || reduced ? progress : 0
        RingDrawing(progress: amount, tint: tint)
            .animation(reduced ? nil : .timingCurve(0.22, 0.73, 0.16, 1, duration: appeared ? 0.95 : 0),
                       value: amount)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    label.frame(width: proxy.size.width * 0.74, height: proxy.size.height * 0.68)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
            }
            .onAppear { appeared = true }
            .onDisappear { appeared = false }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Progress")
            .accessibilityValue(Text(progress.formatted(.percent.precision(.fractionLength(0...1)))))
    }
}

private struct RingDrawing: View, Animatable {
    nonisolated var progress: Double
    let tint: Color
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let side = min(size.width, size.height)
            guard side > 0 else { return }
            let thickness = side * 0.076
            let radius = (side - thickness) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            var ticks = c
            ticks.translateBy(x: center.x, y: center.y)
            let tick = Path(roundedRect: CGRect(x: -side * 0.002, y: -side / 2,
                                                width: side * 0.004, height: thickness), cornerRadius: 2)
            for _ in 0..<100 {
                ticks.fill(tick, with: .color(.primary.opacity(0.17)))
                ticks.rotate(by: .degrees(3.6))
            }
            guard progress > 0 else { return }
            let stroke = StrokeStyle(lineWidth: thickness, lineCap: .round)
            func arc(from: Double, to: Double) -> Path {
                var path = Path()
                path.addArc(center: center, radius: radius, startAngle: .radians(from * 2 * .pi - .pi / 2),
                            endAngle: .radians(to * 2 * .pi - .pi / 2), clockwise: false)
                return path
            }
            let lap = progress.truncatingRemainder(dividingBy: 1)
            let end = progress < 1 ? progress : 1 + lap
            if progress >= 1 {
                let track = CGRect(x: center.x - radius, y: center.y - radius,
                                   width: radius * 2, height: radius * 2)
                c.stroke(Path(ellipseIn: track), with: .color(tint), style: stroke)
            } else {
                c.stroke(arc(from: 0, to: progress), with: .color(tint), style: stroke)
            }
            if progress > 1 {
                let angle = (lap - 0.25) * 2 * .pi
                let head = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                let overlay = arc(from: end - 0.12, to: end)
                c.drawLayer { shadow in
                    shadow.clip(to: Path(ellipseIn: CGRect(x: head.x - thickness, y: head.y - thickness,
                                                           width: thickness * 2, height: thickness * 2)))
                    shadow.addFilter(.shadow(color: .black.opacity(0.57), radius: thickness * 0.26,
                                             x: -sin(angle) * thickness * 0.31, y: cos(angle) * thickness * 0.31))
                    shadow.stroke(overlay, with: .color(tint), style: stroke)
                }
                c.stroke(overlay, with: .color(tint), style: stroke)
                // Keep the extra fraction visible even when the underlying lap is full.
                if lap > 0 {
                    c.stroke(arc(from: 1, to: end), with: .color(.white.opacity(0.38)), style: stroke)
                }
                let dot = thickness * 0.42
                c.fill(Path(ellipseIn: CGRect(x: head.x - dot / 2, y: head.y - dot / 2,
                                              width: dot, height: dot)), with: .color(.white))
            }
        }
    }
}
