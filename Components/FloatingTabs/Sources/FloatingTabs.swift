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
/// On iOS 26 and later, the buttons use interactive Liquid Glass.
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
                bar(in: proxy.size)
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

    @ViewBuilder private func bar(in size: CGSize) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *), !opaque {
            scroller(in: size) {
                // The resting gap is just wider than the merge distance.
                GlassEffectContainer(spacing: 8) {
                    buttons { tab, active in
                        let tint = active ? contrastColor.opacity(0.32) : nil
                        label(for: tab, active: active)
                            .glassEffect(.regular.tint(tint).interactive(!reduced), in: .capsule)
                            // Replace the glass immediately under Reduce Motion. Keeping
                            // its identity lets the system animate the old bounds.
                            .id(reduced && active)
                    }
                }
            }
            // Allow vertical expansion under a finger without exposing offscreen tabs.
            .scrollClipDisabled()
            .padding(.vertical, 24)
            .clipped()
            .padding(.vertical, -24)
        } else {
            scroller(in: size) { fallbackButtons }
        }
        #else
        scroller(in: size) { fallbackButtons }
        #endif
    }

    private func scroller(in size: CGSize, @ViewBuilder content: () -> some View) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            content()
                .animation(reduced ? nil : .spring(response: 0.4, dampingFraction: 0.84), value: selection)
                .padding(.horizontal, 12)
                .frame(minWidth: size.width, minHeight: size.height)
        }
    }

    private var contrastColor: Color { scheme == .dark ? .black : .white }

    private func buttons<Label: View>(
        @ViewBuilder content: @escaping (FloatingTab<ID>, Bool) -> Label
    ) -> some View {
        HStack(spacing: 9) {
            ForEach(tabs) { tab in
                let active = selection == tab.id
                Button { selection = tab.id } label: {
                    content(tab, active)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(tab.title))
                .accessibilityAddTraits(active ? .isSelected : [])
                .id(tab.id)
            }
        }
    }

    private func label(for tab: FloatingTab<ID>, active: Bool) -> some View {
        let showName = active || tab.expanded || type.isAccessibilitySize
        return HStack(spacing: 0) {
            Image(systemName: tab.symbol)
                .font(.system(size: 20, weight: .semibold))
            // Keep the title inside its own tab as the neighboring glass contracts.
            Text(tab.title)
                .font(.system(.subheadline, design: .rounded).bold())
                .lineLimit(1)
                .fixedSize()
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .padding(.leading, 9)
                .opacity(showName ? 1 : 0)
                .animation(reduced ? nil : .easeOut(duration: 0.09).delay(showName ? 0.1 : 0), value: showName)
                .frame(width: showName ? nil : 0, alignment: .leading)
                .clipped()
        }
        .padding(.horizontal, showName ? 19 : 0)
        .frame(minWidth: 54, minHeight: type.isAccessibilitySize ? 76 : 54)
        .contentShape(Capsule())
    }

    private var fallbackButtons: some View {
        buttons { tab, active in
            label(for: tab, active: active)
                .foregroundColor(active ? contrastColor : .primary)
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
        }
    }
}
