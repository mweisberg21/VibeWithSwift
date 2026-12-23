import SwiftUI
import BadgeSheet

struct BadgeSheetExample: View {
    @State private var open = false

    var body: some View {
        BadgeSheet(isPresented: $open) { badge in
            Button { open = true } label: {
                HStack {
                    badge
                    Text("Free cappuccino")
                }
            }
        } badge: {
            Image(systemName: "cup.and.saucer.fill")
                .resizable().scaledToFit().foregroundColor(.orange)
        } detail: {
            Text("Reward CAP 2847").font(.title.bold())
        }
    }
}
