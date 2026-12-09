# UI, windows, settings, looks

Version history lives in `CHANGELOG.md`; this file states how things are now.

## Design and layout

- Tailwind palette translated to tokens in `UI.lua` (`UI.TOKENS`, `UI.COLORS`); views never hard-code colours. Flat panels and inputs, one amber accent.
- `UI.MakePanel`: three-ring boundary (grey, dark, faint amber), top level, resize handle (sizes in `db.ui.sizes`, `/gl reset` clears). Main window opens 740 wide.
- `UI.OpenSidecar`/`UI.DockBeside` dock on the side with room (`UI.SidecarSide`) and Raise the panel. The open row is highlighted: `UI.AddSelection`/`UI.RowSelect`, `MakeTable` `spec.isSelected`, repaint via `UI.OnSidecarChange`.
- Lists: `UI.MakeTable` (Log, Schedule, Recruits, Polls, Craft), `UI.FitRows`/`ResizeList` (other lists) show as many rows as fit. `UI.Stripe` (alternate band), `UI.BoxAround` (border and fill). Use these, not inline textures.
- Helpers: `Util.lua`, `UI.ClassColor`, `UI.ShowTooltip`, `UI.MakeConfirm`, `UI.PaintConfirmButton`, `UI.Label/PanelTitle/PanelMessage/Divider/MakeStatRow`, `UI.FitWidths`, `UI.OpenTextWindow` (copyable text).
- Roster, Alts, Roles, Attendance, Review keep their own row code (rows with buttons).
- Navigation: `Window.lua` `TABS`/`GROUPS`; main buttons (Guild, Members, Events, Economy) over a left menu (`UI.NAV_W`). A main button reopens the last tab (`db.ui.groupTab`). Rank-hidden tabs drop out; a button with no tabs hides.
- `Util.OpenWhisper`: on Forever opening the chat box taints, so it prints a clickable `|Hplayer|h` link when `ChatFrameUtil` exists; older clients use `ChatFrame_OpenChat`. Never call `C_GuildInfo.GetMOTD/SetMOTD/SetNote` (blocked, `pcall` cannot stop it).

## Settings

- `Settings.lua` (values, defaults) and `SettingsView.lua`. Gear in title or `/gl settings`. Eight sections via `heading(title, desc)` (`SettingsView.Sections()`); toggles read "Name: On/Off" (`setToggle`); every button has a tooltip (`tip`). Reset appearance asks twice.
- Fonts: four bundled (`GuildLedger/Fonts`, licences in `LICENSES.txt`) plus custom file; `UI.ApplyFonts` restyles from remembered sizes.
- `Settings.SetOpacity` (40-100%, 5% steps), `SetShiftToMove`/`CanDrag`, `SetReduceMotion`; all in defaults so Reset restores them.
- Permissions: `Permissions.lua` hides officer features below the polls rank, honours `C_Calendar.CanAddEvent`; unknown rank stays visible; `/gl perms` toggles.

## Looks and chrome

- `UI.LOOKS` (dark, contrast, slate, horde, pixel) mutate `UI.COLORS`/`UI.TOKENS` via `UI.ApplyLook`; built windows keep colours until /reload. Horde is the default for new installs.
- `Chrome.lua` dresses the main window for horde/pixel from its `STYLES` table: spikes crown, sigil, corner brackets, banner. Art is TGA in `GuildLedger/Media/` (`hd-*` smooth, `px-*` pixel with `NEAREST` via pcall), keyed magenta to transparent, from `docs/ART_BRIEF.md`. Horde sigil is cut from the banner medallion (Gemini's separate sigil was Blizzard's emblem, not shipped); Pixel sigil is used as is.
- `Chrome.Pieces(frame)` holds textures (test stub frames return a function for unknown keys; never test `frame.chrome`).
- `node scripts/media.js` (CI) checks every named texture exists. A new look needs /reload.

## Support systems

- `Anim.Fade(obj, from, to, dur)`: one driver frame, only while fading; Reduce motion jumps to the end.
- `Perf.Wrap(name, fn)`: free when off; `/gl perf` toggles and reports. `UI.Guard` and the four OnUpdate ticks are wrapped.
- `GL.L["English"]`, `Locale.Register(code, tbl)`, `Locale.Use(GetLocale())`; only setup uses it so far, move strings over when touching them.
- `Report.lua`: `/gl report` copyable block (version, build, rank, calendar APIs, permissions, last five `UI.Guard` errors); never includes character, guild or member names.
- `Setup.lua`/`SetupView.lua`: three-page first run (`db.setup.seen`; existing users marked seen); `/gl setup`.
- `Commands.lua` is table-driven: register slash commands there.
- Launcher: floating and minimap buttons, addon compartment (`AddonCompartmentFunc*` in the .toc to `GuildLedger_OnAddonCompartment*` in `Launcher.lua`; CI checks names).
- `Comm.lua`: `Comm.New(prefix)` channel with `On(kind, fn)`, `Send`, `Pump`, `Handle`, `transport`, `Init`; `Comm.Pack/Unpack/Fit`. `Comm.Interval` 0.3 s, 1.2 s in combat, held 5 s after a loading screen. Identical queued messages send once. `H` beacon every 10 min; `ch.Peers(s)`; header pill opens the troubleshooting report.
- `Prices.lua`: optional Auctionator (`Available/Auction`), `Vendor`, `Money(copper)`; `## OptionalDeps: Auctionator`.

## Click-again confirmations

- `UI.MakeConfirm(seconds)` (default 5 s): `Ask(key, onExpire)` arms on the first call and confirms on a second call with the same key inside the window. `onExpire` runs once if the window passes unanswered (not after confirm, `Reset` or re-arm), so the view repaints and clears its prompt.
- `UI.PaintConfirmButton(button, pending, idleText, armedText)` is the shared look: armed buttons show the armed text in the danger style; the idle text returns on expiry. Used by rank change (`Confirm: <rank>`), blocklist and absence removal, settings reset and the delete buttons. Rank changes and deletes also set a message naming the member or item.
- The expiry timer (`C_Timer.After`) and the red look are unverified on the client. No undo toast and no screen reader announcement (WoW has no such API for addons).
