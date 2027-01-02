import RecipeKit
import SwiftUI

#if os(iOS)
/// The chips above the search bar, to add, remove and reorder. Opened from the end of the chips.
struct QuickFiltersSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            QuickFiltersList()
                .toolbar { ToolbarItem(placement: .confirmationAction) { ConfirmButton { dismiss() } } }
        }
        .appTheme()
    }
}

/// Which quick filter chips the Search tab shows, in order: the built-in filters and any tags.
private struct QuickFiltersList: View {
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.quickChips) private var raw = QuickChip.raw(QuickChip.defaults)
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyleRaw = RatingStyle.favorites.rawValue

    private var style: RatingStyle { RatingStyle(rawValue: ratingStyleRaw) ?? .favorites }
    private var chips: [QuickChip] { QuickChip.parse(raw) }

    var body: some View {
        ThemedList {
            Section {
                ForEach(chips, id: \.self) { chip in
                    Label(chip.title(style), systemImage: chip.symbol(style))
                }
                .onMove { from, to in
                    var chips = chips
                    chips.move(fromOffsets: from, toOffset: to)
                    raw = QuickChip.raw(chips)
                }
                .onDelete { offsets in
                    var chips = chips
                    chips.remove(atOffsets: offsets)
                    raw = QuickChip.raw(chips)
                }
            } header: {
                Text("Shown")
            } footer: {
                Text(chips.isEmpty ? "No quick filters show above the search bar." : "Drag to reorder. Filters that are on move to the front as icons.")
            }
            let filters = QuickFilter.allCases.map(QuickChip.filter).filter { !chips.contains($0) }
            if !filters.isEmpty {
                Section("Filters") {
                    ForEach(filters, id: \.self) { add($0) }
                }
            }
            let tags = flattened(library.categoryTree).map { QuickChip.tag($0.path) }.filter { !chips.contains($0) }
            if !tags.isEmpty {
                Section("Tags") {
                    ForEach(tags, id: \.self) { chip in
                        if case .tag(let path) = chip { add(chip, title: CategoryTree.displayName(path)) }
                    }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .settingsForm()
        .settingsPage("Quick Filters")
    }

    private func add(_ chip: QuickChip, title: String? = nil) -> some View {
        Button {
            withAnimation { raw = QuickChip.raw(chips + [chip]) }
        } label: {
            Label {
                Text(title ?? chip.title(style)).foregroundStyle(Color.primary)
            } icon: {
                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
            }
            .labelStyle(.titleAndIcon)
        }
    }

    private func flattened(_ nodes: [CategoryNode]) -> [CategoryNode] {
        nodes.flatMap { [$0] + flattened($0.children) }
    }
}
#endif
