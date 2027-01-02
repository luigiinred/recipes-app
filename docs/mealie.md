# Syncing with Mealie

The app can keep its library in step with a [Mealie](https://github.com/mealie-recipes/mealie) server. It is optional: the app stays local-first, reads and writes the same JSON files with or without it, and works offline. Mealie is one more place those files are copied to and from.

The sync code is `MealieSync` in `apps/ios/Sources/RecipeKit/Mealie`, shared by the app and the `recipes mealie` command. It is separate from the [file sync protocol](sync-protocol.md), which only talks to this repo's own server.

## Connecting

In Mealie, open your profile, choose **API Tokens** and create one. In the app, go to Settings, Sync & Sharing, Connect to Mealie, and enter the server address and token. The address and token are kept in one iCloud Keychain item, so pairing one device pairs every device signed in to the same iCloud account, and disconnecting on one disconnects them all. Which things sync (planned meals, groceries, the shopping list name) is still chosen per device. Use `https://`; plain `http://` only works for servers on your local network.

## Sharing

Settings, Sync & Sharing, **Share Your Recipes** makes a link three ways. Each opens Recipes and sets everything up; the sheet that shows it can send it, copy it, or open it on the same device to try it.

- **Add a New User** makes a one-use invitation to your household (`POST /api/households/invitations`, or `/api/groups/invitations` on older servers) and a `recipes://mealie-invite?server=<address>&token=<invitation>` link. Opening it asks for a name, email, username and password, signs the new user up, signs in as them, makes them an API token and syncs as them.
- **Share This Account** makes a new API token named "Recipes shared <date>" and a `recipes://mealie?server=<address>&token=<token>` link. Opening it asks before connecting, and whoever opens it can read and change your Mealie recipes as you.
- **Share Read-Only** makes a token named "Recipes Discover shared <date>" and a `recipes://discover?…` link that adds the server to Discover.

Revoke an account or read-only link by deleting its token under API Tokens in Mealie; your own devices keep working. Links only work once the app is installed.

## Discover

Discover shows a friend's Mealie cookbook without syncing with it. Cookbooks come from a Share Read-Only link, from entering the server's address in **Find Sites**, or from **Follow a Friend's Cookbook** in Settings, Sync & Sharing. A link asks before the server is contacted. The same server can be added more than once, each with its own name, and **Use the Server I Sync With** fills in your own connection so you can see your recipes the way someone you share them with would. Servers are kept in the iCloud Keychain like your own connection, so they appear on every device.

A server needs no token when its group is public: paste the group's page (`https://mealie.example.com/g/<group>`) and leave the token empty. Recipes then reads Mealie's public explore API (`/api/explore/groups/<group>/recipes`), which shows only recipes marked public in households that aren't private. A Share Read-Only link for such a server is `recipes://discover?server=<address>&group=<group>`.

A search also lists matches from each cookbook you follow after your own recipes, read from the server the first time you search.

Each cookbook is one of the names across the top of Discover (and can also be a Kitchen section). **Save to My Recipes** keeps a copy with its photo and the cookbook's name; saving the same recipe again opens that copy. Adding one to Up Next or the plan saves it too. In **Following**, a cookbook can be renamed, shared, unfollowed or given a new key when its link stops working. The list is read from Mealie's recipe list and each recipe is read in full when it's opened. Ratings, favorites and the Up Next queue on the server belong to its owner and are left out.

The app never writes with a Discover token, but Mealie tokens carry the full rights of the user who made them, so the token itself could change that user's recipes. Share it only with people you trust.

From a terminal:

```bash
export MEALIE_URL=https://mealie.example.com MEALIE_TOKEN=...
recipes mealie            # --skip-meal-plan, --skip-groceries, --list "Name", --json
```

## What syncs

| In the app | In Mealie |
|---|---|
| Recipe title, summary, servings | name, description, servings |
| Prep and cook minutes | prep time and perform time (read from seconds or text) |
| Ingredients and their sections | ingredient text and ingredient titles |
| Steps | instructions |
| Tags | tags (and categories, which stay categories) |
| Source URL | `orgURL` |
| Notes | a note titled "Notes" |
| Star rating, favorite | your rating and favorite (per user) |
| Main photo | recipe image |
| Timeline (the times you cooked it, with notes) | the recipe's timeline: "info" and "comment" events, and its last-made date |
| Planned meals, ideas | meal plan entries (breakfast, lunch, dinner, snack) |
| Groceries | one shopping list, named in Settings (default "Recipes") |

Mealie's own system events (recipe created, updated) stay in Mealie. An event is matched by its time and note, so a recipe already in both places doesn't gain duplicates. Editing an event's note after it syncs isn't carried across.

Step timestamps, the Up Next queue and the recipe's photo URL have no place in Mealie, so they are stored in the recipe's `extras` under `recipesApp`. That is also what lets every device give a recipe the same id. Step photos stay on the device; Mealie has no per-step photos.

## How a pass works

Mealie has no change feed or ETags, so each device keeps the state both sides had after its last pass in `Application Support/MealieSync/<key>.json` (per library and server, outside the library folder, so iCloud never shares it between devices). A pass compares the library, Mealie and that state for every item.

- Changed on one side only: the change is copied across.
- Recipe changed on both: the later `updatedAt` wins. Meal plan and grocery items have no edit date, so the app's version wins.
- Recipes, photos and timeline events are never deleted by a sync, in either direction. A recipe removed from the app stays in Mealie, and one removed from Mealie stays in the app. Editing the copy that's left brings the recipe back on the other side, and so does losing the state file, for a recipe removed from the app.
- Planned meals and groceries do follow: one removed on one side and unchanged on the other is removed there too.
- Pushing re-reads the recipe from Mealie and changes only the fields above, so Mealie's nutrition, tools, structured ingredients (food, unit, quantity) and anything else it holds are left as they were.
- A pass that would remove more than half of the synced planned meals or groceries (and more than 10) stops and asks first.
- Losing the state file is safe: recipes are matched again by Mealie's own id, then the id in `extras`, then by title, ingredients and steps, so nothing is duplicated.
- Devices that share an iCloud library each keep their own state file. A recipe Mealie already knows by either id is never sent as a new one, and a copy of a recipe already in the library is never brought in.
- A pass only writes what really differs. Rewriting an identical recipe or photo would look like an edit to the other devices, and they would keep answering each other.

## Limits

- Ingredients the app writes reach Mealie as plain text (its "note"), not parsed into food and unit.
- Mealie's other meal types (side, drink, dessert) show up in the app as snacks.
- Several Mealie households or shopping lists are not browsed; the app uses the list whose name you give it.
- Ratings and favorites belong to the user the token was made for.

## Trying it locally

```bash
docker run -d -p 9925:9000 -e ALLOW_SIGNUP=false ghcr.io/mealie-recipes/mealie:latest
# sign in at http://localhost:9925 (changeme@example.com / MyPassword), then create an API token
```

`swift test` covers the sync against an in-memory Mealie (`FakeMealie`), so it needs no server.
