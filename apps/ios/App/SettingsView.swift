import ImagePlayground
import RecipeKit
import SwiftUI
import UserNotifications

enum SettingsPage: Hashable {
    case layout, recipes, planner, groceries, discover, mealie, features, notifications, theme, intelligence, data, about
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    var inSheet = true
    /// iPad: the pages sit in a sidebar next to the page you pick, instead of being pushed.
    var splitsPages = false
    /// Fixed Apple Intelligence state for previews and snapshots, so they don't depend on the machine.
    var intelligenceOverride: (status: AppleIntelligence.Status, imagePlayground: Bool)?
    var listing = AppStoreLink.listing
    var writeReview = AppStoreLink.writeReview

    @State private var showingTour = false
    @State private var page: SettingsPage? = .recipes

    var body: some View {
        Group {
            if splitsPages { split } else { stack }
        }
        .appTheme()
        #if os(iOS)
        .fullScreenCover(isPresented: $showingTour) { OnboardingView { showingTour = false } }
        #else
        .sheet(isPresented: $showingTour) { OnboardingView { showingTour = false } }
        #endif
        #if os(macOS)
        .panelHost(sidebar: .constant(.detailOnly))
        .frame(minWidth: inSheet ? 760 : nil, minHeight: inSheet ? 520 : nil)
        #endif
    }

    private var stack: some View {
        NavigationStack {
            ThemedForm { rows }
                .formStyle(.grouped)
                .settingsSpacing()
                .themedCanvas()
                .navigationTitle("Settings")
                #if os(iOS)
                .navigationBarTitleDisplayMode(inSheet ? .inline : .large)
                #endif
                .toolbar {
                    if inSheet { ToolbarItem(placement: .confirmationAction) { ConfirmButton { dismiss() } } }
                }
                .navigationDestination(for: SettingsPage.self) { destination($0) }
        }
    }

    private var split: some View {
        NavigationSplitView {
            List(selection: $page) { rows }
                .settingsSpacing()
                .themedCanvas()
                .navigationTitle("Settings")
                .navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 460)
                #if os(iOS)
                .toolbar(removing: .sidebarToggle)
                #endif
        } detail: {
            NavigationStack {
                if let page { destination(page) } else { EmptyStateView(symbol: "gearshape", title: "Settings") }
            }
        }
    }

    @ViewBuilder
    private var rows: some View {
        Section {
            NavigationLink(value: SettingsPage.layout) { Label("Layout", systemImage: "square.grid.3x1.below.line.grid.1x2") }
            NavigationLink(value: SettingsPage.theme) { Label("Appearance", systemImage: "paintpalette") }
        }
        Section {
            NavigationLink(value: SettingsPage.recipes) { Label("Recipes", systemImage: "book.closed") }
            NavigationLink(value: SettingsPage.planner) { TabRowLabel(tab: .plan) }
            NavigationLink(value: SettingsPage.groceries) { TabRowLabel(tab: .groceries) }
            NavigationLink(value: SettingsPage.discover) { TabRowLabel(tab: .feeds) }
            NavigationLink(value: SettingsPage.mealie) { Label("Mealie", image: "MealieLogo") }
        }
        Section {
            NavigationLink(value: SettingsPage.features) { Label("Features", systemImage: "switch.2") }
            NavigationLink(value: SettingsPage.notifications) { Label("Notifications", systemImage: "bell") }
            NavigationLink(value: SettingsPage.intelligence) { Label("Apple Intelligence", systemImage: "sparkles") }
            NavigationLink(value: SettingsPage.data) { Label("Data & Developer", systemImage: "externaldrive") }
        }
        Section {
            if let writeReview {
                Link(destination: writeReview) {
                    #if os(iOS)
                    Label { Text("Leave a Review").foregroundStyle(Color.primary) } icon: { Image(systemName: "star.bubble").foregroundStyle(.tint) }
                    #else
                    Label("Leave a Review", systemImage: "star.bubble").foregroundStyle(Color.primary)
                    #endif
                }
            }
            NavigationLink(value: SettingsPage.about) { Label("About & Feedback", systemImage: "info.circle") }
        } footer: {
            Text("Recipes is free, open source, and will never show you an ad.")
        }
    }

    @ViewBuilder
    private func destination(_ page: SettingsPage) -> some View {
        switch page {
        case .layout:
            TabsSettingsPage()
        case .recipes: RecipesSettingsPage()
        case .planner: PlannerSettingsPage()
        case .groceries: GroceriesSettingsPage()
        case .discover: DiscoverSettingsPage()
        case .mealie: MealieSettingsPage()
        case .features: FeaturesSettingsPage()
        case .notifications: RemindersSettingsPage()
        case .theme: AppearanceSettingsPage()
        case .intelligence: IntelligenceSettingsPage(override: intelligenceOverride)
        case .data: DataSettingsPage()
        case .about: AboutSettingsPage(listing: listing) { showingTour = true }
        }
    }
}

/// Feeds you follow and where search looks online.
private struct DiscoverSettingsPage: View {
    var body: some View {
        ThemedForm {
            Section {
                NavigationLink { RecipeFeedsPage(showsTabToggle: true) } label: {
                    Label("Feeds", systemImage: "dot.radiowaves.up.forward")
                }
                NavigationLink { SearchSettingsPage() } label: {
                    Label("Search Sources", systemImage: "magnifyingglass")
                }
            } footer: {
                Text("Recipe sites, blogs and YouTube channels you follow, and where search looks online.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Discover")
    }
}

/// Optional parts of the app you can turn on.
struct FeaturesSettingsPage: View {
    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false

    var body: some View {
        ThemedForm {
            Section {
                Toggle(isOn: $drinksEnabled) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Drinks")
                            Text("Powered by TheCocktailDB").appFont(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "wineglass")
                    }
                }
            } footer: {
                Text("Browse cocktails by spirit or ingredient in Discover, see matching drinks when you search, and keep your favorites in the Kitchen.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Features")
    }
}

/// Sharing, feedback, the welcome tour and the source code.
private struct AboutSettingsPage: View {
    let listing: URL?
    let showTour: () -> Void

    var body: some View {
        ThemedForm {
            if let listing {
                Section {
                    ShareLink(
                        item: listing,
                        message: Text("I keep all my recipes in Recipes. It's free, open source, and has no ads or account.")
                    ) { Label("Tell a Friend Who Cooks", systemImage: "heart") }
                } footer: {
                    Text("Word of mouth is our whole marketing budget, and a kind review is how the next home cook finds us.")
                }
            }
            Section {
                Link(destination: FeedbackLink.url(for: .bug)) { Label("Report a Bug", systemImage: "ladybug").foregroundStyle(.tint) }
                Link(destination: FeedbackLink.url(for: .feature)) { Label("Suggest a Change", systemImage: "lightbulb").foregroundStyle(.tint) }
            } header: {
                Text("Feedback")
            } footer: {
                Text("Opens a ready-to-fill GitHub issue with your app version and system already added. Nothing from your recipes is included. You'll need a free GitHub account to send it.")
            }
            Section {
                Button(action: showTour) { Label("Show Welcome Tour", systemImage: "sparkles") }
                Link(destination: URL(string: "https://github.com/luigiinred/recipes-app")!) {
                    Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right").foregroundStyle(.tint)
                }
            }
        }
        .formStyle(.grouped)
        .settingsPage("About & Feedback")
    }
}

private struct RecipesSettingsPage: View {
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyle = RatingStyle.favorites.rawValue
    @AppStorage(AppSettings.Key.showDeleteSwipe) private var showDeleteSwipe = false
    @AppStorage(AppSettings.Key.recipeDetails) private var recipeDetailsRaw = RecipeDetail.raw(RecipeDetail.defaults)
    @AppStorage(AppSettings.Key.keepAwake) private var keepAwake = true
    @AppStorage(AppSettings.Key.remembersSort) private var remembersSort = true
    @AppStorage(AppSettings.Key.defaultSort) private var defaultSort = RecipeSort.recent

    var body: some View {
        ThemedForm {
            Section {
                Picker("Mark Recipes With", selection: $ratingStyle) {
                    ForEach(RatingStyle.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
            } header: {
                Text("Browsing")
            } footer: {
                Text("Favorites are a heart on the recipes you love. Star ratings give each recipe one to five stars, and Top Rated lists the 4 and 5 star ones. Both are always in a recipe’s ⋯ menu, and switching never deletes either.")
            }
            Section {
                ForEach(RecipeDetail.allCases, id: \.self) { detail in
                    Toggle(isOn: Binding(
                        get: { RecipeDetail.parse(recipeDetailsRaw).contains(detail) },
                        set: { on in
                            var details = RecipeDetail.parse(recipeDetailsRaw)
                            if on { details.insert(detail) } else { details.remove(detail) }
                            recipeDetailsRaw = RecipeDetail.raw(details)
                        }
                    )) {
                        Label(detail.title, systemImage: detail.symbol)
                    }
                }
            } header: {
                Text("Recipe Details")
            } footer: {
                Text("What shows under each recipe's title in cards and lists.")
            }
            #if os(iOS)
            Section {
                NavigationLink { QuickFiltersSettingsPage() } label: {
                    Label("Quick Filters", systemImage: "line.3.horizontal.decrease.circle")
                }
            } header: {
                Text("Search")
            } footer: {
                Text("The buttons above the search bar. Choose which filters and tags they show and in what order.")
            }
            #endif
            Section {
                Toggle("Remember Last Sort", isOn: $remembersSort)
                if !remembersSort {
                    Picker("Default Sort", selection: $defaultSort) {
                        ForEach(RecipeSort.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                }
            } header: {
                Text("Sorting")
            } footer: {
                Text(remembersSort
                     ? "The Recipes home keeps the last sort you chose."
                     : "The Recipes home opens sorted this way each time, and a sort you choose lasts until you leave the app.")
            }
            Section {
                Toggle("Show Delete", isOn: $showDeleteSwipe)
            } header: {
                Text("Swipe Actions")
            } footer: {
                Text("Swipe a recipe left for Up Next and Favorite. Turn this on to add Delete, which always asks before removing anything.")
            }
            Section {
                Toggle("Keep the Screen Awake", isOn: $keepAwake)
            } header: {
                Text("Cook Mode")
            } footer: {
                Text("Stops the screen from locking while you're following a recipe.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Recipes")
    }
}

/// Which sections the Home page shows, in order.
struct HomeSettingsPage: View {
    var title = "Kitchen"
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(AppSettings.Key.homeSections) private var orderRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenRaw = ""
    @AppStorage(AppSettings.Key.dismissedHomeCards) private var dismissedCardsRaw = ""
    @AppStorage(AppSettings.Key.homeTipDismissed) private var homeTipDismissed = false

    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false

    /// On iPhone, Home's page tiles sit in this list too; iPad gets around with its sidebar instead.
    private var showsPages: Bool {
        #if os(iOS)
        sizeClass != .regular
        #else
        false
        #endif
    }

    private var listed: [HomeSection] { HomeSection.order(orderRaw).filter { showsPages || !$0.isPage } }

    var body: some View {
        let hidden = HomeSection.hidden(hiddenRaw, order: orderRaw)
        List {
            Section {
                ForEach(listed) { section in
                    Toggle(isOn: Binding(
                        get: { !hidden.contains(section) },
                        set: { (orderRaw, hiddenRaw) = HomeSection.showing(section, $0, order: orderRaw, hidden: hiddenRaw) }
                    )) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.title)
                                Text(section.needsDrinks && !drinksEnabled ? "Turn on Drinks in Features settings to see it here." : section.detail)
                                    .appFont(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: section.symbol)
                        }
                    }
                    .disabled(section.needsDrinks && !drinksEnabled)
                }
                .onMove { from, to in
                    var order = listed
                    order.move(fromOffsets: from, toOffset: to)
                    orderRaw = HomeSection.raw(order + HomeSection.order(orderRaw).filter { !order.contains($0) })
                }
            } header: {
                Text("In the Kitchen")
            } footer: {
                Text(showsPages
                     ? "Everything in the Kitchen, top to bottom. Drag to reorder, and switch off what you don't want. Tiles next to each other share a row."
                     : "Drag to reorder. Turned-off sections don't show in the Kitchen.")
            }
            Section {
                Button("Reset to Default") {
                    withAnimation { orderRaw = ""; hiddenRaw = "" }
                }
                .disabled(orderRaw.isEmpty && hiddenRaw.isEmpty)
                Button("Show Dismissed Cards") {
                    withAnimation { dismissedCardsRaw = ""; homeTipDismissed = false }
                }
                .disabled(dismissedCardsRaw.isEmpty && !homeTipDismissed)
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
        .settingsPage(title)
    }
}

#if os(iOS)
/// Which quick filter chips the Search tab shows, in order: the built-in filters and any tags.
private struct QuickFiltersSettingsPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.quickChips) private var raw = QuickChip.raw(QuickChip.defaults)
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyleRaw = RatingStyle.favorites.rawValue

    private var style: RatingStyle { RatingStyle(rawValue: ratingStyleRaw) ?? .favorites }
    private var chips: [QuickChip] { QuickChip.parse(raw) }

    var body: some View {
        List {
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
        .settingsPage("Quick Filters")
    }

    private func add(_ chip: QuickChip, title: String? = nil) -> some View {
        Button {
            withAnimation { raw = QuickChip.raw(chips + [chip]) }
        } label: {
            Label {
                Text(title ?? chip.title(style)).foregroundStyle(.primary)
            } icon: {
                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
            }
        }
    }

    private func flattened(_ nodes: [CategoryNode]) -> [CategoryNode] {
        nodes.flatMap { [$0] + flattened($0.children) }
    }
}
#endif

private struct PlannerSettingsPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.mealCalendar) private var syncsCalendar = false
    @State private var calendarDenied = false
    @AppStorage(AppSettings.Key.defaultMeal) private var defaultMeal = MealChoice.automatic.rawValue
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenMeals = ""
    @AppStorage(AppSettings.Key.weekStart) private var weekStart = AppSettings.WeekStart.system.rawValue

    var body: some View {
        ThemedForm {
            TabVisibilitySection(tab: .plan)
            Section {
                Picker("Add Recipes As", selection: $defaultMeal) {
                    ForEach(MealChoice.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
            } footer: {
                Text("Automatic files a recipe under breakfast, lunch, a snack, or dinner based on the time of day. You can still change the meal whenever you add one. Recipes in Up Next leave the queue when you plan them.")
            }
            Section("My Week") {
                Picker("Week Starts On", selection: $weekStart) {
                    ForEach(AppSettings.WeekStart.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
            }
            Section("Meals to Plan") {
                ForEach(Meal.allCases, id: \.self) { meal in
                    Toggle(isOn: shown(meal)) { Label(meal.title, systemImage: meal.symbol) }
                }
            }
            Section {
                Toggle(isOn: Binding(get: { syncsCalendar }, set: setCalendar)) {
                    Label("Show in Calendar", systemImage: "calendar.badge.clock")
                }
            } footer: {
                Text(calendarDenied
                     ? "Recipes can't reach your calendars. Allow it in Settings → Privacy & Security → Calendars."
                     : "Adds every planned meal to a “Meal Plan” calendar in the Calendar app, at breakfast, lunch, snack or dinner time, and keeps it up to date. Turning this off removes that calendar.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Plan")
    }

    private func setCalendar(_ on: Bool) {
        let sync = MealCalendarSync.shared
        guard on else {
            sync.removeCalendar()
            syncsCalendar = false
            return
        }
        Task {
            guard await sync.requestAccess() else {
                calendarDenied = true
                return
            }
            calendarDenied = false
            syncsCalendar = true
            try? sync.sync(library.mealPlan)
        }
    }

    private func shown(_ meal: Meal) -> Binding<Bool> {
        Binding(
            get: { !AppSettings.hiddenMeals(hiddenMeals).contains(meal) },
            set: { visible in
                var hidden = AppSettings.hiddenMeals(hiddenMeals)
                if visible { hidden.remove(meal) } else { hidden.insert(meal) }
                hiddenMeals = AppSettings.encode(hidden)
            }
        )
    }
}

private struct GroceriesSettingsPage: View {
    @EnvironmentObject private var library: RecipeLibrary

    var body: some View {
        ThemedForm {
            TabVisibilitySection(tab: .groceries)
            Section {
                Toggle("Sync with Reminders", isOn: Binding(
                    get: { library.remindersEnabled },
                    set: { value in Task { await library.setRemindersEnabled(value) } }
                ))
            } footer: {
                Text("Keeps your grocery list in a “Groceries” list in the Reminders app, in both directions.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Groceries")
    }
}

struct RemindersSettingsPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.openURL) private var openURL
    @AppStorage(AppSettings.Key.reminderOn(.logDinner)) private var logOn = false
    @AppStorage(AppSettings.Key.reminderMinutes(.logDinner)) private var logMinutes = ReminderPreferences.defaultSetting(for: .logDinner).minutes
    @AppStorage(AppSettings.Key.reminderOn(.planWeek)) private var planOn = false
    @AppStorage(AppSettings.Key.reminderMinutes(.planWeek)) private var planMinutes = ReminderPreferences.defaultSetting(for: .planWeek).minutes
    @AppStorage(AppSettings.Key.reminderWeekday(.planWeek)) private var planWeekday = ReminderPreferences.defaultSetting(for: .planWeek).weekday
    @AppStorage(AppSettings.Key.reminderOn(.addRecipe)) private var addOn = false
    @AppStorage(AppSettings.Key.reminderMinutes(.addRecipe)) private var addMinutes = ReminderPreferences.defaultSetting(for: .addRecipe).minutes
    @AppStorage(AppSettings.Key.reminderWeekday(.addRecipe)) private var addWeekday = ReminderPreferences.defaultSetting(for: .addRecipe).weekday
    @State private var authorization: UNAuthorizationStatus = .notDetermined

    private var blocked: Bool { authorization == .denied }

    var body: some View {
        ThemedForm {
            Section {
                reminder("Log Dinner", isOn: $logOn, minutes: $logMinutes, weekday: nil)
            } header: {
                Text("Every Day")
            } footer: {
                Text("A nudge to log what you cooked. It names the dinner you planned, and stays quiet on days you've already logged something.")
            }
            Section {
                reminder("Plan Next Week", isOn: $planOn, minutes: $planMinutes, weekday: $planWeekday)
            } header: {
                Text("Planning")
            } footer: {
                Text("Skipped for any week that already has a few meals planned.")
            }
            Section {
                reminder("Add a Recipe", isOn: $addOn, minutes: $addMinutes, weekday: $addWeekday)
            } header: {
                Text("Saving")
            } footer: {
                Text("A weekly reminder to save a recipe from a link, a photo, or a video.")
            }
            Section {
                Button("Turn All Off", role: .destructive) { logOn = false; planOn = false; addOn = false }
                    .disabled(!(logOn || planOn || addOn))
            } footer: {
                if blocked {
                    Text("Notifications are off for Recipes in system settings, so none of these will appear.")
                } else {
                    Text("Reminders are off until you turn one on. They stay on this device, and fade out on their own if you stop opening Recipes.")
                }
            }
            if blocked, let url = Self.systemSettingsURL {
                Section { Button("Open System Settings") { openURL(url) } }
            }
        }
        .formStyle(.grouped)
        .settingsPage("Notifications")
        .task { authorization = await ReminderCenter.shared.authorization }
        .onChange(of: [logOn, planOn, addOn]) { _, new in
            guard new.contains(true) else { return reschedule() }
            Task {
                if await ReminderCenter.shared.authorization == .notDetermined { _ = await ReminderCenter.shared.requestAuthorization() }
                authorization = await ReminderCenter.shared.authorization
                reschedule()
            }
        }
        .onChange(of: [logMinutes, planMinutes, planWeekday, addMinutes, addWeekday]) { reschedule() }
    }

    private func reschedule() {
        Task { await ReminderCenter.shared.reschedule(plan: library.mealPlan, recipes: library.recipes) }
    }

    @ViewBuilder
    private func reminder(_ title: String, isOn: Binding<Bool>, minutes: Binding<Int>, weekday: Binding<Int>?) -> some View {
        Toggle(title, isOn: isOn)
        if isOn.wrappedValue {
            if let weekday {
                Picker("Day", selection: weekday) {
                    ForEach(Array(Calendar.current.weekdaySymbols.enumerated()), id: \.offset) { Text($0.element).tag($0.offset + 1) }
                }
            }
            DatePicker("Time", selection: time(minutes), displayedComponents: .hourAndMinute)
        }
    }

    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(byAdding: .minute, value: minutes.wrappedValue, to: Calendar.current.startOfDay(for: Date())) ?? Date() },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    private static var systemSettingsURL: URL? {
        #if os(iOS)
        URL(string: UIApplication.openNotificationSettingsURLString)
        #else
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        #endif
    }
}

struct FontSettingsPage: View {
    @AppStorage(AppSettings.Key.fontStyle) private var fontStyle = FontStyle.serif.rawValue

    var body: some View {
        ThemedForm {
            Section {
                ThemePreview().themedRow(raised: true)
            }
            fonts("System", FontStyle.system)
            fonts("Serif", FontStyle.serifs)
            fonts("Sans Serif", FontStyle.sansSerifs)
            Section {
                rows(FontStyle.typewriters)
            } header: {
                Text("Typewriter")
            } footer: {
                Text("Text size still follows your device's settings.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Font")
    }

    private func fonts(_ title: String, _ styles: [FontStyle]) -> some View {
        Section(title) { rows(styles) }
    }

    private func rows(_ styles: [FontStyle]) -> some View {
        ForEach(styles) { style in
            Button { fontStyle = style.rawValue } label: {
                HStack {
                    VStack {
                        Text(style.title)
                            .font(style.family.map { .custom($0, size: 17, relativeTo: .body) } ?? .system(.body, design: style.design))
                            .foregroundStyle(.primary)
                    }
                    .fontDesign(nil)
                    Spacer()
                    if fontStyle == style.rawValue {
                        Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(fontStyle == style.rawValue ? .isSelected : [])
            .themedRow(raised: true)
        }
    }
}

/// Picture tiles three to a row, like the system's own appearance picker.
struct ThemeTileRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3), spacing: 14) {
            content
        }
        .padding(.vertical, 6)
    }
}

/// A tiny recipe screen: a title, two cards of text and an accent button.
struct ThemeThumbnail: View {
    let swatch: Swatch
    let scheme: ColorScheme

    private var ink: Color { scheme == .dark ? .white : .black }

    var body: some View {
        ZStack(alignment: .topLeading) {
            swatch.canvas
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(ink.opacity(0.85)).frame(width: 38, height: 6)
                card(lines: [0.8, 0.55])
                card(lines: [0.65])
                Capsule().fill(swatch.accent).frame(width: 30, height: 10)
            }
            .padding(9)
        }
        .aspectRatio(0.75, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(.separator))
        .accessibilityHidden(true)
    }

    private func card(lines: [CGFloat]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines.indices, id: \.self) { index in
                GeometryReader { proxy in
                    Capsule().fill(ink.opacity(index == 0 ? 0.6 : 0.3)).frame(width: proxy.size.width * lines[index])
                }
                .frame(height: 4)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(swatch.surface, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct ThemeTile<Thumbnail: View>: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let thumbnail: Thumbnail
    @Environment(\.appAccent) private var accent

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                thumbnail
                    .frame(maxWidth: 110)
                    .padding(3)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: Radius.small + 3, style: .continuous).strokeBorder(accent, lineWidth: 3)
                        }
                    }
                Text(title)
                    .appFont(.footnote, weight: isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

struct DiagonalHalf: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.maxX * 0.6, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX * 0.4, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

struct ThemePreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sunday Sauce").appFont(.title2, weight: .bold)
            IngredientLine(text: "2 tbsp olive oil, plus more for serving")
            Text("Simmer for 20 minutes, stirring now and then.").foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Label("Cook", systemImage: "frying.pan")
                    .appFont(.subheadline, weight: .semibold)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Theme.accent, in: Capsule())
                    .foregroundStyle(.white)
                Label("4.5", systemImage: "star.fill")
                    .appFont(.subheadline, weight: .semibold)
                    .foregroundStyle(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Builds the Custom theme: a page, card and accent color for light and for dark.
struct CustomThemePage: View {
    @AppStorage(AppSettings.Key.colorTheme) private var themeRaw = ColorTheme.classic.rawValue
    @AppStorage(AppSettings.Key.accentColor) private var classicAccent = Theme.defaultAccentHex
    @Environment(\.self) private var environment
    @Environment(\.colorScheme) private var scheme
    private var custom = StoredCustomTheme()
    @State private var editing: ColorScheme?

    private var isOn: Bool { themeRaw == ColorTheme.custom.rawValue }
    private var edited: ColorScheme { editing ?? scheme }

    /// Any edit switches to the Custom theme, so the change shows straight away.
    private func color(_ part: WritableKeyPath<Swatch, String>) -> Binding<Color> {
        Binding(
            get: { Color(hex: custom.colors.swatch(for: edited)[keyPath: part]) ?? .white },
            set: {
                var swatch = custom.colors.swatch(for: edited)
                swatch[keyPath: part] = $0.hex(in: environment)
                custom.set(swatch, for: edited)
                themeRaw = ColorTheme.custom.rawValue
            }
        )
    }

    var body: some View {
        ThemedForm {
            Section {
                ThemePreview().themedRow(raised: true)
            }
            Section {
                ThemeTileRow {
                    ForEach([ColorScheme.light, .dark], id: \.self) { variant in
                        ThemeTile(title: variant == .dark ? "Dark" : "Light", isSelected: edited == variant) {
                            editing = variant
                        } thumbnail: {
                            ThemeThumbnail(swatch: custom.colors.swatch(for: variant), scheme: variant)
                        }
                    }
                }
                .themedRow(raised: true)
            } header: {
                Text("Editing")
            } footer: {
                Text("Custom has its own colors for light and for dark, and follows the Appearance you pick in Theme.")
            }
            Section {
                ColorPicker("Page", selection: color(\.canvasHex), supportsOpacity: false)
                    .themedRow(raised: true)
                ColorPicker("Cards", selection: color(\.surfaceHex), supportsOpacity: false)
                    .themedRow(raised: true)
                ColorPicker("Accent", selection: color(\.accentHex), supportsOpacity: false)
                    .themedRow(raised: true)
            } header: {
                Text(edited == .dark ? "Dark colors" : "Light colors")
            } footer: {
                Text("The page sits behind every screen, cards and rows sit on it, and the accent colors buttons, links and ratings.")
            }
            Section {
                Menu {
                    ForEach(ColorTheme.colors) { starter in
                        Button(starter.title) { start(from: starter) }
                    }
                } label: {
                    Label("Start From a Theme", systemImage: "square.on.square")
                }
                .themedRow(raised: true)
            } footer: {
                Text("Copies a theme's light and dark colors here to tweak.")
            }
            if !isOn {
                Section {
                    Button("Use Custom Theme") { themeRaw = ColorTheme.custom.rawValue }
                        .themedRow(raised: true)
                }
            }
        }
        .formStyle(.grouped)
        .settingsPage("Theme Creator")
    }

    private func start(from starter: ColorTheme) {
        for variant in [ColorScheme.light, .dark] {
            custom.set(starter.previewSwatch(for: variant, classicAccent: classicAccent), for: variant)
        }
        themeRaw = ColorTheme.custom.rawValue
    }
}

private struct IntelligenceSettingsPage: View {
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @EnvironmentObject private var library: RecipeLibrary
    let override: (status: AppleIntelligence.Status, imagePlayground: Bool)?

    var body: some View {
        let status = override?.status ?? AppleIntelligence.status
        ThemedForm {
            Section {
                statusRow("Smart Plan for My Week", ready: status.isAvailable)
                statusRow("Recipes from Video Captions", ready: status.isAvailable)
                statusRow("Ideas from Meal Photos", ready: status.isAvailable)
                statusRow("Photos with Image Playground", ready: override?.imagePlayground ?? supportsImagePlayground)
            } footer: {
                if status.isAvailable {
                    Text("Everything runs on this device. Smart Plan fills your week from your recipes, and videos without a written recipe are turned into one from their captions.")
                } else {
                    Text(status.explanation + " Smart Plan falls back to a simple rotation, and a video without a written recipe opens as a draft with its captions beside it.")
                }
            }
            Section {
                NavigationLink { AIImprovementsPage() } label: { Label("AI Improvements", systemImage: "wand.and.stars") }
            } footer: {
                Text("Suggested cleanups for your recipes: what's offered, the background check, and the recipes waiting.")
            }
            Section {
                ForEach(AIAction.allCases) { action in
                    NavigationLink { PromptSettingsPage(action: action) } label: {
                        PromptRow(action: action)
                    }
                }
            } header: {
                Text("Prompts")
            } footer: {
                Text("The instructions the on-device model follows for each job. Open one to read it, or turn on Customize to write your own.")
            }
        }
        .formStyle(.grouped)
        .settingsPage("Apple Intelligence")
    }

    private func statusRow(_ title: String, ready: Bool) -> some View {
        LabeledContent {
            Label(ready ? "Ready" : "Not available", systemImage: ready ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(ready ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.secondary))
        } label: {
            Text(title)
        }
    }
}

private struct PromptRow: View {
    let action: AIAction
    @AppStorage private var customized: Bool

    init(action: AIAction) {
        self.action = action
        _customized = AppStorage(wrappedValue: false, action.isCustomizedKey)
    }

    var body: some View {
        LabeledContent {
            Text(customized ? "Custom" : "Default")
                .foregroundStyle(customized ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.secondary))
        } label: {
            Label(action.title, systemImage: action.symbol)
        }
    }
}

private struct PromptSettingsPage: View {
    let action: AIAction
    @AppStorage private var customized: Bool
    @AppStorage private var text: String

    init(action: AIAction) {
        self.action = action
        _customized = AppStorage(wrappedValue: false, action.isCustomizedKey)
        _text = AppStorage(wrappedValue: "", action.textKey)
    }

    var body: some View {
        ThemedForm {
            Section {
                Toggle("Customize This Prompt", isOn: customizing)
            } footer: {
                Text(action.summary)
            }
            Section {
                if customized {
                    TextEditor(text: $text)
                        .appFont(.callout)
                        .frame(minHeight: 280)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.sentences)
                        #endif
                } else {
                    Text(action.defaultInstructions)
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } header: {
                Text(customized ? "Your prompt" : "Default prompt")
            } footer: {
                if customized {
                    Text("Only the instructions change. The app still decides what the model hands back, so a prompt can't break an import. Leave it empty to use the default.")
                } else {
                    Text("This is what the model is told today. Turn on Customize to start from it and make it your own.")
                }
            }
            if customized {
                Section {
                    Button("Reset to Default Prompt", role: .destructive) { text = action.defaultInstructions }
                        .disabled(text == action.defaultInstructions)
                }
            }
        }
        .formStyle(.grouped)
        .settingsPage(action.title)
    }

    private var customizing: Binding<Bool> {
        Binding(
            get: { customized },
            set: { on in
                if on, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = action.defaultInstructions }
                customized = on
            }
        )
    }
}

struct DataSettingsPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var mealie: MealieSyncController
    @State private var isFindingDuplicates = false
    @State private var found: FoundDuplicates?
    @State private var duplicatesMessage: String?
    @State private var confirmingErase = false
    @State private var isErasing = false
    @State private var exportDocument: LibraryExportDocument?
    @State private var isExportPresented = false
    @State private var isExporting = false
    @State private var exportError: String?
    @State private var tidyMessage: String?

    var body: some View {
        ThemedForm {
            Section {
                Button {
                    Task {
                        let count = await library.tidyRecipes()
                        tidyMessage = count == 0 ? "Every recipe is already tidy." : "Cleaned up \(count) \(count == 1 ? "recipe" : "recipes")."
                    }
                } label: {
                    Label("Tidy Imported Recipes", systemImage: "wand.and.sparkles")
                }
            } header: {
                Text("Clean Up")
            } footer: {
                Text("Removes stray symbols from ingredients, turns labels like “Dressing:” into sections, splits steps that were pasted as one block, and adds tags you already use where a recipe fits.")
            }
            Section {
                Button { Task { await findDuplicates() } } label: {
                    Label(isFindingDuplicates ? "Looking for Duplicates…" : "Remove Duplicate Recipes", systemImage: "square.on.square")
                }
                .disabled(isFindingDuplicates || isErasing)
            } footer: {
                Text(mealie.isConnected
                    ? "Finds recipes with the same title, ingredients, and steps, and empty copies left in Mealie. You see how many before anything is removed."
                    : "Finds recipes with the same title, ingredients, and steps. You see how many before anything is removed.")
            }
            Section {
                Button { Task { await prepareExport() } } label: {
                    Label("Export All Data as JSON", systemImage: "square.and.arrow.up")
                }
                .disabled(isExporting)
            } header: {
                Text("Your Data")
            } footer: {
                Text("Saves every recipe, photo, planned meal, and grocery item to one JSON file that you own. Photos are included as base64.")
            }
            Section {
                Button(role: .destructive) { confirmingErase = true } label: {
                    Label(isErasing ? "Deleting…" : "Delete All Recipes", systemImage: "trash").foregroundStyle(.red)
                }
                .disabled(isErasing || isFindingDuplicates)
            } footer: {
                Text("Deletes every recipe, photo, planned meal, and grocery item. Settings and the feeds you follow stay.")
            }
            Section("Developer") {
                NavigationLink { DeveloperToolsView() } label: { Label("Developer Tools", systemImage: "wrench.and.screwdriver") }
            }
        }
        .formStyle(.grouped)
        .fileExporter(
            isPresented: $isExportPresented,
            document: exportDocument,
            contentType: .json,
            defaultFilename: LibraryExportDocument.defaultFilename()
        ) { result in
            if case .failure(let error) = result { exportError = error.localizedDescription }
        }
        .alert("Tidy Imported Recipes", isPresented: Binding(get: { tidyMessage != nil }, set: { if !$0 { tidyMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(tidyMessage ?? "")
        }
        .alert("Remove Duplicates?", isPresented: Binding(get: { found != nil }, set: { if !$0 { found = nil } }), presenting: found) { found in
            Button("Remove", role: .destructive) { Task { await remove(found) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text($0.message) }
        .alert("Duplicates", isPresented: Binding(get: { duplicatesMessage != nil }, set: { if !$0 { duplicatesMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(duplicatesMessage ?? "")
        }
        .alert("Delete All Recipes?", isPresented: $confirmingErase) {
            Button("Delete Everything", role: .destructive) { Task { await erase() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(eraseMessage)
        }
        .alert("Couldn't Export", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
        .settingsPage("Data & Developer")
    }

    private struct FoundDuplicates {
        var here: Int
        var server: MealieSyncController.ServerDuplicates?

        var message: String {
            let onServer = server?.count ?? 0
            var lines: [String] = []
            if here > 0 { lines.append("\(here) extra \(here == 1 ? "copy" : "copies") in your library. The copy that stays gets their photo, tags, notes, and planned meals.") }
            if onServer > 0 { lines.append("\(onServer) empty \(onServer == 1 ? "copy" : "copies") in Mealie. All of its recipes are backed up on this device first.") }
            return lines.joined(separator: "\n\n")
        }
    }

    private func findDuplicates() async {
        isFindingDuplicates = true
        defer { isFindingDuplicates = false }
        let here = await library.duplicateCount()
        do {
            let server = try await mealie.serverDuplicates()
            if here + (server?.count ?? 0) > 0 { found = FoundDuplicates(here: here, server: server) } else { duplicatesMessage = "You have no duplicate recipes." }
        } catch {
            if here > 0 { found = FoundDuplicates(here: here) } else { duplicatesMessage = "None in your library. Couldn't check Mealie: \(error.localizedDescription)" }
        }
    }

    private func remove(_ found: FoundDuplicates) async {
        isFindingDuplicates = true
        defer { isFindingDuplicates = false }
        if found.here > 0 { await library.removeDuplicates() }
        do {
            if let server = found.server { _ = try await mealie.remove(server) }
            duplicatesMessage = "Duplicates removed."
        } catch {
            duplicatesMessage = "Some empty copies are still in Mealie: \(error.localizedDescription)"
        }
        mealie.request()
    }

    private var eraseMessage: String {
        let count = library.recipes.count
        var lines = ["This deletes \(count) \(count == 1 ? "recipe" : "recipes") with their photos, your planned meals, and your groceries. You can't undo it."]
        if library.isICloud { lines.append("They're also deleted from your other devices that use iCloud.") }
        if mealie.isConnected { lines.append("Mealie is disconnected first, so your recipes stay on the server.") }
        return lines.joined(separator: "\n\n")
    }

    private func erase() async {
        isErasing = true
        defer { isErasing = false }
        await mealie.detach()
        await library.eraseAll()
    }

    private func prepareExport() async {
        isExporting = true
        defer { isExporting = false }
        do {
            exportDocument = LibraryExportDocument(data: try await library.exportJSON())
            isExportPresented = true
        } catch {
            exportError = error.localizedDescription
        }
    }
}

extension View {
    /// Room between a Settings page's title and its first section.
    func settingsSpacing() -> some View {
        safeAreaPadding(.top, 16)
    }
}

/// A tab's name in Settings, marked when it's hidden from the tab bar.
private struct TabRowLabel: View {
    @AppStorage(AppSettings.Key.tabOrder) private var hiddenRaw = ""
    let tab: MainTab

    var body: some View {
        LabeledContent {
            if AppSettings.hiddenTabs(hiddenRaw).contains(tab) { Text("Hidden") }
        } label: {
            Label(tab.title, systemImage: tab.symbol)
        }
    }
}

/// The switch that shows or hides a tab, at the top of its settings page.
struct TabVisibilitySection: View {
    @AppStorage(AppSettings.Key.tabOrder) private var hiddenRaw = ""
    @Environment(\.horizontalSizeClass) private var sizeClass
    let tab: MainTab

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { !AppSettings.hiddenTabs(hiddenRaw).contains(tab) },
                set: { hiddenRaw = AppSettings.showing(tab, $0, hidden: hiddenRaw) }
            )) {
                Label(sizeClass == .regular ? "Show \(tab.title) in the Sidebar" : "Show \(tab.title) in the Kitchen", systemImage: tab.symbol)
            }
        } footer: {
            Text("Hiding a page keeps everything in it. Turn it back on any time.")
        }
    }
}

extension View {
    func settingsPage(_ title: String) -> some View {
        settingsSpacing()
            .themedCanvas()
            .navigationTitle(title)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// The tab bar as a list to reorder, with the tabs that aren't in it below to add.
struct TabsSettingsPage: View {
    @AppStorage(AppSettings.Key.tabOrder) private var tabOrderRaw = ""
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var onHome: Bool {
        #if os(iOS)
        sizeClass != .regular
        #else
        false
        #endif
    }
    private var shown: [TabItem] { AppSettings.tabs(tabOrderRaw) }

    @ViewBuilder
    var body: some View {
        if onHome { HomeSettingsPage(title: "Layout") } else { sidebarTabs }
    }

    private var sidebarTabs: some View {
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
                Text("In the Sidebar")
            } footer: {
                Text("Drag to reorder. Keep Kitchen, Recipes, or both. Settings is always in the sidebar.")
            }
            Section {
                NavigationLink { HomeSettingsPage() } label: { Label("Kitchen Sections", systemImage: "house") }
            } footer: {
                Text("What the Kitchen shows, and in what order.")
            }
            if !others.isEmpty {
                Section("More Pages") {
                    ForEach(others) { item in
                        Button {
                            tabOrderRaw = AppSettings.encode(shown + [item])
                        } label: {
                            HStack {
                                Label(item.title, systemImage: item.symbol).foregroundStyle(.primary)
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
        .formStyle(.grouped)
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
        .settingsPage("Layout")
    }
}
