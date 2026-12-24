# Vibe With Swift

SwiftUI components for iPhone and iPad by Mark Weisberg. Swift 6 and iOS 15 or later.

## Install

In Xcode, choose **File → Add Package Dependencies** and enter the package URL.

```text
https://github.com/mweisberg21/VibeWithSwift.git
```

Choose version **0.4.1** and add the product you need to your app target. Each component works independently.

## Components

Select a component to see the interaction or a product to open its SwiftUI example.

| Component | Product and example | Interaction |
| --- | --- | --- |
| [Keyboard Dock](https://vibewithswift.com/components/keyboard-dock/) | [`KeyboardDock`](Components/KeyboardDock/Example.swift) | Float a camera over the composer, swap the keyboard for a picker and attach multiple items. |
| [Tear-off calendar](https://vibewithswift.com/components/tear-off-calendar/) | [`TearOffCalendar`](Components/TearOffCalendar/Example.swift) | Peel the corner to preview the next month. Tap a date or its marker to select it. |
| [Slider with animated ticks](https://vibewithswift.com/components/wave-slider/) | [`WaveSlider`](Components/WaveSlider/Example.swift) | Drag to adjust a value. The ticks rise under your finger and settle on the nearest step. |
| [Interactive bar chart](https://vibewithswift.com/components/cascade-chart/) | [`CascadeChart`](Components/CascadeChart/Example.swift) | Tap a bar or drag across the chart to read each value. |
| [Floating tab bar](https://vibewithswift.com/components/floating-tabs/) | [`FloatingTabs`](Components/FloatingTabs/Example.swift) | The selected tab expands to show its label. Uses native Liquid Glass on iOS 26 and later. |
| [Progress ring beyond 100%](https://vibewithswift.com/components/overflow-ring/) | [`OverflowRing`](Components/OverflowRing/Example.swift) | Show how far a value exceeds its goal with a second arc over the full ring. |
| [Expandable badge sheet](https://vibewithswift.com/components/badge-sheet/) | [`BadgeSheet`](Components/BadgeSheet/Example.swift) | Tap a badge to open a bottom sheet. Drag down to return the badge to its button. |
| [Dynamic Island pull-to-refresh](https://vibewithswift.com/components/island-refresh/) | [`IslandRefresh`](Components/IslandRefresh/Example.swift) | Pull down to stretch a drop from the Dynamic Island. Release to refresh a list or scroll view. |
| [Profile photo upload progress](https://vibewithswift.com/components/avatar-upload/) | [`AvatarUpload`](Components/AvatarUpload/Example.swift) | Show the new photo immediately and draw upload progress around its edge. |
| [Animated sign-in screen](https://vibewithswift.com/components/ripple-sign-in/) | [`RippleSignIn`](Components/RippleSignIn/Example.swift) | Place your logo over expanding rings of light and add your own sign-in buttons. |
| [Letter-by-letter title transition](https://vibewithswift.com/components/rolling-title/) | [`RollingTitle`](Components/RollingTitle/Example.swift) | Change a heading one letter at a time and reverse the animation when going back. |
| [Rolling digit counter](https://vibewithswift.com/components/flip-counter/) | [`FlipCounter`](Components/FlipCounter/Example.swift) | Roll only the digits that change as a count goes up or down. |

## Keyboard Dock

Attach the menu to your Add button and the dock to the screen containing the composer. The dock shares the field’s focus binding, so tapping the field brings back the keyboard with the draft intact.

```swift
import SwiftUI
import KeyboardDock

struct QuickReplies: View {
    @State private var draft = ""
    @State private var open = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Button("Replies") { open = true }
                TextField("Message", text: $draft).focused($typing)
            }
            .padding()
        }
        .keyboardDock(isPresented: $open, focused: $typing) {
            Button("On my way!") {
                draft += "On my way!"
                typing = true
            }
        }
    }
}
```

The [attachment example](Components/KeyboardDock/Example.swift) combines a glass menu, instrument stickers and camera capture. The camera floats over the composer and fits the full preview at the active lens’s aspect ratio. Tap outside the card or pull the handle down to return to the draft. Photos, stickers and other custom panels still take the keyboard’s place.

Provide `NSCameraUsageDescription` in Info.plist for the camera. With no camera access, the button offers the system photo picker. The custom panel can contain any SwiftUI view, including your own photo grid.

Share one `KeyboardAttachmentSelection` across panels and give the same item a stable ID in every album. Pass `limit:` for a maximum or omit it for unlimited picks. Send `items` in selection order, then call `removeAll()` when sending succeeds. Your app owns the data and the send action.

## Tear-off calendar

```swift
import SwiftUI
import TearOffCalendar

struct DayPicker: View {
    @State private var day = Date()

    var body: some View {
        TearOffCalendar(selection: $day)
            .padding()
    }
}
```

Lift the lower-right corner a little and let go to stay on the same page. Pull farther to turn it. Browsing leaves the selected date in place. To drive a separate agenda, pass a second date binding with `month:`. The [example](Components/TearOffCalendar/Example.swift) shows how to mark individual days and keep their numbers visible.

## Dynamic Island pull-to-refresh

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
