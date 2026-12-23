import SwiftUI

/// A tab with an accessible name and an SF Symbol. The selected tab shows
/// its title. Set expanded to keep the title visible when deselected too.
public struct FloatingTab<ID: Hashable>: Identifiable {
    /// A stable identifier used by the selection binding.
    public let id: ID
    let title: LocalizedStringKey
    let symbol: String
    let expanded: Bool

    /// Give each tab in the same bar a distinct ID.
    public init(_ title: LocalizedStringKey, systemImage: String, id: ID, expanded: Bool = false) {
        self.id = id
        self.title = title
        self.symbol = systemImage
        self.expanded = expanded
    }
}

/// Floating destination buttons. Switching the binding moves the selection
/// between circles and capsules without taking ownership of navigation.
public struct FloatingTabs<ID: Hashable>: View {
    private let tabs: [FloatingTab<ID>]
    @Binding private var selection: ID
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var space

    /// Add to the bottom safe-area inset of the app's content.
    public init(_ tabs: [FloatingTab<ID>], selection: Binding<ID>) {
        self.tabs = tabs
        self._selection = selection
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(tabs) { tab in
                            tabButton(tab)
                                .id(tab.id)
                        }
                    }
                    .animation(reduced ? nil : .spring(response: 0.4, dampingFraction: 0.84), value: selection)
                    .padding(.horizontal, 8)
                    .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
                }
                .onAppear { scroll.scrollTo(selection, anchor: .center) }
                .onChange(of: selection) { index in
                    withAnimation(reduced ? nil : .easeOut(duration: 0.23)) {
                        scroll.scrollTo(index, anchor: .center)
                    }
                }
            }
        }
        .frame(height: type.isAccessibilitySize ? 94 : 66)
    }

    private func tabButton(_ tab: FloatingTab<ID>) -> some View {
        let active = selection == tab.id
        let showName = active || tab.expanded || type.isAccessibilitySize
        let inverse: Color = scheme == .dark ? .black : .white
        return Button { selection = tab.id } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 20, weight: .semibold))
                if showName {
                    Text(tab.title)
                        .font(.system(.subheadline, design: .rounded).bold())
                        .lineLimit(1)
                        .fixedSize()
                        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                        .transition(reduced ? .identity : .opacity)
                }
            }
            .padding(.horizontal, showName ? 19 : 0)
            .frame(minWidth: 54, minHeight: type.isAccessibilitySize ? 76 : 54)
            .foregroundColor(active ? inverse : .primary)
            .background {
                if active {
                    Capsule().fill(Color.primary).matchedGeometryEffect(id: "selection", in: space)
                }
            }
            .background {
                if opaque {
                    Capsule().fill(Color(uiColor: .secondarySystemBackground))
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.14)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
