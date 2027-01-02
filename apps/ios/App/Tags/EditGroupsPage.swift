import RecipeKit
import SwiftUI

/// The tags one shelf splits into, if any: picked for it, or chosen, ordered and taken out by hand. Each change saves as it's made.
struct EditGroupsPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StoredTagKinds private var kinds
    let shelf: String

    private var name: String { CategoryTree.node(at: shelf, in: library.categoryTree)?.name ?? shelf }
    private var recipes: [Recipe] { RecipeCollection.category(shelf).filter(library.recipes) }

    var body: some View {
        let candidates = ShelfGrouping.candidates(recipes, on: shelf)
        let counts = Dictionary(candidates.map { ($0.tag.lowercased(), $0.count) }, uniquingKeysWith: max)
        let isGrouped = library.shelfGroups.isGrouped(shelf)
        let groups = library.groups(on: shelf, kinds: kinds).filter { counts[$0.lowercased()] != nil }
        let others = candidates.filter { candidate in !groups.contains { $0.caseInsensitiveCompare(candidate.tag) == .orderedSame } }
        ThemedList {
            Section {
                Toggle(isOn: Binding(get: { isGrouped }, set: { isOn in change { [shelf] in $0.setGrouped(isOn, for: shelf) } })) {
                    Text("Show Groups").appFont(.body, weight: .semibold)
                }
                .slidesIn(once: "groups.shown")
                if isGrouped { automatic(groups) }
            } footer: {
                if !isGrouped { Text("This shelf is one list.") }
            }
            if isGrouped {
                chosen(groups, counts: counts, hasOthers: !others.isEmpty)
                if !others.isEmpty { adding(others, to: groups) }
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .panelTitle("Groups in \(name)")
    }

    private func automatic(_ groups: [String]) -> some View {
        Toggle(isOn: Binding(get: { library.shelfGroups.chosen(for: shelf) == nil }, set: { isOn in
            let kept = library.shelfGroups.kept(for: shelf)
            change { [shelf] in $0.choose(isOn ? nil : kept.isEmpty ? groups : kept, for: shelf) }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Automatic").appFont(.body, weight: .semibold)
                Text("Picks groups from the tags these recipes have").appFont(.subheadline).foregroundStyle(.secondary)
            }
        }
        .slidesIn(once: "groups.automatic")
    }

    private func chosen(_ groups: [String], counts: [String: Int], hasOthers: Bool) -> some View {
        Section {
            ForEach(groups, id: \.self) { tag in
                HStack(spacing: 12) {
                    row(tag, count: counts[tag.lowercased()] ?? 0)
                        .accessibilityActions {
                            if tag != groups.first { Button("Move Up") { move(tag, by: -1, in: groups) } }
                            if tag != groups.last { Button("Move Down") { move(tag, by: 1, in: groups) } }
                        }
                    #if os(macOS)
                    Spacer(minLength: 0)
                    Button { save(groups.filter { $0 != tag }) } label: {
                        Image(systemName: "minus.circle.fill").appFont(.title3).foregroundStyle(.red).padding(6).contentShape(Rectangle()).padding(-6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(CategoryTree.displayName(tag))")
                    .help("Remove from the groups")
                    #endif
                }
            }
            .onMove { from, to in
                var groups = groups
                groups.move(fromOffsets: from, toOffset: to)
                save(groups, haptic: .drop)
            }
            .onDelete { offsets in
                var groups = groups
                groups.remove(atOffsets: offsets)
                save(groups)
            }
            if groups.isEmpty { Text(emptyText(hasTags: hasOthers)).foregroundStyle(.secondary).slidesIn(once: "groups.empty.\(shelf)") }
        } header: {
            Text("Groups").rises(once: "groups.heading")
        } footer: {
            if !groups.isEmpty {
                Text("A recipe in two groups shows in the first one. Everything else goes at the bottom.")
                    .fixedSize(horizontal: false, vertical: true)
                    .rises(once: "groups.footer")
            }
        }
    }

    private func adding(_ others: [ShelfGrouping.Candidate], to groups: [String]) -> some View {
        Section {
            ForEach(others, id: \.tag) { other in
                Button { save(groups + [other.tag]) } label: {
                    HStack(spacing: 12) {
                        row(other.tag, count: other.count)
                        Spacer(minLength: 0)
                        Image(systemName: "plus.circle.fill").appFont(.title3).foregroundStyle(.tint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(CategoryTree.displayName(other.tag)), \(RecipesHomeView.countText(other.count))")
            }
        } header: {
            Text("Add a Group").rises(once: "groups.add")
        }
    }

    private func row(_ tag: String, count: Int) -> some View {
        let style = ShelfStyle.of(tag, in: library, kinds: kinds)
        return HStack(spacing: 12) {
            FoodArt(style.food, size: 34)
                .frame(width: 44, height: 44)
                .background(style.paper.fill, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(CategoryTree.displayName(tag)).appFont(.body, weight: .semibold)
                Text(RecipesHomeView.countText(count)).appFont(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .slidesIn(once: "groups.\(shelf).\(tag)")
    }

    private func emptyText(hasTags: Bool) -> String {
        if !hasTags { return "These recipes have no other tags. File them on more shelves to group them here." }
        return library.shelfGroups.chosen(for: shelf) == nil ? "Groups wouldn't help here yet, so this shelf is one list." : "No groups, so this shelf is one list."
    }

    private func move(_ tag: String, by step: Int, in groups: [String]) {
        guard let index = groups.firstIndex(of: tag), groups.indices.contains(index + step) else { return }
        var groups = groups
        groups.swapAt(index, index + step)
        save(groups, haptic: .drop)
    }

    /// Groups no recipe here has are kept after the rest: a library still downloading hasn't got all its recipes.
    private func save(_ groups: [String], haptic: Haptic = .snap) {
        let present = Set(ShelfGrouping.candidates(recipes, on: shelf).map { $0.tag.lowercased() })
        let absent = library.groups(on: shelf, kinds: kinds).filter { !present.contains($0.lowercased()) }
        change(haptic) { [shelf] in $0.choose(groups + absent, for: shelf) }
    }

    private func change(_ haptic: Haptic = .snap, _ change: @escaping @Sendable (inout ShelfGroups) -> Void) {
        haptic.play()
        withAnimation(reduceMotion ? Motion.reduced : Motion.turn) { library.changeGroups(change) }
    }
}

extension RecipeLibrary {
    /// The tags `shelf` splits into, chosen by hand or picked for it.
    func groups(on shelf: String, kinds: TagKinds) -> [String] {
        shelfGroups.chosen(for: shelf) ?? ShelfGrouping.automatic(RecipeCollection.category(shelf).filter(recipes), on: shelf, shelves: kinds.shelves(in: categoryTree).map(\.path))
    }
}
