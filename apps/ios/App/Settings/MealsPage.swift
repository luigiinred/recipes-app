import RecipeKit
import SwiftUI
import UserNotifications

/// The meals to plan and when they're eaten, the two reminders, and Calendar.
struct MealsPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.openURL) private var openURL
    @AppStorage(AppSettings.Key.mealCalendar) private var syncsCalendar = false
    @State private var calendarDenied = false
    @State private var authorization = UNAuthorizationStatus.notDetermined

    private var blocked: Bool { authorization == .denied }

    var body: some View {
        ThemedForm {
            MealtimesSection(title: "Meals")
            Section {
                ReminderRow(kind: .logDinner, title: "Log Dinner", detail: "Every day, unless you've logged something", authorization: $authorization)
                ReminderRow(kind: .planWeek, title: "Plan Next Week", detail: "Skipped if a few meals are planned", authorization: $authorization)
                if blocked, let url = ReminderCenter.systemSettingsURL {
                    Button { openURL(url) } label: { Label("Open System Settings", systemImage: "gear").labelStyle(.settingsAction) }
                }
            } header: {
                Text("Notifications")
            } footer: {
                if blocked { Text("Notifications are off for Recipes in your system settings, so these can't appear.") }
            }
            Section {
                Toggle("Show Meals in Calendar", isOn: Binding(get: { syncsCalendar }, set: setCalendar))
            } header: {
                Text("Calendar")
            } footer: {
                Text(calendarDenied
                     ? "Recipes can't reach your calendars. Allow it in Settings → Privacy & Security → Calendars."
                     : "Keeps a “Meal Plan” calendar up to date in the Calendar app. Turning it off removes that calendar.")
            }
        }
        .settingsForm()
        .settingsPage("Meals & Notifications")
        .task { authorization = await ReminderCenter.shared.authorization }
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
}

/// Each meal's switch and the time it's eaten. Settings and the Kitchen both show this one.
struct MealtimesSection: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenRaw = ""
    @AppStorage(AppSettings.Key.mealtimes) private var mealtimes = Mealtimes()
    var title: String?

    var body: some View {
        Section {
            ForEach([Meal.breakfast, .lunch, .snack, .dinner], id: \.self) { mealRow($0) }
        } header: {
            if let title { Text(title) }
        } footer: {
            Text("When you usually eat. The Kitchen and Calendar go by these times. A meal you turn off leaves the plan but keeps what's in it.")
        }
        .onChange(of: mealtimes) { MealCalendarSync.shared.request(plan: library.mealPlan) }
    }

    private func mealRow(_ meal: Meal) -> some View {
        let isOn = Binding(
            get: { !AppSettings.hiddenMeals(hiddenRaw).contains(meal) },
            set: { shown in
                var hidden = AppSettings.hiddenMeals(hiddenRaw)
                if shown { hidden.remove(meal) } else { hidden.insert(meal) }
                withAnimation(Motion.turn) { hiddenRaw = AppSettings.encode(hidden) }
            }
        )
        let time = TimePicker(title: "\(meal.title) time", minutes: $mealtimes[meal])
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Label(meal.title, systemImage: meal.symbol).accessibilityHidden(true)
                Spacer(minLength: 0)
                if isOn.wrappedValue, !typeSize.isAccessibilitySize { time }
                Toggle(meal.title, isOn: isOn).labelsHidden()
            }
            if isOn.wrappedValue, typeSize.isAccessibilitySize { time }
        }
    }
}

/// A reminder's switch, with its time, and day if it's weekly, once it's on. Permission is asked for only then.
struct ReminderRow: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage private var isOn: Bool
    @AppStorage private var minutes: Int
    @AppStorage private var weekday: Int
    @Binding private var authorization: UNAuthorizationStatus
    private let title: String
    private let detail: String
    private let isWeekly: Bool

    init(kind: ReminderKind, title: String, detail: String, authorization: Binding<UNAuthorizationStatus>) {
        let usual = ReminderPreferences.defaultSetting(for: kind)
        _isOn = AppStorage(wrappedValue: false, AppSettings.Key.reminderOn(kind))
        _minutes = AppStorage(wrappedValue: usual.minutes, AppSettings.Key.reminderMinutes(kind))
        _weekday = AppStorage(wrappedValue: usual.weekday, AppSettings.Key.reminderWeekday(kind))
        _authorization = authorization
        self.title = title
        self.detail = detail
        isWeekly = kind != .logDinner
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                SettingsTitle(title, detail: detail).accessibilityHidden(true)
                Spacer(minLength: 0)
                if isOn, !isWeekly, !typeSize.isAccessibilitySize { time }
                Toggle(title, isOn: $isOn.animation(Motion.turn)).labelsHidden().accessibilityHint(detail)
            }
            if isOn, isWeekly || typeSize.isAccessibilitySize {
                HStack(spacing: 8) {
                    if isWeekly { day }
                    time
                    Spacer(minLength: 0)
                }
            }
        }
        .onChange(of: isOn) {
            Task {
                if isOn, await ReminderCenter.shared.authorization == .notDetermined { _ = await ReminderCenter.shared.requestAuthorization() }
                authorization = await ReminderCenter.shared.authorization
                await reschedule()
            }
        }
        .onChange(of: [minutes, weekday]) { Task { await reschedule() } }
    }

    private var time: some View { TimePicker(title: "\(title) time", minutes: $minutes) }

    private var day: some View {
        Picker("\(title) day", selection: $weekday) {
            ForEach(Array(Calendar.current.weekdaySymbols.enumerated()), id: \.offset) { Text($0.element).tag($0.offset + 1) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .settingsPicker()
    }

    private func reschedule() async {
        await ReminderCenter.shared.reschedule(plan: library.mealPlan, recipes: library.recipes)
    }
}

/// A compact time, kept as minutes after midnight.
private struct TimePicker: View {
    let title: String
    @Binding var minutes: Int

    var body: some View {
        DatePicker(title, selection: Binding(
            get: { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date() },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        ), displayedComponents: .hourAndMinute)
        .labelsHidden()
        .fixedSize()
    }
}
