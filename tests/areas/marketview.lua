-- The Market tab: filters over the craft-and-sell ideas.
local ns, check = ...

local V = ns.MarketView
local db = GuildLedgerDB
local BOB = "Player-2-BOB"
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
local oldCrafting = db.crafting
db.crafting = {
	members = {
		[BOB] = {
			profs = {
				Blacksmithing = {
					skill = 300,
					max = 300,
					recipes = { 1000, 1001 },
					at = 1,
				},
				Alchemy = { skill = 200, max = 300, recipes = { 1002 }, at = 1 },
			},
		},
	},
	names = {
		["1000"] = "Iron Sword",
		["1001"] = "Iron Helm",
		["1002"] = "Frost Potion",
	},
	mats = {
		["1000"] = { { id = 2000, n = 4 } },
		["1001"] = { { id = 2002, n = 1 } },
		["1002"] = { { id = 2003, n = 1 } },
	},
}
local realAuc = Auctionator
local prices = {
	[1000] = 100000,
	[2000] = 12500,
	[1001] = 40000,
	[2002] = 10000,
	[1002] = 300000,
	[2003] = 200000,
}
Auctionator = {
	API = {
		v1 = {
			GetAuctionPriceByItemID = function(_, id)
				return prices[id]
			end,
		},
	},
}

ns.Window.OpenTab("market")
check(db.ui.tab == "market", "the window opens on the market tab")
check(#V.GetState().list == 3, "the market lists every priced item")
check(V.GetState().list[1].name == "Frost Potion", "best profit first")
check(ns.Commands.Run("market") == nil, "/gl market opens the tab")
check(V.Active() == 0, "no filters are set to begin with")

V.SetProfession("Blacksmithing")
check(#V.GetState().list == 2, "a profession chip narrows the list")
V.SetProfession(nil)
V.SetSearch("potion")
check(#V.GetState().list == 1, "search narrows the list")
V.SetSearch("")

V.Cycle("minProfit")
check(V.GetState().minProfit == 10000, "the profit filter steps up")
check(V.Active() == 1, "a set filter is counted")
check(V.GetState().list[1] ~= nil, "the list is rebuilt")
for _ = 1, 4 do
	V.Cycle("minProfit")
end
check(V.GetState().minProfit == nil, "the filter wraps back to any")
V.Cycle("minProfit")
V.Cycle("minProfit")
V.Cycle("minProfit")
check(V.GetState().minProfit == 200000, "the profit filter reaches 20g")
check(#V.GetState().list == 0, "nothing clears a high bar")
check(
	V.Summary():find("No items match", 1, true),
	"an empty result says to widen the filters"
)
V.Reset()
check(V.Active() == 0 and #V.GetState().list == 3, "reset clears every filter")

V.Cycle("crafter")
check(V.GetState().crafter == "online", "the crafter filter steps")
check(#V.GetState().list == 0, "nobody online, nothing to show")
V.Reset()
V.Cycle("sort")
check(V.GetState().sort == "margin", "the sort steps")
check(V.GetState().list[1].name == "Iron Helm", "the list follows the sort")
V.Reset()
check(V.GetState().sort == "profit", "reset restores the sort")

local row = V.GetState().list[1]
local items = V.RowMenu(row)
check(
	#items == 1 and items[1].text == "Whisper Bob",
	"a row offers a whisper to its crafter"
)
Auctionator = nil
V.Reset()
check(
	V.Summary():find("Auctionator", 1, true),
	"without Auctionator the tab explains"
)

Auctionator = realAuc
db.crafting = oldCrafting
db.members[BOB] = nil
db.ui.tab = "roster"
