# External data and history sync

Version history lives in `CHANGELOG.md`. Background: issue #14 asked for an option to push history to an external database.

## Why the addon alone cannot feed an external DB

- Addons run in the game's sandboxed Lua. There is no HTTP, socket, `io` or `os` library, so nothing can contact a server. A search of the code for http, socket, webhook and discord finds nothing, and `scripts/` is dev tooling that never touches a network.
- The only outbound paths are `C_ChatInfo.SendAddonMessage` and `SendChatMessage` (`Comm.lua`, `Activity.lua`, `Polls.lua`). They reach other players in the game, in one chat channel, about 255 bytes at a time and throttled. They never reach an outside server.
- Saved data lives in `GuildLedgerDB` (SavedVariables). The game writes that file on logout or `/reload`, not live, and addons cannot read or write other files.

So a real external DB needs a program outside the game. A companion program would read `WTF/.../SavedVariables/GuildLedger.lua` and push it to an endpoint the user supplies. Hosting, auth and consent would belong to that tool, never to the addon. It is not built; the idea is tracked in issue #14, separately from the in-game sync below.

## What exists instead: guild history sync

`HistorySync.lua` shares history between members running GuildLedger, so a newcomer fills the gaps from whoever is online. The protocol is documented in the file header. In short:

- Prefix `GuildLedgerHist`, one `Comm` channel. Every hour and shortly after login each client sends `D` (which of the last 90 days it holds, in ranges) and `K` (its newest shareable log entry and how many it has). A client that holds days or newer entries the sender lacks answers after a random delay with `H` (up to 7 days per message) or `L` (2 log entries per message, 20 per answer, oldest first), and stays quiet if someone else answers first.
- After new data arrives a client announces again after 30 s, so a newcomer is filled in a few rounds.
- Merges are idempotent and order-free, and every field is validated: `History.Merge` (a known day keeps our total and inactive and takes the larger online count; days outside the 90 days or with bad numbers are dropped) and `Changelog.Merge` (deduped on time, kind and member; merged entries are filed by time and never count as unseen). At most 40 data messages per minute are taken.
- Only `joined`, `left`, `rejoined`, `promoted` and `demoted` log entries are shared (`Changelog.SHARED_KINDS`). Notes, officer notes, level-ups and renames stay local, as do absences, blocklist, recruits, bank logs and profiles.
- Setting: Settings > Guild history > "Share guild history" (`shareHistory`, default on). Off means nothing is sent; history is still received.

Limits: the log fills forward from the newest entry the receiver holds, so a hole older than that is not repaired. Day keys use the UTC date, so every timezone files one moment under the same day. Days stored by earlier versions used the local date and are not re-keyed; at most one boundary day per member can look shifted. A modified client could send false history; merges only fill gaps and bound values. Addon messages on the Forever client are unverified: test with two accounts in one guild.
