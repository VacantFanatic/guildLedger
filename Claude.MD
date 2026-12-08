# GuildLedger

Personal guild management addon for WoW: Forever (realmless; member key is `Name-Surname`).

Plan: see `docs/PLAN.md`. Status: 0.1.0 has the launcher, roster, alt linking, change log, member profile, scheduler (events and series on the native calendar, upcoming list, reminders) and sign-ups (panel with counts, role fit from the event's Needs line, not-signed-up list, own answer, delete). Probe v1-v3 live only as slash commands (/glprobe, /glprobe2, /glprobe3); the Probe tab was removed in 0.4.3. Design: Tailwind palette translated to tokens in UI.lua (UI.TOKENS; views never hard-code colours), flat panels and inputs, one amber accent. Role fit: Role column/filter on the roster, Roles tab (active members vs a target group, one-click role tags stored as profile tags). Attendance: Raids tab (rates per member, raid list), Start raid in the sign-up panel, auto-record 10 minutes after an event starts, raid panel for fixes. Officer polls: Polls tab (Polls.lua, PollsView.lua), sent over guild addon messages with prefix GuildLedgerPoll; officers create, everyone in the audience votes, creator or guild master closes. Unverified in game: addon messages on Forever (the tab shows a ping status). Permissions: Permissions.lua hides Roles and Raids tabs, New event and Start raid below the officer rank (the polls rank), and honours the game C_Calendar.CanAddEvent; unknown rank stays visible; /gl perms switches it off. Recruits: Recruits tab (Recruits.lua, RecruitsView.lua), prospects by status with the roster shortfall from the Roles targets. Settings: gear button in the window title (and /gl settings) opens SettingsView; Settings.lua holds font and size/scale settings, UI.ApplyFonts restyles every panel from remembered original sizes; every other control calls its own module. Fonts: four bundled (GuildLedger/Fonts, licenses in LICENSES.txt) plus a custom file option. Roster Export button opens a copyable CSV or text window (UI.OpenTextWindow). The Battle.net companion tool was built and then dropped as redundant. Overview: first tab (History.lua keeps a daily snapshot from Roster.Scan, OverviewView.lua draws stat tabs, 30-day chart, class/role/level splits, officers needing a look). Do-not-invite: Blocklist.lua and BlocklistView.lua (opened from the Recruits tab or the roster row menu; officer-only feature blocklist); warns in chat and the Log when a listed name (or a linked alt or main) joins, and asks for a second Save in the recruit form. Review: officer-only Review tab (Review.lua pure Candidates, ReviewView.lua) suggests promotions and conversations from activity and attendance with 30-day Dismiss; rules are cycle buttons in Settings. Absences: Absences.lua and AbsenceView.lua (profile Away button, roster row menu; officer-only feature absences); away members are left out of the sign-up missing list, role fit (setting skipAway) and attendance eligibility, and show on the profile, roster Last column and Overview. Announce: Announce.lua and AnnounceView.lua (templates with {event} {date} {time} {needs} {signups} {missing} {guild}, guild or officer chat, one line per click because the game blocks chat sent on a timer, Announce button in the sign-up panel and /gl announce; officer-only feature announce). Fixed: Core now actually calls Polls.Init and Announce.Init. Layout 0.13.0: every panel made by UI.MakePanel has a resize handle (sizes saved in db.ui.sizes, /gl reset clears them); main window opens 740 wide; UI.MakeTable (Log, Schedule, Recruits, Polls), UI.FitRows/ResizeList (other tabs and side-panel lists) show as many rows as fit; Settings scrolls and its button rows use UI.FitWidths; shared helpers Util.lua, UI.ClassColor, UI.ShowTooltip, UI.MakeConfirm. Refactor 0.13.3: Roster.IsActive/RankOf/OfficerRank, Schedule.WallFromInfo, table-driven Commands.lua (register new slash commands there), UI.Label/PanelTitle/PanelMessage/Divider/MakeStatRow, Probe panel code removed, later tests split into tests/areas (run with GL_ROOT=GuildLedger fengari tests/smoke.lua; areas load via RunArea). tests include a layout audit that nothing sits outside its panel. Roster, Alts, Roles, Attendance and Review keep their own row code (custom rows with buttons). Activity: Activity tab (Activity.lua, ActivityView.lua), a heatmap of average members online by day of week (Mon-Sun) and time of day (Morning 6-12, Afternoon 12-17, Evening 17-22, Late evening 22-6, shown in the viewer's local time). Data is one peak online count per UTC hour (db.activity.slots, 12 weeks), recorded on every roster scan and shared over guild addon messages with prefix GuildLedgerAct; clients merge by keeping the larger value per hour, so everyone converges on the same data (throttled outbox; no manual sync and no bulk pushes: at login and every hour each client broadcasts per-day summaries (D: hash and sum per UTC day, 85 days in four messages); a client hearing a day that differs sends its own data for that day after a random delay (T, dropped when an answer covering it arrives first) and asks (N) when the other side has more, so matching days cost nothing; only the first loading screen counts as login). /glprobe4 checks sharing between clients (own echo, other clients answering, matching checksums); run it on two clients at once. Sharing between clients is unverified in game. /gl activity opens the tab. Navigation: three main buttons (Guild, Members, Events) across the top and a bordered left menu of that button's tabs (Window.lua TABS/GROUPS; UI.NAV_W is the menu's width, so UI.ContentPanel starts that far right and the window is that much wider). A main button reopens the tab last used under it (db.ui.groupTab). Rank-hidden tabs drop out of the menu and a main button with no tabs left hides. Lists: UI.Stripe gives every second row a visible band and UI.BoxAround draws a one pixel border and faint fill behind a list or block (anchored to it, so it follows resizes); use them for new lists instead of inline textures. Quick add to prospects: Recruits.AddQuick/AddFromUnit (officers only, the tabRecruits permission). Entry points: the roster row's right-click menu, the game's own player right-click menus (target, nameplate, party, chat names) through the Menu system when the client has it (Recruits.InitMenus; unverified in game), and /gl prospect for the current target as a fallback.

## Rules

- All code must pass a prettifier check: `stylua --check .` for Lua, `deno fmt --check` and `deno lint` for the TS tool.
- Extra memory MD files live in this repo root and are listed below.

## Memory files

- (none yet) Edit event: an Edit button in the sign-up panel (top right, beside Announce) opens the event dialog in edit mode (ScheduleView.OpenEdit, not a sidecar so the open event stays open); saving calls Schedule.UpdateOpenEvent (EventSetTitle/Description/Date/Time then C_Calendar.UpdateEvent, type is locked, instance/size/needs kept in schedule.meta). If the client has no UpdateEvent the button explains that instead of deleting and recreating. /glprobe5 lists which edit calls exist (saved as probe5). UpdateEvent is unverified in game. 0.14.4 polish: Edit and Delete in the sign-up panel are always visible, greyed out with a tooltip when Schedule.CanEditOpen says no (game EventCanEdit, ContextMenuEventCanEdit/Remove, own invite CREATOR/MODERATOR, invitedBy = player); the panel is 440 wide. /glprobe5 prints the creator, your invite role and the addon verdict. The Schedule list shows Needs (dash when unknown; from meta or the description Needs line) and Sign-ups as '1 yes · 2 maybe' from live counts: Schedule.RefreshSignups opens upcoming events one at a time (tab open, Refresh, every 5 minutes, never while a sign-up panel is open). Windows: UI.MakePanel draws a three ring boundary (grey, dark, faint amber) and is top level; UI.OpenSidecar/UI.DockBeside dock on the side with room (UI.SidecarSide) and Raise the panel so it draws above the window with its children. The row whose details are open is highlighted (UI.AddSelection/UI.RowSelect, MakeTable spec.isSelected, repainted through UI.OnSidecarChange); use these for new lists. Answers: Schedule.TrackResponse watches that the game shows a new answer; if not within 4 s it reopens the event (Schedule.CheckResponding, on the 1 s tick) and answers again, then reports failure (saved in schedule.lastRespond). Workflow is test first (TDD): write the failing check in tests/smoke.lua or a tests/areas file, see it fail, then make it pass. Run locally with `npm ci && npm test` (tests/run.js runs tests/smoke.lua on fengari, no Lua install needed) and `stylua --check .`. CI (.github/workflows/ci.yml) runs StyLua, luacheck (advisory), the tests, and checks every GuildLedger/*.lua is listed in the .toc. Ranks: the member profile has Promote and Demote buttons (two clicks, ProfileView.ChangeRank/RankState) built on Roster.RankChange (pure rules: only members below your rank, only to ranks below yours, never to guild master), Roster.ChangeRank (GuildPromote/GuildDemote one rank at a time, honouring CanGuildPromote/CanGuildDemote) and Roster.RankName/MaxRankIndex; the Change Log records the result on the next roster scan. Unverified in game. Packaging rule: the zip always carries the version in its file name (GuildLedger-<version>.zip, for example GuildLedger-0.14.7.zip); build it with ./package.sh, which reads the version from the .toc and replaces any older zip, and send that file. Dungeon list (Instances.lua, hardcoded because the game returns none) now includes the nine World of Warcraft: Forever dungeons; exact in-game spellings are unverified, edit DUNGEON_NAMES if one differs. The instance dropdown shows level ranges (Instances.Label, 'Hall of Thanes (13-18)', raids '(60)') and dungeons are sorted by minimum level, then maximum, then name; ranges for the classic dungeons are the usual guide values and the Forever ones follow Blizzard's preview, so adjust the DUNGEONS table in Instances.lua if any differ in game. New event dialog (0.14.10): three groups (event, when, group) separated by dividers; number boxes are 46 wide with centred text so two digits fit; the group size and role needs are seeded from the type (raid 40 = 4/10/26, dungeon 5 = 1 tank 1 healer 3 DPS) instead of starting blank, and choosing an instance still overrides them. Announce: the third default template (id recruiting, now named New event) announces an event and how to register ('open the in-game calendar, click the event and press Sign Up'); Announce.Init upgrades a saved copy that still has the old recruiting wording and leaves edited ones alone. Addon compartment: the game's addon menu entry is wired in the .toc (AddonCompartmentFunc*) to GuildLedger_OnAddonCompartment* in Launcher.lua (click toggles the window); CI checks the .toc names them. The Forever dungeon names match the Polestar addon's data, including 'Excavation Site: Wetlands'. Classic dungeon level ranges could not be cross-checked from Polestar's committed data (its journal levels are fetched, not stored), so they remain the usual guide values.

## Linting

`.luacheckrc` (std lua51, 100 columns, tests excluded) must stay clean: CI's
lint job is blocking. Declare new WoW API names in `read_globals`; use
`-- luacheck: ignore <code>` only with a reason. Avoid shadowing and unused
variables.

Function size: `node scripts/fnsize.js 150` (CI step) fails on functions over
150 lines. Split big builders into helpers; `-- fnsize: allow` exists but
nothing uses it, so do not add exemptions.

## Window options, report, setup (0.15.0)

- `Settings.SetOpacity` (40-100%, 5% steps, `panel.ground` alpha) and
  `Settings.SetShiftToMove` / `Settings.CanDrag`; both are in Settings
  defaults, so Reset appearance restores them.
- `Report.lua`: `/gl report` opens a copyable block (version, build, rank,
  calendar APIs, permissions, last five errors from `UI.Guard`). It must never
  include character, guild or member names.
- `Setup.lua` / `SetupView.lua`: three-page first-run setup, shown once after
  login for fresh saved data (`db.setup.seen`; existing users are marked seen).
  `/gl setup` reopens it. Skipping changes no setting.

## Motion, perf, strings, looks (0.16.0)

- `Anim.Fade(obj, from, to, dur)`: one driver frame, only while fading;
  panels fade in on show. "Reduce motion" (`Settings.SetReduceMotion`) jumps
  to the end.
- `Perf.Wrap(name, fn)`: free while off; `/gl perf` turns it on, run again
  to read and turn off. `UI.Guard` and the four OnUpdate ticks are wrapped.
- `GL.L["English text"]` reads as itself when untranslated;
  `Locale.Register(code, tbl)`; `Locale.Use(GetLocale())` at load. So far only
  the setup window uses it; move other strings over when touching them.
- Looks: `UI.LOOKS` (dark, contrast, slate) mutate `UI.COLORS`/`UI.TOKENS`
  in place via `UI.ApplyLook`; windows already built keep their colours until
  /reload.
- `CONTRIBUTING.md` and the bug-report template ask for `/gl report`.

## Settings window layout (0.16.1)

Eight sections (Text and fonts, Windows, Floating button, Who sees what,
Schedule reminders, Raid attendance, Role fit, Review rules), each a rule, a
title and a one-line description (`heading(title, desc)`, listed by
`SettingsView.Sections()`). Toggles read "Name: On/Off" (`setToggle`); every
button has a tooltip (`tip`, or a default). Reset appearance asks twice.

## Economy groundwork (0.17.0)

Phase 0 of the crafting and bank tabs (plan: Crafting + Bank & gold in a new
Economy group). Nothing else is built until `/glprobe6` shows which calls
Forever has.
- `Comm.lua`: `Comm.New(prefix)` -> channel with `On(kind, fn)`, `Send`,
  `Pump` (one per 0.3 s, identical queued messages sent once), `Handle`,
  `transport` hook, `Init`. `Comm.Pack/Unpack/Fit`. Used by new modules only.
- `Prices.lua`: optional Auctionator (`Prices.Available/Auction`), `Vendor`
  (item sell price), `Money(copper)` -> "1g 23s 45c". `## OptionalDeps:
  Auctionator` in the .toc. The Auctionator function name is from memory.
- `/glprobe6` (`Probe.RunV6`): profession, item and guild bank calls plus
  Auctionator; saved in `GuildLedgerDB.probe6`.

`/glprobe6` result on Forever (0.17.0): guild bank calls all exist
(GetGuildBankMoney, tabs, QueryGuildBankLog, money and item transaction
calls); the classic profession calls (GetNumTradeSkills etc.) and the global
GetItemInfo/GetItemCount do NOT; `C_TradeSkillUI` exists; Auctionator's
`GetAuctionPriceByItemID` exists. So: bank tab as planned, crafting scan via
`C_TradeSkillUI` (see `/glprobe7`), items via `C_Item`.

## Crafting tab (0.18.0)

Phase 1 of the economy tabs; new "Economy" group in `Window.lua`.
- `Craft.lua`: `ScanOwn` reads `C_TradeSkillUI` (GetBaseProfessionInfo,
  GetAllRecipeIDs, GetRecipeInfo.learned, GetRecipeItemLink); keys are item ids
  or minus the recipe id. `db.crafting.members[guid].profs[prof]`, names cache.
  Sync over `GuildLedgerEco` via `Comm`: V (version), N (need), R (chunks,
  base-36 keys); newest `at` wins; answers are jittered and cancelled when
  someone else answers first; accepts only guids in `db.members`.
  "Share my recipes" (Settings, default on) stops V/R sending.
- Queries: `RecipeRows(online, search)`, `Coverage()` (alt and main count
  once), `Counts()`.
- `CraftView.lua`: Recipes and Coverage views over one `UI.MakeTable`
  (`c1..c4` columns relabelled per mode); a recipe click opens a whisper menu;
  "Sells for" shows only with Auctionator. `/gl crafting`.
- Not yet: craft requests (phase 2), reagents and profit (Market phase).
- Forever API: `/glprobe7` showed GetAllRecipeIDs returns every recipe of the
  open profession (262), so the scan filters on `learned`.

## Craft requests (0.19.0)

Third view of the Crafting tab. Records in `db.crafting.requests[id]`
(`{id, key, by, mats, status, claimedBy, at}`; id is `seq@guid`), status
open -> claimed -> done, or cancelled; message `Q`. Newest `at` wins and each
change is authorised against the sender's member guid: only the requester
opens, only the claimer claims (not their own), done by requester/claimer/
officer, cancel by requester/officer (`Polls.IsOfficer`). Future-dated and
unknown-member records are dropped. Owners resend their active requests at
login and hourly; finished ones are pruned after 3 days, any after 14.
Players who hold the recipe get a chat line for a new request, and the
requester is told when it is claimed. A recipe click offers "Request this"
(with or without materials); a request click offers Claim, Done, Cancel and
Whisper (`CraftView.RequestMenu`).

## Crafting by profession (0.20.0)

The Coverage view became a row of profession chips (All first, then one per
profession with its crafter count; amber text when only one person has it).
A chip filters the recipe list (`Craft.RecipeRows(online, search, prof)`);
`CraftView.Summary()` states the selection in words; Requests is a button
beside the search. Chips: up to 12 in two rows of six.

## Bank & gold, part 1 (0.21.0)

`Bank.lua` + `BankView.lua`, tab "Bank & gold" in the Economy group
(`/gl bank`). Captured at the bank (GUILDBANKFRAME_OPENED, GUILDBANKLOG_UPDATE,
GUILDBANK_UPDATE_MONEY): balance, tab names, daily snapshots, and the money
and item logs (`GetGuildBankMoneyTransaction`, `GetGuildBankTransaction`).
Log times are hours-ago, so lines are bucketed by hour and de-duplicated with
the hour either side. Only the balance is shared (message `M`, officers'
only, newest wins); the log stays on the machines that opened the bank.
`Bank.NetChange(days)` needs a snapshot between `days` and `2*days` old.
Views: Overview (contributors) and Log (searchable). Goals, requests and
market follow.

## Bank goals and requests (0.22.0)

`Goals.lua` holds officer goals (message `G`: title, target, status; progress
is bank gold gained since the goal began) and member requests for gold or
items (message `B`: note, gold, status open/approved/denied/fulfilled).
Only officers create goals and decide requests; a requester may cancel their
own. Newest `at` wins, future-dated records are dropped, owners resend active
records at login. `BankView` gained Goals and Requests views with a New
button (`BankView.NewKind()`), a row menu (`BankView.RowMenu`) and
`BankForm.lua` (frame `GuildLedgerBankForm`; gold is typed in gold, stored in
copper). Market (Auctionator) follows.

## Market (0.23.0)

`Market.lua` plus `MarketView.lua`, its own Economy tab (`/gl market`, moved out of Bank & gold in 0.24.0). Reagents are read
when my own professions are scanned (`Craft.ScanOwn` calls
`Market.ReadMats`, via `C_TradeSkillUI.GetRecipeSchematic`) and kept in
`db.crafting.mats[itemKey]`; they are not shared, so ideas cover recipes whose
reagents I have seen myself. `Market.Ideas()` prices each with Auctionator
(`Prices.Auction`, vendor price as fallback for reagents): sells for, cost,
profit after the 5% auction cut, and who can craft it. A row click offers a
whisper to each crafter. Without Auctionator the view says so. Not built:
bank items worth selling, an officer watchlist.

### Market filters (0.24.0)

`Market.Ideas(filter)` takes `prof`, `search`, `minProfit`, `minMargin`
(percent), `maxCost`, `crafter` ("any"/"online"/"me", with `online` a guid
set from `Craft.OnlineMap()`) and `sort` ("profit"/"margin"/"sell"/"cost");
each idea has a `margin`. `MarketView` shows profession chips, a search box
and one cycle button per filter (amber when set), a Reset button, and a
five-column table (Item, Sells for, Costs, Profit, Margin).

## Market: bank items and watchlist (0.25.0)

The Market tab has three views: Craft and sell, Bank items, Watchlist.
- **Bank items** (local only): `Bank.CaptureItems` reads every tab's slots on
  GUILDBANKFRAME_OPENED and GUILDBANKBAGSLOTS_CHANGED (`GetGuildBankItemLink`,
  `GetGuildBankItemInfo`); a tab that returns nothing keeps what was seen
  before, so a tab that was emptied stays stale until it loads again.
  `Bank.ItemTotals()`, `Market.BankItems(filter)` (minTotal, tab, search,
  sort total/unit/count), priced with `Prices.Auction`.
- **Watchlist** (`Watch.lua`, shared): officers add items by ID or pasted
  link (`BankForm.Open("watch")`); message `W` (id, by, at, removed), officers
  only, newest wins, removals kept as records for 30 days, capped at 100,
  resent at login. `Watch.Rows()` gives price, vendor price and the move
  since the price last changed on this machine.
Item-scan calls and event are not yet confirmed on Forever; if Bank items
stays empty after opening the bank, run `/glprobe6` and send the output.
The repo icon is `assets/icon.png` (400x400).

## Ideas from other guild addons (0.26.0)

- **Whispers** (`Util.OpenWhisper`): on Forever an addon that opens the chat
  box taints it and the whisper is blocked, so when `ChatFrameUtil` exists the
  name is printed as a clickable `|Hplayer|h` link ("link"); older clients use
  `ChatFrame_OpenChat`. Never call `C_GuildInfo.GetMOTD/SetMOTD/SetNote`:
  Forever blocks them and `pcall` cannot stop it.
- **Trade link** (`Craft.TradeLink/ViewProfession`): `trade:<guid>:<spell>:<skill>`
  through `SetItemRef` opens a guildmate's profession window (English
  profession names only; the server decides). Crafting menu: "View X's Alchemy"
  for online crafters.
- **Recipe filters**: `Craft.RecipeRows(online, search, prof, {binding, rarity})`;
  binding hidebop (default) / all / boe / bop / unknown, minimum quality;
  uncached items stay visible. Remembered in `db.ui.craft`.
- **Shared reagents**: message `T` (key, "id:n,..."): sent when my own scan
  reads or changes a recipe's reagents; accepted from guild members only for a
  recipe someone has, 1-8 reagents, never replacing what is held. Crafting menu
  "Materials and what I carry" shows have/need; Market ideas now cover every
  recipe whose reagents anyone has scanned.
- **Bank**: clicking a member in the Overview opens the log filtered to them.
- **Peers**: `H` beacon every 10 minutes; `ch.Peers(s)`; the window header pill
  ("N other ledgers online") opens the troubleshooting report.
- **Send pacing**: `Comm.Interval`: 0.3 s, 1.2 s in combat, held for 5 s after a
  loading screen.
- `.toc`: `IconTexture`, `Category: Guild` (the addon list entry already existed).

## The Horde look (0.27.0)

`UI.LOOKS.horde` (forge iron `#140F0D`, rust `#3A2A24`, blood red `#C0352E`,
bone text `#E9DFCF`, brass warnings) is the default look for new installs;
existing users keep theirs. `Chrome.lua` dresses the main window only when
that look is on: a crown of iron spikes along the top edge (`hd-spikes.tga`,
tiled), a spiked medallion beside the title (`hd-sigil.tga`), brackets on the
bottom corners (`hd-corner.tga`) and a red war banner at the foot of the left
menu (`hd-banner.tga`). `Chrome.Pieces(frame)` holds the textures (frames in
the test stub return a function for unknown keys, so never test `frame.chrome`).
The art is TGA in `GuildLedger/Media/`, made with Gemini from
`docs/ART_BRIEF.md` (magenta keyed to transparency; the title sigil is cut
from the banner's own fang medallion, because Gemini's separate sigil was
Blizzard's real Horde emblem and is not shipped). `hd-spikes` is 128x50,
stretched wide so the teeth stay chunky, and tiles every 250 source px. `node scripts/media.js` (CI)
checks every named texture exists (including the per-look prefixes in Chrome.lua). A new look needs /reload.

## The Pixel look (0.28.0)

`UI.LOOKS.pixel` is the Horde palette; `Chrome.lua` picks art per look from its
`STYLES` table (`hd-*` smooth, `px-*` pixel art with `NEAREST` filtering set via
pcall). Pixel art came from a second Gemini set (magenta keyed, downsampled on
the logical pixel grid): banner 123x165, sigil 48x48, corner 40x40, spikes
37x45 (one 500 source-px period, tiled). The Pixel sigil is Gemini's Horde
crest used as is (personal guild use; the Horde look still cuts its sigil from
the banner medallion).

## Releasing (CurseForge packaging)

See docs/RELEASING.md. CHANGELOG.md follows Keep a Changelog (Unreleased at the top; add every user-visible change there, and move it under a dated version heading when releasing); `.pkgmeta` ships it as the CurseForge changelog and release-check.yml requires a section for the tag. Project ID 1859967 is in the .toc. `.pkgmeta` (repo root) lifts GuildLedger/GuildLedger to the zip root and ignores tooling, so CurseForge's tag-triggered packager works with our subfolder layout (tested locally with BigWigsMods release.sh -d -z). Tag = .toc version (v0.28.0); `release-check.yml` enforces it. The webhook and X-Curse-Project-ID need the owner's CurseForge token and project ID.

## Loot history and wishlists (0.29.0)

`Loot.lua`: `CHAT_MSG_LOOT` lines are read with `Loot.Parse` (patterns built from
the game's `LOOT_ITEM*` globals; stack forms are tried first), quality comes
from the link colour (`Loot.Quality`), and `Loot.Record` keeps guild members'
items at `Loot.MinQuality()` (default 3, rare) or better; the same drop seen
twice in a minute is one entry. History is shared (0.30.0): message `D` (at, who
guid, itemID, quality, count, name); each client waits 2-10 s after recording
and stays quiet if someone already reported the drop (`entry.shared`), so about
one message per drop; accepted from guild members about members, at most 3
days old, at or above my minimum quality; 500 entries, 90 days. Wishlists are `L` messages
(`at`, "id,id,..."), up to 20 items, accepted only from the sender's own guid,
newest `at` wins. `LootView.lua` is the Loot tab (Events menu): History and
Wishlists views; the wish form is `BankForm` kind `wish`. Forever has no global
`GetItemInfo`/`GetItemCount` (only `C_Item.*`); the guild bank calls all exist
except `GetGuildBankItemInfo`, which is unconfirmed (the scan works without it).

## 0.30.0 additions

- Market craft view: `kind` filter ("any", "consumable"; `Craft.ItemClass` uses
  `C_Item.GetItemInfoInstant`, class 0 = consumable). Cycle buttons are 98 wide so six fit.
- Bank requests: `Goals` plays `SOUNDKIT.READY_CHECK` (fallback `RAID_WARNING`)
  when a request needs an officer and when mine is decided; setting
  `requestSound` (default on) in Settings > Loot and bank alerts.
- Wishlists show auction price, change and a "(cheap)" flag (down 20%+ since
  the price last moved; kept in `db.loot.prices`).
- `docs/CURSEFORGE.md` holds the project page text.
- Skipped on purpose: anything raid related (loot to attendance, raid night flow).

Pull requests: open an issue first (bug template headings), then a PR that says "Fixes #N", and turn on auto-merge for it (squash) with `gh api repos/{owner}/{repo}/pulls/{n}/ccr/auto_merge -X PUT -f merge_method=squash`. CI (StyLua, luacheck, fengari tests) must pass before it merges. Written by the owner as the standing default.
