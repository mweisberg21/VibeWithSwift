# Vibe With Swift

SwiftUI components for iPhone and iPad by Mark Weisberg. Swift 6 and iOS 15 or later.

## Install

In Xcode, choose **File → Add Package Dependencies** and enter the package URL.

```text
https://github.com/mweisberg21/VibeWithSwift.git
```

Choose version 0.1.1 and add the **IslandRefresh** product to your app target.

## Island Refresh

Pull down on a vertical scroll view to stretch a drop from the Dynamic Island. The connection starts wide and narrows as you pull farther. Release after the eight spokes fill to refresh. A short pull or moving back under the threshold cancels the gesture.

```swift
import SwiftUI
import IslandRefresh

struct Feed: View {
    @State private var count = 0

    var body: some View {
        ScrollView {
            Text("Pulls: \(count)")
        }
        .islandRefreshable {
            count += 1
        }
    }
}
```

In a real feed, replace the increment with `await reload()` and handle errors in your model. Apply the modifier to the scrolling view itself in place of `.refreshable`. Await the full operation inside the closure so the spinner follows the work.

The custom animation needs iOS or iPadOS 18 or later. It uses the Dynamic Island on supported centered-Island iPhones and the top edge on iPad and iPhone Duo. Older systems, unsupported layouts, VoiceOver and Reduce Motion use the standard refresh control.

[Source](Components/IslandRefresh/Sources) · [MIT license](LICENSE)
