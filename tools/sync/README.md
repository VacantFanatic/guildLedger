# GuildLedger sync tool (optional)

Reads your guild's web profiles from the Battle.net API and writes
`GuildLedger/Data/Import.lua`. The addon then shows each member's item
level on their profile and in the roster export, and warns when the web
and the game disagree about a level. The addon works without it.

The addon cannot reach the internet, so this runs on **your own computer**.

## One-time setup

1. Install [Deno](https://deno.com).
2. Create a client at <https://develop.battle.net/access/clients> (any name; the
   redirect URL can be `https://localhost`). Copy the client ID and secret.
3. In this folder: `cp .env.example .env`, then fill it in. `.env` is ignored by git.
4. Find your guild's slug: its name in lowercase, spaces as hyphens
   (`Night Watch` is `night-watch`). Put it in `.env` as `GUILD_SLUG`.

## Each time

```bash
deno task sync
```

It reads the roster, then one profile per member (about 8 per second, so 150
members take around 20 seconds), and writes `../../GuildLedger/Data/Import.lua`.
Then `/reload` in game. `deno task sync --dry-run` reads without writing.

A character only has a web profile from level 10 and after a logout, and not if
the player turned off "Community Sites and Apps". Those show as "not found" or
"hidden" in the addon.

## Keeping the secret secret

- The client ID and secret live only in `.env` on your computer. They are never
  in the addon, the SavedVariables, the zip, the chat with Claude or any cloud
  session. Do not paste them anywhere.
- `.env` is in `.gitignore`. Only `.env.example` (empty placeholders) is committed.
- Deno gets only the permissions it needs: reading `.env`, the four Blizzard API
  hosts, and writing the one output file (see `deno.json`). A bug or a bad
  dependency cannot read other files or reach other sites.
- The tool never prints the secret or the access token; errors go through a
  redaction step. The token is fetched fresh each run and not stored.
- `tools/check-secrets.sh` blocks a commit that contains a secret or your real
  `Import.lua`. Install it once in your clone:

  ```bash
  cp tools/check-secrets.sh .git/hooks/pre-commit
  ```

- `Import.lua` holds only member names, levels, ranks and item levels. Do not
  commit your copy: `git update-index --skip-worktree GuildLedger/Data/Import.lua`
  tells git to ignore your changes to it.
- If the secret ever leaks, open the client page on develop.battle.net, create a
  new secret and delete the old one.

## Checks

```bash
deno task check   # format, lint and tests
```
