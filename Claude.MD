# GuildLedger

Personal guild management addon for WoW: Forever (realmless; member key `Name-Surname`). Lua in `GuildLedger/`, one .toc entry per file.

History: `CHANGELOG.md` (do not repeat it here). Roadmap: `docs/PLAN.md`.

## Memory files (read only what the task touches)

- `docs/dev/UI.md`: panels, lists, settings, looks, chrome, Comm, perf, locale, report, setup.
- `docs/dev/MEMBERS.md`: roster, ranks, roles, attendance, overview, review, absences, recruits, blocklist, activity.
- `docs/dev/EVENTS.md`: scheduler, sign-ups, edit, polls, announce, instances, loot.
- `docs/dev/ECONOMY.md`: crafting, bank, goals, market, watchlist, Forever API facts.
- `docs/dev/EXTERNAL-DATA.md`: why no external DB from the addon, guild history sync.
- `docs/RELEASING.md`, `docs/TROUBLESHOOTING.md`, `docs/CURSEFORGE.md`, `docs/ART_BRIEF.md`.

Add new memory docs under `docs/dev/` and list them here. Document current behaviour there, not version narrative.

## Rules

- Code must pass prettifier checks: `stylua --check .` (Lua); Markdown with `prettier --check`.
- TDD: write the failing check in `tests/smoke.lua` or `tests/areas`, see it fail, then pass it. Run `npm ci && npm test` (fengari, no Lua needed). Layout audit test: nothing sits outside its panel.
- CI (`.github/workflows/ci.yml`): StyLua, luacheck (blocking), tests, every `GuildLedger/*.lua` listed in the .toc, `node scripts/media.js`, `node scripts/fnsize.js 150` (no function over 150 lines, no `-- fnsize: allow`).
- `.luacheckrc`: std lua51, 100 columns. Declare new WoW globals in `read_globals`; `-- luacheck: ignore <code>` only with a reason.
- New slash commands go in `Commands.lua`. New lists use `UI.MakeTable`/`UI.FitRows`, `UI.Stripe`, `UI.BoxAround`, `UI.AddSelection`.
- Anything unverified on the Forever client is marked "unverified" in the docs; probes are `/glprobe`..`/glprobe7`.

## Changelog and release

- Add every user-visible change under `## [Unreleased]` in `CHANGELOG.md` (Keep a Changelog). Releasing moves it under a dated version; see `docs/RELEASING.md`. Tag = .toc version; `.pkgmeta` ships the changelog.
- Zip: `./package.sh` builds `GuildLedger-<version>.zip` (version from the .toc, replaces older zips); send that file.

## Pull requests

Open an issue first (bug template headings), then a PR saying "Fixes #N", with auto-merge on (squash): `gh api repos/{owner}/{repo}/pulls/{n}/ccr/auto_merge -X PUT -f merge_method=squash`. CI must pass first. Owner's standing default.
