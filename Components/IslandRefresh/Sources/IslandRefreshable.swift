import SwiftUI
import UIKit

public extension View {
    /// Adds pull-to-refresh to a vertical `ScrollView` or `List`.
    ///
    /// Apply this directly to the scrolling view in place of `refreshable(action:)`.
    /// On iOS 18 and later, the drop starts at the centered Dynamic Island on
    /// supported iPhones or the window's top edge on iPad and iPhone Duo.
    /// Other configurations, including VoiceOver and Reduce Motion, use the
    /// system refresh control.
    ///
    ///     List(items) { item in
    ///         Text(item.title)
    ///     }
    ///     .islandRefreshable { await reload() }
    ///
    /// - Parameter action: The main-actor operation to run on a full pull.
    ///   Await the entire refresh here and handle errors in the calling view.
    ///   Returning ends the loading state. The custom indicator stays visible
    ///   for at least 550 milliseconds and cancels the task on disappearance.
    @MainActor
    func islandRefreshable(
        action: @escaping @MainActor @Sendable () async -> Void
    ) -> some View {
        modifier(IslandRefreshModifier(action: action))
    }
}

private struct IslandRefreshModifier: ViewModifier {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let action: @MainActor @Sendable () async -> Void

    @StateObject private var session = PullSession()

    private var origin: RefreshOrigin? {
        guard #available(iOS 18.0, *), !voiceOver, !reduceMotion,
              let origin = RefreshOrigin.current,
              origin == .topEdge || verticalSizeClass == .regular else { return nil }
        return origin
    }

    func body(content: Content) -> some View {
        // Only branch on fixed capabilities. Rotation and accessibility
        // changes must leave both the scroll content and its session mounted.
        if #available(iOS 16, *), !RefreshOrigin.supportsCustomPull {
            content.refreshable { await action() }
        } else {
            content
                .background(ScrollBoundary(session: session, position: .before, origin: origin, action: action))
                .overlay(ScrollBoundary(session: session, position: .after, origin: origin, action: action))
                .onAppear { session.appear() }
                .onDisappear { session.reset() }
        }
    }
}

enum RefreshOrigin {
    case island, narrowIsland, topEdge

    static var supportsCustomPull: Bool {
        if #available(iOS 18, *) { return current != nil }
        return false
    }

    // A tall safe area alone also matches other camera layouts. Fail closed
    // for new hardware until its cutout has been checked, including on Simulator.
    static let current: Self? = {
        #if targetEnvironment(simulator)
        guard let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] else { return nil }
        #else
        var system = utsname()
        guard uname(&system) == 0 else { return nil }
        let model = withUnsafeBytes(of: &system.machine) {
            String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #endif

        // The edge treatment doesn't depend on a particular iPad's cutout.
        if model.hasPrefix("iPad") { return .topEdge }
        switch model {
        case "iPhone19,4": // iPhone Duo, both displays
            return .topEdge
        case "iPhone15,2", "iPhone15,3", "iPhone15,4", "iPhone15,5", // 14 Pro, 15
             "iPhone16,1", "iPhone16,2",                           // 15 Pro
             "iPhone17,1", "iPhone17,2", "iPhone17,3", "iPhone17,4", // 16 Pro, 16
             "iPhone18,1", "iPhone18,2", "iPhone18,3", "iPhone18,4": // 17 Pro, 17, Air
            return .island
        case "iPhone19,2", "iPhone19,3", "iPhone19,7": // 18 Pro
            return .narrowIsland
        default:
            return nil
        }
    }()
}

// Keep the iOS 18 drawing implementation out of the iOS 15 control path.
@MainActor
protocol PullIndicator: UIView {
    func track(distance: CGFloat, threshold: CGFloat)
    func beginRefreshing()
    func retract()
}

@MainActor
final class PullSession: NSObject, ObservableObject {
    weak var before: UIView?
    weak var after: UIView?
    private weak var scroll: UIScrollView?
    private var previousBounce = false
    private var visible = false
    private var origin: RefreshOrigin?
    private var action: (@MainActor @Sendable () async -> Void)?
    private var task: Task<Void, Never>?
    private var native: UIRefreshControl?
    private weak var indicator: (any PullIndicator)?
    private let threshold: CGFloat = 80
    private var armed = false
    private var startFraction: CGFloat?
    private weak var dragOwner: PullSession?
    private lazy var probe = TouchProbe(session: self)

    func appear() {
        visible = true
        connect()
    }

    func update(origin: RefreshOrigin?, action: @escaping @MainActor @Sendable () async -> Void) {
        self.action = action
        if self.origin != origin {
            self.origin = origin
            discardPull()
            updateControl()
        }
    }

    func connect() {
        guard visible, let before, let after, let window = before.window,
              window === after.window,
              let target = ScrollBoundary.findScroll(between: before, and: after) else { return }
        if target !== scroll {
            detach()
            scroll = target
            previousBounce = target.alwaysBounceVertical
            target.addGestureRecognizer(probe)
            target.panGestureRecognizer.addTarget(self, action: #selector(panChanged))
        }
        if !target.alwaysBounceVertical { target.alwaysBounceVertical = true }
        updateControl()
    }

    private func updateControl() {
        guard let scroll else { return }
        if origin == nil {
            // UIRefreshControl also gives a plain SwiftUI ScrollView a real
            // pull gesture on iOS 15. Never replace another owner's control.
            if scroll.refreshControl == nil {
                let control = UIRefreshControl()
                control.addTarget(self, action: #selector(nativeRefresh), for: .valueChanged)
                scroll.refreshControl = control
                native = control
            }
        } else if let native {
            native.endRefreshing()
            if scroll.refreshControl === native { scroll.refreshControl = nil }
            self.native = nil
        }
    }

    @objc private func nativeRefresh(_ sender: UIRefreshControl) {
        guard sender === native, task == nil, let action else { return }
        run(action)
    }

    // Decide eligibility once, before the pan starts. A rejected contact
    // can't turn into a new refresh if a task finishes while it's held.
    fileprivate func begin(_ touch: UITouch) {
        startFraction = nil
        dragOwner = nil
        guard let scroll, scroll.isScrollEnabled else { return }
        var view = touch.view
        while let child = view, child !== scroll {
            if let inner = child as? UIScrollView, inner.isScrollEnabled,
               inner.alwaysBounceVertical || inner.contentSize.height > inner.bounds.height {
                // At the top of a nested scroller, UIKit can hand the bounce
                // to its parent. Only the touched scroller may own the action.
                dragOwner = inner.gestureRecognizers?.compactMap { $0 as? TouchProbe }.first?.session
                return
            }
            view = child.superview
        }
        guard view === scroll, task == nil, origin != nil else { return }
        dragOwner = self
        let x = touch.location(in: scroll).x - scroll.bounds.minX
        startFraction = min(1, max(0, x / max(scroll.bounds.width, 1)))
    }

    @objc private func panChanged(_ pan: UIPanGestureRecognizer) {
        guard let scroll else { return }
        dragOwner?.track(pan, source: scroll)
    }

    private func track(_ pan: UIPanGestureRecognizer, source: UIScrollView) {
        guard #available(iOS 18, *), let fraction = startFraction, let origin,
              let scroll, let window = scroll.window, task == nil else { return }
        guard scroll === source || scroll.contentOffset.y <= -scroll.adjustedContentInset.top else { return }
        switch pan.state {
        case .began:
            // A previous return animation may still belong to the other
            // side of a folded display. Each new pan owns its own drop.
            indicator?.removeFromSuperview()
            indicator = nil
            armed = false
        case .changed, .ended:
            break
        case .cancelled, .failed:
            startFraction = nil
            armed = false
            indicator?.retract()
            return
        default:
            return
        }

        let distance = -source.contentOffset.y - source.adjustedContentInset.top
        if pan.state == .ended { startFraction = nil }
        if distance <= 6 {
            indicator?.removeFromSuperview()
            indicator = nil
            armed = false
            return
        }
        if indicator == nil {
            let view = IslandIndicator(origin: origin, scroll: scroll, pullFraction: fraction)
            window.addSubview(view)
            indicator = view
        }
        indicator?.track(distance: distance, threshold: threshold)
        if distance >= threshold && !armed {
            UIImpactFeedbackGenerator(style: .light, view: window).impactOccurred()
        }
        armed = distance >= threshold
        guard pan.state == .ended else { return }
        defer { armed = false }
        guard armed, let action else {
            indicator?.retract()
            return
        }
        indicator?.beginRefreshing()
        run(action)
    }

    private func run(_ action: @escaping @MainActor @Sendable () async -> Void) {
        let custom = indicator != nil
        task = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let start = CACurrentMediaTime()
            await action()
            if custom, !Task.isCancelled {
                let remaining = max(0, 0.55 - (CACurrentMediaTime() - start))
                try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            }
            guard !Task.isCancelled else { return }
            self?.native?.endRefreshing()
            self?.indicator?.retract()
            self?.task = nil
        }
    }

    private func discardPull() {
        startFraction = nil
        dragOwner = nil
        armed = false
        indicator?.removeFromSuperview()
        indicator = nil
    }

    private func detach() {
        discardPull()
        if let scroll {
            scroll.panGestureRecognizer.removeTarget(self, action: #selector(panChanged))
            scroll.removeGestureRecognizer(probe)
            scroll.alwaysBounceVertical = previousBounce
            if let native, scroll.refreshControl === native {
                native.endRefreshing()
                scroll.refreshControl = nil
            }
        }
        native = nil
        scroll = nil
    }

    func reset() {
        visible = false
        task?.cancel()
        task = nil
        detach()
    }
}

// Observe touch-down without competing with the system pan or taking its delegate.
private final class TouchProbe: UIGestureRecognizer {
    weak var session: PullSession?

    init(session: PullSession) {
        self.session = session
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { session?.begin(touch) }
        state = .failed
    }
}
