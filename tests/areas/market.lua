-- The market view: what the guild can craft and sell, from Auctionator.
local ns, check = ...

local M = ns.Market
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
					recipes = { 1000, 1001, -77 },
					at = 1,
				},
			},
		},
	},
	names = { ["1000"] = "Iron Sword", ["1001"] = "Iron Helm" },
	mats = {},
}

-- reading what a recipe needs from the profession window
local realT = C_TradeSkillUI
C_TradeSkillUI = {
	GetRecipeSchematic = function(id)
		if id ~= 5 then
			return nil
		end
		return {
			reagentSlotSchematics = {
				{ quantityRequired = 4, reagents = { { itemID = 2000 } } },
				{ quantityRequired = 2, reagents = { { itemID = 2001 } } },
			},
		}
	end,
}
check(M.ReadMats(5, 1000) == true, "the reagents of a recipe are read")
local mats = db.crafting.mats["1000"]
check(
	mats and #mats == 2 and mats[1].id == 2000 and mats[1].n == 4,
	"reagents are stored with their quantities"
)
check(M.ReadMats(6, 1001) == false, "a recipe with no schematic is skipped")
C_TradeSkillUI = realT

-- without Auctionator nothing can be priced
local realAuc = Auctionator
Auctionator = nil
check(not M.Available(), "the market needs Auctionator")
check(#M.Ideas() == 0, "no ideas without prices")
check(M.Summary():find("Auctionator", 1, true), "the summary says why")

-- with prices
local prices = { [1000] = 100000, [2000] = 10000, [2001] = 5000 }
Auctionator = {
	API = {
		v1 = {
			GetAuctionPriceByItemID = function(_, id)
				return prices[id]
			end,
		},
	},
}
check(M.Available(), "prices are available")
local ideas = M.Ideas()
check(#ideas == 1, "only a recipe with known reagents and a price is listed")
local i = ideas[1]
check(i.name == "Iron Sword", "the idea names the item")
check(i.cost == 50000, "cost adds each reagent price times quantity")
check(i.sell == 100000, "the sale price comes from the auction house")
check(i.profit == 45000, "profit is after the 5% auction cut")
check(i.crafters[1].name == "Bob", "the idea names who can craft it")
check(M.Count() == 1, "the count is of profitable ideas")
check(M.Summary():find("1 item", 1, true), "the summary counts the ideas")

-- filters: a bigger guild
local ME = "Player-2-ME"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
local c = db.crafting
c.members[BOB].profs.Alchemy =
	{ skill = 200, max = 300, recipes = { 1002 }, at = 1 }
c.members[ME] = {
	profs = {
		Blacksmithing = { skill = 100, max = 300, recipes = { 1001 }, at = 1 },
	},
}
c.names["1002"] = "Frost Potion"
c.mats["1001"] = { { id = 2002, n = 1 } }
c.mats["1002"] = { { id = 2003, n = 1 } }
prices[1001], prices[2002] = 40000, 10000
prices[1002], prices[2003] = 300000, 200000
local function names(list)
	local out = {}
	for _, r in ipairs(list) do
		out[#out + 1] = r.name
	end
	return table.concat(out, ",")
end
check(#M.Ideas() == 3, "all three items are priced")
check(
	names(M.Ideas()) == "Frost Potion,Iron Sword,Iron Helm",
	"the default sort is by profit"
)
check(M.Ideas()[3].margin == 280, "margin is profit over cost, in percent")
check(
	names(M.Ideas({ sort = "margin" })) == "Iron Helm,Iron Sword,Frost Potion",
	"sort by margin"
)
check(
	names(M.Ideas({ sort = "sell" })) == "Frost Potion,Iron Sword,Iron Helm",
	"sort by sale price"
)
check(
	names(M.Ideas({ sort = "cost" })) == "Iron Helm,Iron Sword,Frost Potion",
	"sort by cost, cheapest first"
)
check(
	names(M.Ideas({ prof = "Alchemy" })) == "Frost Potion",
	"filter by profession"
)
check(names(M.Ideas({ search = "helm" })) == "Iron Helm", "filter by name")
check(
	names(M.Ideas({ minProfit = 40000 })) == "Frost Potion,Iron Sword",
	"filter by minimum profit"
)
check(
	names(M.Ideas({ minMargin = 100 })) == "Iron Helm",
	"filter by minimum margin"
)
check(
	names(M.Ideas({ maxCost = 50000 })) == "Iron Sword,Iron Helm",
	"filter by maximum cost"
)

-- consumables only (item class 0)
local realItemApi = C_Item
C_Item = {
	GetItemInfoInstant = function(id)
		return id, "type", "sub", "", 0, id == 1002 and 0 or 4, 0
	end,
}
check(
	names(M.Ideas({ kind = "consumable" })) == "Frost Potion",
	"filter to consumables"
)
check(#M.Ideas({ kind = "any" }) == 3, "any kind lists everything")
check(
	ns.Craft.ItemClass(1002) == 0,
	"an item's class is read without the cache"
)
C_Item = nil
check(
	#M.Ideas({ kind = "consumable" }) == 0,
	"with no way to know the class, nothing counts as a consumable"
)
C_Item = realItemApi
check(
	names(M.Ideas({ crafter = "me" })) == "Iron Helm",
	"filter to what I can craft"
)
check(
	#M.Ideas({ crafter = "online" }) == 0,
	"nobody online means nothing for online crafters"
)
check(
	names(M.Ideas({ crafter = "online", online = { [BOB] = true } }))
		== "Frost Potion,Iron Sword,Iron Helm",
	"filter to items an online member can craft"
)
check(
	names(M.Ideas({ prof = "Blacksmithing", minProfit = 40000 }))
		== "Iron Sword",
	"filters combine"
)
check(
	M.Chips()[1].prof == nil
		and M.Chips()[2].prof == "Alchemy"
		and M.Chips()[3].prof == "Blacksmithing",
	"chips are All and each profession"
)
UnitGUID = realGUID
db.members[ME] = nil

prices[2000] = 30000
check(M.Count() == 2, "a loss is listed but not counted")
check(M.Ideas({ sort = "cost" })[2].profit < 0, "a loss is negative")
prices[2000] = nil
check(#M.Ideas() == 2, "a missing reagent price hides the idea")

-- price history: the median smooths out spikes
local P = ns.Prices
local realTime = time
local day = 1000
time = function()
	return day * 86400
end
local function scan(id, price)
	prices[id] = price
	return P.Smoothed(id)
end
db.prices = {}
check(P.Median(9000) == nil, "no history means no median")
scan(9000, 100)
check(P.Smoothed(9000) == 100, "one sample falls back to the latest scan")
day = day + 1
scan(9000, 110)
check(P.Median(9000) == nil, "two samples are not enough for a median")
day = day + 1
scan(9000, 900)
check(P.Median(9000) == 110, "the median ignores a one-day spike")
check(P.Smoothed(9000) == 110, "smoothed uses the median by default")
check(P.Smoothed(9000, "latest") == 900, "latest mode uses the last scan")
day = day + 1
scan(9000, 120)
check(P.Median(9000) == 115, "an even count averages the middle two")
scan(9000, 130)
check(#db.prices[9000] == 4, "a second change the same day replaces the sample")
scan(9000, 130)
check(#db.prices[9000] == 4, "an unchanged price adds nothing")
day = day + 20
scan(9000, 200)
check(#db.prices[9000] == 1, "samples older than two weeks are dropped")
prices[9000] = nil
check(P.Smoothed(9000) == nil, "no scan price means no price")

-- plain reads do not record; login prunes every list
prices[9100] = 500
check(
	P.Auction(9100) == 500 and db.prices[9100] == nil,
	"a plain read records nothing"
)
db.prices = {
	[1] = { { d = day - 20, p = 5 }, { d = day, p = 6 } },
	[2] = { { d = day - 30, p = 5 } },
	[3] = {},
}
P.Prune()
check(
	#db.prices[1] == 1 and db.prices[1][1].p == 6,
	"prune drops stale samples"
)
check(db.prices[2] == nil and db.prices[3] == nil, "prune drops empty lists")

-- the market uses the median unless asked for the latest scan
db.crafting.members[BOB].profs.Blacksmithing.recipes = { 1000 }
db.crafting.members[BOB].profs.Alchemy = nil
prices[1000], prices[2000], prices[2001] = 100000, 10000, 5000
db.prices = {}
M.Ideas()
day = day + 1
prices[1000] = 110000
M.Ideas()
day = day + 1
prices[1000] = 400000
M.Ideas()
check(
	M.Ideas({ priceMode = "latest" })[1].sell == 400000,
	"latest mode prices from the last scan"
)
check(
	M.Ideas()[1].sell == 110000,
	"median mode shrugs off a one-scan spike in profit"
)
check(
	M.Summary("latest"):find("last scan", 1, true)
		and M.Summary():find("median", 1, true),
	"the summary says which price it uses"
)
time = realTime
db.prices = {}

-- the consumables filter also lists recipes with no price yet, last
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
c.members[BOB].profs.Alchemy =
	{ skill = 200, max = 300, recipes = { 1002, 1003, 1004 }, at = 1 }
c.names["1003"] = "Plain Elixir"
c.names["1004"] = "Bare Flask"
c.mats["1003"] = { { id = 2003, n = 1 } }
prices[1003] = nil
prices[1004] = 50000
local cons = M.Ideas({ kind = "consumable" })
check(
	names(cons) == "Frost Potion,Bare Flask,Plain Elixir",
	"unpriced consumables are listed after the priced ones"
)
check(
	cons[2].sell == 50000 and cons[2].cost == nil,
	"a consumable with a price but no known reagents shows its price"
)
check(cons[3].sell == nil, "a consumable with no price has no price")
check(
	names(M.Ideas({ kind = "consumable", sort = "sell" }))
		== "Frost Potion,Bare Flask,Plain Elixir",
	"sorting by price puts unpriced consumables last"
)
check(
	names(M.Ideas({ kind = "consumable", sort = "cost" }))
		== "Frost Potion,Bare Flask,Plain Elixir",
	"sorting by cost puts unknown costs last"
)
check(#M.Ideas() == 3, "other kinds still hide recipes with no price")
check(
	names(M.Ideas({ kind = "consumable", minProfit = 1 })) == "Frost Potion",
	"a profit filter drops unpriced consumables"
)
check(
	names(M.Ideas({ kind = "consumable", maxCost = 1000000 })) == "Frost Potion",
	"a cost filter drops consumables with no known cost"
)
C_Item = realItemInfo
c.members[BOB].profs.Alchemy = nil
c.names["1003"], c.names["1004"] = nil, nil
c.mats["1003"] = nil
prices[1003], prices[1004] = nil, nil

Auctionator = realAuc
db.crafting = oldCrafting
db.members[BOB] = nil
