import SwiftUI
import UIKit

/// Two noninteractive markers bracket just the modified view. Starting from
/// the outside keeps a nested list or editor from becoming the refresh target.
struct ScrollBoundary: UIViewRepresentable {
    enum Position { case before, after }

    let session: PullSession
    let position: Position
    let origin: RefreshOrigin?
    let action: @MainActor @Sendable () async -> Void

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.accessibilityElementsHidden = true
        marker.session = session
        return marker
    }

    func updateUIView(_ marker: Marker, context: Context) {
        switch position {
        case .before: session.before = marker
        case .after:
            session.after = marker
            session.update(origin: origin, action: action)
        }
        marker.setNeedsLayout()
    }

    final class Marker: UIView {
        weak var session: PullSession?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { setNeedsLayout() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if self === session?.after { session?.connect() }
        }
    }

    static func findScroll(between before: UIView, and after: UIView) -> UIScrollView? {
        var first = before
        while let container = first.superview {
            if after.isDescendant(of: container) {
                let siblings = container.subviews
                guard let left = siblings.firstIndex(of: first),
                      let right = siblings.firstIndex(where: { after.isDescendant(of: $0) }),
                      left + 1 < right else { return nil }
                for child in siblings[(left + 1)..<right] {
                    if let scroll = outerScroll(in: child) { return scroll }
                }
                return nil
            }
            first = container
        }
        return nil
    }

    private static func outerScroll(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView { return scroll }
        for child in view.subviews {
            if let scroll = outerScroll(in: child) { return scroll }
        }
        return nil
    }
}
