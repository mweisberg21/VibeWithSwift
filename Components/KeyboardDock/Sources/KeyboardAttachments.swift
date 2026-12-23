import SwiftUI

/// A draft's attachments in selection order. Share one binding across all pickers.
/// Give the same item the same ID in different albums and each new capture a fresh ID.
public struct KeyboardAttachmentSelection<Item: Identifiable> {
    /// The attachments to send, in the order they were added.
    public private(set) var items: [Item] = []
    private let limit: Int?

    /// Creates an empty selection. Omit the limit for unlimited selection.
    /// A limit of zero disables additions.
    public init(limit: Int? = nil) {
        self.limit = limit.map { max(0, $0) }
    }

    /// How many more items can be added, or nil for unlimited selection.
    public var remainingCapacity: Int? {
        limit.map { $0 - items.count }
    }

    /// The item's one-based badge number, or nil if it isn't selected.
    public func position(of item: Item) -> Int? {
        items.firstIndex { $0.id == item.id }.map { $0 + 1 }
    }

    /// Appends a new attachment. Returns false for duplicate IDs or a full selection.
    @discardableResult
    public mutating func append(_ item: Item) -> Bool {
        guard remainingCapacity != 0, position(of: item) == nil else { return false }
        items.append(item)
        return true
    }

    /// Removes one attachment by identity, preserving the order of the others.
    public mutating func remove(_ item: Item) {
        items.removeAll { $0.id == item.id }
    }

    /// Clears the draft while keeping its configured limit.
    public mutating func removeAll() {
        items.removeAll()
    }
}

/// A selectable tile with an ordered badge. Selected tiles remain tappable at the limit.
public struct KeyboardAttachmentButton<Item: Identifiable, Label: View>: View {
    private let item: Item
    @Binding private var selection: KeyboardAttachmentSelection<Item>
    private let label: Label

    /// Uses the host's thumbnail as the button label.
    public init(_ item: Item, selection: Binding<KeyboardAttachmentSelection<Item>>,
                @ViewBuilder label: () -> Label) {
        self.item = item
        _selection = selection
        self.label = label()
    }

    public var body: some View {
        let position = selection.position(of: item)
        let unavailable = position == nil && selection.remainingCapacity == 0
        Button {
            if selection.position(of: item) != nil {
                selection.remove(item)
            } else {
                selection.append(item)
            }
        } label: {
            label
                .overlay(alignment: .bottomTrailing) {
                    if let position {
                        Text(verbatim: String(position))
                            .font(.footnote.bold().monospacedDigit())
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .frame(minWidth: 25, minHeight: 25)
                            .background(Color.blue, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                            .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                            .padding(7)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(unavailable)
        .opacity(unavailable ? 0.45 : 1)
        .accessibilityValue(position.map { Text("Selected \($0)") } ?? Text(""))
        .accessibilityAddTraits(position == nil ? [] : .isSelected)
    }
}

/// A horizontal row of removable previews. Place it above the composer, inside the dock.
/// The row collapses when the selection is empty.
public struct KeyboardAttachmentTray<Item: Identifiable, Thumbnail: View>: View {
    private enum ScrollTarget { case end }

    @Binding private var selection: KeyboardAttachmentSelection<Item>
    private let thumbnail: (Item) -> Thumbnail
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// Renders each attachment with the supplied square thumbnail.
    public init(selection: Binding<KeyboardAttachmentSelection<Item>>,
                @ViewBuilder thumbnail: @escaping (Item) -> Thumbnail) {
        _selection = selection
        self.thumbnail = thumbnail
    }

    public var body: some View {
        if !selection.items.isEmpty {
            GeometryReader { bounds in
                let side = max(44, bounds.size.height - 14)
                ScrollViewReader { scroll in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(selection.items) { item in
                                thumbnail(item)
                                    .frame(width: side, height: side)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(alignment: .topTrailing) {
                                        removeButton(for: item)
                                    }
                            }
                            Color.clear.frame(width: 6).id(ScrollTarget.end)
                        }
                        .padding(.leading, 16)
                    }
                    .task(id: selection.items.last?.id) {
                        // Coalesce rapid picks and let the keyboard finish its handoff.
                        // Scrolling during that transition can reset the horizontal offset.
                        guard selection.items.count > 1 else { return }
                        do { try await Task.sleep(nanoseconds: 260_000_000) } catch { return }
                        withAnimation(reduced ? nil : .easeOut(duration: 0.2)) {
                            scroll.scrollTo(ScrollTarget.end, anchor: .trailing)
                        }
                    }
                }
            }
            .frame(minHeight: 58, idealHeight: 86, maxHeight: 86)
        }
    }

    private func removeButton(for item: Item) -> some View {
        Button {
            selection.remove(item)
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.white, .black.opacity(0.78))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove attachment")
        .accessibilityValue(Text("\(selection.position(of: item) ?? 0) of \(selection.items.count)"))
        .offset(x: 7, y: -7)
    }
}
