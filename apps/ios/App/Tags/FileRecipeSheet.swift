import RecipeKit
import SwiftUI

/// Puts a recipe on shelves with a tap each. Nothing is saved until Done.
struct FileRecipeSheet: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @SheetDismiss private var dismiss
    @StoredTagKinds private var kinds
    let recipe: Recipe
    @State private var filing: RecipeFiling
    /// What the sheet opened with, suggestions included, so leaving without a change never asks.
    @State private var opening: [String]
    /// Names made here, which stay on offer even when the recipe is taken off them again.
    @State private var created: [String] = []
    @State private var facts: [RecipeFact] = []
    @State private var landed = 0
    @State private var naming = false
    @State private var newName = ""
    @State private var confirmingDiscard = false

    init(recipe: Recipe) {
        self.recipe = recipe
        _filing = State(initialValue: RecipeFiling(recipe.tags))
        _opening = State(initialValue: recipe.tags)
    }

    private var tree: [CategoryNode] {
        CategoryTree.build(from: library.recipes.flatMap(\.tags) + filing.tags + created, order: library.categoryOrder)
    }

    private var hasChanges: Bool { filing.differs(from: opening) }

    private func isFact(_ name: String, in tree: [CategoryNode]) -> Bool { CategoryTree.node(at: name, in: tree).map(kinds.isFact) ?? false }

    var body: some View {
        let tree = tree
        let shelves = kinds.shelves(in: tree)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    sentence(in: tree)
                    shelfGrid(shelves)
                    ForEach(shelves.filter { !$0.children.isEmpty && filing.contains($0.path) }) { sections($0) }
                    workedOut(tree)
                }
                .padding(20)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .themedCanvas()
            .panelTitle("File Recipe")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { if hasChanges { confirmingDiscard = true } else { dismiss() } } label: { Label("Close", systemImage: "xmark") }
                        .labelStyle(.iconOnly)
                        .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                            Button("Discard Changes", role: .destructive) { dismiss() }
                            Button("Keep Filing", role: .cancel) {}
                        }
                }
                ToolbarItem(placement: .confirmationAction) { ConfirmButton(action: done) }
            }
        }
        .asksBeforeDismissing(hasChanges) { confirmingDiscard = true }
        .sensoryFeedback(.impact(weight: .medium), trigger: landed)
        .alert("New Shelf", isPresented: $naming) {
            TextField("Name", text: $newName)
                #if os(iOS)
                .textInputAutocapitalization(.words)
                #endif
            Button("Cancel", role: .cancel) {}
            Button("Add", action: addShelf).disabled(CategoryTree.tags(from: newName).isEmpty)
        } message: {
            Text("Use a slash for a section, like Dinner/Pasta.")
        }
        .onAppear(perform: prepare)
        #if os(macOS)
        .sheetFrame(minWidth: 420, idealWidth: 520, minHeight: 480)
        #endif
    }

    // MARK: Pieces

    private func sentence(in tree: [CategoryNode]) -> some View {
        let places = filing.places { isFact($0, in: tree) }
        var text = AttributedString(places.isEmpty ? "Where does \(recipe.title) go?" : recipe.title)
        func add(_ words: String, isPicked: Bool = false) {
            var piece = AttributedString(words)
            if isPicked { piece[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = .accentColor }
            text += piece
        }
        for (index, place) in places.enumerated() {
            add(index == 0 ? " goes on " : index == places.count - 1 ? " and on " : ", on ")
            add(place.shelf, isPicked: true)
            guard !place.sections.isEmpty else { continue }
            add(", in ")
            for (position, section) in place.sections.enumerated() {
                if position > 0 { add(position == place.sections.count - 1 ? " and " : ", ") }
                add(section, isPicked: true)
            }
            if index < places.count - 1 { add(",") }
        }
        return FilingSentence(text: text)
            .contentTransition(reduceMotion ? .identity : .opacity)
    }

    private func shelfGrid(_ shelves: [CategoryNode]) -> some View {
        let styles = ShelfStyle.assign(to: shelves, recipes: library.recipes)
        let columns = typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 104, maximum: 180), spacing: 12)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(shelves) { shelf in
                let isOn = filing.contains(shelf.path)
                Button { toggle(shelf.path) } label: { FilingTile(name: shelf.name, style: styles[shelf.path.lowercased()] ?? .plain, isOn: isOn) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(shelf.name)
                    .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            }
            Button { newName = ""; naming = true } label: {
                VStack(spacing: 6) {
                    Image(systemName: "plus").appFont(.title3, weight: .semibold)
                    Text("New Shelf").appFont(.subheadline, weight: .semibold).multilineTextAlignment(.center)
                }
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 92)
                .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func sections(_ shelf: CategoryNode) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "In \(shelf.name)")
            ChipFlow {
                ForEach(CategoryTree.descendants(of: shelf)) { node in
                    let isOn = filing.contains(node.path)
                    Button { toggle(node.path) } label: {
                        Text(CategoryTree.components(node.path).dropFirst().joined(separator: " › ")).shelfChip(isOn: isOn)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private func workedOut(_ tree: [CategoryNode]) -> some View {
        let tagged = tree.filter { kinds.isFact($0) && filing.contains($0.path) }.map(\.name)
        let guesses = facts.filter { fact in fact.isGuess && !tagged.contains { RecipeTags.factName($0) == fact.name } && kinds.factNames(in: tree).contains(fact.name) }
        let others = kinds.factNames(in: tree).filter { name in
            !tagged.contains { $0 == name || RecipeTags.factName($0) == name } && !guesses.contains { $0.name == name }
        }
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Worked Out")
            ChipFlow {
                ForEach(tagged, id: \.self) { name in
                    Button { toggle(name) } label: { Text(name).shelfChip(isOn: true) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(.isSelected)
                }
                ForEach(guesses, id: \.self) { fact in
                    Button { toggle(tagName(for: fact.name, in: tree)) } label: { outlined(Text(fact.label)) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Adds \(fact.name) as a tag")
                }
                Menu {
                    ForEach(others, id: \.self) { name in Button(name) { toggle(tagName(for: name, in: tree)) } }
                } label: {
                    outlined(HStack(spacing: 6) { Image(systemName: "plus"); Text("Add") })
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityLabel("Add a Fact")
            }
            if !guesses.isEmpty {
                Text("Guessed from the ingredients, so don't rely on it for allergies or diets.")
                    .appFont(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func outlined(_ label: some View) -> some View {
        label
            .appFont(.subheadline, weight: .semibold)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1) }
            .contentShape(Rectangle().inset(by: -4))
    }

    // MARK: Filing

    /// The library's own spelling of a fact, where it has the tag.
    private func tagName(for fact: String, in tree: [CategoryNode]) -> String {
        tree.first { kinds.isFact($0) && RecipeTags.factName($0.name) == fact }?.name ?? fact
    }

    /// Shelves that fit come picked for a recipe with no tags yet.
    private func prepare() {
        facts = RecipeTags.facts(for: recipe)
        guard recipe.tags.isEmpty, opening.isEmpty else { return }
        let tree = tree
        for tag in RecipeTags.matching(library.tags, for: recipe) where !isFact(tag, in: tree) && !filing.contains(tag) { filing.toggle(tag) }
        opening = filing.tags
    }

    private func toggle(_ path: String) {
        withAnimation(reduceMotion ? Motion.reduced : Motion.place) { filing.toggle(path) }
        if filing.contains(path) { landed += 1 }
    }

    private func addShelf() {
        for name in CategoryTree.tags(from: newName) {
            created.append(name)
            if !filing.contains(name) { toggle(name) }
        }
    }

    private func done() {
        if filing.differs(from: recipe.tags) {
            var changed = library.recipe(id: recipe.id) ?? recipe
            changed.tags = filing.tags
            Task { await library.save(changed) }
        }
        dismiss()
    }
}

private struct FilingSentence: View {
    @Environment(\.appAccent) private var accent
    let text: AttributedString

    var body: some View {
        Text(tinted)
            .appFont(.title, weight: .semibold)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.updatesFrequently)
    }

    private var tinted: AttributedString {
        var tinted = text
        for run in text.runs where run.foregroundColor != nil { tinted[run.range].foregroundColor = accent }
        return tinted
    }
}

/// A shelf to put the recipe on. Picking it sets its food down and rings it.
private struct FilingTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    let style: ShelfStyle
    let isOn: Bool

    var body: some View {
        Text(name)
            .appFont(.subheadline, weight: .bold)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .allowsTightening(true)
            .multilineTextAlignment(.leading)
            .foregroundStyle(style.paper.label)
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .padding(.trailing, typeSize.isAccessibilitySize ? 76 : 0)
            .frame(maxWidth: .infinity, minHeight: 92, maxHeight: typeSize.isAccessibilitySize ? nil : 92, alignment: .bottomLeading)
            .background(alignment: .topTrailing) {
                FoodArt(style.food, size: 66, angle: .degrees(isOn || reduceMotion ? 0 : -6))
                    .scaleEffect(isOn || reduceMotion ? 1 : 0.9)
                    .offset(x: 8, y: -14)
            }
            .overlay(alignment: .topLeading) {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(style.paper.fill)
                        .frame(width: 24, height: 24)
                        .background(style.paper.label, in: Circle())
                        .padding(8)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .background(style.paper.fill)
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            .padding(isOn ? 5 : 0)
            .overlay { if isOn { RoundedRectangle(cornerRadius: Radius.medium + 4, style: .continuous).strokeBorder(Color.primary, lineWidth: 3) } }
            .contentShape(Rectangle())
    }
}

/// At the end of a recipe's tags: files it on the shelf it fits with one tap, or opens the sheet to choose.
struct FileChips: View {
    @EnvironmentObject private var library: RecipeLibrary
    @StoredTagKinds private var kinds
    let recipe: Recipe
    var onPhoto = false
    let choose: () -> Void
    @State private var suggestion: String?

    private var isUnfiled: Bool {
        let tree = library.categoryTree
        return !recipe.tags.contains { tag in
            let parts = CategoryTree.components(tag)
            return parts.count > 1 || !(CategoryTree.node(at: tag, in: tree).map(kinds.isFact) ?? false)
        }
    }

    var body: some View {
        Group {
            if isUnfiled, let suggestion {
                Button { file(in: suggestion) } label: { dashed(Text("File in \(CategoryTree.components(suggestion).last ?? suggestion)")) }
            }
            Button(action: choose) { dashed(Label(isUnfiled && suggestion == nil ? "File Recipe" : "File", systemImage: "plus").labelStyle(.titleAndIcon)) }
                .accessibilityLabel("File Recipe")
        }
        .buttonStyle(.plain)
        .task(id: recipe.tags) { suggest() }
    }

    private func dashed(_ label: some View) -> some View {
        label
            .appFont(.footnote, weight: .medium)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .overlay { Capsule().strokeBorder(onPhoto ? .white.opacity(0.55) : Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
            .foregroundStyle(onPhoto ? .white : Color.primary)
            .contentShape(Rectangle().inset(by: -7))
    }

    private func suggest() {
        guard isUnfiled else { suggestion = nil; return }
        let tree = library.categoryTree
        suggestion = RecipeTags.matching(library.tags, for: recipe)
            .filter { tag in !(CategoryTree.node(at: tag, in: tree).map { kinds.isFact($0) && CategoryTree.components(tag).count == 1 } ?? false) }
            .max { RecipeCollection.category($0).filter(library.recipes).count < RecipeCollection.category($1).filter(library.recipes).count }
    }

    private func file(in shelf: String) {
        let before = recipe.tags
        Task {
            await library.addTag(recipe.id, to: shelf)
            ToastCenter.shared.show("Filed in \(CategoryTree.components(shelf).last ?? shelf)") {
                guard var back = library.recipe(id: recipe.id) else { return }
                back.tags = before
                await library.save(back)
            }
        }
    }
}
