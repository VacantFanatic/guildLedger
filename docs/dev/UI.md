# UI, windows, settings, looks

Version history lives in `CHANGELOG.md`; this file states how things are now.

## Design and layout

- Tailwind palette translated to tokens in `UI.lua` (`UI.TOKENS`, `UI.COLORS`); views never hard-code colours (`tests/colors.test.js` scans for literals; chat colour codes use `UI.ColorCode(T.x)`; `T.hover` is the row hover overlay). Flat panels and inputs, one amber accent. Button and input edges use `COLORS.borderControl` (3:1 against panel and bg in every look, tested); `COLORS.border` is for dividers and panels.
- Text colours: `T.text`, `T.textMuted`, `T.textHint` for hints and empty states (4.5:1 in every look; a test checks it). `T.textFaint` is decorative only. `UI.FOCUS_RING` (2px) is the ring on a focused text box.
- Button heights: `UI.BTN_H` (24, primary: header, nav, forms) and `UI.BTN_H_SMALL` (20, list rows, Export). Views pass these, never literals. Window title is "GuildLedger" with the version in a small muted `frame.version` beside it.
- Header buttons: close (`frame.close`) and the settings gear are `UI.HEADER_BTN` (28) square, `UI.HEADER_GAP` (6) apart, with the status chip left of the gear, all centred on one line. The gear icon has 4px padding. Fit in game unverified.
- `UI.MakePanel`: three-ring boundary (grey, dark, faint amber), top level, resize handle (sizes in `db.ui.sizes`, `/gl reset` clears). Main window opens 740 wide.
- `UI.OpenSidecar`/`UI.DockBeside` dock on the side with room (`UI.SidecarSide`) and Raise the panel. The open row is highlighted: `UI.AddSelection`/`UI.RowSelect`, `MakeTable` `spec.isSelected`, repaint via `UI.OnSidecarChange`.
- Lists: `UI.MakeTable` (Log, Schedule, Recruits, Polls, Craft), `UI.FitRows`/`ResizeList` (other lists) show as many rows as fit. `spec.flexText = { fontString, margin }` keeps a note as wide as the panel. `UI.Stripe` (alternate band), `UI.BoxAround` (border and fill). Use these, not inline textures.
- Disabled buttons: darker face, `textDisabled` at 3:1 in every look; `UI.SetDisabledReason(btn, text)` shows why on hover while disabled (rank, selection, permission cases).
- Helpers: `Util.lua`, `UI.ClassColor`, `UI.ShowTooltip`, `UI.MakeConfirm`, `UI.PaintConfirmButton`, `UI.Label/PanelTitle/PanelMessage/EmptyMessage/Divider/MakeStatRow`, `UI.FitWidths`, `UI.OpenTextWindow` (copyable text).
- `UI.EmptyMessage(panel, tbl.holder, text)`: the empty-state text of a `MakeTable` list, pinned to both sides of the holder at `UI.EMPTY_Y`, so it is in one place on every tab and follows resizing. No fixed widths or per-tab offsets.
- Roster, Alts, Roles, Attendance, Review keep their own row code (rows with buttons). Roster header actions are grouped top right (freshness label, Refresh, Export); see MEMBERS.md.
- Shortcuts (window-only, no `Bindings.xml` entries): the main window is keyboard-enabled and `Window.HandleKey` runs from `OnKeyDown`: Ctrl+1..4 open the four main buttons, Ctrl+F calls `SetFocus` on `panel.searchBox` of the open tab (set by Roster, Bank, Craft, Loot, Market). Handled keys call `SetPropagateKeyboardInput(false)`, all others pass on; focused edit boxes take keys first. Tooltips on the group buttons and search boxes name the shortcut. Unverified in game: that propagation keeps chat and movement keys working and that Ctrl+number does not clash with default bindings. Read the box with `rawget(panel, "searchBox")` (test stubs return a function for unknown keys).
- Cross-links: the roster profile's Attendance and Alts buttons call `Window.OpenTab` then `AttendanceView.FocusMember(guid)` / `AltsView.FocusMember(guid)` (scroll and `UI.RowSelect` the member's rows; an alt shows as their main).
- Navigation: `Window.lua` `TABS`/`GROUPS`; main buttons (Guild, Members, Events, Economy) over a left menu (`UI.NAV_W`). A main button reopens the last tab (`db.ui.groupTab`). Rank-hidden tabs drop out; a button with no tabs hides.
- `Util.OpenWhisper`: on Forever opening the chat box taints, so it prints a clickable `|Hplayer|h` link when `ChatFrameUtil` exists; older clients use `ChatFrame_OpenChat`. Never call `C_GuildInfo.GetMOTD/SetMOTD/SetNote` (blocked, `pcall` cannot stop it).

## Settings

- `Settings.lua` (values, defaults) and `SettingsView.lua`. Gear in title (flat white `Media/ui-gear.tga`, made by `scripts/gear-glyph.js`, tinted `textMuted`, `accent` on hover) or `/gl settings`. The panel is 540 wide: a list of twelve sections on the left (`ui.nav`, `ShowSection(i)`, the last one stays chosen), one section pane on the right (`ui.panes`), each pane opening with `heading(title, desc)` (`SettingsView.Sections()`). A Guild history section holds the "Share guild history" toggle and a last Troubleshooting section holds the "Troubleshooting report" button (`GL.Report.Open`, also `/gl report`).
- Every control is a `row(key, kind, label, desc, place)`: name on the left, the control on the right, a muted line under it saying what it does (`SettingsView.Controls()` lists them; the tests require a label and description for each). Kinds: `toggle` (On/Off button, active edge too), `stepper` (`<` value with unit `>`, `SettingsView.Step(key, dir)`, stops at both ends and shows its range after the description), `slider` (text, heading, window size, opacity, value beside it), `dropdown` (font, look), `action` (Reset buttons; reset appearance asks twice).
- Steppers walk the owning module's choice list with `Util.stepIn`: `Roles.SIZES/ACTIVE_STEPS/LEVEL_STEPS`, `Review.STEPS`, `Attendance.WINDOWS`, `Polls.Ranks()`, record-drops qualities 2 to 4. Writers: `Roles.SetSize/SetActive/SetLevel`, `Review.SetRule/SetPromoteFrom`, `Attendance.SetWindow`, `Loot.SetMinQuality`, `Polls.SetOfficerRank`. The old `Cycle*` functions remain for the tab buttons (Roles, Attendance).
- Fonts: four bundled (`GuildLedger/Fonts`, licences in `LICENSES.txt`) plus custom file; `UI.ApplyFonts` restyles from remembered sizes. Edit boxes start on Friz Quadrata 12 and `styleInput` applies the current font settings at once, so a box built later (lazy windows) matches; `ApplyFonts` also restyles existing ones (tests in `tests/areas/settings.lua`).
- `Settings.SetOpacity` (40-100%, 5% steps), `SetShiftToMove`/`CanDrag`, `SetReduceMotion`; all in defaults so Reset restores them.
- Permissions: `Permissions.lua` hides officer features below the polls rank, honours `C_Calendar.CanAddEvent`; unknown rank stays visible; `/gl perms` toggles.

## Looks and chrome

- `UI.LOOKS` (dark, contrast, slate, horde, pixel) mutate `UI.COLORS`/`UI.TOKENS` via `UI.ApplyLook`; built windows keep colours until the UI reloads. Settings shows a preview of the chosen look (`UI.LookColors(key)` reads a look without applying it; six swatches in `ui.preview`) and a "Reload now" button (`SettingsView.ReloadNow`, refused in combat; unverified in game). User-facing text says "reload the UI", not `/reload`. Horde is the default for new installs.
- `Chrome.lua` dresses the main window for horde/pixel from its `STYLES` table: spikes crown, sigil, corner brackets, banner. Art is TGA in `GuildLedger/Media/` (`hd-*` smooth, `px-*` pixel with `NEAREST` via pcall), keyed magenta to transparent, from `docs/ART_BRIEF.md`. Horde sigil is cut from the banner medallion (Gemini's separate sigil was Blizzard's emblem, not shipped); Pixel sigil is used as is.
- `Chrome.Pieces(frame)` holds textures (test stub frames return a function for unknown keys; never test `frame.chrome`).
- `node scripts/media.js` (CI) checks every named texture exists. A new look needs a UI reload.

## Support systems

- `Anim.Fade(obj, from, to, dur)`: one driver frame, only while fading; Reduce motion jumps to the end.
- `Perf.Wrap(name, fn)`: free when off; `/gl perf` toggles and reports. `UI.Guard` and the four OnUpdate ticks are wrapped.
- `GL.L["English"]`, `Locale.Register(code, tbl)`, `Locale.Use(GetLocale())`; setup, Bank/Craft/Loot views and the Windows section of Settings use it; move strings over when touching them (whole-addon move not done). Copy rules: no jargon ("reload the UI", not `/reload`; no "peers"/"sidecar" in player text); a refusal says what to do next and `Permissions.RankNeeded()` names the rank.
- `Report.lua`: `/gl report` copyable block (version, build, rank, calendar APIs, permissions, last five `UI.Guard` errors); never includes character, guild or member names.
- `Setup.lua`/`SetupView.lua`: three-page first run (`db.setup.seen`; existing users marked seen); `/gl setup`.
- `Commands.lua` is table-driven: register slash commands there.
- Launcher: floating and minimap buttons, addon compartment (`AddonCompartmentFunc*` in the .toc to `GuildLedger_OnAddonCompartment*` in `Launcher.lua`; CI checks names).
- `Comm.lua`: `Comm.New(prefix)` channel with `On(kind, fn)`, `Send`, `Pump`, `Handle`, `transport`, `Init`; `Comm.Pack/Unpack/Fit`. `Comm.Interval` 0.3 s, 1.2 s in combat, held 5 s after a loading screen. Identical queued messages send once. `H` beacon every 10 min; `ch.Peers(s)`; header chip (`frame.pill`, a plain non-clickable status label, 150 wide, left of the gear) reads "N guildmates synced" / "1 guildmate synced" / "No guildmates online" (`Craft.PeerText`); its tooltip (`Craft.PeerTip`) says it counts other online GuildLedger users and that the troubleshooting report is in Settings.
- `Prices.lua`: optional Auctionator (`Available/Auction`), `Vendor`, `Money(copper)`; `## OptionalDeps: Auctionator`.

## Click-again confirmations

- `UI.MakeConfirm(seconds)` (default 5 s): `Ask(key, onExpire)` arms on the first call and confirms on a second call with the same key inside the window. `onExpire` runs once if the window passes unanswered (not after confirm, `Reset` or re-arm), so the view repaints and clears its prompt.
- `UI.PaintConfirmButton(button, pending, idleText, armedText)` is the shared look: armed buttons show the armed text in the danger style; the idle text returns on expiry. Used by rank change (`Confirm: <rank>`), blocklist and absence removal, settings reset and the delete buttons. Rank changes and deletes also set a message naming the member or item.
- The expiry timer (`C_Timer.After`) and the red look are unverified on the client. No undo toast and no screen reader announcement (WoW has no such API for addons).
