# Contributing to GuildLedger

GuildLedger is a Lua 5.1 addon for WoW: Forever, in `GuildLedger/`. Tests run
outside the game against a stubbed WoW API.

## Report a bug

In the game type `/gl report`, copy the block it shows and paste it into a
[bug report](../../issues/new?template=bug_report.yml) with what you did and
what you expected. The report holds no character, guild or member names.

## Work on the code

```bash
npm ci
npm test
stylua --check .
node scripts/fnsize.js 150
```

- Write the failing test first (`tests/smoke.lua`, or an area file in
  `tests/areas/`), then the code.
- Code must pass `stylua --check .` and luacheck (`.luacheckrc`); functions
  stay under 150 lines.
- Every new `.lua` file goes in `GuildLedger/GuildLedger.toc` and in the file
  list in `tests/smoke.lua`.
- Interface strings go through `GL.L["English text"]`; a translation is a
  table registered with `GL.Locale.Register("deDE", { ... })`.
- Add a line for every user-visible change under `## [Unreleased]` in
  `CHANGELOG.md`. The next release version is worked out from it (see
  `docs/RELEASING.md`); do not edit the version yourself.
- Build a zip with `./package.sh` (named `GuildLedger-<version>.zip`).

`Claude.MD` holds notes on how each feature works.
