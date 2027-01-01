# App Store listing: Recipes

Everything needed to fill in App Store Connect for Recipes 1.0: copy you can paste, the screenshots and artwork in [`images/`](images/), and what's still open. Character counts are checked against Apple's limits.

Design decisions for the artwork (fonts, colors) are in [`design.markdown`](../../../design.markdown).

## Contents

1. [Positioning](#positioning)
2. [Asset index](#asset-index)
3. [Listing copy](#listing-copy)
4. [Screenshots and captions](#screenshots-and-captions)
5. [App information](#app-information)
6. [Before you submit](#before-you-submit)
7. [Regenerating the assets](#regenerating-the-assets)
8. [Photo credits](#photo-credits)

## Positioning

**The free, open-source recipe manager built for iPhone, iPad and Mac.** Three pillars carry the listing, the screenshots and the marketing, and a fourth line covers where recipes come from beyond your own library:

1. **Save recipes from anywhere on the web.** Safari's Share sheet, a pasted link, a YouTube video or a scanned page. The importer reads the page and you review it before anything is saved.
2. **Plan with recipes or ideas.** My Week takes a recipe or a free-text idea such as "Taco night".
3. **Apple Intelligence that stays out of your way.** It helps you *add* (video captions to a recipe, splitting steps pasted as one block), *organize* (grouping a long ingredient list into sections) and *plan* (Smart Plan fills the empty slots). It runs on the device and you review the result.

Beyond the pillars: **follow and share.** Feeds follows recipe blogs and YouTube channels on Home, Discover browses a friend's shared Mealie server and copies the recipes you like, and the whole library can sync both ways with your own Mealie server.

Claims were checked against the code before they went into the copy:

| Claim | Status |
|---|---|
| Free | Yes. There is no StoreKit or purchase code |
| Open source | Yes. [`LICENSE`](../../../LICENSE) is MIT. Without a license file the public repo would not have granted anyone permission to reuse it, which is why it was added before advertising this |
| Import from anywhere on the web | Yes. Web pages, YouTube, public Instagram, TikTok, Facebook and Pinterest posts, scanned pages and the Share sheet |
| Plan with recipes or ideas | Yes. The Add Meal sheet takes free text (`NewIdeaSheet`); the plan model already allowed an entry with no recipe |
| Apple Intelligence for add, organize and plan | Yes, and no wider than that. Image Playground photos are separate |
| iPhone, iPad and Mac | Yes, and each has its own screenshot set |
| Follow recipe blogs and YouTube channels | Yes. Feeds reads RSS and Atom, saves the newest posts for offline reading, and shows them on Home and in their own tab |
| Browse a shared Mealie server | Yes. Discover is read-only; Add to My Recipes copies a recipe and its photo (`DiscoverController`) |
| Sync with Mealie | Yes. Recipes, photos, timelines, planned meals and groceries, both ways (`MealieSync`, [`docs/mealie.md`](../../../docs/mealie.md)) |

**One Apple rule shapes the wording.** Price words such as "free" can't appear in the app name, subtitle or screenshots (App Review Guideline 2.3.7; worth re-reading before each submission). So "free and open source" lives in the description and promotional text, the subtitle says "Open source recipe manager", and the screenshots show the product, not the price. Competitor names also can't appear in any metadata. **Mealie is in the keywords anyway**, by choice: the app syncs with it, so people searching for a Mealie client should find it. Apple discourages other apps' names in keywords, so a reviewer may ask for it to come out; if they do, drop it from the keywords and keep "Works with Mealie" in the description, where naming an integration is allowed. A competing listing was used for structure only (short ALL-CAPS feature sections), never its wording.


## Asset index

| What | File | Size | Upload to |
|---|---|---|---|
| App icon | [`images/icon/app-icon-1024.png`](images/icon/app-icon-1024.png) | 1024 × 1024, opaque | Flat copy of the default pot icon. The shipping icon comes from the binary (`App/AppIcon.icon`) |
| iPhone screenshots (10) | [`images/iphone/`](images/iphone/) | 1320 × 2868 | iPhone 6.9" display |
| iPad screenshots (10) | [`images/ipad/`](images/ipad/) | 2752 × 2064, landscape | iPad 13" display |
| Mac screenshots (9) | [`images/mac/`](images/mac/) | 2880 × 1800 | Mac |
| iPhone Duo screenshots, open (10) | [`images/iphone-duo-open/`](images/iphone-duo-open/) | 2853 × 2007 | iPhone Duo |
| iPhone Duo screenshots, closed (10) | [`images/iphone-duo/`](images/iphone-duo/) | 1398 × 2034 | iPhone Duo, if the open set isn't used |
| Product page header | [`images/creative/header.png`](images/creative/header.png) | 3840 × 1646 (21:9) | Product page header |
| Search result image | [`images/creative/search.png`](images/creative/search.png) | 3840 × 2560 (3:2) | Search results |
| Universal creative | [`images/creative/universal.png`](images/creative/universal.png) | 5244 × 2950 (16:9) | Header and search from one file |

Screenshots are high-quality JPEG (sRGB, no alpha). The icon and creative assets are PNG. App Store Connect scales the 6.9" and 13" sets down to the smaller device sizes, so no other iPhone or iPad sizes are needed. Mac accepts 1280 × 800, 1440 × 900, 2560 × 1600 and 2880 × 1800.

## Listing copy

### App name (30 characters max)

```
Recipes: Cook, Plan & Shop
```

26 characters. The app's display name on the Home Screen is "Recipes" (`CFBundleDisplayName`), and the plain name is almost certainly taken, so the listing name adds descriptors. **Availability is not checked**: reserve it in App Store Connect first. Alternates if it's taken:

- `Recipe Keeper: Cook & Plan` (26)
- `Recipes: Plan, Cook, Shop` (25)

### Subtitle (30 characters max)

```
Open source recipe manager
```

26 characters. "Open source" is indexed from here, so it is not repeated in the keywords.

### Promotional text (170 characters max)

Editable any time without a new release. This is where "free" can be said.

```
A free, open-source recipe manager for iPhone, iPad and Mac. Save recipes from any website, follow your favorite cooks, plan your week, and sync with Mealie. No ads.
```

165 characters.

### Description (4,000 characters max)

Leads with free and open source, then the three pillars in the order of the screenshots.

```
Recipes is a free, open-source recipe manager built for iPhone, iPad and Mac. There is no account to create and no ads, and the source code is public under the MIT license.

SAVE FROM ANYWHERE ON THE WEB
Send a recipe from Safari with the Share sheet, paste a link, or import a YouTube video. Recipes reads the ingredients, steps and photo, and you review them before anything is saved. The video stays pinned above the recipe, and tapping a step's time jumps to that moment. Cooking from a book? Scan the page with your camera. Or type one in yourself.

PLAN YOUR WEEK, WITH RECIPES OR IDEAS
Line up what you'll cook next in Up Next, then place recipes on days in your week. Not every meal is a recipe, so you can add an idea too, like "Taco night" or "Leftovers".

APPLE INTELLIGENCE, WHEN YOU WANT IT
On devices that support it, Apple Intelligence helps you add, organize and plan, and it runs on your device. It turns a video's captions into a recipe and splits steps that were pasted as one block. It sorts a long ingredient list into sections such as "For the sauce", and Smart Plan fills the empty slots in your week. You review everything before it's saved.

READS LIKE A COOKBOOK
Clear serif titles, amounts in bold, and preparation notes in quiet italics. Under every step you can see exactly which ingredients it uses.

COOK WITHOUT FUSS
Cook mode shows one step at a time in large type, keeps your screen awake, and lists the ingredients for that step. Times in the text become timers you start with a tap, and they keep counting on your Lock Screen. Cook several recipes at once.

SHOPPING THAT KEEPS UP
Add a recipe's ingredients to your grocery list in one tap. The list syncs both ways with the Reminders app.

A HOME THAT'S YOURS
Home shows today's meals, what's up next, your favorites, your tags and your newest recipes. Reorder the sections, hide the ones you don't use, and pick a cookbook color theme.

FOLLOW YOUR FAVORITE COOKS
Follow recipe blogs and YouTube channels and see their newest posts on Home, saved for reading offline. Swipe through them one at a time and save the ones you want to cook.

DISCOVER AND MEALIE
Works with Mealie. Browse a friend's shared Mealie recipes in Discover and add the ones you like to your own. Or sync your whole library with your own Mealie server: recipes, photos, planned meals and groceries, both ways.

STAYS ORGANIZED
Favorites or star ratings, tags you can nest like Dinner > Pasta, and quick search across titles, ingredients and tags. Give any recipe a photo from your library or Image Playground.

YOURS
Your recipes live in your own iCloud Drive and sync across iPhone, iPad and Mac. Print or share any recipe, and ask Siri to save a recipe, find one, or start cooking.

Some features, such as Smart Plan, ingredient sections and Image Playground photos, need a device that supports Apple Intelligence. Everything else works on every supported device.
```

### Keywords (100 characters max, comma-separated, no spaces)

Words already in the name and subtitle aren't repeated, since the store indexes those anyway.

```
mealie,meal planner,grocery list,cookbook,cooking,kitchen,timer,import,scan,video,dinner,organizer
```

### What's New (version 1.0)

```
Welcome to Recipes. Save recipes from the web or a video, plan your week, and cook step by step.
```

### URLs and legal

| Field | Value |
|---|---|
| Support URL | **Needed.** Not in the repo |
| Marketing URL | Optional |
| Privacy policy URL | **Needed.** Not in the repo (required for every app) |
| Copyright | `2026 Timmy Garrabrant` (confirm the legal name or entity to show) |

## Screenshots and captions

### The story

Each frame sells one thing in two or three words. Most people only see the first three in search results, so those carry the library, saving and Mealie.

| # | Caption | Line under it | Screen |
|---|---|---|---|
| 1 | Every recipe | Saved, synced and cooked from one place. | A recipe (the Kitchen on the Mac) |
| 2 | Save from anywhere | Videos, posts and any website. | The Share sheet just after a save, under the source logos |
| 3 | Sync with Mealie | Your own server, synced both ways. | The library, under the Mealie and Recipes icons |
| 4 | Cook step by step | Tap a time to start its timer. | Cook mode with a running timer |
| 5 | Plan your week | Add recipes, or just an idea. | The plan, with "Pizza night" beside real recipes |
| 6 | Shop from one list | It stays in sync with Reminders. | Groceries |
| 7 | Fill the gaps | Apple Intelligence plans your empty days. | Smart Plan's review page |
| 8 | Follow great cooks | Sites, YouTube channels and Reddit. | Discover |
| 9 | Borrow from a friend | Browse a shared Mealie server. | A shared library. Not in the Mac set |
| 10 | Just recipes | Open source. No account. No ads. Pick the icon you like. | The pot icon and the other choices |

The iPhone captions are in [`design/config.js`](design/config.js), and the other devices share the ones in [`design/devices.js`](design/devices.js).

### Style

| Role | Value |
|---|---|
| Backgrounds, in order | Tomato `#E23D28`, basil `#14714A`, blueberry `#3448B8`, lemon `#FFC42E`, then repeat |
| Text | Cream `#FFF6E6`, or ink `#33190B` on lemon |
| Type | Bricolage Grotesque ExtraBold for captions, Figtree SemiBold for the line under them (both OFL, in [`design/fonts`](design/fonts)) |
| Food | Cut-paper shapes with a cream edge that cross from one frame into the next. No food repeats within a set |
| Devices | Large, and cut off by the bottom edge |

### Sets

Upload in file order: the food only lines up when neighbors stay together. App Store Connect takes one iPhone Duo set per language, at either display size; use the open one.

### Creative assets

The header, search and universal images put the pot icon and "Every recipe, one place" among the same foods. They carry no pricing, URLs, other platforms or awards, per Apple's guidance. Preview them in App Store Connect's template before uploading, because Apple's safe areas differ slightly between the three.

### Preview video

[`preview/iphone.mp4`](preview/iphone.mp4) is the iPhone app preview, in the same style. It needs the music credit in [`preview/music/CREDITS.md`](preview/music/CREDITS.md) wherever it is shown. [`preview/README.md`](preview/README.md) has how to change it.

### Notes on the screenshots

- **The screens are the app's own views**, drawn by a test with the recipes in [`ScreenshotData/`](../ScreenshotData/), not photographed on a device. Developer Tools can add the same recipes to the app. The status bar, device frames and enlarged callouts are added by the templates.
- **Mac windows are finished by hand.** macOS draws the sidebar highlight and window buttons outside the app's view, so [`design/capture/mac.html`](design/capture/mac.html) lays them over the capture.
- **Smart Plan shows sample suggestions**, filled in by the capture test. Apple Intelligence wasn't run to make them.
- **The page behind the Share sheet is made up**, with a licensed photo.
- **Logos.** Meta's brand rules discourage showing its marks beside other networks, and Pinterest asks for its logo to link to a profile. If App Review or a brand objects, remove names from `logos` in `design/config.js` and render again.
- The captions never use price words ("free"), see [Positioning](#positioning).

## App information

| Field | Suggested value |
|---|---|
| Primary category | Food & Drink (already set in the app: `public.app-category.food-and-drink`) |
| Secondary category | Lifestyle |
| Platforms | iPhone, iPad, Mac. Requires iOS 26 and macOS 26 |
| Price | Your choice. Not set here |
| Age rating | Expected **4+**. Answer "None" to every content question. For "Unrestricted web access", the app only reads pages you give it and plays an embedded video, so the answer should be No, but confirm |
| Export compliance | No non-exempt encryption (`ITSAppUsesNonExemptEncryption` is already `false`) |
| Version / build | 1.0 (6), from `project.yml` |

### App Privacy ("nutrition label")

Suggested answer: **Data Not Collected.** Reasoning from the code:

- No analytics, advertising, crash-reporting or tracking SDKs. The only package dependency is Swift Argument Parser, used by the command-line tool.
- Recipes, plans and groceries are stored on the device and in the user's own iCloud Drive container. Nothing goes to a server you run.
- The app downloads web pages and video details only when the user imports a link.

**Check before you answer:** playing a video shows YouTube's embedded player, which is Google's code and can set its own cookies. Decide whether that needs to be disclosed. Apple's questionnaire asks about data collected by the app *and its third-party partners*.

### Permissions the app asks for

| Permission | When | Text shown to the user |
|---|---|---|
| Camera | First time they scan a recipe | Recipes uses the camera to scan recipes from books and printouts. |
| Reminders | When Groceries sync is on | Recipes keeps your grocery list in sync with a list in the Reminders app. |

### App Review notes

```
There is no sign-in. The app starts with an empty library and a short welcome tour.

To see it with content quickly: Settings (gear) > Data & Developer > Developer Tools > "Add Sample Recipes, Plan and Groceries". This adds a handful of built-in recipes, a week plan and a grocery list.

To try importing: tap + > "Import from Web or YouTube..." and paste any public recipe page or YouTube recipe video. Importing needs an internet connection.

Camera access is used only for "Scan Recipe...". Reminders access is used only when Groceries sync is on, to keep a list called "Groceries" in step with the app.

Apple Intelligence features (Smart Plan, ingredient sections, Image Playground photos) are optional. On devices without it, Smart Plan falls back to a simple rotation, and Settings explains what isn't available and why.

Syncing uses the user's iCloud Drive. Without iCloud, the app keeps the library on the device.
```

Verify the Developer Tools path on the final build, and decide whether you want reviewers to see that screen at all.

## Before you submit

- [ ] **Ship a build with the pot icon and the Instagram, TikTok and Pinterest import** before or with these screenshots, since they show both.
- [ ] **Support and privacy policy URLs.** Required, and neither exists in the repo.
- [ ] **Reserve the app name** (see alternates above).
- [x] **Set the Apple ID** in `App/AppStoreLink.swift`. Without it Settings hides the "Help Support Us" section, and the "Rate us" banner falls back to the in-app rating dialog, which iOS may not show.
- [ ] **Preview the creative assets** in App Store Connect's template for header, search and universal.
- [ ] **Localize** the captions in `design/` and the copy above if you ship in other languages.
- [ ] **App Privacy answers** (YouTube embed question above).

## Regenerating the assets

### Change a caption, color or food

The captured screens are in [`design/screens`](design/screens), so this needs only Node and Google Chrome:

```bash
node app-store/design/render.mjs              # every set, written to images/
node app-store/design/render.mjs ipad mac     # some sets
node app-store/design/render.mjs iphone/03    # one frame
```

Delete a set's old files first if you rename or reorder frames, since files are named by position.

### Capture the screens again

Needed when the app's UI changes. The capture test needs small temporary edits to the app, so do this in a separate worktree and don't commit it.

1. Apply [`design/capture/capture.patch`](design/capture/capture.patch) and copy [`CaptureTests.swift`](design/capture/CaptureTests.swift) into `RecipesTests/`, then run `bin/generate.sh`. The patch goes stale as the app changes; it hides the sidebar for the recipe frame, gives it a solid color elsewhere, loads feed photos at once, and fills in Smart Plan and the Share sheet.
2. Run `CaptureTests` on an iPhone simulator for the iPhone, iPad and iPhone Duo screens, and on `platform=macOS` for the Mac. Images go to `$CAPTURE_OUT/raw`.
3. Combine the Share sheet, Smart Plan and Mac windows with `design/capture/save.html` and `mac.html`, then save each screen as `design/screens/<device>/<scene>.jpg`.

`tools/capture.sh` and `capture-mac.sh` drive the real app instead. They still work for one-off screenshots, but the Mac one needs macOS to allow UI automation.

## Photo credits

The demo recipes use photos released under CC0, found on Wikimedia Commons, or under the Pexels License. Neither requires attribution. They're listed for the record, and in case a photo is ever re-licensed or taken down.

| Recipe photo | Commons file | License | Page |
|---|---|---|---|
| burrata | Valeria Boltneva on Pexels | Pexels License | <https://www.pexels.com/photo/gourmet-burrata-with-tomato-sauce-dish-29380175/> |
| caprese | Anya Dunes on Pexels | Pexels License | <https://www.pexels.com/photo/fresh-caprese-salad-with-cherry-tomatoes-36094517/> |
| tomato-soup | Sacha Moreau on Pexels | Pexels License | <https://www.pexels.com/photo/a-creamy-tomato-soup-17302314/> |
| pesto-pasta | Pesto Pasta (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Pesto_Pasta_(Unsplash).jpg> |
| butternut-soup | Autumn Soup (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Autumn_Soup_(Unsplash).jpg> |
| red-curry | Red Curry (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Red_Curry_(Unsplash).jpg> |
| pappardelle | Plate of Pasta (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Plate_of_Pasta_(Unsplash).jpg> |
| quiche | Quiche and Salad (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Quiche_and_Salad_(Unsplash).jpg> |
| shakshuka | Shakshuka (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Shakshuka_(Unsplash).jpg> |
| cookies | Chocolate chip cookies on cutting board.jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Chocolate_chip_cookies_on_cutting_board.jpg> |
| lemon-loaf | Lemon and lavender Bread (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Lemon_and_lavender_Bread_(Unsplash).jpg> |
| braised-beef | Meat Stew (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Meat_Stew_(Unsplash).jpg> |
| noodle-soup | Pho for Dinner (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Pho_for_Dinner_(Unsplash).jpg> |
| fig-toast | Gourmet Toast (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Gourmet_Toast_(Unsplash).jpg> |
| clams | Seafood Boil (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Seafood_Boil_(Unsplash).jpg> |
| lentil-salad | Healthy Lentil Salad (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Healthy_Lentil_Salad_(Unsplash).jpg> |
| egg-salad | Salad for dinner (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Salad_for_dinner_(Unsplash).jpg> |
| pancakes | Slicing Pancakes with Fork 374819.jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Slicing_Pancakes_with_Fork_374819.jpg> |
| fried-rice | Fried rice (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Fried_rice_(Unsplash).jpg> |
| feed: spring-greens | Fresh Salad (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Fresh_Salad_(Unsplash).jpg> |
| feed: galaxy-smoothie-bowl | Galaxy Smoothie Bowl (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Galaxy_Smoothie_Bowl_(Unsplash).jpg> |
| feed: brunch-bowl | Healthy Trendy Brunch (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:Healthy_Trendy_Brunch_(Unsplash).jpg> |
| feed: arugula-flatbread | A well garnished pizza (Unsplash).jpg | CC0 | <https://commons.wikimedia.org/wiki/File:A_well_garnished_pizza_(Unsplash).jpg> |

The photos are captured as shown on Commons at the time of download. Licensing was read from each file's Commons metadata, not independently verified.
