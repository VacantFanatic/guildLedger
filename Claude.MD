# GuildLedger

Personal guild management addon for WoW: Forever (realmless; member key is `Name-Surname`).

Plan: see `docs/PLAN.md`. Status: 0.1.0 has the launcher, roster, alt linking, change log, member profile, scheduler (events and series on the native calendar, upcoming list, reminders) and sign-ups (panel with counts, role fit from the event's Needs line, not-signed-up list, own answer, delete). Probe tab v1-v3. Design: Tailwind palette translated to tokens in UI.lua (UI.TOKENS; views never hard-code colours), flat panels and inputs, one amber accent. Next: Start raid and attendance, roster-fit on the roster.

## Rules

- All code must pass a prettifier check: `stylua --check .` for Lua, `deno fmt --check` and `deno lint` for the TS tool.
- Extra memory MD files live in this repo root and are listed below.

## Memory files

- (none yet)
