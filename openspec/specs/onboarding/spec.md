# onboarding Specification

## Purpose
A welcome tour introduces the app and helps the user import a first recipe, and cut-paper animations show that it is working. Both run in the app on iPhone, iPad and Mac; the animations also appear in the Share extension.

## Requirements

### Requirement: When the tour shows
The system SHALL show the welcome tour once, after the library first loads, if the tour has not been completed and the library is empty; a library that already has recipes marks the tour completed without showing it. The tour covers the full screen on iPhone and iPad and opens as a 560 by 700 point sheet on Mac, and cannot be swiped away. Settings > Show Welcome Tour replays it at any time.

#### Scenario: First launch
- **GIVEN** a fresh install with an empty library
- **WHEN** the app finishes loading the library
- **THEN** the welcome tour opens

#### Scenario: Existing library
- **GIVEN** the tour was never completed and the library has recipes
- **WHEN** the app launches
- **THEN** the tour does not open and will not open on later launches

#### Scenario: Replay
- **WHEN** the user taps Show Welcome Tour in Settings
- **THEN** the tour opens on its first page

### Requirement: Tour pages
The system SHALL present seven pages in order: welcome ("Good food happens here."), Save any recipe (a mock share sheet with Save to Recipes highlighted and four numbered steps), Keep it organized, Cook with confidence, Let's add your first recipe!, Make it yours, and You're all set!. Page dots show the position. The primary button reads "Get Started" on the first page, "Next" on the next three, "Continue" on the add and try pages, and "Start Cooking" on the last, which finishes the tour.

#### Scenario: Walk through
- **GIVEN** the tour on the welcome page
- **WHEN** the user taps Get Started
- **THEN** the Save any recipe page is shown with a Next button

#### Scenario: Finish
- **GIVEN** the tour on the You're all set! page
- **WHEN** the user taps Start Cooking
- **THEN** the tour closes and is marked completed

### Requirement: Skipping
The system SHALL offer Skip Tour on every page except the last, which closes the tour and marks it completed.

#### Scenario: Skip early
- **WHEN** the user taps Skip Tour on the welcome page
- **THEN** the tour closes and does not open again on its own

### Requirement: Tour recipe sources
The system SHALL offer four real sources on the add page as photo cards: "World's Best Lasagna" (AllRecipes), "Easy Pancakes" (BBC Good Food), "White Chocolate Chip Cookies" (YouTube · Preppy Kitchen) and "Perfect Scrambled Eggs" (YouTube · Gordon Ramsay), loading their previews and cover photos in the background when the tour opens. A card whose recipe is already in the library, matched by source link (by video id for YouTube), shows a checkmark and its saved photo and cannot be tapped again.

#### Scenario: Video already saved with a different link
- **GIVEN** the library has a recipe whose source is the Scrambled Eggs video link with `&t=30s` appended
- **WHEN** the add page is shown
- **THEN** the Scrambled Eggs card shows as added

### Requirement: Importing a first recipe
The system SHALL import a tapped source card through the normal review step (see web-import and youtube-import), showing a loading card with Cancel while the import runs if its preview is not ready, and showing a failed import's error on the card. Continue stays disabled, with the note "Add at least one recipe to continue.", until at least one tour recipe is saved.

#### Scenario: Import a card
- **GIVEN** the add page with no tour recipes saved
- **WHEN** the user taps "Easy Pancakes" and saves it from the review screen
- **THEN** the card shows a checkmark
- **AND** Continue becomes enabled

#### Scenario: Nothing saved yet
- **GIVEN** the add page with no tour recipes saved
- **THEN** Continue is disabled and "Add at least one recipe to continue." is shown

### Requirement: Trying features on the saved recipe
The system SHALL show the first saved tour recipe on the Make it yours page with two actions: adding it to or removing it from Up Next, and adding its ingredients to Groceries (shown as "Added to Groceries" once any of its ingredients is on the list). If no tour recipe is saved the page shows "No recipe yet".

#### Scenario: Add to Up Next from the tour
- **GIVEN** a tour recipe was saved
- **WHEN** the user taps Add to Up Next on the Make it yours page
- **THEN** the recipe joins Up Next and the button reads "In Up Next"

### Requirement: Moving paper while the app works
The system SHALL show cut-paper animations while it works, in the app and in the Share extension: a stirring pot for importing a link, reading a scan, finding a video's recipe and Smart Plan; sliced fruit for pull to refresh and for rows and buttons that work; and a carrot cut by a real count for exporting and for a first read of 100 or more recipes from iCloud. They are hidden from VoiceOver, which reads the words beside them. Results and taps never wait for them.

#### Scenario: Importing a link
- **WHEN** an import is running
- **THEN** a pot is stirred above the import progress, and ingredients fall in only as they are really read

#### Scenario: A short wait
- **WHEN** a wait ends within 0.4 seconds
- **THEN** no animation is shown

#### Scenario: Stopped or failed
- **WHEN** work is stopped or comes to nothing
- **THEN** the pot fades away without its lid landing

### Requirement: Reduce Motion
The system SHALL hold the pot still, fade between opened fruits, and cut the carrot without moving the knife when Reduce Motion is on.

#### Scenario: Reduce Motion on
- **GIVEN** Reduce Motion is turned on
- **WHEN** a scan is being read
- **THEN** the pot is drawn still
