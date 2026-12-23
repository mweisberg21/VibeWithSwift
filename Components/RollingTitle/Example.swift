import SwiftUI
import RollingTitle

struct RollingTitleExample: View {
    @State private var next = false

    var body: some View {
        VStack {
            RollingTitle(next ? "Key lime" : "Blood orange", reverse: !next)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Button(next ? "Back" : "Next") { next.toggle() }
        }
    }
}
