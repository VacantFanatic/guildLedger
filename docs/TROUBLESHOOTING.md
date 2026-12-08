# Troubleshooting: I can't open GuildLedger

Work down this list. Each step says how to tell whether it was the problem.

## 1. Is the addon loaded?

Log in and look for this line in chat a few seconds after the loading screen:

> GuildLedger v0.x.x loaded. Click the floating button or type /gl

- **You see it:** the addon is loaded. Go to step 3.
- **You don't:** go to step 2.

## 2. The addon isn't loading

**It isn't in the AddOns list on the character select screen.** The folder is
in the wrong place. The file `GuildLedger.toc` must be at
`AddOns/GuildLedger/GuildLedger.toc`. A common mistake is unzipping into a
folder of the same name, giving `AddOns/GuildLedger/GuildLedger/GuildLedger.toc`.
Move the inner folder up one level so only one `GuildLedger` folder remains,
then restart the game.

**It is in the list but greyed out, or marked "out of date".** Tick **Load out
of date AddOns** at the top of the AddOns screen, and tick GuildLedger. If that
fixes it, tell us (see the end of this page): the addon's Interface number may
need updating for your client.

**It is in the list but unticked.** Tick it for the character you are using
and reload with `/reload`.

**The game shows a Lua error when you log in.** Type `/gl report` if it works,
and paste the error into a
[bug report](https://github.com/VacantFanatic/guildLedger/issues/new?template=bug_report.yml).

## 3. The addon is loaded but you can't find the window

Try these in order:

1. Type `/gl`. The window should open. If chat says **commands:** instead, the
   addon is working and only the window needs a nudge: type `/gl reset`, then
   `/gl`.
2. Type `/gl button`. This shows or hides the floating button. Run it twice
   if nothing seems to change. The button starts in the middle of the screen,
   above the centre. `/gl reset` moves it back there.
3. Type `/gl minimap`. This shows or hides the book button on the minimap edge.
4. Open Settings from the gear in the window title (or `/gl settings`) and
   check the **Floating button** section: _Shown_, _Minimap_ and _Locked_.

**Bind a key.** In the game's Key Bindings, under AddOns, set a key for
**Toggle GuildLedger**. It works even if the buttons are hidden.

## 4. It isn't in the game's addon menu

The addon menu is a small list some clients show near the minimap. GuildLedger
asks the game to list it there, and adds itself by hand a couple of seconds
after login if the game skipped it. Some clients have no such menu at all.
Use `/gl` or the minimap button instead; they always work.

## 5. Still stuck?

Open an
[issue](https://github.com/VacantFanatic/guildLedger/issues/new?template=bug_report.yml)
and tell us:

- What you see on the character select **AddOns** screen (is GuildLedger
  listed, ticked, marked out of date?).
- What happens when you type `/gl`.
- The output of `/gl report`, if the command works.
