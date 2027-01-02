# app-settings Specification

## Purpose
The app's Settings on iPhone, iPad and Mac: pages of preferences for recipes, the planner, cooking, groceries, reminders, appearance, Mealie, Apple Intelligence and data, plus Developer Tools and links for support, feedback and the welcome tour. Preferences are stored on the device in user defaults.

## Requirements

### Requirement: Where Settings opens
The system SHALL open Settings from a Settings tab on iPhone (pages pushed onto a stack) and on iPad (pages in a sidebar beside the selected page, opening on Recipes), and on Mac from the app's Settings window (⌘,) or the gear at the bottom of the sidebar. Settings applies light or dark itself, so a change shows immediately.

#### Scenario: iPad settings tab
- **GIVEN** an iPad in regular width
- **WHEN** the user selects the Settings tab
- **THEN** the page list appears beside the Recipes settings page

### Requirement: Settings pages
The system SHALL list these pages: Recipes, Planner, Cooking, Groceries, Reminders; Appearance; Mealie (under "Sync"); Apple Intelligence; and Data & Developer. Below them it shows a Feedback section with Report a Bug and Suggest a Change (see app-feedback), Show Welcome Tour (replays the tour; see onboarding), and a Source Code link to https://github.com/luigiinred/recipes-app.

#### Scenario: Replay the tour
- **WHEN** the user taps Show Welcome Tour
- **THEN** the welcome tour opens (full screen on iPhone and iPad, as a sheet on Mac)

### Requirement: Arrange Tabs
On iPhone and iPad, the system SHALL offer Settings → Tabs → Arrange Tabs, a list of the tabs in the tab bar in order (key `tabOrder`) that can be dragged to reorder and swiped to remove, with the remaining tabs under "More Tabs" to add at the end. The tabs are Home, Recipes (every recipe), Feeds, Up Next, Plan, Groceries and Settings; at least one of Home and Recipes always stays. The iPhone tab bar holds five tabs, so adding is disabled once five are shown; without Settings in the bar, the gear on Home or Recipes opens it. On iPad, Settings is always in the sidebar and Home and Recipes sit in its Recipes section. Recipes opened from links, widgets and reminders open in the first of Home and Recipes. Before the tabs were first arranged, the list comes from the older First Tab, hidden tab and Settings in Tab Bar choices.

#### Scenario: Both library tabs
- **WHEN** the user adds Recipes under Home
- **THEN** the tab bar shows Home and Recipes as separate tabs, each with its own navigation

#### Scenario: Last library tab
- **GIVEN** Recipes is in the tab bar and Home is not
- **WHEN** the user opens Arrange Tabs
- **THEN** Recipes can't be removed

### Requirement: Home Screen navigation
On iPhone, Arrange Tabs SHALL start with "Navigate With: Tabs | Home Screen" (key `navigationStyle`, Tabs by default). With Home Screen there is no tab bar: the app is one stack rooted at Home, whose search field sits at the bottom, and Home shows a tile for each page in the Arrange Tabs list other than Home and Settings (Recipes, Discover, Up Next, Plan, Groceries), in that order, each opening that page on the same stack. Settings opens from the gear on Home. The list is headed "On Home", has no five-page limit, and its additions sit under "More Pages". Links, widgets and reminders that would switch to a tab open that page on Home's stack instead. iPad keeps its sidebar.

#### Scenario: Open a page from Home
- **GIVEN** Navigate With is Home Screen
- **WHEN** the user taps the Plan tile on Home
- **THEN** Plan opens with a back button to Home, and there is no tab bar

### Requirement: Home sections
Every Home section SHALL open with the same header: its title and at most one accessory, a tinted text link with a small chevron ("View Plan" on Today, "View All" on Up Next, Favorites, Feeds and Recipes, "Show All"/"Show Less" on Tags). A section with nothing in it shows a prompt card with an X; a dismissed card stays hidden until Settings → Home → Show Dismissed Cards. Discover shows Mealie servers only once one has been added; it never prompts to set Mealie up.

#### Scenario: Dismiss an empty section's card
- **GIVEN** nothing is planned for today
- **WHEN** the user taps the X on Today's card
- **THEN** the card goes away and stays away

### Requirement: Help Support Us section
The system SHALL show a "Help Support Us" section with Leave a Review (the App Store write-review page) and Tell a Friend Who Cooks (shares the App Store listing with a message) only when the app has an App Store ID configured, and hide it otherwise.

#### Scenario: No App Store ID
- **GIVEN** no App Store ID is configured
- **WHEN** the user opens Settings
- **THEN** the Help Support Us section is not shown

### Requirement: Recipes page
The system SHALL offer on the Recipes page: "Recipe list" (Photo Cards or Compact List; key `recipeListStyle`), "Mark recipes with" (Favorites or Star Ratings; key `ratingStyle`), "Show Delete" under Swipe actions (key `showDeleteInSwipeActions`). See recipe-browsing for list style, rating style and swipe actions.

#### Scenario: Defaults
- **GIVEN** a fresh install
- **WHEN** the user opens the Recipes page
- **THEN** Recipe list is Compact List, Mark recipes with is Favorites, Show Delete is off

### Requirement: Planner page
The system SHALL offer on the Planner page: "Add recipes as" (the default meal, including Automatic, which picks breakfast, lunch, a snack or dinner by time of day; key `defaultMeal`), "Week starts on" (System Default, Sunday, Monday or Saturday; key `weekStart`), and a "Meals to plan" toggle for each meal, stored as a comma-separated list of hidden meals (key `hiddenMeals`). Their effect is described in meal-planning.

#### Scenario: Hide a meal
- **WHEN** the user turns off Snack under Meals to plan
- **THEN** `hiddenMeals` contains the snack meal

### Requirement: Cooking page
The system SHALL offer "Keep the screen awake" for cook mode on the Cooking page, on by default (key `keepAwakeWhileCooking`; see cook-mode).

#### Scenario: Default on
- **GIVEN** the setting has never been changed
- **WHEN** the user opens the Cooking page
- **THEN** Keep the screen awake is on

### Requirement: Groceries and Reminders pages
The system SHALL offer "Sync with Reminders" on the Groceries page, which keeps the grocery list in a "Groceries" list in the Reminders app in both directions, and on the Reminders page the opt-in "Log dinner", "Plan next week" and "Add a recipe" notifications with their day and time, "Turn All Off", and a notice with "Open System Settings" when notifications are blocked. Their behavior is described in reminders.

#### Scenario: Turn All Off disabled
- **GIVEN** no reminder is on
- **WHEN** the user opens the Reminders page
- **THEN** Turn All Off is disabled

### Requirement: Appearance page
The system SHALL offer Settings → Appearance with, in order:
- Color scheme: six cards, System, White, Gray, Sepia, Dark Sepia and Black (key `appearance`, values `system`, `light`, `dark`, `sepia`, `darkSepia`, `black`; default System), each with a miniature phone drawn in that color, System showing half white and half gray; the chosen card has an accent border. They sit in one row of six, or in rows of three, two or one where that's too narrow for the names, so no row is left part full and a name never breaks inside a word.
- App icon: a grid of the default pot, nine more cut-paper icons and Classic (the earlier fork, spoon and book), with an accent ring on the one in use. Icons in a row share one line with their names starting below them, and the grid has fewer columns as text grows, so a name never breaks inside a word. On iPhone and iPad the choice changes the Home Screen icon. On Mac (key `macAppIcon`) it changes the Dock icon while the app is open.

#### Scenario: Choose black
- **WHEN** the user taps Black
- **THEN** `appearance` becomes `black` and every screen has a black page, whatever the device's mode

#### Scenario: Follow the device
- **GIVEN** System is chosen
- **WHEN** the device goes from light to dark
- **THEN** pages go from white to gray

### Requirement: One look
The system SHALL draw every screen, sheet and full-screen cover in one look: a page in the chosen color, white, sepia (F8F1E3, cards FFFBF3), gray (191919, cards 282828), dark sepia (221A13, cards 2F251C) or black, the tomato accent (DB4738, darker at CE3F30 on sepia and lighter at E65C4B on gray and EB6A58 on dark sepia) on buttons, links, highlights and ratings, and the New York typeface throughout, including navigation titles and tab labels on iPhone and iPad. A recipe's own color stands in for the accent on its page and in Cook Mode. White and Sepia are always light, Gray, Dark Sepia and Black are always dark, and System is white or gray with the device; the share extension follows the same choice; text size follows the device. There is no choice of theme, accent or font, and values saved by versions that had them (`colorTheme`, `colorThemeDark`, `accentColorHex`, `fontStyle`, `customTheme…Hex`) are ignored.

#### Scenario: Updating from Light and Dark
- **GIVEN** a version with Light, Dark and System
- **WHEN** the user updates
- **THEN** Light opens as White, Dark as Gray and System stays System

#### Scenario: Updating from the first themes
- **GIVEN** `appearance` still holds `black` or `sepia` from a version with themes
- **WHEN** the user updates
- **THEN** it opens as Black or Sepia

#### Scenario: A choice this version doesn't have
- **GIVEN** `appearance` holds a value this version doesn't know, such as `darkSepia` in a version from before it
- **WHEN** the user opens the app
- **THEN** it opens as System

#### Scenario: Updating with an old theme
- **GIVEN** a version with themes, set to Blueberry, Dark and the Georgia font, with the Ramen icon
- **WHEN** the user updates and opens the app
- **THEN** it opens in the one look, on a gray page and still with the Ramen icon

### Requirement: Apple Intelligence page
The system SHALL show on the Apple Intelligence page whether each of "Smart Plan for My Week", "Recipes from video captions", "Recipes from meal photos" and "Photos with Image Playground" is "Ready" or "Not available" on this device, and when the model is unavailable, why, and what falls back (see apple-intelligence).

#### Scenario: Unavailable model
- **GIVEN** Apple Intelligence is not available on the device
- **WHEN** the user opens the page
- **THEN** the first three rows read "Not available" and the footer explains why

### Requirement: Customizable model prompts
The system SHALL list under "Prompts" on the Apple Intelligence page each job the on-device model does (meal photo, video captions, web page, splitting steps, grouping ingredients, Smart Plan), marked "Default" or "Custom". Opening one shows its default prompt; "Customize this prompt" opens an editor seeded with it, and "Reset to Default Prompt" restores it. Only the instructions change, not the shape of the model's answer. Keys: `aiPrompt.<job>.custom` and `aiPrompt.<job>.text`.

#### Scenario: Customize a prompt
- **WHEN** the user opens Split a pasted method into steps and turns on Customize this prompt
- **THEN** an editable copy of the default prompt appears and the row on the Apple Intelligence page reads "Custom"

#### Scenario: Empty custom prompt
- **GIVEN** a customized prompt whose text was cleared
- **WHEN** the model runs that job
- **THEN** it uses the default prompt

### Requirement: Data & Developer page
The system SHALL offer on the Data & Developer page: "Tidy imported recipes", which re-saves every recipe not yet in standard form and reports "Cleaned up N recipes." or "Every recipe is already tidy."; "Export all data as JSON", which saves one JSON file named "Recipes Export <date>" holding every recipe, photo and step photo (base64), planned meal, grocery item and feed; and a link to Developer Tools.

#### Scenario: Export
- **WHEN** the user taps Export all data as JSON
- **THEN** a save dialog offers a file named "Recipes Export" followed by the date

### Requirement: Developer Tools
The system SHALL offer in Developer Tools "Add Sample Recipes, Plan and Groceries", which saves seven sample recipes with photos and step photos, a week of planned meals and a grocery list, replacing earlier copies; and "Import from real sites", a list of real recipe pages and YouTube videos that each import through the normal importer straight into the library, plus "Import All".

#### Scenario: Import one source
- **WHEN** the user taps a source in Import from real sites
- **THEN** it shows a spinner, then a checkmark when the recipe is saved, or the error message if the import fails

#### Scenario: Samples are not duplicated
- **GIVEN** the samples were added once
- **WHEN** the user taps Add Sample Recipes, Plan and Groceries again
- **THEN** the library still has one copy of each sample recipe
