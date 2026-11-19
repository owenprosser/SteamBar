# SteamBar Game Browser — Design

**Date:** 2026-11-19
**Status:** Approved
**Builds on:** [2026-11-17-steambar-design.md](2026-11-17-steambar-design.md)

## Summary

A window for browsing the whole Steam library: a searchable list of every owned game on the left, and the selected game's details on the right (playtime, achievements, store info, artwork, install state on the PC). Games can be launched from it like from the menu, and games not installed on the PC can be installed there.

## UI

Standard SwiftUI/AppKit controls only, as in the main spec.

- `Window("Games", id: "browser")` scene with a `NavigationSplitView`.
- Opened from a new "Browse Games" menu item (⌘B), above "Settings…". While the window is open the app shows in the Dock and ⌘-Tab (`NSApp.setActivationPolicy(.regular)`); when it closes the app returns to `.accessory`.

### Sidebar

- `List` of every owned game with `.searchable` (case- and diacritic-insensitive match on the name).
- Toolbar: Show picker (All / Installed) and Sort picker (Recently played / Name / Playtime). Recently played puts never-played games last, by name.
- Row: 32 pt icon, name, subtitle: "Installed · 12.4 h", "Not installed · 3.0 h", or just the playtime when the install state is unknown. Playtime under one hour shows minutes ("45 min"); never played shows "Never played".
- Selection persists while the window is open; the first game is selected when the window opens.
- Empty states: "No games — check Settings" when the library is empty; "No matches" when the search or filter hides everything.

### Detail pane

A `ScrollView` of sections; each loads and fails on its own.

1. **Header** — hero artwork (`library_hero`, else a grey frame with a game-controller symbol), game name, and the primary button:
   - Installed: **Play** (same flow as the menu: wake, launch, switch desk).
   - Not installed: **Install on PC** (see Install flow).
   - Install state unknown: **Play** (the agent reports failure if it isn't installed).
   - Disabled while any launch or install request is in progress.
2. **Stats** — total playtime, last two weeks, last played; on the PC: Installed (size on disk, "Update pending" when set) / Not installed / Unknown (PC never reported).
3. **Achievements** — "23 of 50" with a `ProgressView`, then one row per achievement: icon (locked icons for locked achievements), name, description, unlock date, global rarity ("4.2 % of players"). Unlocked first, newest first; then locked, rarest last. Locked hidden achievements show "Hidden achievement" with no description. Omitted when the game has no achievements.
4. **About** — short description, developer, publisher, release date, genres, and a "View in Steam Store" link (`https://store.steampowered.com/app/<appID>`).

Section failures show one secondary-text line in the section ("Couldn't load achievements."), never a notification. A private profile shows "Achievements are private — set Game details to Public in your Steam privacy settings." Sections show a `ProgressView` while loading.

The menu bar menu is unchanged: it shows the 10 most recently played games.

## Data sources

| Data | Source | Cached |
|---|---|---|
| Library, names, icons, last played, total and 2-week playtime | Steam Web API `IPlayerService/GetOwnedGames` (`playtime_forever`, `playtime_2weeks`) | `games.json`, refreshed as now |
| Install state, size on disk, update pending | Agent `GET /games` | in `games.json` (last known) |
| Player achievements | `ISteamUserStats/GetPlayerAchievements/v1` (key, steamid, appid) | 2 min; rechecked every 2 min while the game's page is open |
| Achievement names, descriptions (hidden ones included; a locked hidden one's is never shown), icons, hidden flag, global rarity | `IPlayerService/GetGameAchievements/v1` (appid, language; no key; undocumented, used by Steam's store) | 7 days |
| Description, developer, publisher, release date, genres | `https://store.steampowered.com/api/appdetails?appids=<id>` (unofficial; ~200 requests / 5 min) | 7 days |
| Artwork | Library hero (1920 × 620) at the URL from the keyless `IStoreBrowseService/GetItems` with `include_assets` (hashed folder and `?t=` timestamp); no fallback image | lookup daily; image kept while its URL is unchanged |
| Achievement icons | URLs from the schema | 7 days |

Details are fetched only when a game is selected. The details cache is limited to 200 MB; past that, the games viewed least recently are removed. Data younger than its cache age is shown without a request; older data is re-fetched, and if that fails the old data is shown instead. With no network, whatever is cached is shown and missing sections show their failure line.

A Steam Web API key and SteamID64 are required for playtime and achievements; without them those sections show "Add your Steam API key in Settings to see achievements." The store and artwork need no key.

## Components

### SteamBarCore

- **`Game`** — adds `playtimeTotal: Int?` and `playtimeRecent: Int?` (minutes; nil when only the agent knows the game) and `install: InstallState?` (`installed: Bool`, `sizeOnDisk: Int64?`, `updatePending: Bool`; nil = the PC never reported this game). Decoding an old `games.json` without these fields must succeed.
- **`GameMerger`** — `library(agent:web:)` returns every game from both sources (agent wins for name and install state; latest last-played wins). When the Web API doesn't answer, the previous library stands in for it. Agent-only games that were never played (Steam tools such as Steamworks Common Redistributables) are left out. A web game missing from a successful agent response is `install = .notInstalled`; when the agent didn't answer, the previous install state from the cached library is kept. The menu's list is `recent(from: library, limit: 10)` (the current filter and sort).
- **`AppModel`** — `games` becomes the full library (cached in `games.json`); `menuGames` is the recent 10. New `install(_ game:)`.
- **`SteamWebAPI`** — `ownedGames` reads the playtime fields; new `playerAchievements(appID:)`, `achievementSchema(appID:)`, `globalAchievementPercentages(appID:)`.
- **`SteamStore`** — `appDetails(appID:) -> StoreDetails?` (nil when the store has no page for the app).
- **`GameDetailsLoader`** (actor) — per game, returns `GameDetails` with independent `Result`s for achievements, store info and artwork. Caches JSON and image files in `~/Library/Caches/SteamBar/details/<appID>/` with the ages above, using file modification dates. Concurrent requests for the same game share one load.
- **`BrowserModel`** (@MainActor @Observable) — search text, filter, sort, selection; `visibleGames` computed from the library. Pure logic, no I/O.
- **`AgentClient`** — `install(appID:)` → `POST /install`.

### SteamBar (app)

- `GameBrowserView` (split view), `GameListRow`, `GameDetailView` with one view per section.
- `MenuContent` — "Browse Games" item using `openWindow(id: "browser")`.
- Activation policy switch on window appear/disappear.

### Windows agent

- `GET /games` entries add `sizeOnDisk` (bytes, from the manifest's `SizeOnDisk`; omitted if absent) and `updatePending` (`StateFlags` bit 2, UpdateRequired).
- `POST /install { appId }` — opens `steam://install/<appId>`, returns 202. Does not set the launched-from-Mac flag and never switches the desk. 400 for a missing or non-positive `appId`.

## Install flow

1. User clicks Install on PC.
2. Same wake step as launch: if `/status` is unreachable, Wake-on-LAN and poll for up to 90 s.
3. `POST /install`.
4. Status line and the button read "Install started on PC — confirm in Steam on the PC." The desk does not switch.
5. An agent without `/install` (404) gives "Update the PC agent to install games."

Install progress is not tracked; the next refresh picks up the new install state.

## Compatibility

- New `Game` fields are optional, so an old cache and an old agent work. With an old agent, install state shows Installed for games it lists and `sizeOnDisk`/`updatePending` are absent.
- The agent's new `/games` fields are additive.

## Error handling

- Each detail section fails independently, as above. Failures are logged, not notified.
- `GetPlayerAchievements` answering `success: false` with "Profile is not public" maps to the private-profile message; "Requested app has no stats" maps to no achievements section.
- Store rate limiting (HTTP 429) or any store failure: the About section shows its failure line; cached store data, if any, is shown instead.
- Launch and install failures use the existing status line and notification.

## Testing

- Unit tests with fixture JSON for: the three achievement endpoints (including private-profile and no-stats responses), `appdetails` (including `success: false`), playtime parsing, `GameMerger.library` (install state from agent, kept when the agent is offline, marked not installed when absent from a successful response), cache expiry and fallback to expired data in `GameDetailsLoader`, `BrowserModel` search/filter/sort, achievement ordering, playtime formatting, and decoding an old `games.json`.
- Agent: xUnit tests for `sizeOnDisk`/`updatePending` from manifest fixtures and for `POST /install` (202, 400, 401, launcher called, flag not set).
- Manual checklist additions in `docs/testing.md`: open/close the window (Dock icon appears and goes), search/filter/sort, details for a game with and without achievements, offline behaviour, Install on PC.

## Out of scope

- Install or download progress.
- Uninstalling, verifying files, or other Steam actions.
- Friends, news, reviews, screenshots, DLC.
- Grid/cover view.
