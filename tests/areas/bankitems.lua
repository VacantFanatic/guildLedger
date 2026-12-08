-- Items in the guild bank, and which are worth selling.
local ns, check = ...

local B = ns.Bank
local M = ns.Market
local db = GuildLedgerDB
db.bank = nil
B.Reset()

local saved = {
	GetNumGuildBankTabs = GetNumGuildBankTabs,
	GetGuildBankItemLink = GetGuildBankItemLink,
	GetGuildBankItemInfo = GetGuildBankItemInfo,
	QueryGuildBankTab = QueryGuildBankTab,
	Auctionator = Auctionator,
}
local slots = {
	[1] = {
		[1] = { "|Hitem:2589:0|h[Linen Cloth]|h", 20 },
		[2] = { "|Hitem:2589:0|h[Linen Cloth]|h", 15 },
		[5] = { "|Hitem:7910:0|h[Star Ruby]|h", 2 },
	},
	[2] = { [1] = { "|Hitem:2589:0|h[Linen Cloth]|h", 5 } },
}
local queried = {}
GetNumGuildBankTabs = function()
	return 2
end
QueryGuildBankTab = function(tab)
	queried[#queried + 1] = tab
end
GetGuildBankItemLink = function(tab, slot)
	local s = slots[tab] and slots[tab][slot]
	return s and s[1]
end
GetGuildBankItemInfo = function(tab, slot)
	local s = slots[tab] and slots[tab][slot]
	return nil, s and s[2]
end

check(B.CaptureItems(100) == 4, "every filled slot is read")
check(#queried == 2, "each tab is asked for")
local totals = B.ItemTotals()
check(totals[2589].n == 40, "stacks are summed across slots and tabs")
check(
	totals[2589].tabs[1] == 35 and totals[2589].tabs[2] == 5,
	"the tabs are kept"
)
check(totals[7910].name == "Star Ruby", "the name comes from the link")
check(B.ItemsAt() == 100, "the capture time is kept")

-- a tab that has not loaded keeps what we knew
slots[1] = {}
B.CaptureItems(200)
check(B.ItemTotals()[2589].tabs[1] == 35, "an unloaded tab keeps its old items")
slots[2] = { [1] = { "|Hitem:2589:0|h[Linen Cloth]|h", 1 } }
B.CaptureItems(300)
check(B.ItemTotals()[2589].tabs[2] == 1, "a loaded tab is replaced")
slots[1] = {
	[1] = { "|Hitem:2589:0|h[Linen Cloth]|h", 35 },
	[5] = { "|Hitem:7910:0|h[Star Ruby]|h", 2 },
}
B.CaptureItems(400)

-- prices
Auctionator = nil
check(#M.BankItems() == 0, "no prices, no bank items")
local prices = { [2589] = 200, [7910] = 150000 }
Auctionator = {
	API = {
		v1 = {
			GetAuctionPriceByItemID = function(_, id)
				return prices[id]
			end,
		},
	},
}
local rows = M.BankItems()
check(#rows == 2, "priced bank items are listed")
check(
	rows[1].name == "Star Ruby" and rows[1].total == 300000,
	"best total first"
)
check(
	rows[2].total == 36 * 200 and rows[2].count == 36,
	"count times unit price"
)
check(rows[1].unit == 150000, "the unit price is shown")
check(#M.BankItems({ minTotal = 100000 }) == 1, "filter by minimum total value")
check(#M.BankItems({ tab = 2 }) == 1, "filter by tab")
check(
	M.BankItems({ tab = 2 })[1].count == 1,
	"a tab filter counts that tab only"
)
check(M.BankItems({ search = "ruby" })[1].name == "Star Ruby", "filter by name")
check(M.BankItems({ sort = "count" })[1].name == "Linen Cloth", "sort by count")
check(
	M.BankItems({ sort = "unit" })[1].name == "Star Ruby",
	"sort by unit price"
)
prices[7910] = nil
check(#M.BankItems() == 1, "an unpriced item is left out")

-- a client without GetGuildBankItemInfo still reads the links (one each)
GetGuildBankItemInfo = nil
db.bank.itemTabs = nil
check(
	B.CaptureItems(500) > 0 and next(B.ItemTotals()) ~= nil,
	"the scan works without a stack count call"
)

GetNumGuildBankTabs = saved.GetNumGuildBankTabs
GetGuildBankItemLink = saved.GetGuildBankItemLink
GetGuildBankItemInfo = saved.GetGuildBankItemInfo
QueryGuildBankTab = saved.QueryGuildBankTab
Auctionator = saved.Auctionator
db.bank = nil
B.Reset()
