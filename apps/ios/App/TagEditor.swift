import RecipeKit
import SwiftUI

/// Chips for the current tags, a field that adds one on Return or comma, and every tag in the library to tap.
struct TagEditor: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Binding var tags: [String]
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !tags.isEmpty {
                ChipFlow {
                    ForEach(tags, id: \.self) { tag in
                        Button { remove(tag) } label: {
                            HStack(spacing: 6) {
                                Text(CategoryTree.displayName(tag))
                                Image(systemName: "xmark").appFont(.caption2, weight: .bold)
                            }
                            .appFont(.callout, weight: .medium)
                            .tagChip()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(CategoryTree.displayName(tag))")
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                TextField("Add a new tag", text: $draft)
                    .focused($focused)
                    .onSubmit { commit(); focused = true }
                    .onChange(of: draft) { _, value in
                        if value.contains(",") { commit() }
                    }
                    #if os(iOS)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    #endif
                if !CategoryTree.normalized(draft).isEmpty {
                    Button("Add") { commit() }
                        .appFont(.callout, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .onTapGesture { focused = true }
            if !suggestions.isEmpty {
                Text(libraryTags.isEmpty ? "Suggestions" : "Your tags")
                    .appFont(.caption, weight: .medium)
                    .foregroundStyle(.secondary)
                ChipFlow {
                    ForEach(suggestions, id: \.self) { tag in
                        Button { add(tag) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus").appFont(.caption2, weight: .bold)
                                Text(CategoryTree.displayName(tag))
                            }
                            .appFont(.callout)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                            .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(CategoryTree.displayName(tag))")
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var libraryTags: [String] { library.tags }

    /// Every tag already on a recipe.
    private var suggestions: [String] {
        let query = draft.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        return libraryTags.filter { tag in
            !contains(tag) && seen.insert(tag.lowercased()).inserted
                && (query.isEmpty || CategoryTree.displayName(tag).localizedCaseInsensitiveContains(query))
        }
    }

    private func contains(_ tag: String) -> Bool {
        tags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
    }

    private func add(_ tag: String) {
        let normalized = CategoryTree.normalized(tag)
        if !normalized.isEmpty, !contains(normalized) { tags.append(normalized) }
        draft = ""
    }

    private func commit() {
        CategoryTree.tags(from: draft).forEach(add)
        draft = ""
    }

    private func remove(_ tag: String) {
        tags.removeAll { $0 == tag }
    }
}

/// The quiet capsule a tag sits in.
struct TagChip: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.well, in: Capsule())
            .foregroundStyle(Color.primary)
    }
}

extension View {
    func tagChip() -> some View { modifier(TagChip()) }
}
