# GuildLedger

A guild management addon for **WoW: Forever**: roster, alts, change log,
events and sign-ups, polls, attendance, crafting, bank, market and loot.
Everything syncs between guild members who run it.

## Install

1. Download the latest zip from the CurseForge project page or from the
   [GitHub releases](../../releases).
2. Unzip it so the folder named `GuildLedger` sits **directly** inside the
   `AddOns` folder of your WoW: Forever install, next to your other addons.
   The result must be `AddOns/GuildLedger/GuildLedger.toc`, not
   `AddOns/GuildLedger/GuildLedger/GuildLedger.toc`.
3. Start the game. On the character select screen, open **AddOns** and check
   that GuildLedger is ticked.

## How to open it

Any of these opens the window:

| Way                            | Notes                                                     |
| ------------------------------ | --------------------------------------------------------- |
| Type `/gl`                     | Also `/guildledger`. Opens and closes the window.         |
| The floating book button       | In the middle of the screen at first. Drag it to move it. |
| The book button on the minimap | Drag it around the minimap edge. Right-click for a menu.  |
| The game's addon menu          | Only if your client has one.                              |

The first time you log in after installing or updating, a short message in
chat repeats this, the window opens once, and the two buttons glow until you
next open the window yourself. `/gl welcome` shows the message
again.

If you can't see the button or the window, see
[Troubleshooting](docs/TROUBLESHOOTING.md).

## Commands

Type `/gl help` in the game for the full list. The ones for getting around:

| Command       | What it does                                |
| ------------- | ------------------------------------------- |
| `/gl`         | Open or close the window                    |
| `/gl button`  | Show or hide the floating button            |
| `/gl minimap` | Show or hide the minimap button             |
| `/gl lock`    | Lock or unlock dragging the floating button |
| `/gl reset`   | Reset the button position and window sizes  |
| `/gl welcome` | Show how to open the window                 |
| `/gl report`  | A block to paste into a bug report          |

## Report a bug

Type `/gl report` in the game and paste the block into a
[bug report](../../issues/new?template=bug_report.yml).

## Contributing and releases

See [CONTRIBUTING.md](CONTRIBUTING.md) and [docs/RELEASING.md](docs/RELEASING.md).
