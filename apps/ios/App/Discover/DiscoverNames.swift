import RecipeKit
import SwiftUI

/// What Discover shows: everything new, or one place you follow.
enum DiscoverName: Hashable {
    case all
    case site(String)
    case cookbook(UUID)
}

struct DiscoverNameItem: Identifiable, Equatable {
    let id: DiscoverName
    let title: String
    var new = 0
    var spoken: String { new > 0 ? "\(title), \(new) new" : title }
}

/// The names across the top of Discover. At the largest text they're one menu.
struct DiscoverNames: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let items: [DiscoverNameItem]
    @Binding var selected: DiscoverName
    var margin: CGFloat
    var showsDrinks = false
    let menu: (DiscoverName) -> AnyView
    @State private var showingDrinks = false

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize { picker } else { capsules }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .navigationDestination(isPresented: $showingDrinks) { DrinksView() }
    }

    private var capsules: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { item in
                        Button { select(item.id) } label: { capsule(item, isSelected: selected == item.id) }
                            .buttonStyle(.plain)
                            .contextMenu { menu(item.id) }
                            .accessibilityLabel(item.spoken)
                            .accessibilityAddTraits(selected == item.id ? .isSelected : [])
                            .id(item.id)
                    }
                    if showsDrinks {
                        Button { showingDrinks = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "wineglass").imageScale(.small)
                                Text("Drinks")
                            }
                            .modifier(NameCapsule(isSelected: false))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, margin)
            }
            .scrollClipDisabled()
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: selected, initial: true) { _, name in proxy.scrollTo(name, anchor: .center) }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                // A link chooses a name during the first layout, before the row can scroll.
                Task { proxy.scrollTo(selected, anchor: .center) }
            }
        }
    }

    private func capsule(_ item: DiscoverNameItem, isSelected: Bool) -> some View {
        HStack(spacing: 6) {
            Text(item.title).lineLimit(1)
            if item.new > 0 { Text("\(item.new)").fontWeight(.regular).monospacedDigit().opacity(0.7) }
        }
        .modifier(NameCapsule(isSelected: isSelected))
    }

    private var picker: some View {
        Menu {
            Picker("Show", selection: $selected.animation(Motion.turn)) {
                ForEach(items) { Text($0.new > 0 ? "\($0.title) (\($0.new))" : $0.title).tag($0.id) }
            }
            if showsDrinks { Button("Drinks", systemImage: "wineglass") { showingDrinks = true } }
        } label: {
            HStack {
                Text(items.first { $0.id == selected }?.title ?? "All").fontWeight(.semibold).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .appFont(.body)
            .padding(.horizontal, 20)
            .frame(minHeight: 56)
            .background(.well, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, margin)
    }

    private func select(_ name: DiscoverName) { withAnimation(Motion.turn) { selected = name } }
}

private struct NameCapsule: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .appFont(.subheadline, weight: .semibold)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .foregroundStyle(isSelected ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
            .background { if isSelected { Capsule().fill(.primary) } else { Capsule().fill(.well) } }
            .frame(maxWidth: 260)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}
