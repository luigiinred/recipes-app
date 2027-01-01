# feeds Specification

## Purpose
Following recipe sites, YouTube channels, subreddits and friends' Mealie cookbooks, seeing their newest recipes in Discover, searching for recipes online, and saving what you find with its maker's credit.

## Requirements

### Requirement: Feed subscriptions
The system SHALL store each subscription as a feed with `id`, `url`, `title` and `createdAt`, listed oldest first. See library-storage for where feeds are kept.

#### Scenario: Subscribing saves a feed
- **WHEN** the user subscribes to a blog
- **THEN** a feed with its feed URL and title is saved

### Requirement: Discover page
Discover SHALL list the newest posts of everything followed, newest first under Today, Yesterday, Past Week and then each month, each with its maker's name, its age and a save button. The newest post with a photo leads. A row of names filters the page to one site or one cookbook; those with something new come first, and the order holds until the page is left or refreshed. Posts viewed before the visit are hidden unless Show Viewed Posts is on. Mark All as Viewed can be undone. A wide screen shows columns; iPhone landscape has the names across the full width with the lead beside the newest posts, and an unfolded iPhone Duo keeps the lead on its left page. Anyone who chose One at a Time keeps it, and the menu offers Show as List.

#### Scenario: Nobody followed
- **WHEN** someone who follows nothing opens Discover
- **THEN** it opens on Find Sites, asking what they like to cook

#### Scenario: Everything viewed
- **GIVEN** every loaded post has been viewed and older pages remain
- **WHEN** the user opens Discover
- **THEN** older pages load before it says "You're all caught up"

#### Scenario: Offline with nothing saved
- **WHEN** no site answers because the device is offline
- **THEN** it says "You're offline" and offers Try Again, never that there are no recipes

### Requirement: Saving a found recipe
Every recipe that isn't in the library SHALL have one save button, wherever it was found. Saving keeps the photo and the maker's name and address. A recipe already saved from the same address, or the same recipe of the same server, is never saved twice; its button shows a check that opens the saved copy. The check is worked out from the library, so it survives a restart. Undo restores the library to what it was. Adding to Up Next or the plan saves it too. Saving needs a connection unless the recipe was already read.

#### Scenario: The same post twice
- **WHEN** the user saves a post, then saves a search result for the same page
- **THEN** the library holds one copy

#### Scenario: A video without a written recipe
- **WHEN** the user saves a video whose recipe can't be read
- **THEN** it's saved as an idea, and the app keeps looking for its recipe in the description and captions

### Requirement: Found recipe page
Opening a found recipe SHALL show its photo, maker and title at once and the rest as it's read, on the app's own recipe page. Saving turns the same page into the saved recipe's. A YouTube post's player shows right away and keeps playing when the recipe arrives. A post with no recipe opens as an article, in Reader or as the web page.

### Requirement: Find Sites
Find Sites SHALL offer popular sites by kind of cooking, each with its newest photos, a search by name that includes YouTube channels, and following by address. An address is only visited when the user submits it. Following lists every site and cookbook followed, where each can be opened or unfollowed, and a cookbook renamed, shared or given a new key. Unfollowing can be undone.

#### Scenario: Follow a channel by name
- **WHEN** the user searches "Pasta Grannies" and taps its Follow button
- **THEN** the channel's newest videos show up in Discover

#### Scenario: The address of a Mealie server
- **WHEN** the user enters a Mealie server's address
- **THEN** it offers to follow that cookbook

### Requirement: Finding the feed behind an address
The system SHALL accept either a feed URL or a site URL, prefixing "https://" when no scheme is given. If the address is not itself a feed, it looks for a `<link>` of type `application/rss+xml` or `application/atom+xml` in the page and subscribes to that. It reports "That doesn't look like a web address." for an invalid address, "No feed found at that address." when no feed link exists, and the HTTP status for a non-2xx response.

#### Scenario: Site address
- **GIVEN** a blog page links an RSS feed in its head
- **WHEN** the user submits the blog's address
- **THEN** the linked feed is saved with the feed's own title

### Requirement: Parsing RSS and Atom
The system SHALL read RSS, Atom and RDF feeds into posts with a title, link (resolved against the feed URL), optional published date, a plain-text summary of at most 240 characters, and an optional image taken from an image enclosure, a media thumbnail or content, or the first `<img>` in the summary. Posts without a title or a web link are dropped, and a document that is not a feed is rejected with "That address isn't an RSS or Atom feed."

#### Scenario: Atom entry
- **WHEN** an Atom feed titled "Atom Eats" with an entry "Tart" linking to https://example.com/tart is parsed
- **THEN** the feed title is "Atom Eats" and one post "Tart" with that link is returned

#### Scenario: Not a feed
- **WHEN** an HTML page is parsed as a feed
- **THEN** parsing fails

### Requirement: Search
One search SHALL serve Kitchen, Discover, All Recipes and the Mac window: matching recipes of yours under In My Recipes, then New to You with posts and cookbooks followed, the web and YouTube, without repeats. Posts and cookbooks already loaded show at once; the rest arrive together, waiting at most three seconds for slow ones. Each source has its own switch in Settings → Search. "Search the Web for …" comes last and opens Google in the app. No source needs an API key.

#### Scenario: A place that doesn't answer
- **WHEN** YouTube can't be reached
- **THEN** the other results show with "Couldn't reach YouTube." and Try Again

#### Scenario: Nothing anywhere
- **WHEN** every source answers and nothing matches
- **THEN** it says "No recipes found"

#### Scenario: A pasted address
- **WHEN** the search text is a web address
- **THEN** it offers to open that recipe
