# Guild management addon for WoW: Forever (working name: **GuildLedger**)

## Context

A personal-use guild management addon for **WoW: Forever**, Blizzard's throwback ruleset on the modern client. Forever shares Mainline's UI architecture and most 12.1.x APIs. Midnight-era restrictions also apply: Secret Values, and limits on protected guild actions. The audience is one guild (the user's), so there's no multi-guild support and no public release polish. The goal is a tool that answers "who's in my guild, who's active, who's raiding, who needs attention" without spreadsheets.

Research findings (sources below):

- Existing addons: GRM (alts/mains, join + promo history, change log, export, guild-wide sync only between same versions), RosterForge (recruit tracker, rank permission viewer, ban list, audit log), Z-Guild Manager (events, signups, attendance, DKP, loot, polls, bank snapshots), GuildHQ (health analytics), GuildAssist, Forte Guild Tools (inactivity export), Athenaeum EPGP.
- Gap: the all-in-one ones are new and unproven. GRM is the incumbent, but its author reports Midnight broke parts of roster data (missing fields, nil server names, faction inference by race workaround). A tool built for the new API from day one has room.
- Risk: **Forever API specifics are not verified.** The `## Interface:` number is likely 16001 but unconfirmed, and exact roster/note API behavior must be checked in-game.

## Recommended feature set

**MVP (v0.1)**

1. **Roster view**: sortable and filterable table (name, class, level, rank, zone, last online, note, officer note). Online/offline toggle, class color, search.
2. **Alt/main linking**: link characters under a main (stored locally, optionally mirrored to officer note via a `[main:Name]` tag when permitted). Roster can collapse alts under mains.
3. **Activity and inactivity**: last-online tracking with snapshots, flag members inactive for 14/30/60 days, one-click export of the list.
4. **Change log**: diff each roster scan: joins, leaves, kicks, promotions/demotions, level-ups, note changes, name changes.
5. **Member profile panel**: join date, rank history, alts, free-text local notes, tags.

**v0.2** 6. **Recruitment tracker**: prospects with status (contacted, trial, accepted, declined), class/spec needs, notes. 7. **Raid attendance**: record raid group rosters at start, compute attendance %, per-member history. 8. **Roster composition**: role/class/spec breakdown of active raiders vs. targets (e.g. 2 tanks, 5 healers).

**Scheduler (dungeons and raids), added at your request.** Placed in v0.2 alongside attendance, since they feed each other (a scheduled event becomes the attendance record).

- Create events with type (raid/dungeon), instance, date/time (local and server time shown), size, role needs, and description. One-click templates for recurring raid nights (e.g. "Tue/Thu 20:00 MC").
- Sign-ups with Accept / Tentative / Decline and a role (tank/healer/DPS). Roster-fit meter vs. role needs; "who hasn't responded" list.
- Reminders: chat/raid-warning/toast 24h, 1h and 10min before; optional guild-chat announcement from an officer.
- Hand-off: on start time, "Start raid" snapshots the group into the attendance record.
- **Calendar backend (needs a Phase 0 probe).** Intended path is the native calendar API: `C_Calendar.OpenCalendar` then wait for `CALENDAR_UPDATE_EVENT_LIST`; create with `C_Calendar.CreateGuildSignUpEvent` (or `CreateGuildAnnouncementEvent`), `EventSetTitle/Date/Time/Type`, then `AddEvent`; read with `GetNumGuildEvents`, `GetDayEvent`, `EventSignUp`. Two caveats found in research: `AddEvent` is marked restricted and may need a user click (hardware event), and docs disagree on `GetDayEvent` argument order, so confirm in-game.
- **Bigger risk:** one addon author states the built-in Blizzard calendar was never ported to Classic Era and is switched off in WoW: Forever (unconfirmed by Blizzard). If so, `C_Calendar` is unusable. So the scheduler is built behind a small `ScheduleBackend` interface with two implementations: `NativeCalendar` (used if the probe finds a working `C_Calendar`) and `LocalScheduler` (own storage, own UI month/week view, shared with officers via addon messages; a "copy event text" button for pasting to Discord/guild chat). UI and sign-up logic are identical either way. Ultimate Calendar already fills this gap on Forever for general use, so if the native API is absent, consider integrating with it rather than rebuilding (check its API in the probe).

**v0.3+ (only if wanted)** 9. Guild bank log snapshots and gold/item contribution summary. 10. Events/signups, officer polls. 11. Loot history and wishlist (decide DKP vs. loot council vs. plain history later). 12. Guild-wide data sync (AceComm) so officers share notes. Skipped for a personal tool unless officers want it.

**Explicit non-goals:** combat automation, auto-kicking/auto-inviting (protected actions, and against API-restriction intent), multi-guild management.

## Mockups (ASCII)

### 1. Roster (main window)

```
┌─ GuildLedger ───────────────────────────────────────────── [_][X] ┐
│ [Roster] [Activity] [Log] [Recruits] [Raids]      🔍 search...    │
├───────────────────────────────────────────────────────────────────┤
│ ☑ Online  ☐ Show alts  Rank: [All ▾]  Class: [All ▾]  Inactive:[▾]│
├────────────────┬────┬───────────┬────────────────┬────────┬───────┤
│ Name ▾         │Lvl │ Rank      │ Zone           │ Last   │ Alts  │
├────────────────┼────┼───────────┼────────────────┼────────┼───────┤
│ ● Thrallmoore  │ 60 │ Guild Mstr│ Orgrimmar      │ online │  +3   │
│ ● Elariel      │ 60 │ Officer   │ Molten Core    │ online │  +1   │
│ ● Gorrak       │ 58 │ Raider    │ Stranglethorn  │ online │  +0   │
│ ○ Vyssa        │ 60 │ Raider    │ -              │ 4d     │  +2   │
│ ○ Bramblefoot  │ 52 │ Member    │ -              │ 23d ⚠  │  +0   │
│ ○ Quillon      │ 41 │ Initiate  │ -              │ 61d ⛔ │  +0   │
├────────────────┴────┴───────────┴────────────────┴────────┴───────┤
│ 143 members · 38 online · 9 flagged inactive      [Export CSV]    │
└───────────────────────────────────────────────────────────────────┘
```

### 2. Member profile (side panel)

```
┌─ Vyssa ─ Level 60 Priest ───────────┐
│ Rank: Raider  (since 2026-09-14)    │
│ Joined: 2026-08-02   Last seen: 4d  │
│ Main: Vyssa   Alts: Vyssi, Voidwick │
│ ─ Rank history ───────────────────  │
│  Initiate → Member   08-20          │
│  Member → Raider     09-14          │
│ ─ Attendance (last 8 raids) ──────  │
│  ██████░█  87%                      │
│ ─ Tags ─ [healer] [reliable]        │
│ ─ Notes ──────────────────────────  │
│  Prefers Tue/Thu. Can lead trash.   │
│ [Link alt] [Add note] [Add tag]     │
└─────────────────────────────────────┘
```

### 3. Change log

```
┌─ Log ──────────────────────────── Filter: [All ▾] ┐
│ 12-01 21:04  ▲ Elariel promoted Raider → Officer │
│ 12-01 20:48  + Quillon joined the guild          │
│ 12-01 18:12  ✎ Gorrak note changed               │
│ 11-30 23:30  − Dunnbar left the guild            │
│ 11-30 19:02  ↻ Zug renamed to Zugzugan           │
└──────────────────────────────────────────────────┘
```

### 4. Recruitment board

```
┌ Prospects ────────────────────────────────────────────────┐
│ Needs: Healer ×2, Tank ×1                                 │
│ ┌ Contacted ──┐ ┌ Trial ──────┐ ┌ Accepted ──┐ ┌ Declined┐│
│ │ Mirelle     │ │ Aldo        │ │ Fenwick    │ │ Kragga  ││
│ │ Priest 58   │ │ Warrior 60  │ │ Druid 60   │ │         ││
│ │ 11-28       │ │ 2 raids     │ │            │ │         ││
│ └─────────────┘ └─────────────┘ └────────────┘ └─────────┘│
└───────────────────────────────────────────────────────────┘
```

### 5a. Scheduler

```
┌ Schedule ───────────────────── [Month] [Week] [List] ─ [+ New event] ┐
│        ◀  December 2026  ▶        backend: Native calendar ✔          │
│  Mon   Tue        Wed   Thu        Fri   Sat   Sun                    │
│   1    2          3     4          5     6     7                      │
│        ⚔ MC 20:00       ⚔ MC 20:00       ☗ Dungeons 19:00             │
│        18/40            14/40                 4/5                     │
├───────────────────────────────────────────────────────────────────────┤
│ Tue 12-02  ⚔ Molten Core · 20:00 server (17:00 your time) · 40-man    │
│ Needs: Tanks 3/3 · Healers 8/9 · DPS 22/28   ⚠ 6 not responded        │
│  ✔ Accepted 18   ? Tentative 3   ✘ Declined 2   … No reply 6          │
│ [Sign up ▾ Tank/Healer/DPS] [Remind no-replies] [Announce] [Start raid]│
└───────────────────────────────────────────────────────────────────────┘
New event dialog
┌ New event ──────────────────────────────┐
│ Type: (•) Raid ( ) Dungeon              │
│ Instance: [Molten Core ▾]  Size: [40]   │
│ Title: [Tuesday MC]                     │
│ Date: [2026-12-02]  Time: [20:00]       │
│ Repeat: [Weekly Tue/Thu ▾]              │
│ Needs: Tank [3] Healer [9] DPS [28]     │
│ Reminders: ☑ 24h ☑ 1h ☑ 10m             │
│              [Cancel]  [Create]         │
└─────────────────────────────────────────┘
```

### 5. Raid attendance

```
┌ Attendance ─────────────── Last 8 raids ┐
│ Name        ▌▌▌▌▌▌▌▌   %                │
│ Elariel     ████████  100               │
│ Vyssa       ██████░█   87               │
│ Gorrak      ███░░███   75               │
│ Bramblefoot █░░░░░░░   12 ⚠             │
│ Roster fit: Tanks 2/2 · Healers 4/5 · DPS 14/18 │
└─────────────────────────────────────────┘
```

## Technical approach

- **Stack:** Lua + XML-free frames (plain Lua with `CreateFrame` and templates), a `.toc` file, SavedVariables for persistence. Optional libs: Ace3 (AceDB, AceEvent, AceTimer), LibDBIcon for a minimap button. Start without Ace if the footprint stays small.
- **Data sources:** `GUILD_ROSTER_UPDATE` with `C_GuildInfo.GuildRoster()` and `GetGuildRosterInfo`; guild log events for promotions and joins. Treat any value as possibly missing or secret; wrap reads defensively.
- **Storage:** `GuildLedgerDB` keyed by member GUID/name-realm: profile, alts, tags, local notes, snapshots, log entries (capped ring buffer).
- **Layout:** `GuildLedger.toc`, `Core.lua` (init, DB), `Roster.lua` (scan + diff), `UI/*.lua` (windows), `Alts.lua`, `Attendance.lua`, `Recruit.lua`.
- **Code quality:** user preference is that all code passes a prettifier check. Use StyLua (`stylua.toml`) for Lua, plus `luacheck` for linting, run in CI/pre-commit.
- **Memory file:** the user asked that any additional memory MD files be created in their vault and listed in `Claude.MD`. Decision: they live in the addon repo root.

## Companion sync tool (from the Pinta365/blizzard_api repo you linked)

[Pinta365/blizzard_api](https://github.com/Pinta365/blizzard_api) is a TypeScript client for the **Battle.net web API**, with a `client.wowForever` namespace. It's not the in-game Lua API, and WoW addons can't make HTTP calls, so it can't live inside the addon. It fits as an **optional external companion**: a small Deno/TypeScript CLI (`tools/sync`, run by the user before logging in) that fetches data and writes a Lua file the addon loads.

What the Forever endpoints give us (checked in the repo's docs, last verified 2026-12-01):

- `guildRoster(slug)`: all members with name, surname, level, class, race, faction, rank number. Works even for characters under level 10. No last-online, no notes.
- `characterProfile`, `characterEquipments`, statistics: item level (missing on some level 60s), gear, stats. Only for level 10+ after a logout, and 404 if the player disabled "Community Sites and Apps". `active_spec` is absent.
- `guild`, `guildAchievements`, `guildActivity`: work, but achievements totals are absent and activity is empty so far.
- `auctionHouses` and commodities (possible later: price checks for consumables).
- Needs a Battle.net API client ID and secret (free, from develop.battle.net). Keep them in a `.env`, never committed.

How it plugs in:

- Tool writes `GuildLedger/Data/Import.lua` (a Lua table: roster snapshot with timestamps, item levels, gear score). The addon reads it on load and merges with in-game data. Fits the addon's `DataSource` pattern, so the addon works standalone without it.
- Use for: cross-checking the in-game roster, item level/gear column on the roster and in raid composition, "who has not logged out at 10+ and is invisible to the web API" hints, and a second opinion on rank/level changes for the change log.
- Does **not** replace in-game data: last-online, officer notes and live online status only exist in the game client.

Data-model consequence: Forever is realmless, so the member key is **`Name-Surname`** (lowercase slug as in the web API), not name-realm. Guilds are keyed by slug plus ruleset.

Tooling: the tool is TypeScript, so the "passes a prettifier check" preference applies to it too. Use `deno fmt` and `deno lint` for the TS tool, StyLua and luacheck for Lua.

Added to phasing: companion tool in v0.2 (after the MVP roster), because the MVP works purely from in-game data.

## Verification

- No Lua or WoW client in this container, so in-game testing is on the user's machine. Plan: unit-test pure logic (roster diffing, inactivity buckets, attendance math) with `busted` or plain Lua against fake roster fixtures; run StyLua and luacheck; manual in-game checklist (`/reload`, scan, check log entries, promote/demote an alt to see log).
- First task in implementation (Phase 0 probe addon): dump `GetGuildRosterInfo` output, confirm the Forever interface number, and check `C_Calendar` (exists? `OpenCalendar` fires `CALENDAR_UPDATE_EVENT_LIST`? can `CreateGuildSignUpEvent` + `AddEvent` run from a button click?). The result decides which `ScheduleBackend` ships first.
- Scheduler tests: unit-test recurrence expansion, time-zone conversion, role-fit math and reminder timing with fake clocks.

## Open questions

Resolved:

1. **Memory files / vault:** live in the addon repo root (`Claude.MD` plus any extra memory MD files, each linked from `Claude.MD`).
2. **Alt/main storage:** local now, behind an `AltStore` interface so officer-note write-back can be added later once the probe confirms note edits work.
3. **Interface number:** user can't check now. TOC starts with `16001` (likely, unverified); the Phase 0 probe corrects it on first load.
4. **Calendar:** user reports a Blizzard calendar button exists on Forever. Start with the `NativeCalendar` backend; the probe still confirms event creation (`AddEvent` hardware-event limits). `LocalScheduler` stays as fallback behind the same interface.

Still unverified (resolved by the probe): exact roster API behavior, `C_Calendar` event creation from a button click, `GetDayEvent` argument order.

## Sources

- [CurseForge addon search results (RosterForge, Z-Guild Manager, GuildHQ, Forte Guild Tools, others)](https://www.curseforge.com/wow/addons/rosterforge)
- [Pinta365/blizzard_api](https://github.com/Pinta365/blizzard_api) and its [WoW: Forever notes](https://blizzard.pinta.land/forever/)
- [GRM on CurseForge](https://www.curseforge.com/wow/addons/guild-roster-manager)
- [C_Calendar.CreateGuildSignUpEvent](https://warcraft.wiki.gg/wiki/API:C_Calendar.CreateGuildSignUpEvent), [C_Calendar.AddEvent](https://warcraft.wiki.gg/wiki/API:C_Calendar.AddEvent), [C_Calendar.GetDayEvent](https://warcraft.wiki.gg/wiki/API:C_Calendar.GetDayEvent)
- [Ultimate Calendar (claims native calendar is off in Forever)](https://www.curseforge.com/wow/addons/ultimatecalendar)
- [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes)
- [Patch 1.60.1 API changes (Forever)](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes)
- [Icy Veins: addons in WoW Forever](https://www.icy-veins.com/wow-forever/news/addons-in-wow-forever-blizzard-devs-just-addressed-the-big-question/)
- [GamesRadar: Forever add-on restrictions](https://www.gamesradar.com/games/world-of-warcraft/world-of-warcraft-forever-takes-page-out-of-retails-book-as-blizzard-confirms-access-to-add-ons-will-be-restricted-in-the-throwback-mmo/)
