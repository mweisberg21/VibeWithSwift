import SwiftUI

/// A single-date month calendar with a peelable paper corner.
///
/// Tap a date to select it. Lift the lower-right corner or use the arrows to
/// browse months without changing the selection. Supply a month binding when
/// other views, such as an agenda, need to follow or control the visible page.
public struct TearOffCalendar<Marker: View>: View {
    @Binding private var selection: Date
    private let month: Binding<Date>?
    private let marker: (Date) -> Marker?
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var browsed: Date?
    @State private var flight: PageFlight?
    @State private var referenceDate = Date()
    @ScaledMetric(relativeTo: .body) private var rowHeight = 48.0

    /// Creates a calendar with numbered days. A changed selection brings its
    /// month into view unless you supply an independent month binding.
    public init(selection: Binding<Date>, month: Binding<Date>? = nil) where Marker == EmptyView {
        self.init(selection: selection, month: month) { _ in nil }
    }

    /// Creates a calendar with optional artwork in place of individual numbers.
    /// Return a resizable view for a marked day, or nil for an ordinary number.
    /// Marked days retain their number in a small badge. The closure can run
    /// for both visible sheets during a turn. Supply a short accessibility label
    /// on artwork that conveys information.
    public init(
        selection: Binding<Date>,
        month: Binding<Date>? = nil,
        marker: @escaping (Date) -> Marker?
    ) {
        _selection = selection
        self.month = month
        self.marker = marker
    }

    public var body: some View {
        var local = calendar
        local.locale = locale
        local.firstWeekday = calendar.firstWeekday
        local.timeZone = timeZone
        let visible = month?.wrappedValue ?? browsed ?? selection
        // Use actual boundaries. A month can begin at 01:00 after a clock change.
        let interval = local.dateInterval(of: .month, for: visible)
        let start = interval?.start ?? visible
        let previous = local.dateInterval(of: .month, for: start.addingTimeInterval(-1))?.start ?? start
        let next = interval?.end ?? start
        let today = local.startOfDay(for: referenceDate)
        let height = min(70, max(46, rowHeight)) * 6

        func page(_ date: Date) -> MonthPage<Marker> {
            MonthPage(start: date, selected: selection, today: today, gridHeight: height,
                      marker: marker, select: { selection = $0 }, turn: { direction in
                guard flight == nil else { return }
                if reduceMotion {
                    show(direction < 0 ? previous : next)
                } else {
                    flight = PageFlight(source: start, backward: direction < 0)
                }
            })
        }

        return VStack(spacing: 0) {
            BindingStrip()
            PaperTurn(
                source: start, gestureID: month == nil ? selection : start,
                flight: $flight, reduced: reduceMotion,
                front: page(flight?.backward == true ? previous : start),
                behind: page(flight?.backward == true ? start : next),
                turn: { backward in show(backward ? previous : next) }
            )
            .environment(\.calendar, local)
        }
        .background { PaperStack() }
        .task(id: scenePhase == .active ? local : nil) { [local] in
            guard scenePhase == .active else { return }
            // Both sheets share one clock. Recheck on activation and time zone changes.
            while !Task.isCancelled, let day = local.dateInterval(of: .day, for: .now) {
                referenceDate = day.start
                let seconds = max(0, day.end.timeIntervalSinceNow)
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
        }
        .onChange(of: start) { _ in flight = nil }
        .onChange(of: selection) { _ in
            guard month == nil else { return }
            flight = nil
            browsed = nil
        }
        .onChange(of: reduceMotion) { _ in flight = nil }
        .onChange(of: scenePhase) { if $0 != .active { flight = nil } }
        .onDisappear { flight = nil }
    }

    private func show(_ date: Date) {
        if let month {
            month.wrappedValue = date
        } else {
            browsed = date
        }
    }
}
