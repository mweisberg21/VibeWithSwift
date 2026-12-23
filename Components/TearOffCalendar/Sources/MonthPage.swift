import SwiftUI

struct MonthPage<Marker: View>: View {
    let start: Date
    let selected: Date
    let today: Date
    let gridHeight: CGFloat
    let marker: (Date) -> Marker?
    let select: (Date) -> Void
    let turn: (Int) -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 31
        let rows = max(5, (offset + count + 6) / 7)
        let weekdays = textSize >= .xxxLarge
            ? calendar.veryShortStandaloneWeekdaySymbols : calendar.shortStandaloneWeekdaySymbols
        VStack(spacing: 0) {
            header
                .padding(.leading, 12)
                .padding(.top, 9)
                .padding(.bottom, 12)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    Text(weekdays[(index + calendar.firstWeekday - 1) % 7])
                        .font(.footnote.weight(.medium))
                        .minimumScaleFactor(0.85)
                        .foregroundColor(.primary.opacity(0.56))
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            .padding(.bottom, 8)
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let index = row * 7 + column - offset
                        if let date = calendar.date(byAdding: .day, value: index, to: start) {
                            day(calendar.startOfDay(for: date), inMonth: (0..<count).contains(index))
                        }
                    }
                }
                .frame(height: gridHeight / CGFloat(rows))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 12)
        .padding(.bottom, 24)
        .background(Color.paper(scheme).allowsHitTesting(false))
        .clipShape(SheetOutline())
    }

    private var header: some View {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let name = Text(start, format: style.month(.wide))
            .font(.title2.weight(.semibold))
        let year = Text(start, format: style.year()).font(.title2).foregroundColor(.secondary)
        return HStack(spacing: 0) {
            Group {
                if textSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        name
                        year
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        name
                        year
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .allowsTightening(true)
            .accessibilityLabel(Text(start, format: style.month(.wide).year()))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("calendar.month")
            Spacer(minLength: 4)
            Button { turn(-1) } label: { chevron("chevron.backward") }
                .accessibilityLabel("Previous month")
            Button { turn(1) } label: { chevron("chevron.forward") }
                .accessibilityLabel("Next month")
        }
        .buttonStyle(.plain)
    }

    private func chevron(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(.primary.opacity(0.64))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    @ViewBuilder private func day(_ date: Date, inMonth: Bool) -> some View {
        let day = calendar.component(.day, from: date)
        let number = Text(day, format: .number.locale(locale)).monospacedDigit()
        let active = calendar.isDate(date, inSameDayAs: selected)
        let isToday = date == today
        let label = Text(date, format: Date.FormatStyle(date: .complete, locale: locale,
                                                        calendar: calendar, timeZone: calendar.timeZone))
        if inMonth {
            Button { select(date) } label: {
                ZStack {
                    if let artwork = marker(date) {
                        artwork
                            .aspectRatio(1, contentMode: .fit)
                            .frame(maxWidth: 39, maxHeight: 39)
                            .padding(4)
                            .overlay(alignment: .bottomTrailing) {
                                number
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 4)
                                    .frame(minWidth: 18, minHeight: 18)
                                    .foregroundColor(active ? Color.paper(scheme) : .primary)
                                    .background(active ? Color.primary : Color.paper(scheme), in: Capsule())
                                    .overlay(Capsule().strokeBorder(.primary.opacity(0.06), lineWidth: 0.5))
                                    .shadow(color: .black.opacity(0.11), radius: 2, y: 1)
                                    .accessibilityLabel(label)
                            }
                    } else {
                        number
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(active ? Color.paper(scheme) : .primary)
                            .accessibilityLabel(label)
                            .padding(2)
                            .frame(maxWidth: 34, maxHeight: 34)
                            .background {
                                if active { Circle().fill(Color.primary) }
                            }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if isToday { Circle().fill(.tint).frame(width: 5, height: 5) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityValue(isToday ? Text("Today") : Text(""))
            .accessibilityIdentifier("calendar.day.\(day)")
        } else {
            number.font(.subheadline.weight(.medium)).foregroundColor(.secondary.opacity(0.48))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
