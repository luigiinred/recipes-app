import RecipeKit
import SwiftUI

/// Everything that's rarely changed, in one list. Where there's room, the look sits beside it.
struct SettingsView: View {
    @EnvironmentObject private var mealie: MealieSyncController
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.savedSettings) private var savedSettings
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @AppStorage(AppSettings.Key.appearance) private var appearance = Appearance.system
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyle = RatingStyle.favorites.rawValue
    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false
    @AppStorage(AppSettings.Key.tabOrder) private var tabOrderRaw = ""
    /// The iPhone opens Settings as a sheet; iPad and Mac keep it in their sidebar.
    var inSheet = true
    var listing = AppStoreLink.listing
    var writeReview = AppStoreLink.writeReview
    @Environment(RatingStore.self) private var ratings: RatingStore?
    @State private var older: [OlderSetting] = []

    private static let twoColumnWidth: CGFloat = 700

    private var isShort: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    private var hasKitchen: Bool { inSheet || AppSettings.tabs(tabOrderRaw).contains(.home) }

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                if space.size.width >= Self.twoColumnWidth, !typeSize.isAccessibilitySize {
                    HStack(spacing: 0) {
                        ScrollView { AppearanceChoices().padding(.horizontal, 20).padding(.vertical, 16) }
                            .scrollBounceBehavior(.basedOnSize)
                            .frame(maxWidth: isShort ? 360 : .infinity)
                        list(showsAppearance: false)
                    }
                    .frame(maxWidth: 1000)
                    .frame(maxWidth: .infinity)
                } else {
                    list(showsAppearance: true)
                }
            }
            .groupedPage()
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if inSheet { ToolbarItem(placement: .confirmationAction) { ConfirmButton { dismiss() } } }
            }
            .onAppear { older = OlderSetting.changed(in: savedSettings) }
        }
        .modifier(SheetToasts(isOn: inSheet))
        .appTheme()
        #if os(macOS)
        .panelHost(sidebar: .constant(.detailOnly))
        #endif
    }

    private func list(showsAppearance: Bool) -> some View {
        ThemedForm {
            Section {
                if showsAppearance {
                    NavigationLink { AppearanceSettingsPage() } label: {
                        LabeledContent { Text(appearance.title) } label: { Label("Appearance", systemImage: "paintpalette").labelStyle(.settings) }
                    }
                }
                if hasKitchen {
                    Button(action: editKitchen) { Label("Edit Kitchen", systemImage: "house") }
                }
                if !inSheet {
                    NavigationLink { SidebarPage() } label: { Label("Sidebar", systemImage: "sidebar.leading") }
                }
            }
            Section {
                NavigationLink { MealsPage() } label: { Label("Meals & Notifications", systemImage: "calendar") }
                Picker(selection: $ratingStyle) {
                    ForEach(RatingStyle.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                } label: {
                    Label("Mark Recipes With", systemImage: ratingStyle == RatingStyle.stars.rawValue ? "star" : "heart").labelStyle(.settings)
                }
                .settingsPicker()
                Toggle(isOn: $drinksEnabled) {
                    Label { SettingsTitle("Drinks", detail: "Cocktails in Discover, search and the Kitchen") } icon: { Image(systemName: "wineglass") }.labelStyle(.settings)
                }
            }
            Section {
                NavigationLink { SyncPage() } label: {
                    LabeledContent { if mealie.refusedDeletions != nil { Text("Paused") } } label: {
                        Label("Sync & Sharing", systemImage: "arrow.triangle.2.circlepath").labelStyle(.settings)
                    }
                }
                NavigationLink { YourDataPage() } label: { Label("Your Data", systemImage: "externaldrive") }
                if !older.isEmpty {
                    NavigationLink { OlderSettingsPage(settings: older) } label: {
                        LabeledContent { Text(older.count.formatted()) } label: { Label("Older Settings", systemImage: "clock.arrow.circlepath").labelStyle(.settings) }
                    }
                }
            }
            Section {
                if let writeReview {
                    Link(destination: writeReview) { Label("Leave a Review", systemImage: "star.bubble").labelStyle(.settingsAction) }
                        .environment(\.openURL, OpenURLAction { _ in
                            ratings?.leftReview()
                            return .systemAction
                        })
                }
                NavigationLink { AboutPage(listing: listing) } label: { Label("About & Feedback", systemImage: "info.circle") }
            } footer: {
                Text("Recipes is free, open source, and will never show you an ad.")
            }
        }
        .settingsForm()
        .settingsSpacing()
    }

    private func editKitchen() {
        if inSheet { dismiss() }
        router.editsKitchen = true
    }
}

/// The window's own toasts are covered by a sheet.
private struct SheetToasts: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.toastHost() } else { content }
    }
}
