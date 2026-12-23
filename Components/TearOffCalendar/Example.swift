import SwiftUI
import TearOffCalendar

struct TearOffCalendarExample: View {
    @Environment(\.calendar) private var calendar
    @State private var day = Date()

    var body: some View {
        TearOffCalendar(selection: $day) { date in
            if calendar.isDateInWeekend(date) {
                return Image(systemName: "bicycle.circle.fill")
                    .resizable()
                    .foregroundColor(.indigo)
                    .accessibilityLabel("Weekend ride")
            }
            return nil
        }
        .padding()
    }
}
