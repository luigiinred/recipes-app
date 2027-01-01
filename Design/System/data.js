window.DESIGN_SYSTEM = {
 "components": [
  {
   "group": "Cards",
   "id": "card-hero",
   "note": "PhotoCard, 4:3, corner 24.",
   "source": "RecipesHomeView.swift \u00b7 HeroCard",
   "title": "Hero card (Today, Up Next, Favorites)",
   "width": 370,
   "images": {
    "light": "components/card-hero.light.png",
    "dark": "components/card-hero.dark.png"
   },
   "size": [
    370,
    278
   ]
  },
  {
   "group": "Cards",
   "id": "card-recipe",
   "note": "PhotoCard, 4:3, corner 24.",
   "source": "RecipeListView.swift \u00b7 RecipeCard",
   "title": "Recipe card (grids)",
   "width": 260,
   "images": {
    "light": "components/card-recipe.light.png",
    "dark": "components/card-recipe.dark.png"
   },
   "size": [
    260,
    195
   ]
  },
  {
   "group": "Cards",
   "id": "card-drink-shelf",
   "note": "Home and Drinks shelves use 260; the Drinks page uses 280.",
   "source": "DrinksView.swift \u00b7 DrinkCard",
   "title": "Drink card in a shelf",
   "width": 260,
   "images": {
    "light": "components/card-drink-shelf.light.png",
    "dark": "components/card-drink-shelf.dark.png"
   },
   "size": [
    260,
    260
   ]
  },
  {
   "group": "Cards",
   "id": "card-drink-grid",
   "note": "",
   "source": "DrinksView.swift \u00b7 DrinkCard(aspectRatio: 1.2)",
   "title": "Drink card in a grid",
   "width": 179,
   "images": {
    "light": "components/card-drink-grid.light.png",
    "dark": "components/card-drink-grid.dark.png"
   },
   "size": [
    179,
    150
   ]
  },
  {
   "group": "Cards",
   "id": "card-feed",
   "note": "FeedShelf is 260 wide (300 on iPad); FeedRow uses 240.",
   "source": "FeedStreamView.swift \u00b7 FeedCard",
   "title": "Feed post card",
   "width": 260,
   "images": {
    "light": "components/card-feed.light.png",
    "dark": "components/card-feed.dark.png"
   },
   "size": [
    260,
    195
   ]
  },
  {
   "group": "Tiles",
   "id": "tile-page",
   "note": "Two columns, 12 apart, corner 18, padding 14.",
   "source": "RecipesHomeView.swift \u00b7 HomePages",
   "title": "Home page tile",
   "width": 370,
   "images": {
    "light": "components/tile-page.light.png",
    "dark": "components/tile-page.dark.png"
   },
   "size": [
    370,
    101
   ]
  },
  {
   "group": "Tiles",
   "id": "tile-tag",
   "note": "Minimum 84 wide, 16 apart.",
   "source": "RecipesHomeView.swift \u00b7 TagTile",
   "title": "Tag tile",
   "width": 84,
   "images": {
    "light": "components/tile-tag.light.png",
    "dark": "components/tile-tag.dark.png"
   },
   "size": [
    84,
    98
   ]
  },
  {
   "group": "Tiles",
   "id": "tile-folder",
   "note": "Corner 16, padding 16.",
   "source": "RecipeListView.swift \u00b7 FolderTile",
   "title": "Folder tile",
   "width": 370,
   "images": {
    "light": "components/tile-folder.light.png",
    "dark": "components/tile-folder.dark.png"
   },
   "size": [
    370,
    73
   ]
  },
  {
   "group": "Tiles",
   "id": "tile-mealie",
   "note": "",
   "source": "DiscoverView.swift \u00b7 MealieServerTile",
   "title": "Mealie server tile",
   "width": 260,
   "images": {
    "light": "components/tile-mealie.light.png",
    "dark": "components/tile-mealie.dark.png"
   },
   "size": [
    260,
    73
   ]
  },
  {
   "group": "Rows",
   "id": "row-recipe",
   "note": "ThumbnailRow: 64 thumbnail, 14 gap, 8 vertical padding.",
   "source": "RecipeListView.swift \u00b7 RecipeRow",
   "title": "Recipe row",
   "width": 370,
   "images": {
    "light": "components/row-recipe.light.png",
    "dark": "components/row-recipe.dark.png"
   },
   "size": [
    370,
    80
   ]
  },
  {
   "group": "Rows",
   "id": "row-feed",
   "note": "",
   "source": "FeedStreamView.swift \u00b7 FeedEntryRow",
   "title": "Feed post row",
   "width": 370,
   "images": {
    "light": "components/row-feed.light.png",
    "dark": "components/row-feed.dark.png"
   },
   "size": [
    370,
    80
   ]
  },
  {
   "group": "Rows",
   "id": "row-server",
   "note": "",
   "source": "MealieSettingsPage.swift \u00b7 MealieServerRow",
   "title": "Mealie server row",
   "width": 370,
   "images": {
    "light": "components/row-server.light.png",
    "dark": "components/row-server.dark.png"
   },
   "size": [
    370,
    88
   ]
  },
  {
   "group": "Chips",
   "id": "chip-tag",
   "note": "12 \u00d7 6 padding, capsule.",
   "source": "TagEditor.swift \u00b7 TagChip",
   "title": "Tag chip",
   "width": 140,
   "images": {
    "light": "components/chip-tag.light.png",
    "dark": "components/chip-tag.dark.png"
   },
   "size": [
    140,
    30
   ]
  },
  {
   "group": "Chips",
   "id": "chip-filter",
   "note": "",
   "source": "DrinksView.swift \u00b7 DrinkChip",
   "title": "Filter chip, off",
   "width": 140,
   "images": {
    "light": "components/chip-filter.light.png",
    "dark": "components/chip-filter.dark.png"
   },
   "size": [
    140,
    34
   ]
  },
  {
   "group": "Chips",
   "id": "chip-filter-on",
   "note": "",
   "source": "DrinksView.swift \u00b7 DrinkChip(selected:)",
   "title": "Filter chip, on",
   "width": 140,
   "images": {
    "light": "components/chip-filter-on.light.png",
    "dark": "components/chip-filter-on.dark.png"
   },
   "size": [
    140,
    34
   ]
  },
  {
   "group": "Headers",
   "id": "header-section",
   "note": "",
   "source": "SectionHeader.swift \u00b7 SectionHeader",
   "title": "Section header (the one standard heading)",
   "width": 370,
   "images": {
    "light": "components/header-section.light.png",
    "dark": "components/header-section.dark.png"
   },
   "size": [
    370,
    24
   ]
  },
  {
   "group": "Loading",
   "id": "loading-rows",
   "note": "",
   "source": "Shimmer.swift \u00b7 RecipeRowsSkeleton",
   "title": "Recipe rows skeleton",
   "width": 370,
   "images": {
    "light": "components/loading-rows.light.png",
    "dark": "components/loading-rows.dark.png"
   },
   "size": [
    370,
    170
   ]
  },
  {
   "group": "Loading",
   "id": "loading-drinks",
   "note": "",
   "source": "DrinksView.swift \u00b7 DrinkCardGridSkeleton",
   "title": "Drink grid skeleton",
   "width": 370,
   "images": {
    "light": "components/loading-drinks.light.png",
    "dark": "components/loading-drinks.dark.png"
   },
   "size": [
    370,
    260
   ]
  }
 ],
 "audit": {
  "spacing": [
   {
    "value": 0.0,
    "count": 37,
    "places": [
     "AppearanceSettings.swift:228",
     "CookModeView.swift:34",
     "CookModeView.swift:58",
     "CookModeView.swift:290",
     "DrinksView.swift:210",
     "DrinksView.swift:357",
     "FeedStreamView.swift:551",
     "FeedsView.swift:99",
     "FeedsView.swift:180",
     "ImportPreview.swift:22",
     "ImportPreview.swift:40",
     "IngredientEntryBar.swift:114"
    ]
   },
   {
    "value": 1.0,
    "count": 3,
    "places": [
     "IngredientEntryBar.swift:147",
     "SmartPlanSheet.swift:97",
     "SmartPlanSheet.swift:123"
    ]
   },
   {
    "value": 2.0,
    "count": 26,
    "places": [
     "CleanupAdvisor.swift:143",
     "CleanupAdvisor.swift:334",
     "CleanupAdvisor.swift:496",
     "CookModeView.swift:94",
     "DeveloperToolsView.swift:76",
     "DiscoverSearch.swift:425",
     "DiscoverSearch.swift:595",
     "DiscoverView.swift:197",
     "DiscoverView.swift:391",
     "FeedStreamView.swift:267",
     "FeedStreamView.swift:287",
     "FeedStreamView.swift:652"
    ]
   },
   {
    "value": 3.0,
    "count": 7,
    "places": [
     "AppearanceSettings.swift:240",
     "DiscoverSearch.swift:337",
     "FreeTextItems.swift:134",
     "MealBoardView.swift:416",
     "Onboarding/OnboardingSetupPages.swift:35",
     "RecipeTimelineSheet.swift:30",
     "RecipesHomeView.swift:1581"
    ]
   },
   {
    "value": 4.0,
    "count": 15,
    "places": [
     "AppearanceSettings.swift:239",
     "CleanupAdvisor.swift:302",
     "DrinksView.swift:332",
     "FeedStreamView.swift:653",
     "FreeTextItems.swift:40",
     "InlineAlert.swift:46",
     "InlineAlert.swift:51",
     "MealBoardView.swift:412",
     "Mealie/MealieSettingsPage.swift:255",
     "PhotoCard.swift:15",
     "RecipeActions.swift:28",
     "RecipeListView.swift:416"
    ]
   },
   {
    "value": 6.0,
    "count": 18,
    "places": [
     "AppearanceSettings.swift:107",
     "CleanupAdvisor.swift:263",
     "DrinksView.swift:378",
     "FeedStreamView.swift:609",
     "FlowLayout.swift:78",
     "IngredientEntryBar.swift:14",
     "MascotStyle.swift:86",
     "MealBoardView.swift:310",
     "MealBoardView.swift:508",
     "MealBoardView.swift:617",
     "Mealie/MealieSettingsPage.swift:169",
     "RecipeDetailView.swift:492"
    ]
   },
   {
    "value": 8.0,
    "count": 39,
    "places": [
     "AppearanceSettings.swift:83",
     "CleanupAdvisor.swift:242",
     "CookModeView.swift:333",
     "CookModeView.swift:355",
     "CookModeView.swift:417",
     "DrinksView.swift:229",
     "DrinksView.swift:261",
     "DrinksView.swift:262",
     "FeedStreamView.swift:283",
     "FeedStreamView.swift:390",
     "FeedStreamView.swift:427",
     "FeedStreamView.swift:650"
    ]
   },
   {
    "value": 10.0,
    "count": 21,
    "places": [
     "AppearanceSettings.swift:23",
     "AppearanceSettings.swift:68",
     "AppearanceSettings.swift:106",
     "DiscoverSearch.swift:309",
     "DiscoverSearch.swift:404",
     "DiscoverView.swift:310",
     "DrinksView.swift:278",
     "FeedStreamView.swift:483",
     "FeedsView.swift:121",
     "ImportPreview.swift:138",
     "ImportProgressView.swift:60",
     "MealBoardView.swift:507"
    ]
   },
   {
    "value": 12.0,
    "count": 51,
    "places": [
     "AppearanceSettings.swift:28",
     "AppearanceSettings.swift:28",
     "AppearanceSettings.swift:28",
     "AppearanceSettings.swift:172",
     "AppearanceSettings.swift:172",
     "CleanupAdvisor.swift:141",
     "CleanupAdvisor.swift:238",
     "CleanupAdvisor.swift:333",
     "CookModeView.swift:385",
     "DeveloperToolsView.swift:75",
     "DiscoverSearch.swift:423",
     "DiscoverView.swift:341"
    ]
   },
   {
    "value": 14.0,
    "count": 17,
    "places": [
     "AppearanceSettings.swift:171",
     "DiscoverView.swift:192",
     "DiscoverView.swift:389",
     "FeedStreamView.swift:265",
     "FeedStreamView.swift:285",
     "FeedStreamView.swift:472",
     "ImportProgressView.swift:56",
     "RecipeEditorView.swift:391",
     "RecipeListView.swift:635",
     "RecipePDF.swift:206",
     "RecipesHomeView.swift:764",
     "RecipesHomeView.swift:818"
    ]
   },
   {
    "value": 16.0,
    "count": 16,
    "places": [
     "CookModeView.swift:139",
     "DiscoverView.swift:266",
     "DiscoverView.swift:270",
     "DrinksView.swift:525",
     "DrinksView.swift:548",
     "DrinksView.swift:548",
     "DrinksView.swift:587",
     "DrinksView.swift:587",
     "FeedStreamView.swift:779",
     "FeedsView.swift:156",
     "MealBoardView.swift:231",
     "Mealie/MealieSettingsPage.swift:253"
    ]
   },
   {
    "value": 18.0,
    "count": 2,
    "places": [
     "MascotStyle.swift:84",
     "RecipeDetailView.swift:395"
    ]
   },
   {
    "value": 20.0,
    "count": 13,
    "places": [
     "DiscoverView.swift:291",
     "DrinksView.swift:205",
     "DrinksView.swift:575",
     "FeedStreamView.swift:429",
     "FeedStreamView.swift:513",
     "FeedStreamView.swift:1104",
     "FeedStreamView.swift:1114",
     "FeedStreamView.swift:1122",
     "Onboarding/OnboardingView.swift:96",
     "RecipeListView.swift:180",
     "RecipePDF.swift:207",
     "RecipesHomeView.swift:857"
    ]
   },
   {
    "value": 22.0,
    "count": 2,
    "places": [
     "ImportPreview.swift:83",
     "RecipeDetailView.swift:560"
    ]
   },
   {
    "value": 24.0,
    "count": 4,
    "places": [
     "Onboarding/OnboardingSetupPages.swift:57",
     "Onboarding/OnboardingView.swift:128",
     "RecipeDetailView.swift:245",
     "RecipesHomeView.swift:736"
    ]
   },
   {
    "value": 28.0,
    "count": 7,
    "places": [
     "AppearanceSettings.swift:21",
     "DiscoverView.swift:265",
     "DrinksView.swift:268",
     "DrinksView.swift:302",
     "Onboarding/OnboardingView.swift:92",
     "RecipeDetailView.swift:295",
     "RecipeListView.swift:169"
    ]
   },
   {
    "value": 36.0,
    "count": 2,
    "places": [
     "FeedStreamView.swift:235",
     "FeedStreamView.swift:376"
    ]
   }
  ],
  "padding": [
   {
    "value": 2.0,
    "count": 6,
    "places": [
     "CookModeView.swift:342",
     "InlineAlert.swift:59",
     "MealBoardView.swift:622",
     "MealBoardView.swift:659",
     "RecipePDF.swift:214",
     "RecipesHomeView.swift:1405"
    ]
   },
   {
    "value": 3.0,
    "count": 5,
    "places": [
     "AppearanceSettings.swift:233",
     "DiscoverSearch.swift:332",
     "FreeTextItems.swift:140",
     "MealBoardView.swift:930",
     "SettingsView.swift:742"
    ]
   },
   {
    "value": 4.0,
    "count": 25,
    "places": [
     "AppearanceSettings.swift:35",
     "AppearanceSettings.swift:37",
     "AppearanceSettings.swift:56",
     "AppearanceSettings.swift:69",
     "AppearanceSettings.swift:134",
     "AppearanceSettings.swift:250",
     "CleanupAdvisor.swift:309",
     "CookModeView.swift:296",
     "DiscoverSearch.swift:349",
     "FeedStreamView.swift:498",
     "FlowLayout.swift:83",
     "ImportPreview.swift:103"
    ]
   },
   {
    "value": 5.0,
    "count": 2,
    "places": [
     "FeedStreamView.swift:874",
     "RecipeDetailView.swift:574"
    ]
   },
   {
    "value": 6.0,
    "count": 29,
    "places": [
     "AppearanceSettings.swift:248",
     "CleanupAdvisor.swift:265",
     "CleanupAdvisor.swift:269",
     "CookModeView.swift:320",
     "DiscoverSearch.swift:331",
     "DiscoverSearch.swift:409",
     "EmptyStateView.swift:24",
     "ImportPreview.swift:42",
     "MealBoardView.swift:319",
     "MealBoardView.swift:658",
     "MealBoardView.swift:930",
     "MealBoardView.swift:932"
    ]
   },
   {
    "value": 7.0,
    "count": 3,
    "places": [
     "IngredientEntryBar.swift:53",
     "MealBoardView.swift:534",
     "MealBoardView.swift:622"
    ]
   },
   {
    "value": 8.0,
    "count": 26,
    "places": [
     "AppearanceSettings.swift:244",
     "CookModeView.swift:231",
     "CookModeView.swift:368",
     "DiscoverSearch.swift:200",
     "DiscoverSearch.swift:334",
     "DrinksView.swift:256",
     "DrinksView.swift:362",
     "DrinksView.swift:384",
     "FeedStreamView.swift:310",
     "FeedStreamView.swift:408",
     "FeedStreamView.swift:632",
     "ImportPreview.swift:37"
    ]
   },
   {
    "value": 9.0,
    "count": 3,
    "places": [
     "FlowLayout.swift:83",
     "RecipeDetailView.swift:574",
     "SettingsView.swift:707"
    ]
   },
   {
    "value": 10.0,
    "count": 12,
    "places": [
     "CleanupAdvisor.swift:265",
     "CleanupAdvisor.swift:269",
     "CleanupAdvisor.swift:316",
     "DrinksView.swift:480",
     "FeedStreamView.swift:396",
     "FeedStreamView.swift:873",
     "ImportPreview.swift:35",
     "ImportPreview.swift:58",
     "Onboarding/OnboardingView.swift:161",
     "RootView.swift:638",
     "TagEditor.swift:48",
     "YouTubePlayer.swift:243"
    ]
   },
   {
    "value": 11.0,
    "count": 1,
    "places": [
     "RecipePDF.swift:287"
    ]
   },
   {
    "value": 12.0,
    "count": 24,
    "places": [
     "AppearanceSettings.swift:89",
     "CleanupAdvisor.swift:159",
     "CleanupAdvisor.swift:162",
     "CookModeView.swift:161",
     "CookModeView.swift:172",
     "DiscoverSearch.swift:236",
     "DrinksView.swift:536",
     "FeedStreamView.swift:631",
     "FeedStreamView.swift:860",
     "IngredientEntryBar.swift:14",
     "IngredientEntryBar.swift:30",
     "IngredientEntryBar.swift:52"
    ]
   },
   {
    "value": 14.0,
    "count": 15,
    "places": [
     "AppearanceSettings.swift:113",
     "CleanupAdvisor.swift:158",
     "CookModeView.swift:368",
     "CookModeView.swift:424",
     "DiscoverSearch.swift:431",
     "DrinksView.swift:383",
     "FeedStreamView.swift:407",
     "FeedsView.swift:192",
     "ImportPreview.swift:35",
     "InlineAlert.swift:32",
     "PhotoCard.swift:25",
     "RecipeDetailView.swift:456"
    ]
   },
   {
    "value": 16.0,
    "count": 35,
    "places": [
     "AddToPlanSheet.swift:128",
     "AppearanceSettings.swift:42",
     "AppearanceSettings.swift:52",
     "AppearanceSettings.swift:60",
     "AppearanceSettings.swift:191",
     "CleanupAdvisor.swift:157",
     "CleanupAdvisor.swift:161",
     "DiscoverView.swift:127",
     "DiscoverView.swift:204",
     "DiscoverView.swift:398",
     "FeedStreamView.swift:274",
     "FeedStreamView.swift:308"
    ]
   },
   {
    "value": 18.0,
    "count": 3,
    "places": [
     "FeedsView.swift:125",
     "MascotStyle.swift:93",
     "Toast.swift:65"
    ]
   },
   {
    "value": 20.0,
    "count": 15,
    "places": [
     "AppearanceSettings.swift:59",
     "CookModeView.swift:319",
     "ImportPreview.swift:56",
     "ImportPreview.swift:123",
     "MealBoardView.swift:557",
     "Mealie/MealieSettingsPage.swift:187",
     "Onboarding/OnboardingView.swift:46",
     "Onboarding/OnboardingView.swift:123",
     "Panel.swift:162",
     "RecipeListView.swift:420",
     "RecipesHomeView.swift:1487",
     "Shimmer.swift:72"
    ]
   },
   {
    "value": 22.0,
    "count": 1,
    "places": [
     "RecipeListView.swift:232"
    ]
   },
   {
    "value": 24.0,
    "count": 12,
    "places": [
     "DiscoverView.swift:277",
     "FeedPostActions.swift:83",
     "FeedPostActions.swift:87",
     "FeedStreamView.swift:625",
     "ImportPreview.swift:57",
     "MascotStyle.swift:100",
     "Onboarding/OnboardingView.swift:51",
     "Onboarding/OnboardingView.swift:273",
     "RecipeDetailView.swift:257",
     "RecipeDetailView.swift:301",
     "RecipeDetailView.swift:321",
     "RecipeListView.swift:190"
    ]
   },
   {
    "value": 28.0,
    "count": 3,
    "places": [
     "EmptyStateView.swift:26",
     "FeedStreamView.swift:500",
     "PhotoCard.swift:24"
    ]
   },
   {
    "value": 40.0,
    "count": 2,
    "places": [
     "FeedStreamView.swift:451",
     "Onboarding/OnboardingView.swift:213"
    ]
   },
   {
    "value": 48.0,
    "count": 1,
    "places": [
     "WeekBar.swift:28"
    ]
   },
   {
    "value": 64.0,
    "count": 1,
    "places": [
     "Toast.swift:70"
    ]
   },
   {
    "value": 70.0,
    "count": 2,
    "places": [
     "MealBoardView.swift:197",
     "MealBoardView.swift:664"
    ]
   },
   {
    "value": 72.0,
    "count": 1,
    "places": [
     "RecipeListView.swift:212"
    ]
   },
   {
    "value": 78.0,
    "count": 1,
    "places": [
     "ThumbnailRow.swift:63"
    ]
   }
  ],
  "corner": [
   {
    "value": 3.0,
    "count": 1,
    "places": [
     "RecipesHomeView.swift:1585"
    ]
   },
   {
    "value": 4.0,
    "count": 2,
    "places": [
     "AppearanceSettings.swift:245",
     "AppearanceSettings.swift:246"
    ]
   },
   {
    "value": 5.0,
    "count": 1,
    "places": [
     "SettingsView.swift:726"
    ]
   },
   {
    "value": 6.0,
    "count": 1,
    "places": [
     "DiscoverSearch.swift:333"
    ]
   },
   {
    "value": 8.0,
    "count": 5,
    "places": [
     "CategoryDragAndDrop.swift:51",
     "CategoryDragAndDrop.swift:136",
     "CleanupAdvisor.swift:267",
     "CleanupAdvisor.swift:271",
     "RecipeEditorView.swift:586"
    ]
   },
   {
    "value": 10.0,
    "count": 5,
    "places": [
     "CleanupAdvisor.swift:318",
     "RecipeEditorView.swift:394",
     "RecipePDF.swift:223",
     "SettingsView.swift:710",
     "SettingsView.swift:711"
    ]
   },
   {
    "value": 11.0,
    "count": 1,
    "places": [
     "AppearanceSettings.swift:232"
    ]
   },
   {
    "value": 12.0,
    "count": 9,
    "places": [
     "DiscoverSearch.swift:238",
     "MealBoardView.swift:221",
     "MealBoardView.swift:223",
     "MealBoardView.swift:951",
     "MealBoardView.swift:963",
     "StepImageView.swift:17",
     "StepImageView.swift:19",
     "TagEditor.swift:49",
     "TagEditor.swift:50"
    ]
   },
   {
    "value": 13.0,
    "count": 1,
    "places": [
     "SettingsView.swift:745"
    ]
   },
   {
    "value": 14.0,
    "count": 11,
    "places": [
     "AppearanceSettings.swift:224",
     "CookModeView.swift:426",
     "DiscoverSearch.swift:280",
     "DiscoverSearch.swift:432",
     "FeedStreamView.swift:710",
     "FreeTextItems.swift:130",
     "ImportPreview.swift:36",
     "RecipeDetailView.swift:529",
     "RecipeDetailView.swift:548",
     "RecipeDetailView.swift:549",
     "RecipeListView.swift:787"
    ]
   },
   {
    "value": 16.0,
    "count": 19,
    "places": [
     "DiscoverView.swift:206",
     "DiscoverView.swift:207",
     "DiscoverView.swift:400",
     "DiscoverView.swift:401",
     "FeedStreamView.swift:275",
     "FeedStreamView.swift:276",
     "FeedStreamView.swift:311",
     "MascotStyle.swift:43",
     "MascotStyle.swift:45",
     "MealBoardView.swift:798",
     "MealBoardView.swift:875",
     "MealBoardView.swift:876"
    ]
   },
   {
    "value": 18.0,
    "count": 6,
    "places": [
     "DiscoverSearch.swift:324",
     "InlineAlert.swift:36",
     "MascotStyle.swift:94",
     "RecipeDetailView.swift:500",
     "RecipesHomeView.swift:1629",
     "RecipesHomeView.swift:1630"
    ]
   },
   {
    "value": 20.0,
    "count": 10,
    "places": [
     "AppearanceSettings.swift:44",
     "AppearanceSettings.swift:53",
     "AppearanceSettings.swift:192",
     "ImportPreview.swift:90",
     "Onboarding/OnboardingSetupPages.swift:61",
     "RecipeListView.swift:234",
     "RecipeListView.swift:421",
     "RecipesHomeView.swift:1393",
     "RecipesHomeView.swift:1397",
     "RecipesHomeView.swift:1399"
    ]
   },
   {
    "value": 22.0,
    "count": 3,
    "places": [
     "AppearanceSettings.swift:91",
     "AppearanceSettings.swift:93",
     "CleanupAdvisor.swift:160"
    ]
   },
   {
    "value": 24.0,
    "count": 5,
    "places": [
     "AppearanceSettings.swift:115",
     "AppearanceSettings.swift:117",
     "AppearanceSettings.swift:120",
     "FeedPostActions.swift:94",
     "FeedStreamView.swift:785"
    ]
   },
   {
    "value": 28.0,
    "count": 1,
    "places": [
     "FeedStreamView.swift:630"
    ]
   },
   {
    "value": 40.0,
    "count": 2,
    "places": [
     "MealBoardView.swift:564",
     "MealBoardView.swift:567"
    ]
   }
  ],
  "width": [
   {
    "value": 0.0,
    "count": 5,
    "places": [
     "ChipFlow.swift:27",
     "FlowLayout.swift:26",
     "Panel.swift:115",
     "RecipesHomeView.swift:1278",
     "YouTubePlayer.swift:179"
    ]
   },
   {
    "value": 4.0,
    "count": 1,
    "places": [
     "MealBoardView.swift:417"
    ]
   },
   {
    "value": 5.0,
    "count": 1,
    "places": [
     "AppearanceSettings.swift:241"
    ]
   },
   {
    "value": 6.0,
    "count": 1,
    "places": [
     "CookModeView.swift:295"
    ]
   },
   {
    "value": 7.0,
    "count": 1,
    "places": [
     "RecipesHomeView.swift:1342"
    ]
   },
   {
    "value": 18.0,
    "count": 1,
    "places": [
     "RecipePDF.swift:284"
    ]
   },
   {
    "value": 20.0,
    "count": 1,
    "places": [
     "RecipesHomeView.swift:1010"
    ]
   },
   {
    "value": 22.0,
    "count": 3,
    "places": [
     "AppearanceSettings.swift:141",
     "ImportProgressView.swift:62",
     "RecipeEditorView.swift:357"
    ]
   },
   {
    "value": 24.0,
    "count": 3,
    "places": [
     "CookModeView.swift:254",
     "SmartPlanSheet.swift:96",
     "SmartPlanSheet.swift:122"
    ]
   },
   {
    "value": 28.0,
    "count": 3,
    "places": [
     "CookModeView.swift:220",
     "InlineAlert.swift:45",
     "MealBoardView.swift:480"
    ]
   },
   {
    "value": 30.0,
    "count": 1,
    "places": [
     "SettingsView.swift:705"
    ]
   },
   {
    "value": 32.0,
    "count": 5,
    "places": [
     "DiscoverView.swift:196",
     "DiscoverView.swift:390",
     "FeedStreamView.swift:302",
     "InlineAlert.swift:26",
     "RecipeListView.swift:639"
    ]
   },
   {
    "value": 34.0,
    "count": 1,
    "places": [
     "Onboarding/OnboardingSetupPages.swift:33"
    ]
   },
   {
    "value": 36.0,
    "count": 7,
    "places": [
     "AppearanceSettings.swift:177",
     "DrinksView.swift:473",
     "MealBoardView.swift:534",
     "MealBoardView.swift:716",
     "Onboarding/OnboardingSetupPages.swift:93",
     "RecipeEditorView.swift:585",
     "RecipesHomeView.swift:1090"
    ]
   },
   {
    "value": 38.0,
    "count": 1,
    "places": [
     "SettingsView.swift:702"
    ]
   },
   {
    "value": 44.0,
    "count": 1,
    "places": [
     "YouTubeFeeds.swift:38"
    ]
   },
   {
    "value": 48.0,
    "count": 1,
    "places": [
     "RecipeEditorView.swift:275"
    ]
   },
   {
    "value": 52.0,
    "count": 1,
    "places": [
     "RecipeEditorView.swift:368"
    ]
   },
   {
    "value": 56.0,
    "count": 2,
    "places": [
     "AppearanceSettings.swift:133",
     "YouTubePlayer.swift:243"
    ]
   },
   {
    "value": 58.0,
    "count": 2,
    "places": [
     "AppearanceSettings.swift:226",
     "RecipeEditorView.swift:278"
    ]
   },
   {
    "value": 64.0,
    "count": 1,
    "places": [
     "FreeTextItems.swift:132"
    ]
   },
   {
    "value": 72.0,
    "count": 1,
    "places": [
     "EmptyStateView.swift:48"
    ]
   },
   {
    "value": 76.0,
    "count": 1,
    "places": [
     "RecipesHomeView.swift:1362"
    ]
   },
   {
    "value": 96.0,
    "count": 1,
    "places": [
     "RecipeEditorView.swift:393"
    ]
   },
   {
    "value": 112.0,
    "count": 1,
    "places": [
     "RecipePDF.swift:222"
    ]
   },
   {
    "value": 220.0,
    "count": 1,
    "places": [
     "DiscoverSearch.swift:237"
    ]
   },
   {
    "value": 240.0,
    "count": 1,
    "places": [
     "FeedStreamView.swift:640"
    ]
   },
   {
    "value": 260.0,
    "count": 2,
    "places": [
     "DrinksView.swift:713",
     "FeedStreamView.swift:773"
    ]
   },
   {
    "value": 264.0,
    "count": 1,
    "places": [
     "MealBoardView.swift:233"
    ]
   },
   {
    "value": 280.0,
    "count": 1,
    "places": [
     "DrinksView.swift:518"
    ]
   },
   {
    "value": 560.0,
    "count": 1,
    "places": [
     "Onboarding/OnboardingView.swift:67"
    ]
   }
  ]
 },
 "screens": [
  {
   "title": "Home",
   "image": "screens/homeSearch.light.png"
  },
  {
   "title": "Home sections",
   "image": "screens/testHomeShelf.light.png"
  },
  {
   "title": "Drinks",
   "image": "screens/shelvesBySpirit.light.png"
  },
  {
   "title": "Layout settings",
   "image": "screens/layout.light.png"
  },
  {
   "title": "Mealie server",
   "image": "screens/connected.light.png"
  },
  {
   "title": "Recipe",
   "image": "screens/detail.light.png"
  }
 ]
};
