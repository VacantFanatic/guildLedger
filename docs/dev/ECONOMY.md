# Economy: crafting, bank, goals, market

Version history lives in `CHANGELOG.md`. Forever API facts: guild bank calls exist (money, tabs, `QueryGuildBankLog`, transactions) except `GetGuildBankItemInfo` (unconfirmed; scan works without); classic profession calls and global `GetItemInfo/GetItemCount` do NOT exist; use `C_TradeSkillUI` and `C_Item`. Auctionator `GetAuctionPriceByItemID` exists. `/glprobe6` and `/glprobe7` print the call matrix (`GuildLedgerDB.probe6`).

## Crafting (`Craft.lua`, `CraftView.lua`, `/gl crafting`)

- `ScanOwn` reads `C_TradeSkillUI` (`GetAllRecipeIDs` returns every recipe of the open profession, so filter on `learned`); keys are item ids or minus recipe id. `db.crafting.members[guid].profs[prof]`.
- Headings: `ScanOwn` stores `C_TradeSkillUI.GetCategoryInfo(ri.categoryID).name` in `db.crafting.cats[key]` (local only, not in the `R` message), so recipes only known from guildmates fall under "Other" until scanned here. `GetCategoryInfo` on the Forever client is unverified. `RecipeRows` sorts by prof, heading, name; `CraftView` builds `state.display` (header rows plus recipes; `state.list` stays recipes only); collapsed headings in `db.ui.craft.collapsed`.
- Row polish: name coloured by `Craft.ItemFacts` quality (nil keeps default; `GET_ITEM_INFO_RECEIVED` refreshes), `ANCHOR_CURSOR` item tooltip on hover, right-click menu "View materials needed" (`UI.MakeTable` passes the button to `onClick`).
- Sync on `GuildLedgerEco` via `Comm`: `V` version, `N` need, `R` chunks (base-36 keys); newest `at` wins; answers jittered and cancelled when someone answers first; only guids in `db.members`. "Share my recipes" (default on) stops `V/R`.
- Queries: `RecipeRows(online, search, prof, {binding, rarity})`, `Coverage()` (alt and main count once), `Counts()`. Binding hidebop (default)/all/boe/bop/unknown, min quality; uncached items stay visible; stored in `db.ui.craft`.
- View: profession chips (All, then one per profession with crafter count, amber when one crafter, up to 12 in two rows), Recipes list, Requests button. `CraftView.Summary()`. Recipe click opens whisper menu; "Sells for" only with Auctionator.
- Trade link: `Craft.TradeLink/ViewProfession` (`trade:<guid>:<spell>:<skill>` via `SetItemRef`, English profession names only). Menu: "View X's Alchemy" for online crafters.
- Shared reagents `T` (key, "id:n,..."): sent when my scan reads/changes reagents; accepted from members for a recipe someone has, 1-8 reagents, never replacing held. Menu "Materials and what I carry".
- `Craft.ItemClass` uses `C_Item.GetItemInfoInstant` (class 0 = consumable).
- **Requests** (`db.crafting.requests[id]`, `{id, key, by, mats, status, claimedBy, at}`, id `seq@guid`; message `Q`): open, claimed, done or cancelled. Newest `at` wins; authorised by sender guid: requester opens, claimer claims (not own), done by requester/claimer/officer, cancel by requester/officer (`Polls.IsOfficer`). Future-dated and unknown-member records dropped. Owners resend active ones at login and hourly; finished pruned at 3 days, any at 14. Holders of the recipe get a chat line; requester told on claim. `CraftView.RequestMenu`.

## Bank and gold (`Bank.lua`, `BankView.lua`, `/gl bank`)

- Captured at the bank (`GUILDBANKFRAME_OPENED`, `GUILDBANKLOG_UPDATE`, `GUILDBANK_UPDATE_MONEY`): balance, tab names, daily snapshots, money and item logs. Log times are hours-ago: bucketed by hour, de-duplicated with hour either side. Only balance is shared (`M`, officers only, newest wins); logs stay local. `Bank.NetChange(days)` needs a snapshot between `days` and `2*days` old.
- Views Overview (contributors; click opens log filtered to them), Log (searchable), Goals, Requests; New button `BankView.NewKind()`, `BankView.RowMenu`, `BankForm.lua` (frame `GuildLedgerBankForm`; gold typed in gold, stored in copper).
- `Goals.lua`: officer goals (`G`: title, target, status; progress = bank gold gained since start) and member requests for gold/items (`B`: note, gold, status open/approved/denied/fulfilled). Officers create goals and decide; requester may cancel own. Newest `at` wins, future-dated dropped, owners resend active at login. Sound `SOUNDKIT.READY_CHECK` (fallback `RAID_WARNING`) when a request needs an officer or mine is decided (`requestSound`, default on).
- Bank items (local only): `Bank.CaptureItems` on `GUILDBANKFRAME_OPENED`/`GUILDBANKBAGSLOTS_CHANGED`; a tab returning nothing keeps earlier data. `Bank.ItemTotals()`. If empty after opening the bank, run `/glprobe6`.

## Market (`Market.lua`, `MarketView.lua`, `Watch.lua`, `/gl market`)

- Views: Craft and sell, Bank items, Watchlist.
- Reagents read in `Craft.ScanOwn` via `Market.ReadMats` (`C_TradeSkillUI.GetRecipeSchematic`), kept in `db.crafting.mats[itemKey]`, plus shared `T`. `Market.Ideas(filter)` prices with `Prices.Smoothed` (vendor fallback for reagents; `filter.priceMode` `median` by default or `latest`; `Prices.Smoothed` (not the plain `Prices.Auction` read) records one sample per price change, max one per day, 14 days, in `db.prices[itemID]`, local only, never synced; `Prices.Prune` drops stale samples and empty lists at login; `Prices.Median` needs 3 samples): sells for, cost, profit after 5% cut, margin, crafters. Filter: `prof`, `search`, `minProfit`, `minMargin`, `maxCost`, `crafter` (any/online/me; `online` guid set from `Craft.OnlineMap()`), `kind` (any/consumable), `sort` (profit/margin/sell/cost). UI: chips, search, amber cycle buttons (98 wide), Reset, five columns. Without Auctionator the view says so.
- `Market.BankItems(filter)` (minTotal, tab, search, sort total/unit/count).
- Watchlist `W` (id, by, at, removed): officers add by ID or link (`BankForm.Open("watch")`), newest wins, removals kept 30 days, cap 100, resent at login. `Watch.Rows()` gives price, vendor price, move since last change on this machine.
