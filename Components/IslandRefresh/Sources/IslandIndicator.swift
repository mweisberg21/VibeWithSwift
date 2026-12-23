import UIKit

@available(iOS 18.0, *)
final class IslandIndicator: UIView, PullIndicator {
    private enum Motion {
        case tracking
        case released(CFTimeInterval)
        case returning(CFTimeInterval)
    }

    private static let edgeSize = CGSize(width: 112, height: 120)
    private let origin: RefreshOrigin
    private weak var scroll: UIScrollView?
    private let pullFraction: CGFloat
    private var motion = Motion.tracking
    private var centerY: CGFloat = -24
    private var progress: CGFloat = 0
    private var spinStart: CFTimeInterval?
    private lazy var link = UIUpdateLink(view: self) { [weak self] _, _ in
        self?.advance()
    }

    init(origin: RefreshOrigin, scroll: UIScrollView, pullFraction: CGFloat) {
        self.origin = origin
        self.scroll = scroll
        self.pullFraction = pullFraction
        super.init(frame: .zero)
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            link.isEnabled = false
            return
        }
        updatePlacement()
        link.requiresContinuousUpdates = true
    }

    // Read the live viewport during the gesture and while loading. A pane can
    // move or resize, and the Duo can fold, before the async action finishes.
    private func updatePlacement() {
        guard let window else { return }
        if origin == .topEdge {
            let x = edgeCenter(in: window) - Self.edgeSize.width / 2
            frame = CGRect(origin: CGPoint(x: x, y: window.bounds.minY), size: Self.edgeSize)
            return
        }
        // The lower edge of the pill is just above the safe area. Tuck
        // the shoulders underneath it, keeping the status items untouched.
        frame = CGRect(x: window.bounds.midX - 44,
                       y: window.safeAreaInsets.top - 15.5, width: 88, height: 96)
    }

    private func edgeCenter(in window: UIWindow) -> CGFloat {
        let safe = window.bounds.inset(by: window.safeAreaInsets)
        let viewport = scroll.map { $0.convert($0.bounds, to: window) } ?? safe
        let visible = safe.intersection(viewport)
        let column = visible.isEmpty ? safe : visible
        let size = Self.edgeSize
        var band = CGRect(x: column.minX, y: window.bounds.minY, width: column.width, height: size.height)

        // Xcode 27.0 and 27.1 share a Swift compiler. UIKit 9127.0.85
        // is the first shipping SDK with the reserved-region declarations.
        #if canImport(UIKit, _version: 9127.0.85)
        if #available(iOS 27.1, *) {
            let touchX = viewport.minX + pullFraction * viewport.width
            for region in window.reservedRegions(kind: .division) where region.isActive {
                let fold = band.intersection(region.frame)
                guard !fold.isEmpty, region.frame.height > region.frame.width else { continue }
                band = band.side(of: fold, preferLeft: touchX < fold.midX, minimumWidth: size.width)
            }
            for region in window.reservedRegions(kind: .occlusion) where region.isActive {
                let obstacle = band.intersection(region.frame)
                guard !obstacle.isEmpty,
                      abs(obstacle.midX - band.midX) < (obstacle.width + size.width) / 2 else { continue }
                band = band.side(of: obstacle, preferLeft: obstacle.midX > band.midX, minimumWidth: size.width)
            }
        }
        #endif
        return band.midX
    }

    func track(distance: CGFloat, threshold: CGFloat) {
        updatePlacement()
        motion = .tracking
        link.isEnabled = false
        spinStart = nil
        progress = unit((distance - 16) / (threshold - 16))
        // Match the quick emergence and slower stretch of the reference.
        if distance <= 50 {
            let p = unit((distance - 6) / 44)
            centerY = -24 + 41 * p * p * (2.59 - 1.59 * p)
        } else {
            centerY = min(51, 17 + 0.38 * (distance - 50))
        }
        setNeedsDisplay()
    }

    func beginRefreshing() {
        let now = CACurrentMediaTime()
        spinStart = now
        motion = .released(now)
        link.preferredFrameRateRange = .default
        link.isEnabled = true
    }

    func retract() {
        if spinStart != nil { centerY = 36 }
        motion = .returning(CACurrentMediaTime())
        link.preferredFrameRateRange = .default
        link.isEnabled = true
    }

    private var reconnectDuration: TimeInterval { spinStart == nil ? 0 : 0.09 }

    private func advance() {
        let now = CACurrentMediaTime()
        switch motion {
        case .returning(let start) where now - start >= reconnectDuration + 0.24:
            removeFromSuperview()
            return
        case .released(let start) where now - start > 0.55:
            // At rest only the spinner changes, one spoke every 100 ms.
            if link.preferredFrameRateRange.maximum != 10 {
                link.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 10)
            }
        default:
            break
        }
        updatePlacement()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let now = CACurrentMediaTime()
        var y = centerY
        var separation: CGFloat = 0
        var connection: CGFloat = 1
        switch motion {
        case .tracking:
            break
        case .released(let start):
            let t = now - start
            // Stretch to a point, pinch off, then settle on a damped spring.
            if t < 0.10 {
                connection = 1 - ease((t - 0.05) / 0.05)
                y += (56 - y) * sin(.pi * 0.5 * t / 0.10)
            } else {
                connection = 0
                let elapsed = t - 0.10
                y = 36 + 20 * exp(-14 * elapsed) * cos(19 * elapsed)
                separation = ease(elapsed / 0.09)
            }
        case .returning(let start):
            let t = now - start
            let reconnect = reconnectDuration
            if spinStart != nil { connection = ease((t - reconnect) / 0.08) }
            if t < reconnect {
                separation = 1 - ease(t / reconnect)
            } else {
                y -= (y + 24) * ease((t - reconnect) / 0.24)
            }
        }

        // Ease in the extra travel so the edge starts flat and the spinner clears the bar.
        let edge = origin == .topEdge
        let travel = edge ? min(32, max(16, window?.safeAreaInsets.top ?? 0)) : 0
        let dropY = y + travel * ease((y + 24) / 60)
        context.translateBy(x: bounds.midX, y: edge ? 0 : 4)
        context.setFillColor(UIColor.black.cgColor)
        if separation == 1 {
            context.fillEllipse(in: CGRect(x: -24, y: dropY - 24, width: 48, height: 48))
        } else {
            let outline = DropOutline(origin: origin, centerY: dropY, stretch: unit((y - 12) / 50),
                                      separation: separation, connection: connection)
            context.addPath(outline.path)
            context.fillPath()
        }

        guard progress > 0, y > -12 else { return }
        context.clip(to: CGRect(x: -16, y: 0, width: 32, height: bounds.height))
        context.translateBy(x: 0, y: dropY)
        context.setLineWidth(2)
        context.setLineCap(.round)
        let elapsed = spinStart.map { now - $0 }
        for index in 0..<8 {
            var opacity = unit(progress * 8 - CGFloat(index))
            if let elapsed {
                let age = (Int(elapsed * 10) + 8 - index) % 8
                opacity = 1 - unit(elapsed / 0.1) * CGFloat(age) * 0.108
            }
            context.setStrokeColor(UIColor(white: 1, alpha: opacity * unit((y + 12) / 24)).cgColor)
            context.move(to: CGPoint(x: 0, y: -4))
            context.addLine(to: CGPoint(x: 0, y: -11))
            context.strokePath()
            context.rotate(by: .pi / 4)
        }
    }
}

private extension CGRect {
    /// Prefer the side where the pull began, provided the entire drop fits.
    func side(of obstacle: CGRect, preferLeft: Bool, minimumWidth: CGFloat) -> CGRect {
        let left = divided(atDistance: obstacle.minX - minX, from: .minXEdge).slice
        let right = divided(atDistance: maxX - obstacle.maxX, from: .maxXEdge).slice
        let preferred = preferLeft ? left : right
        if preferred.width >= minimumWidth { return preferred }
        let other = preferLeft ? right : left
        // iPad can report its entire status bar as one occlusion. In that
        // case neither side has room and the viewport center is still valid.
        return other.width >= minimumWidth ? other : self
    }
}

private func unit(_ value: CGFloat) -> CGFloat { min(1, max(0, value)) }

private func ease(_ value: CGFloat) -> CGFloat {
    let t = unit(value)
    return t * t * (3 - 2 * t)
}

// One mirrored cubic contour. As the neck reaches zero its two halves
// retract independently, leaving a circle with a 24 pt radius.
private struct DropOutline {
    let origin: RefreshOrigin
    let centerY: CGFloat
    let stretch: CGFloat
    let separation: CGFloat
    let connection: CGFloat

    var path: CGPath {
        let path = CGMutablePath()
        let emergence = unit((centerY + 24) / 36)
        let side = 9 + 15 * emergence
        let sideY = max(centerY, 12 * emergence)
        let slope = 1 - emergence

        // iOS can draw a Live Activity border over the first two points
        // without changing the safe area. Pinch the neck inside that band
        // as the drop emerges and reaches the trigger (~28 pt below the lip).
        let taper = origin == .topEdge ? 0 : ease(centerY / 28)
        let halfWidth: CGFloat = switch origin {
        case .island: 41
        case .narrowIsland: 30
        case .topEdge: 52
        }
        let shoulder = halfWidth + (16 - halfWidth) * taper
        let radius = side + 14 * slope
        let waist = (radius + (2.5 - radius) * taper) * (1 - pow(stretch, 1.5)) * connection
        let depth = max(sideY * 0.32, (centerY - 24) / 2)
        let waistY = depth + (2 - depth) * taper
        let cap = waistY * (1 - separation)
        let tip = waistY + (centerY - 24 - waistY) * separation

        // The lip tucks under the Island or clips cleanly at the window edge.
        path.move(to: CGPoint(x: -shoulder, y: -4))
        path.addLine(to: CGPoint(x: -shoulder, y: 0))
        path.addCurve(to: CGPoint(x: -waist, y: cap),
                      control1: CGPoint(x: -waist - (shoulder - waist) * 0.48, y: 0),
                      control2: CGPoint(x: -waist - 4 * slope, y: cap * 0.45))
        path.addLine(to: CGPoint(x: waist, y: cap))
        path.addCurve(to: CGPoint(x: shoulder, y: 0),
                      control1: CGPoint(x: waist + 4 * slope, y: cap * 0.45),
                      control2: CGPoint(x: waist + (shoulder - waist) * 0.48, y: 0))
        path.addLine(to: CGPoint(x: shoulder, y: -4))
        path.closeSubpath()

        // Turn the pinch into a tangent to the circle as the tip recedes.
        let k = 0.55228475
        let handleX = waist - 4 * slope + k * side * separation
        let handleY = tip + (sideY - tip) * 0.39 * (1 - separation)
        let bottom = centerY + 24
        path.move(to: CGPoint(x: -waist, y: tip))
        path.addCurve(to: CGPoint(x: -side, y: sideY),
                      control1: CGPoint(x: -handleX, y: handleY),
                      control2: CGPoint(x: -side - 4 * slope, y: sideY - k * (sideY - tip)))
        path.addCurve(to: CGPoint(x: 0, y: bottom),
                      control1: CGPoint(x: -side + 6 * slope, y: sideY + k * (bottom - sideY)),
                      control2: CGPoint(x: -side * k, y: bottom))
        path.addCurve(to: CGPoint(x: side, y: sideY),
                      control1: CGPoint(x: side * k, y: bottom),
                      control2: CGPoint(x: side - 6 * slope, y: sideY + k * (bottom - sideY)))
        path.addCurve(to: CGPoint(x: waist, y: tip),
                      control1: CGPoint(x: side + 4 * slope, y: sideY - k * (sideY - tip)),
                      control2: CGPoint(x: handleX, y: handleY))
        path.closeSubpath()
        return path
    }
}
