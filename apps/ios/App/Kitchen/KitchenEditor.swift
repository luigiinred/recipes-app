import RecipeKit
import SwiftUI

/// The Kitchen's sections, to show, hide and reorder. Edit Kitchen and Settings both show this list.
struct KitchenSectionsList: View {
    @EnvironmentObject private var discover: DiscoverController
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(AppSettings.Key.homeSections) private var orderRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenRaw = ""
    @AppStorage(AppSettings.Key.dismissedHomeCards) private var dismissedCardsRaw = ""
    @AppStorage(AppSettings.Key.hiddenHighlights) private var hiddenHighlights: String?
    @State private var showsKinds = false
    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false
    /// An inspector is narrow on any device, so it's told rather than guessing from its own width.
    var hasSidebar: Bool?

    private var showsPages: Bool {
        #if os(iOS)
        !(hasSidebar ?? (sizeClass == .regular))
        #else
        false
        #endif
    }

    /// Only what can show here.
    private var listed: [HomeSection] {
        HomeSection.order(orderRaw).filter { section in
            (showsPages || !section.isPage) && (drinksEnabled || !section.needsDrinks) && (section != .discover || !discover.sources.isEmpty)
        }
    }

    var body: some View {
        let hidden = HomeSection.hidden(hiddenRaw, order: orderRaw)
        List {
            Section {
                ForEach(listed) { section in
                    Group {
                        if section == .today { highlights(isOn: isShown(section, hidden)) } else {
                            Toggle(isOn: isShown(section, hidden)) { Label(section.title, systemImage: section.symbol) }
                        }
                    }
                    .themedRow(raised: true)
                }
                .onMove { from, to in
                    hiddenHighlights = HomeSection.keptHighlights(hiddenHighlights, hidden: hiddenRaw)
                    (orderRaw, hiddenRaw) = HomeSection.moving(listed, from: from, to: to, order: orderRaw, hidden: hiddenRaw)
                }
            }
            if !dismissedCardsRaw.isEmpty {
                Section {
                    Button("Show Dismissed Cards") { withAnimation { dismissedCardsRaw = "" } }.themedRow(raised: true)
                }
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
    }

    private func isShown(_ section: HomeSection, _ hidden: Set<HomeSection>) -> Binding<Bool> {
        Binding { !hidden.contains(section) } set: { shown in
            hiddenHighlights = HomeSection.keptHighlights(hiddenHighlights, hidden: hiddenRaw)
            (orderRaw, hiddenRaw) = HomeSection.showing(section, shown, order: orderRaw, hidden: hiddenRaw)
        }
    }

    /// Its name opens a switch for each kind of page, in the same row so the row still moves as one.
    private func highlights(isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { withAnimation(Motion.turn) { showsKinds.toggle() } } label: {
                    HStack(spacing: 6) {
                        Label { Text(HomeSection.today.title).foregroundStyle(Color.primary) } icon: { Image(systemName: HomeSection.today.symbol).foregroundStyle(.tint) }
                        Image(systemName: "chevron.right").appFont(.caption, weight: .semibold).foregroundStyle(.secondary).rotationEffect(.degrees(showsKinds ? 90 : 0))
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose Highlights")
                .accessibilityValue(showsKinds ? "Expanded" : "Collapsed")
                Toggle(HomeSection.today.title, isOn: isOn).labelsHidden()
            }
            if showsKinds {
                let off = HomeSection.highlightsOff(HomeSection.keptHighlights(hiddenHighlights, hidden: hiddenRaw), hidden: "")
                ForEach(Highlights.Kind.switches) { kind in
                    Toggle(kind.title, isOn: Binding { !off.contains(kind) } set: { hiddenHighlights = Highlights.saved($0 ? off.subtracting([kind]) : off.union([kind])) })
                }
                .padding(.leading, 40)
                .disabled(!isOn.wrappedValue)
            }
        }
    }
}

/// Edit Kitchen: the list on its own, over the Kitchen on iPhone and beside it elsewhere.
struct KitchenEditor: View {
    var hasSidebar = false
    /// Beside the Kitchen it has a heading of its own, as the bar above belongs to the page.
    var isBeside = false
    let done: () -> Void

    var body: some View {
        if isBeside {
            VStack(spacing: 0) {
                HStack {
                    ResetKitchenButton()
                    Spacer()
                    ConfirmButton(action: done).buttonBorderShape(.circle)
                }
                .overlay { Text("Edit Kitchen").appFont(.headline).accessibilityAddTraits(.isHeader) }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                KitchenSectionsList(hasSidebar: hasSidebar).themedCanvas()
            }
        } else {
            NavigationStack {
                KitchenSectionsList(hasSidebar: hasSidebar)
                    .themedCanvas()
                    .panelTitle("Edit Kitchen")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { ResetKitchenButton() }
                        ToolbarItem(placement: .confirmationAction) { ConfirmButton(action: done) }
                    }
            }
        }
    }

}

private struct ResetKitchenButton: View {
    @AppStorage(AppSettings.Key.homeSections) private var orderRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenRaw = ""
    @AppStorage(AppSettings.Key.hiddenHighlights) private var hiddenHighlights: String?

    var body: some View {
        Button("Reset") { withAnimation { orderRaw = ""; hiddenRaw = ""; hiddenHighlights = nil } }
            .disabled(orderRaw.isEmpty && hiddenRaw.isEmpty && hiddenHighlights == nil)
    }
}

/// The Kitchen's sections inside Settings.
struct HomeSettingsPage: View {
    var title = "Kitchen"

    var body: some View {
        KitchenSectionsList()
            .settingsPage(title)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    ResetKitchenButton()
                }
            }
    }
}

/// The "…" button: Edit Kitchen and Settings.
private struct KitchenMenu: ViewModifier {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    @Environment(HomeBrowsing.self) private var browsing
    @State private var isEditing = false
    @State private var hasRoomBeside = false
    @State private var showsSettings = false

    private var hasSidebar: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }

    func body(content: Content) -> some View {
        beside(content)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Edit Kitchen", systemImage: "slider.horizontal.3") { isEditing = true }
                        Button("Settings", systemImage: "gearshape") {
                            #if os(macOS)
                            router.showsSettings = true
                            #else
                            showsSettings = true
                            #endif
                        }
                    } label: { Label("More", systemImage: "ellipsis") }
                    .tint(.primary)
                }
            }
            .onChange(of: router.editsKitchen, initial: true) { _, edits in
                guard edits else { return }
                isEditing = true
                router.editsKitchen = false
            }
            #if os(macOS)
            .panel(isPresented: $isEditing) { KitchenEditor(hasSidebar: true) { isEditing = false } }
            #else
            .sheet(isPresented: Binding { isEditing && !hasRoomBeside } set: { if !hasRoomBeside { isEditing = $0 } }) { KitchenEditor(hasSidebar: hasSidebar) { isEditing = false } }
            .sheet(isPresented: $showsSettings) { SettingsView() }
            #endif
    }

    @ViewBuilder
    private func beside(_ content: Content) -> some View {
        #if os(macOS)
        content
        #else
        HStack(spacing: 0) {
            content
            if isEditing, hasRoomBeside {
                HStack(spacing: 0) {
                    Divider()
                    KitchenEditor(hasSidebar: hasSidebar, isBeside: true) { isEditing = false }.frame(width: 360).tint(accent)
                }
                .background { (appearance.canvas ?? Color(.systemGroupedBackground)).ignoresSafeArea() }
                .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
        }
        .animation(reduceMotion ? Motion.reduced : Motion.settle, value: isEditing)
        .onChange(of: isEditing && hasRoomBeside) { browsing.editsBeside = $1 }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 740 && $0.size.height >= 500 && $0.verticalFold == nil } action: { hasRoomBeside = $0 }
        #endif
    }
}

extension View {
    @ViewBuilder
    func kitchenMenu(_ isOn: Bool) -> some View { if isOn { modifier(KitchenMenu()) } else { self } }
}
