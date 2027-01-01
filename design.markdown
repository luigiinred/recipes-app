# Design system

What the app does today, taken from the code. Where a value is a choice rather than something the code enforces, it says so. SwiftUI only: there is no asset-catalog color, no custom font, and no shared spacing token beyond `Theme.accent`.

## Principles

- **Native first.** System fonts, system materials, system controls, Liquid Glass on iOS 26. We add a serif for recipe titles and one accent color, and little else.
- **Photos carry the color.** Chrome stays neutral so recipe photos are the most colorful thing on screen.
- **Dynamic Type by default.** Text uses semantic styles (`.headline`, `.caption`) rather than point sizes, so it follows the user's text size.
- **Light and dark** both ship. Colors come from semantic styles (`.primary`, `.secondary`) except the accent.

## Color

### App

| Role | Value | Where |
|---|---|---|
| Accent | `Theme.accent` = sRGB `0.86, 0.28, 0.22` (`#DB4738`, a tomato red) | Cook-mode timer chips and progress, prominent glass buttons, ingredient "ready" state |
| Text | `.primary`, `.secondary`, `.tertiary` | All text. `.secondary` is the most used style by far (about 40 uses) |
| Surfaces | System backgrounds, `.regularMaterial`, `.bar`, glass | Lists and grouped screens use system backgrounds; floating controls use glass or material |
| Destructive and errors | `.red` | Delete actions, import failure text |
| Warnings | `.orange` | Editor notices, video warnings, the Plan tab's tint |
| On photos | `.white` | Text and icons drawn over recipe photos |

Notes:

- There is no `AccentColor` asset. The accent is applied per view with `.tint(Theme.accent)`, so a new screen has to opt in.
- A recipe with no photo gets its food cut out on paper. See Paper below.
- Timer pills in cook-mode text are the accent at 14% opacity.
- Always reference `Theme.accent`. Don't copy the numbers.

### Paper

Anything the app draws itself is flat paper with a cut-out food: a recipe with no photo, a Kitchen tile, an empty screen. Photos never get paper, a tint or a food on top.

- `Paper` has ten fixed colors, each with a cream or ink label at full strength. They don't follow the theme or the accent, and darken 12% in dark mode.
- `Food` has 33 drawings, each with the paper it stands out on. `FoodMatcher` in RecipeKit picks one from a recipe's title, tags and ingredients, by whole words, and stores nothing.
- Use `PaperCard`, `PaperTile`, `PaperPicture`, `FoodDisc` and `FoodCapsule` rather than drawing paper by hand.
- The art is in `apps/ios/app-store/design/templates`. After changing it, run `apps/ios/bin/export-food-art`.
- Errors, searches that found nothing and Settings keep a plain symbol.
- Quiet grouped areas fill with `.well`, not a wash of the accent.

### App icon and brand

The default icon is a red lidded pot on yellow, cut from the same paper as the foods: scissor curves, a small shadow under each sheet and a hairline of white paper at its edge. It has one opaque, non-glass layer over a solid fill, so it stays crisp when small.

| Role | Hex |
|---|---|
| Background | `#FFC42E` |
| Pot, lid and rim | `#D5341F`, `#F4543C`, `#A3281B` |
| Paper edge | `#FFFBF1` |
| Knob | `#33190B` |

The layer has three drawings: `art.svg`, `art-dark.svg`, where the darkest papers turn brown so they show on black, and `art-tinted.svg`, a light gray version for tinted and clear icons.

The source of truth is `apps/ios/app-store/design/templates/app-icons.mjs`; `apps/ios/bin/export-app-icons` writes `apps/ios/App/AppIcon.icon`, the other icons and the picker pictures from it. The other choices in Settings → Appearance are in `apps/ios/App/AppIcons/`, each with its own background color, plus `Classic.icon`, the earlier fork, spoon and book. A new choice needs its drawing, its `.icon` file, a preview in `AppIconPreviews.xcassets`, a case in `AppIconChoice` and its name in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`. `Design/AppIcon/` holds an older, brown version and isn't used.

### Marketing and App Store art

Not used inside the app. Defined here so store art stays consistent. The source is [`apps/ios/app-store/design`](apps/ios/app-store/design).

| Role | Value |
|---|---|
| Backgrounds | Tomato `#E23D28`, basil `#14714A`, blueberry `#3448B8`, lemon `#FFC42E` |
| Text | Cream `#FFF6E6`, or ink `#33190B` on lemon |
| Type | Bricolage Grotesque ExtraBold headlines, Figtree SemiBold for the line below |
| Art | Cut-paper foods with a cream edge, each used once per set and shared by two neighboring frames |

## Typography

All system fonts. No font files ship with the app.

| Style | Definition | Use |
|---|---|---|
| Serif display | `.system(.largeTitle, design: .serif, weight: .bold)` | Recipe title on the recipe page and collapsing header, welcome tour title |
| Serif title | `.system(.title2, design: .serif, weight: .semibold or .bold)` | Section and sidebar titles ("Recipes"), the Recipes home heading |
| Serif headline | `.system(.headline, design: .serif)` | Recipe titles in lists and cards, feed entries, tour source titles (`.title3`, semibold) |
| Serif body | `.system(.body, design: .serif)` | Recipe titles in the week plan and Smart Plan, step and ingredient text in cook mode (`.title3`) and on the recipe page |
| Rounded | `.system(.headline, design: .rounded, weight: .semibold)` with `.monospacedDigit()` | Cook-mode timers only |
| Sans (default) | `.headline`, `.subheadline`, `.body`, `.callout`, `.footnote`, `.caption` | Everything else: controls, metadata, labels |

Rules:

- **Recipe content is serif, interface is sans.** If it's a recipe's words (title, ingredient, step), it's serif. If it's a control or a label, it's the default system font.
- **Ingredients:** the amount is bold and the preparation note is grey italic, for example **2 tbsp** butter *softened*. This is drawn by `IngredientLine`.
- **The spine:** on a recipe page, amounts and step numbers share one right-aligned column in the accent, with the text beside it and no boxes. `SpineMetrics` holds the sizes, and `AlignedIngredientLine`, `IngredientPage` and `StepLine` draw it. At accessibility text sizes the amount and number move above their text.
- **Weights:** `.semibold` for emphasis in metadata, `.bold` only for display titles and small badges.
- **Numbers that change** (timers, counts) use `.monospacedDigit()` so they don't jiggle.
- Fixed point sizes are used only for the cook-mode text size setting, large play and placeholder glyphs (44 to 64 pt), and the rating stars.

## Layout

| Token | Value | Notes |
|---|---|---|
| Stack spacing | 12 (most common), 8, 6, 10, 24 | Related items 6 to 8, groups 12, sections 24 |
| Padding | 16 horizontal for rows, 24 for the welcome tour and large panels | |
| Corner radius | 8, 10, 12 (cards, step photos), 20 (tour cards and floating panels) | Pills and timers are full capsules. Continuous corner style is set in only two places, so most radii use the SwiftUI default |
| Materials | `.regularMaterial` for floating panels, `.bar` for bottom bars | |
| Glass | `.glassEffect(.regular, in: Capsule())` for floating pills. `.tint(Theme.accent)` for the primary one. `.buttonStyle(.glass)` in cook mode | iOS 26 and macOS 26 |
| Photos | 4:3 on recipe cards, 16:10 for step photos, `scaledToFill`, clipped | Recipes without photos use paper |

Layouts respond to width, not device: ingredients and steps sit side by side when there is room, and iPad and Mac use a three-column split (collections, recipes, recipe).

## Components

- **Buttons:** `.borderedProminent` for the one primary action on a screen, `.bordered` for secondary, `.glass` for controls floating over content. Destructive actions use `.red`.
- **Chips:** laid out by `ChipFlow` (wrapping). Timer pills in cook mode are drawn as capsules in the accent at low opacity.
- **Lists:** compact list is the default, with photo cards one tap away. Swipe actions are user-configurable.
- **Empty states:** `EmptyStateView` with a food on paper, or a plain SF Symbol for errors, and a short sentence-case title.
- **Icons:** SF Symbols only. `fork.knife` stands for "recipe" and `book.closed` for the Recipes tab.
- **Haptics:** `.sensoryFeedback` is used sparingly, for example after adding sample data.

## Motion

System animations: `.snappy` for state changes (reordering, rating, import steps), `.smooth` for progress. The recipe header collapse and its material fade follow scroll progress. No looping or decorative animation.

## Open questions

1. Icon orange versus app accent red (above).
2. `.orange` is used both as a warning color and as the Plan tab tint. Probably one of those should change.
3. Spacing and radii are repeated literals. If more screens are added, promote the common ones to `Theme`.
