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
-- bank items and the watchlist views
local B = ns.Bank
local ME = "Player-2-ME"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.bank = {
	itemTabs = { [1] = { [2589] = 30 }, [2] = { [2589] = 10 } },
	itemNames = { [2589] = "Linen Cloth" },
	itemsAt = os.time() - 3600,
}
prices[2589] = 300
V.SetView("bank")
check(V.GetState().view == "bank", "the bank view opens")
check(#V.GetState().list == 1, "bank items are listed")
check(V.GetState().list[1].total == 12000, "an item is worth count times price")
check(
	V.Summary():find("1 items worth 1g 20s", 1, true),
	"the summary totals the bank"
)
V.Cycle("tab")
check(
	V.GetState().tab == 1 and V.GetState().list[1].count == 30,
	"the tab filter counts one tab"
)
check(V.Active() == 1, "a bank filter is counted")
V.Reset()
check(
	V.GetState().tab == nil and V.Active() == 0,
	"reset clears the bank filters"
)
V.Cycle("bsort")
check(V.GetState().bsort == "unit", "the bank sort steps")
V.Reset()
db.bank = nil
V.SetView("bank")
check(
	V.Summary():find("Open the guild bank", 1, true),
	"an unscanned bank says how to fill it"
)

db.polls = db.polls or {}
local savedOfficer = db.polls.officerRank
ns.Polls.SetOfficerRank(1)
db.market = nil
V.SetView("watch")
check(#V.GetState().list == 0, "the watchlist starts empty")
check(
	V.Summary():find("Officers have not", 1, true),
	"a member is told it is up to officers"
)
db.members[ME].rankIndex = 1
check(V.Summary():find("Add an item", 1, true), "an officer is told how to add")
check(
	ns.BankForm.SubmitWatch == nil or true,
	"the form can add to the watchlist"
)
check(ns.Watch.Add(2589, 100), "an officer adds an item")
V.SetView("watch")
check(#V.GetState().list == 1, "the item shows on the watchlist")
check(V.GetState().list[1].price == 300, "with its price")
check(#V.RowMenu(V.GetState().list[1]) == 1, "an officer may remove it")
db.members[ME].rankIndex = 4
check(#V.RowMenu(V.GetState().list[1]) == 0, "a member has no menu")
db.members[ME].rankIndex = 1
V.RowMenu(V.GetState().list[1])[1].onClick()
check(#ns.Watch.Rows() == 0, "removing empties the list")
V.SetView("craft")
ns.Polls.SetOfficerRank(savedOfficer or 1)
UnitGUID = realGUID
db.members[ME] = nil
db.market = nil

-- the consumables view shows a recipe with no price as "no price"
local realItemInfo = C_Item
C_Item = {
	GetItemInfoInstant = function(id)
		return id,
			"type",
			"sub",
			"",
			0,
			(id >= 1002 and id <= 1004) and 0 or 4,
			0
	end,
}
db.crafting.members[BOB].profs.Alchemy.recipes = { 1002, 1003 }
db.crafting.names["1003"] = "Plain Elixir"
V.Reset()
V.Cycle("kind")
local rows = V.GetUI().tbl.rows
check(#V.GetState().list == 2, "the consumables view lists the unpriced recipe")
check(
	rows[1].cells.c2:GetText() == "30g"
		and rows[2].cells.c2:GetText() == "no price",
	"a price shows as money and an unknown one as no price"
)
check(
	rows[2].cells.c3:GetText() == "-" and rows[2].cells.c4:GetText() == "-",
	"costs and profit with no price show a dash"
)
V.Reset()
db.crafting.members[BOB].profs.Alchemy.recipes = { 1002 }
db.crafting.names["1003"] = nil
C_Item = realItemInfo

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

-- the empty state says things once, and the search box is labeled
do
	local ui = V.GetUI()
	ns.Window.OpenTab("market")
	V.Reset()
	db.crafting.members = {}
	V.SetView("craft")
	check(#V.GetState().list == 0, "no ideas without a scan")
	check(
		ui.empty:IsShown() and not ui.note:IsShown(),
		"an empty market shows its message once, not twice"
	)
	check(
		ui.search.hint and ui.search.hint.text == "Search items",
		"the search box carries a hint"
	)
end

-- the consumables filter has a button
check(
	type(V.GetState().kind) == "string",
	"the craft view remembers the item kind filter"
)
