# GuildLedger

Personal guild management addon for WoW: Forever (realmless; member key is `Name-Surname`).

Plan: see `docs/PLAN.md`. Status: 0.1.0 has the launcher, roster, alt linking, change log, member profile, scheduler (events and series on the native calendar, upcoming list, reminders) and sign-ups (panel with counts, role fit from the event's Needs line, not-signed-up list, own answer, delete). Probe v1-v3 live only as slash commands (/glprobe, /glprobe2, /glprobe3); the Probe tab was removed in 0.4.3. Design: Tailwind palette translated to tokens in UI.lua (UI.TOKENS; views never hard-code colours), flat panels and inputs, one amber accent. Role fit: Role column/filter on the roster, Roles tab (active members vs a target group, one-click role tags stored as profile tags). Attendance: Raids tab (rates per member, raid list), Start raid in the sign-up panel, auto-record 10 minutes after an event starts, raid panel for fixes. Officer polls: Polls tab (Polls.lua, PollsView.lua), sent over guild addon messages with prefix GuildLedgerPoll; officers create, everyone in the audience votes, creator or guild master closes. Unverified in game: addon messages on Forever (the tab shows a ping status). Permissions: Permissions.lua hides Roles and Raids tabs, New event and Start raid below the officer rank (the polls rank), and honours the game C_Calendar.CanAddEvent; unknown rank stays visible; /gl perms switches it off. Recruits: Recruits tab (Recruits.lua, RecruitsView.lua), prospects by status with the roster shortfall from the Roles targets. Settings: gear button in the window title (and /gl settings) opens SettingsView; Settings.lua holds font and size/scale settings, UI.ApplyFonts restyles every panel from remembered original sizes; every other control calls its own module. Fonts: four bundled (GuildLedger/Fonts, licenses in LICENSES.txt) plus a custom file option. Roster Export button opens a copyable CSV or text window (UI.OpenTextWindow). The Battle.net companion tool was built and then dropped as redundant. Overview: first tab (History.lua keeps a daily snapshot from Roster.Scan, OverviewView.lua draws stat tabs, 30-day chart, class/role/level splits, officers needing a look). Do-not-invite: Blocklist.lua and BlocklistView.lua (opened from the Recruits tab or the roster row menu; officer-only feature blocklist); warns in chat and the Log when a listed name (or a linked alt or main) joins, and asks for a second Save in the recruit form. Next: promotion and review suggestions (0.10.0), see the plan file.

## Rules

- All code must pass a prettifier check: `stylua --check .` for Lua, `deno fmt --check` and `deno lint` for the TS tool.
- Extra memory MD files live in this repo root and are listed below.

## Memory files

- (none yet)
