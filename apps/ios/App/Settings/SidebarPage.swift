import SwiftUI

/// The pages in the sidebar, in order, with the ones left out below to add.
struct SidebarPage: View {
    @AppStorage(AppSettings.Key.tabOrder) private var tabOrderRaw = ""

    private var shown: [TabItem] { AppSettings.tabs(tabOrderRaw) }

    var body: some View {
        let shown = shown
        let others = TabItem.allCases.filter { !shown.contains($0) && $0 != .settings }
        return ThemedForm {
            Section {
                ForEach(shown) { item in
                    let staysShown = item.isLibrary && shown.filter(\.isLibrary).count == 1
                    #if os(iOS)
                    Label(item.title, systemImage: item.symbol).deleteDisabled(staysShown)
                    #else
                    HStack {
                        Label(item.title, systemImage: item.symbol)
                        Spacer()
                        if !staysShown {
                            Button {
                                tabOrderRaw = AppSettings.encode(shown.filter { $0 != item })
                            } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                                    .padding(6).contentShape(Rectangle()).padding(-6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(item.title)")
                            .help("Remove from the sidebar")
                        }
                    }
                    #endif
                }
                .onMove { from, to in
                    var list = shown
                    list.move(fromOffsets: from, toOffset: to)
                    tabOrderRaw = AppSettings.encode(list)
                }
                .onDelete { offsets in
                    var list = shown
                    list.remove(atOffsets: offsets)
                    tabOrderRaw = AppSettings.encode(list)
                }
            } header: {
                Text("Shown")
            } footer: {
                Text("Drag to reorder. Keep Kitchen, Recipes, or both. Settings is always in the sidebar.")
            }
            if !others.isEmpty {
                Section("More Pages") {
                    ForEach(others) { item in
                        Button {
                            tabOrderRaw = AppSettings.encode(shown + [item])
                        } label: {
                            HStack {
                                Label(item.title, systemImage: item.symbol).foregroundStyle(Color.primary)
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                            }
                            .contentShape(Rectangle())
                        }
                        #if os(macOS)
                        .buttonStyle(.plain)
                        #endif
                        .accessibilityLabel("Add \(item.title)")
                    }
                }
            }
        }
        .settingsForm()
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
        .settingsPage("Sidebar")
    }
}
