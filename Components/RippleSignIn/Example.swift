import SwiftUI
import RippleSignIn

struct RippleSignInExample: View {
    @State private var entered = false

    var body: some View {
        if entered {
            Button("Sign out") { entered = false }
        } else {
            RippleSignIn(tint: .mint) {
                VStack {
                    Image(systemName: "leaf.fill").font(.largeTitle)
                    Text("Trail log").font(.largeTitle.bold())
                }
            } actions: {
                Button("Continue as guest") { entered = true }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
