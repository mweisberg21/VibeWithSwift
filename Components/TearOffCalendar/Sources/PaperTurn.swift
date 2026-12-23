import SwiftUI

/// Only a release or a button press needs a clock. During a drag the corner
/// comes directly from the gesture, including when the finger reverses.
struct PageFlight {
    let source: Date
    var backward = false
    var pull = CGSize.zero
    var commits = true
    let began = Date()

    var duration: TimeInterval {
        if !commits { return 0.27 }
        return pull == .zero ? 0.62 : 0.42
    }
}

/// Keep both month views stable while the finger moves. Only the mask and
/// lighting need to be recomputed on each frame.
struct PaperTurn<Page: View>: View {
    let source: Date
    let gestureID: Date
    @Binding var flight: PageFlight?
    let reduced: Bool
    let front: Page
    let behind: Page
    let turn: (_ backward: Bool) -> Void
    @GestureState private var drag = CGSize.zero
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if !reduced && (flight != nil || drag != .zero) {
                behind.accessibilityHidden(true).allowsHitTesting(false)
            }
            if reduced {
                front
            } else {
                movingPage.allowsHitTesting(flight == nil)
            }
        }
        .background {
            // Day buttons receive taps first. Reset only the gesture if the host
            // changes the date controlling the page while a finger is still down.
            corner.environment(\.layoutDirection, .leftToRight).id(gestureID)
        }
    }

    private var movingPage: some View {
        TimelineView(.animation(paused: flight == nil)) { tick in
            let time = flight.map { min(1, max(0, tick.date.timeIntervalSince($0.began) / $0.duration)) } ?? 0
            let curl = Curl(pull: flight?.pull ?? drag, backward: flight?.backward ?? false,
                            commits: flight?.commits ?? false, time: time)
            front
                .overlay {
                    GeometryReader { proxy in
                        let fold = curl.fold(in: proxy.size)
                        SheetOutline().fill(fold.frontLighting)
                    }
                    .allowsHitTesting(false)
                }
                .clipShape(curl)
                .overlay {
                    GeometryReader { proxy in
                        let fold = curl.fold(in: proxy.size)
                        let back = fold.back
                        back.fill(fold.shading(for: scheme))
                            .overlay(back.stroke(.black.opacity(0.10), lineWidth: 0.5))
                            .shadow(color: .black.opacity(0.17), radius: fold.radius * 0.45,
                                    y: fold.radius * 0.25)
                    }
                    .allowsHitTesting(false)
                }
                .opacity(curl.opacity)
                .onChange(of: time == 1) { done in
                    guard done, let completed = flight else { return }
                    flight = nil
                    if completed.commits && completed.source == source {
                        turn(completed.backward)
                    }
                }
        }
    }

    private var corner: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Color.clear
                .frame(width: 58, height: 42)
                .contentShape(Rectangle())
                .position(x: size.width - 29, y: size.height - 21)
                .gesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .global)
                        .updating($drag) { value, state, _ in
                            if flight == nil && !reduced { state = value.translation }
                        }
                        .onEnded { value in
                            guard flight == nil else { return }
                            let distance = -value.translation.height
                            let projected = -value.predictedEndTranslation.height
                            let commit = distance > size.height * 0.34 ||
                                (distance > 44 && projected > size.height * 0.6)
                            if reduced {
                                if commit { turn(false) }
                            } else {
                                flight = PageFlight(source: source, pull: value.translation, commits: commit)
                            }
                        }
                )
        }
        .accessibilityHidden(true)
    }
}

/// The lower-right corner and its dragged position are reflections across
/// the fold. Animate the distance and angle rather than switching masks.
private struct Curl: Shape {
    let pull: CGSize
    let backward: Bool
    let commits: Bool
    let time: CGFloat

    private var travel: CGFloat {
        let t = backward ? 1 - time : time
        if pull == .zero { return t * t * (3 - 2 * t) }
        return commits ? t * (0.55 + 0.45 * t) : 1 - pow(1 - t, 3)
    }

    var opacity: Double { commits ? min(1, (1 - travel) * 4) : 1 }

    func fold(in size: CGSize) -> Fold {
        let t = travel
        let height = size.height
        let up = min(height * 1.05, max(0, -pull.height))
        let left = min(up * 0.72, max(up * 0.12, -pull.width))
        let rest: CGFloat = 38
        let length = hypot(up, left)
        let distance = rest + length * (1 - t) + (commits ? (2.25 * height - rest) * t : 0)
        let angle = atan2(20 + left * (1 - t) + 0.18 * distance * t,
                          20 + up * (1 - t) + distance * t)
        return Fold(size: size, distance: distance, angle: angle)
    }

    func path(in rect: CGRect) -> Path { fold(in: rect.size).front }
}

/// Project a cylindrical bend onto the screen. The part beyond the cylinder
/// is flat again, with the paper's unprinted side facing the viewer.
private struct Fold {
    let size: CGSize
    let normal: CGVector
    let center: CGPoint
    let radius: CGFloat

    init(size: CGSize, distance: CGFloat, angle: CGFloat) {
        self.size = size
        normal = CGVector(dx: sin(angle), dy: cos(angle))
        center = CGPoint(x: size.width - normal.dx * distance / 2,
                         y: size.height - normal.dy * distance / 2)
        radius = min(distance * 0.14, size.height * 0.085)
    }

    private var edge: CGFloat { radius * (1 - .pi / 2) }

    private func point(at depth: CGFloat, across: CGFloat = 0) -> CGPoint {
        CGPoint(x: center.x + normal.dx * depth + normal.dy * across,
                y: center.y + normal.dy * depth - normal.dx * across)
    }

    private func unit(_ depth: CGFloat) -> UnitPoint {
        let p = point(at: depth)
        return UnitPoint(x: p.x / max(1, size.width), y: p.y / max(1, size.height))
    }

    var front: Path {
        let extent = (size.width + size.height) * 2
        var path = Path()
        path.addLines([point(at: edge, across: -extent), point(at: edge, across: extent),
                       point(at: -extent, across: extent), point(at: -extent, across: -extent)])
        path.closeSubpath()
        return path
    }

    var back: Path {
        guard radius > 0, size.width > 0, size.height > 0 else { return Path() }
        let w = size.width, h = size.height
        // A small dog-ear has a tighter tip than the sheet beneath it.
        let corner = min(SheetOutline.corner, radius * 1.6, w / 2, h / 2)
        var path = Path()
        var last = CGPoint.zero
        var lastDepth = -CGFloat.infinity

        // Trace the sheet perimeter. Insert the exact crossing of the fold
        // so its lower edge stays straight even during very small movements.
        func sample(_ p: CGPoint) {
            let depth = (p.x - center.x) * normal.dx + (p.y - center.y) * normal.dy
            func append(_ p: CGPoint, depth: CGFloat) {
                let projection = depth < radius * .pi / 2
                    ? radius * (cos(depth / radius) - .pi / 2) : -depth
                let q = CGPoint(x: p.x + (projection - depth) * normal.dx,
                                y: p.y + (projection - depth) * normal.dy)
                if path.isEmpty { path.move(to: q) } else { path.addLine(to: q) }
            }
            if (lastDepth >= 0) != (depth >= 0), lastDepth.isFinite {
                let t = lastDepth / (lastDepth - depth)
                append(CGPoint(x: last.x + (p.x - last.x) * t,
                               y: last.y + (p.y - last.y) * t), depth: 0)
            }
            if depth >= 0 { append(p, depth: depth) }
            last = p
            lastDepth = depth
        }
        func line(to end: CGPoint) {
            let start = last
            let steps = max(1, Int(hypot(end.x - start.x, end.y - start.y) / 3))
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                sample(CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t))
            }
        }
        func arc(x: CGFloat, from angle: CGFloat) {
            for i in 1...16 {
                let a = angle + .pi * CGFloat(i) / 32
                sample(CGPoint(x: x + corner * cos(a), y: h - corner + corner * sin(a)))
            }
        }
        sample(.zero)
        line(to: CGPoint(x: w, y: 0))
        line(to: CGPoint(x: w, y: h - corner))
        arc(x: w - corner, from: 0)
        line(to: CGPoint(x: corner, y: h))
        arc(x: corner, from: .pi / 2)
        line(to: .zero)
        path.closeSubpath()
        return path
    }

    var frontLighting: LinearGradient {
        let shade = min(0.16, radius * 0.012)
        return LinearGradient(colors: [.clear, .black.opacity(shade / 2), .black.opacity(shade), .white.opacity(0.20)],
                              startPoint: unit(edge - min(5 * radius, radius * radius / 3 + 8)), endPoint: unit(edge))
    }

    func shading(for scheme: ColorScheme) -> LinearGradient {
        let dark = scheme == .dark
        return LinearGradient(stops: [
            .init(color: Color.paper(scheme), location: 0),
            .init(color: Color(white: dark ? 0.26 : 0.99), location: 0.57),
            .init(color: Color(white: dark ? 0.23 : 0.94), location: 0.80),
            .init(color: Color(white: dark ? 0.15 : 0.84), location: 0.95),
            .init(color: Color(white: dark ? 0.09 : 0.70), location: 1)
        ], startPoint: unit(edge - radius * 2.4), endPoint: unit(edge))
    }
}
