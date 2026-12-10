-- The Loot tab: history, wishlists and the wish form.
local ns, check = ...

local V = ns.LootView
local Loot = ns.Loot
local db = GuildLedgerDB
local ME, BOB = "Player-9-ME", "Player-9-BOB"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
db.loot = nil
Loot.Reset()

local EPIC = "|cffa335ee|Hitem:19019:0|h[Thunderfury]|h|r"
local NOW = time()
Loot.Record("Bob receives loot: " .. EPIC .. ".", NOW - 3600)
Loot.WishAdd(19019, NOW - 100)

ns.Window.OpenTab("loot")
check(db.ui.tab == "loot", "the window opens on the loot tab")
check(V.GetState().mode == "history", "the tab starts on the history")
check(#V.GetState().list == 1, "the history lists the drop")
check(V.Summary():find("1 drop", 1, true), "the summary counts drops")
V.SetSearch("nobody")
check(#V.GetState().list == 0, "the history is searchable")
V.SetSearch("")
V.SetMode("wishlist")
check(#V.GetState().list == 1, "the wishlist lists wished items")
local row = V.GetState().list[1]
local items = V.RowMenu(row)
check(
	items[1] and items[1].text:find("Remove", 1, true),
	"my wish can be removed"
)
items[1].onClick()
check(#Loot.Wishes() == 0, "removing takes it off my list")
V.SetMode("history")
items = V.RowMenu(V.GetState().list[1])
check(
	items[1] and items[1].text:find("wishlist", 1, true),
	"a drop can be wished for"
)
items[1].onClick()
check(#Loot.Wishes() == 1, "it is added to my list")

-- the form
local F = ns.BankForm
F.Open("wish")
F.SetFields("|Hitem:2589:0|h[Cloth]|h", "")
check(F.Submit(), "the wish form adds an item")
check(#Loot.Wishes() == 2, "the item is on my list")
F.Open("wish")
F.SetFields("junk", "")
local made, why = F.Submit()
check(not made and why:find("item", 1, true), "a bad item says what to enter")

ns.Commands.Run("loot")
check(db.ui.tab == "loot", "/gl loot opens the tab")
db.ui.tab = "roster"
-- raid nights: a header per night, and a filter to view one night
local DAY = 86400
Loot.Record("Bob receives loot: " .. EPIC .. ".", NOW - 3 * DAY)
V.SetMode("history")
V.SetSearch("")
V.SetNight(nil)
local function headers()
	local n = 0
	for _, r in ipairs(V.GetState().display) do
		if r.header then
			n = n + 1
		end
	end
	return n
end
check(#V.GetState().list == 2, "the history holds both drops")
check(#V.GetState().nights == 2, "drops days apart are two raid nights")
check(headers() == 2, "each raid night has a header")
local top = V.GetState().display[1]
check(
	top.header and top.count == 1 and top.label ~= "",
	"a header names its night and counts its drops"
)
check(not V.GetState().display[2].header, "the drops follow their header")
V.SetNight(V.GetState().nights[2].oldest)
check(#V.GetState().list == 1, "a raid night filter keeps its drops")
check(V.GetState().list[1].at == NOW - 3 * DAY, "the filter picks that night")
check(headers() == 1, "a filtered history has one header")
V.SetNight(nil)
check(#V.GetState().list == 2, "all raid nights shows every drop")
V.SetMode("wishlist")
check(headers() == 0, "the wishlist has no night headers")
V.SetMode("history")
UnitGUID = realGUID
db.members[ME], db.members[BOB] = nil, nil
db.loot = nil
Loot.Reset()
