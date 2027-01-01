import RecipeKit
import SwiftUI

/// The Kitchen's sections, to show, hide and reorder. Edit Kitchen and Settings both show this list.
struct KitchenSectionsList: View {
    @EnvironmentObject private var discover: DiscoverController
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(AppSettings.Key.homeSections) private var orderRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenRaw = ""
    @AppStorage(AppSettings.Key.dismissedHomeCards) private var dismissedCardsRaw = ""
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
                    Toggle(isOn: Binding(
                        get: { !hidden.contains(section) },
                        set: { (orderRaw, hiddenRaw) = HomeSection.showing(section, $0, order: orderRaw, hidden: hiddenRaw) }
                    )) {
                        Label(section.title, systemImage: section.symbol)
                    }
                    .themedRow(raised: true)
                }
                .onMove { (orderRaw, hiddenRaw) = HomeSection.moving(listed, from: $0, to: $1, order: orderRaw, hidden: hiddenRaw) }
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
}

/// Edit Kitchen: the list on its own, over the Kitchen on iPhone and beside it elsewhere.
struct KitchenEditor: View {
    @AppStorage(AppSettings.Key.homeSections) private var orderRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenRaw = ""
    var hasSidebar = false
    /// Beside the Kitchen it has a heading of its own, as the bar above belongs to the page.
    var isBeside = false
    let done: () -> Void

    var body: some View {
        if isBeside {
            VStack(spacing: 0) {
                HStack {
                    reset
                    Spacer()
                    ConfirmButton(action: done).buttonBorderShape(.circle)
                }
                .overlay { Text("Edit Kitchen").appFont(.headline).accessibilityAddTraits(.isHeader) }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                KitchenSectionsList(hasSidebar: hasSidebar)
            }
        } else {
            NavigationStack {
                KitchenSectionsList(hasSidebar: hasSidebar)
                    .panelTitle("Edit Kitchen")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { reset }
                        ToolbarItem(placement: .confirmationAction) { ConfirmButton(action: done) }
                    }
            }
        }
    }

    private var reset: some View {
        Button("Reset") { withAnimation { orderRaw = ""; hiddenRaw = "" } }.disabled(orderRaw.isEmpty && hiddenRaw.isEmpty)
    }
}

/// The Kitchen's sections inside Settings.
struct HomeSettingsPage: View {
    @AppStorage(AppSettings.Key.homeSections) private var orderRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenRaw = ""
    var title = "Kitchen"

    var body: some View {
        KitchenSectionsList()
            .settingsPage(title)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Reset") { withAnimation { orderRaw = ""; hiddenRaw = "" } }.disabled(orderRaw.isEmpty && hiddenRaw.isEmpty)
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
                .background { Color(.systemGroupedBackground).ignoresSafeArea() }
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
