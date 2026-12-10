# Changelog

All notable changes to GuildLedger are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.37.0] - 2026-12-10

### Added

- Loot: the history is grouped by raid night. Drops no more than six hours apart form one night (a raid that runs past midnight stays together), each night has a header with its day, time span and drop count, and a "Raid night" dropdown shows just one night. Search still works within it.
- Market: with the consumables filter on, every consumable recipe you can craft is listed, including ones with no price yet. Those show "no price" under Sells for and sort last; the profit, margin and cost filters leave them out. Prices still come only from your Auctionator scans, and nothing new is sent to the guild (#25).

### Fixed

- Popup menus grow to fit their longest entry, so crafter entries such as "Ask <name>: I bring materials" and "Whisper <name>" no longer run past the popup's edge (#93).

### Changed

- Crafting: hovering a recipe no longer shows the item tooltip at the cursor, so it stops covering the rows beneath. Right-click a recipe and choose "View item" to read it in a small window that stays where you put it (#94).

## [0.36.0] - 2026-12-09

### Added

- Crafting: recipe names are coloured by item quality.
- Crafting: recipes are grouped under the profession-window headings (Legs, Enchant Weapon, Stamina Food...); click a heading to fold it. Recipes not scanned on this character sit under "Other".
- Crafting: hovering a recipe shows the item tooltip at the cursor; right-click offers "View materials needed".
- Crafting: a request can be asked of one crafter (click a crafter, then "Ask <name>"). Requests waiting on you show "For you" first in the Requests view, the button and summary count them, and you get a chat line and sound, including for recipes on your alts (#90).

### Fixed

- Crafting: when the Quality or Binding filter hides every recipe (for example common cooked foods under "Quality: uncommon+"), the empty list now says how many recipes the filters hid instead of "Nothing here yet". A search with no match and an empty Requests view get their own text too (#89).

## [0.35.1] - 2026-12-09

### Fixed

- Guild history sync: the D (days) digest now only accepts YYYY-MM-DD bounds in order, and D and K (log) digests count against the same per-minute budget as data messages, so a spamming client cannot make peers queue sendDays or sendLog work (#58).
- History day keys are now UTC dates instead of the local date, so clients in different timezones file a snapshot under the same day (#55).

## [0.35.0] - 2026-12-09

### Added

- Window shortcuts (only while the main window is open): Ctrl+1 to Ctrl+4 open Guild, Members, Events and Economy, and Ctrl+F focuses the search box of the open tab (Roster, Bank, Craft, Loot, Market). The group buttons and search boxes show the shortcut in their tooltip. The key handling is unverified in game.
- The roster member profile now has Attendance and Alts buttons that open those tabs scrolled to, and marking, that member (#60, #68).

### Changed

- Click-again confirmations are now explicit: while one is pending the button turns red and says so ("Confirm: <rank>" for promote and demote, "Click again to remove/reset/delete"), and it goes back to normal by itself when the 5 seconds run out, along with its prompt message.
- Roster tab header: Export now sits next to Refresh at the top right, with a freshness label beside them ("Updated just now", "Updated 5 min ago", "Updated 3 h ago", "Updated 2 d ago", or "Not scanned yet") that keeps counting while the tab is open. Search stays top left and the filters stay on the second row. Unverified in game.
- Messages no longer tell you to type `/reload`; they say to reload the UI. Refusals for polls and the prospect list now name the rank you need ("Only Officer and above can create polls. Ask an officer.").
- Clearer tab names (#60): Raids is now Attendance (still right after Schedule in Events), Roles is Role fit and Review is Member review. The same names show in the rank permission list and settings text.
- The header peer count is now a plain status label, not a button: "3 guildmates synced" / "1 guildmate synced" / "No guildmates online". Clicking it no longer opens the troubleshooting report; use the new "Troubleshooting report" button in Settings (or `/gl report`) (#63).
- The header close and settings gear buttons are now 28x28 (were 32 and 24) with 6px between the status chip, the gear and the close button, so they are harder to mis-click. The fit is unverified in game (#64).
- Buttons now come in two heights: `UI.BTN_H` (24, primary) and `UI.BTN_H_SMALL` (20, list rows and Export). The left-menu tab buttons were 26 and are now 24 (#70).
- The "Bank & gold" tab is now "Bank and gold", like the other tab labels (#70).
- The window title is just "GuildLedger"; the version sits beside it, small and muted (#70).
- Settings shows a colour preview of the chosen look and says in plain words ("reload the UI") that open windows need a reload to use it; the existing "Reload now" button now sits on its own "Apply to open windows" row (not in combat).
- Settings has a section list on the left and shows one section at a time instead of one long scroll. Every setting has a name and a line saying what it does. Choices such as group size, active days, level and the review rules are now `<` value `>` steppers that show their unit and range and stop at either end instead of cycling; toggles read On or Off, with clearer names (Floating button, Minimap button, Lock floating button); the look is picked from a list.
- Overview chart: a legend (Members as a line, Online as bars, so the two read apart without colour), a "0" baseline label, the first recorded day and "today" under the chart, and the peak labelled. Unverified in game.
- Overview columns now widen with the window and keep room for long class names at the largest text size; the "Needs a look" and "Away" blocks are as tall as their text. Unverified in game.
- The notes above the Bank, Craft, Loot, Market and Recruits tables now fill the window width instead of wrapping at the narrowest size. Unverified in game.

## [0.34.0] - 2026-12-09

### Changed

- Buttons and text boxes now have an edge that reaches 3:1 contrast against the panel in every look (it was 1.7:1 in Dark and 1.4:1 in Horde, so an idle input or button nearly vanished). It uses a new `borderControl` colour; dividers and panel borders stay faint.
- Disabled buttons are easier to tell apart: the text is lighter (3:1 contrast in every look, was about 2:1) and the face sits darker than an enabled button. Buttons disabled for a reason (poll voting and creation, promote and demote, link to main, edit and delete event) now say why in a tooltip. New `UI.SetDisabledReason` helper.
- Colours that bypassed the design tokens now use them: the chat prefix, launcher tooltips (accent, no longer a second green), the schedule warning, the blocklist join alert, sign-up tooltip text, and one new `hover` token for row hover overlays and the roster scrollbar track. A test fails if a view adds a raw colour literal.
- The header peer pill now reads "3 peers" / "1 peer" / "No peers" instead of a long sentence, and is narrower. Its tooltip says it counts other online GuildLedger users and that clicking opens the troubleshooting report.
- The settings gear in the window title is now a flat glyph tinted to the look's muted text colour (accent on hover) instead of the painted item icon.
- Settings > Windows now says "Takes effect after /reload" beside the look button and adds a "Reload now" button (not used in combat), so a new look no longer looks like it did nothing.

### Fixed

- Text boxes now use the font and text size you chose in Settings even when their window is built after the change, instead of always starting on Friz Quadrata (#33).
- The header settings gear and peer pill now sit on the 4/8/12/16 spacing scale (offsets from `UI.GUTTER`), share one vertical centre, are 8px apart and no longer touch the close button.
- Empty-list messages (Log, Schedule, Bank, Craft, Loot, Market) now sit in one place under the column headings and fill the panel width, so they follow window resizing instead of using fixed offsets and a 560 pixel width.

## [0.33.0] - 2026-12-09

### Added

- Economy > Market > Craft and sell: profit and margin now use the median of your recent auction scans (up to two weeks, one sample per day) instead of only the latest scan, so one undercut or odd listing no longer swings the list. A "Price: median / latest" button beside the search box switches back to the last scan. With fewer than three samples the latest scan is used. The history stays on your machine and is not shared with the guild.

### Changed

- Hints, empty states and notes use a new `textHint` colour that reaches 4.5:1 contrast in every look. The old `textFaint` was 3.7:1 in Dark and Slate.
- A focused text box now shows a 2px ring in the active colour instead of a 1px edge.

## [0.32.0] - 2026-12-08

### Added

- Guild history is now shared between members running GuildLedger: the daily guild counts behind the trends and the join, leave and rank-change log. A new member fills in the history from whoever is online, in a few rounds after login. Notes are never shared. Settings > Guild history > "Share guild history" turns sending off (you still receive).

### Fixed

- Economy > Market: on the Market tab the empty message no longer shows twice, and the search box now has a "Search items" hint (other search boxes get a hint too).
- The setup wizard's options now say "On" or "Off" in their label, so you no longer have to tell them apart by the colour of the edge.
- Sign-ups made in the game's own calendar now show as your answer in the sign-up panel, and people the game has not resolved yet get their name and class from the guild roster instead of "?". ([#12](https://github.com/VacantFanatic/guildLedger/issues/12))
- The sign-ups panel no longer stays open beside the Raids tab (or any other tab) after you switch tabs. ([#11](https://github.com/VacantFanatic/guildLedger/issues/11))
- Choosing the answer you already have now says so instead of reporting that the game did not accept it. ([#11](https://github.com/VacantFanatic/guildLedger/issues/11))
- Refresh in the sign-ups panel loads the event again if the first load failed, so the answer buttons work again. ([#11](https://github.com/VacantFanatic/guildLedger/issues/11))

## [0.31.0] - 2026-12-08

### Added

- A README with how to install and open the addon, and `docs/TROUBLESHOOTING.md` for when it does not show up. The CurseForge description now starts with a Getting started section.
- Releases are automated: a "Release vX.Y.Z" pull request is kept up to date with the next version and the changelog, and merging it tags and publishes the release (see `docs/RELEASING.md`).
- A one-time welcome in chat after login that says how to open GuildLedger, and the window opens once with it (after the setup wizard, if that is due). Players who already had the addon see it once too, and `/gl welcome` shows the message again.
- A "Toggle GuildLedger" key binding under Key Bindings > AddOns.
- After the first welcome the floating and minimap buttons glow until you open the window yourself (a steady glow with Reduce motion on).
- A minimap button that opens the window (left-click), shows the menu (right-click) and can be dragged around the minimap. `/gl minimap` or the Settings toggle hides it.

### Fixed

- The entry in the game's addon menu is added by hand when the client did not list it from the `.toc`.

## [0.30.0] - 2026-12-08

### Added

- Loot history is now shared: whoever sees a drop first reports it, so every member has the same log and officers who were not in the group see it too.
- Market: a Type filter to show consumables only.
- A sound when a bank request needs an officer and when your own request is decided, with a setting to turn it off.
- Wishlists show each item's auction price, the change since it last moved, and flag items that have dropped 20% or more.
- `docs/CURSEFORGE.md` with the project page description.

### Changed

- Market filter buttons are slightly narrower so all six fit in a row.

## [0.29.1] - 2026-12-08

### Added

- Settings: a Loot section with a button that cycles the lowest quality the Loot tab records (uncommon, rare or epic).

## [0.29.0] - 2026-12-08

### Added

- Loot tab (Events menu, `/gl loot`): drops from guild members in your group, newest first, with a search box. Items of rare quality or better are kept for 90 days on this machine.
- Wishlists: each member keeps a list of up to 20 wanted items, shared with the guild. A drop shows who wanted it, and a second view lists every wished-for item by how many members want it.

### Fixed

- The guild bank item scan no longer errors on clients without `GetGuildBankItemInfo`; it counts each stack as one item instead.
- `/glprobe6` now also checks `GetGuildBankItemInfo`.

## [0.28.2] - 2026-12-08

### Changed

- `/glprobe7` with a profession window open now also prints the shape of a sample recipe's schematic, info and item link, so reagent parsing can be checked against the real game.

## [0.28.1] - 2026-12-08

### Added

- CurseForge packaging: the changelog is now this file, and the project ID is set in the .toc.

## [0.28.0] - 2026-12-07

### Added

- Pixel look: the Horde palette with pixel-art window dressing (spike crown, corner brackets, crest and war banner).

## [0.27.1] - 2026-12-07

### Changed

- The Horde look now uses the Gemini-made art for the banner, corner brackets and spike crown.

## [0.27.0] - 2026-12-07

### Added

- Horde look, the default for new installs: forge iron and blood red palette, iron spike crown, spiked sigil beside the title, corner brackets and a war banner at the foot of the left menu.

## [0.26.0] - 2026-12-07

### Added

- Trade-skill links to view a guildmate's recipes, recipe filters, shared reagent lists and a pill showing how many guildmates run the addon.

### Fixed

- Whispering a crafter no longer gets blocked on Forever; the name is a clickable link instead.

## [0.25.0] - 2026-12-07

### Added

- Bank items worth selling, ranked by auction value.
- A shared watchlist that officers manage for the whole guild.
- A 400x400 addon icon.

## [0.24.0] - 2026-12-07

### Changed

- Market has its own tab in the Economy menu, with filters for profession, profit, crafter availability, price band and sort.

## [0.23.0] - 2026-12-07

### Added

- Market view of craftable items priced from Auctionator.

## [0.22.0] - 2026-12-07

### Added

- Bank goals set by officers and member requests for gold or items, with a request form.

## [0.21.0] - 2026-12-07

### Added

- Bank & gold tab: balance, money and item logs, and top contributors.

## [0.20.0] - 2026-12-07

### Changed

- Crafting is browsed by profession chips instead of a coverage view.

## [0.19.0] - 2026-12-07

### Added

- Craft requests: ask, claim, finish and cancel, synced between guild members.

## [0.18.0] - 2026-12-07

### Added

- Crafting tab with recipe scanning and guild-wide recipe sharing.

## [0.17.1] - 2026-12-07

### Fixed

- Vendor prices now use the C_Item API.

## [0.17.0] - 2026-12-07

### Added

- Guild communication channel shared by the economy tabs and Auctionator price support.

## [0.16.1] - 2026-12-07

### Changed

- Settings window polish: sections, descriptions, On/Off toggles and tooltips.

## [0.16.0] - 2026-12-07

### Added

- Window fades, a performance probe and colour looks.

## [0.15.0] - 2026-12-07

### Added

- Window opacity, Shift-to-move, a `/gl report` command and a first-run setup.

## [0.14.15] - 2026-12-07

### Changed

- Split the four oversized UI builders into smaller functions.

## [0.14.12] - 2026-12-07

### Added

- Addon compartment entry in the game's addon menu.

### Fixed

- Excavation Site now uses the in-game dungeon name.

## [0.14.11] - 2026-12-07

### Changed

- Reworded the event announcement text.

## [0.14.10] - 2026-12-07

### Changed

- New event dialog has wider number boxes and seeded group values.

## [0.14.9] - 2026-12-07

### Changed

- The instance list shows level ranges and is sorted by level.

## [0.14.8] - 2026-12-07

### Added

- The World of Warcraft: Forever dungeons in the event list.

## [0.14.7] - 2026-12-07

### Added

- Promote and demote members from their profile.

## [0.14.6] - 2026-12-07

### Fixed

- The New event button was hidden by a leftover open event.

## [0.14.5] - 2026-12-06

### Fixed

- Changing an answer after answering an event.

## [0.14.4] - 2026-12-05

### Added

- Live sign-up counts, window borders and a highlighted row for the open event.

### Fixed

- Event panel fixes.

## [0.14.3] - 2026-12-05

### Added

- An Edit button for events.

## [0.14.2] - 2026-12-05

### Changed

- Activity syncs automatically at login and every hour; the Sync now button is gone.

## [0.14.1] - 2026-12-05

### Added

- Add to prospects from the roster menu, the game's player menus and `/gl prospect`.

## [0.14.0] - 2026-12-05

### Added

- Roster, change log, member profiles, scheduler and sign-ups, attendance, officer polls, guild overview, do-not-invite list, away notices, announcements and recruitment tracker. Earlier versions (0.1 to 0.13) are in the git history.

[Unreleased]: https://github.com/VacantFanatic/guildLedger/compare/v0.37.0...HEAD
[0.37.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.36.0...v0.37.0
[0.36.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.35.1...v0.36.0
[0.35.1]: https://github.com/VacantFanatic/guildLedger/compare/v0.35.0...v0.35.1
[0.35.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.34.0...v0.35.0
[0.34.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.33.0...v0.34.0
[0.33.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.32.0...v0.33.0
[0.32.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.31.0...v0.32.0
[0.31.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.30.0...v0.31.0
[0.30.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.29.1...v0.30.0
[0.29.1]: https://github.com/VacantFanatic/guildLedger/compare/v0.29.0...v0.29.1
[0.29.0]: https://github.com/VacantFanatic/guildLedger/compare/v0.28.2...v0.29.0
[0.28.2]: https://github.com/VacantFanatic/guildLedger/compare/v0.28.1...v0.28.2
[0.28.1]: https://github.com/VacantFanatic/guildLedger/compare/v0.28.0...v0.28.1
[0.28.0]: https://github.com/VacantFanatic/guildLedger/releases/tag/v0.28.0
