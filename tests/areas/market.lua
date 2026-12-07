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
local ideas = M.Ideas({ [BOB] = true })
check(#ideas == 1, "only a recipe with known reagents and a price is listed")
local i = ideas[1]
check(i.name == "Iron Sword", "the idea names the item")
check(i.cost == 50000, "cost adds each reagent price times quantity")
check(i.sell == 100000, "the sale price comes from the auction house")
check(i.profit == 45000, "profit is after the 5% auction cut")
check(i.crafters[1].name == "Bob", "the idea names who can craft it")
check(M.Count() == 1, "the count is of profitable ideas")
check(M.Summary():find("1 item", 1, true), "the summary counts the ideas")

-- the Bank & gold tab shows them
ns.Window.OpenTab("bank")
local V = ns.BankView
V.SetMode("market")
check(#V.GetState().list == 1, "the market view lists the idea")
check(
	V.Summary():find("1 item", 1, true),
	"the market view explains the numbers"
)
local menu
local realMenu = ns.UI.OpenMenu
ns.UI.OpenMenu = function(items)
	menu = items
end
local row = V.GetState().list[1]
check(
	#V.RowMenu(row) == 1 and V.RowMenu(row)[1].text == "Whisper Bob",
	"a row offers a whisper to its crafter"
)
ns.UI.OpenMenu = realMenu
V.SetMode("overview")
db.ui.tab = "roster"

prices[2000] = 30000
check(#M.Ideas() == 1 and M.Count() == 0, "a loss is listed but not counted")
check(M.Ideas()[1].profit < 0, "a loss is negative")
prices[2000] = nil
check(#M.Ideas() == 0, "a missing reagent price hides the idea")

Auctionator = realAuc
db.crafting = oldCrafting
db.members[BOB] = nil
