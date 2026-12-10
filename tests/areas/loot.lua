-- Loot history (what dropped and who got it) and member wishlists.
local ns, check = ...

local Loot = ns.Loot
local Comm = ns.Comm
local db = GuildLedgerDB
local ME, BOB, OLGA = "Player-8-ME", "Player-8-BOB", "Player-8-OLGA"
local realGUID = UnitGUID
local who = ME
UnitGUID = function()
	return who
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
db.members[OLGA] = { name = "Olga", rank = "Officer", rankIndex = 1 }
db.loot = nil
Loot.Reset()

local function link(id, name, colour)
	return "|c"
		.. (colour or "ffa335ee")
		.. "|Hitem:"
		.. id
		.. ":0|h["
		.. name
		.. "]|h|r"
end
local EPIC = link(19019, "Thunderfury")
local RARE = link(2589, "Cloth", "ff0070dd")
local GREEN = link(7910, "Ruby", "ff1eff00")

-- reading the chat line
local name, got, count, mine = Loot.Parse("Bob receives loot: " .. EPIC .. ".")
check(name == "Bob" and got == EPIC and count == 1, "another player's drop")
check(mine == false, "it is not mine")
name, got, count, mine = Loot.Parse("You receive loot: " .. RARE .. "x3.")
check(got == RARE and count == 3 and mine == true, "my own stack of three")
check(
	Loot.Parse("You receive item: " .. EPIC .. ".") == nil,
	"trades are not loot"
)
check(Loot.Parse("nonsense") == nil, "other chat is ignored")
check(
	Loot.Quality(EPIC) == 4 and Loot.Quality(RARE) == 3,
	"quality from colour"
)
check(Loot.Quality(GREEN) == 2, "uncommon is 2")
check(Loot.Quality("[plain]") == nil, "no colour, no quality")

-- recording
local e = Loot.Record("Bob receives loot: " .. EPIC .. ".", 1000)
check(
	e and e.who == BOB and e.itemID == 19019 and e.quality == 4 and e.at == 1000,
	"a guildmate's epic is recorded"
)
check(
	Loot.Record("Bob receives loot: " .. GREEN .. ".", 1001) == nil,
	"below the minimum quality is skipped"
)
check(
	Loot.Record("Stranger receives loot: " .. EPIC .. ".", 1002) == nil,
	"someone outside the guild is skipped"
)
e = Loot.Record("You receive loot: " .. RARE .. "x2.", 1003)
check(e and e.who == ME and e.count == 2, "my own drop is recorded")
check(
	Loot.Record("Bob receives loot: " .. EPIC .. ".", 1004) == nil,
	"the same drop seen again within a minute is one entry"
)
check(
	Loot.Record("Bob receives loot: " .. EPIC .. ".", 1100) ~= nil,
	"a later drop of the same item is a new entry"
)
Loot.SetMinQuality(2)
check(
	Loot.Record("Bob receives loot: " .. GREEN .. ".", 1200) ~= nil,
	"lowering the minimum records more"
)
check(not Loot.SetMinQuality(9), "an odd minimum is refused")
Loot.SetMinQuality(3)

-- the setting
check(Loot.QualityLabel(3) == "Rare or better", "a quality has a label")
check(Loot.QualityLabel(4) == "Epic or better", "epic")
check(Loot.QualityLabel(2) == "Uncommon or better", "uncommon")
check(Loot.CycleMinQuality() and Loot.MinQuality() == 4, "cycling goes up")
check(
	Loot.CycleMinQuality() and Loot.MinQuality() == 2,
	"and wraps to uncommon"
)
check(Loot.CycleMinQuality() and Loot.MinQuality() == 3, "then back to rare")
ns.SettingsView.Open()
check(
	type(ns.SettingsView.GetUI().steppers.lootQuality) == "table",
	"settings has a loot quality stepper"
)

-- listing
local rows = Loot.Rows("", 1300)
check(#rows == 4, "four entries are kept")
check(rows[1].at >= rows[#rows].at, "newest first")
check(rows[1].whoName == "Bob", "rows carry the member's name")
check(#Loot.Rows("bob", 1300) == 3, "filter by member")
check(#Loot.Rows("thunder", 1300) == 2, "filter by item")

-- wishlists
check(Loot.WishAdd(19019, 2000), "I can wish for an item")
check(Loot.WishAdd(link(19019, "Thunderfury"), 2001), "adding it again is fine")
check(#Loot.Wishes() == 1, "the list holds it once")
check(not Loot.WishAdd("junk", 2002), "a wish needs an item")
for i = 1, 25 do
	Loot.WishAdd(100 + i, 2010 + i)
end
check(#Loot.Wishes() == 20, "a list holds 20 items")
check(Loot.WishRemove(19019, 2100), "a wish can be removed")
check(#Loot.Wishes() == 19, "and is gone")
Loot.WishAdd(19019, 2200)

local ch = ns.Craft.Channel()
local sent = {}
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
for _ = 1, 400 do
	ch.Pump()
end
sent = {}
Loot.WishRemove(119, 2290)
Loot.WishAdd(2589, 2300)
for _ = 1, 400 do
	ch.Pump()
end
check(#sent >= 1 and sent[#sent]:sub(1, 2) == "L~", "my list is shared")

-- incoming lists
local function wishMsg(stamp, ids, sender)
	ch.Handle(Comm.Pack("L", stamp, table.concat(ids, ",")), sender, stamp)
end
wishMsg(3000, { 19019, 7910 }, "Bob")
check(Loot.WishersOf(19019)[1] == "Bob", "Bob's list is known")
wishMsg(2999, { 1 }, "Bob")
check(#Loot.WishersOf(7910) == 1, "an older list is ignored")
wishMsg(3001, { 7910 }, "Stranger")
check(#Loot.WishersOf(7910) == 1, "a stranger's list is ignored")
wishMsg(time() + 99999, { 555 }, "Olga")
check(#Loot.WishersOf(555) == 0, "a future-dated list is ignored")
wishMsg(3002, {
	1,
	2,
	3,
	4,
	5,
	6,
	7,
	8,
	9,
	10,
	11,
	12,
	13,
	14,
	15,
	16,
	17,
	18,
	19,
	20,
	21,
	22,
}, "Olga")
check(
	#Loot.WishersOf(21) == 0 and #Loot.WishersOf(20) == 1,
	"lists are cut at 20"
)

-- wanted by, in the history
rows = Loot.Rows("thunder", 3100)
check(
	rows[1].wanted:find("Bob", 1, true) and rows[1].wanted:find("Me", 1, true),
	"a drop shows who wanted it"
)
local wish = Loot.WishRows()
local found
for _, r in ipairs(wish) do
	if r.itemID == 19019 then
		found = r
	end
end
check(found and found.count == 2, "the wish table counts the wanters")

-- prices on the wish table
local realAuc = Auctionator
local aucPrices = { [19019] = 100000 }
Auctionator = {
	API = {
		v1 = {
			GetAuctionPriceByItemID = function(_, id)
				return aucPrices[id]
			end,
		},
	},
}
local function wishRow(id)
	for _, r in ipairs(Loot.WishRows()) do
		if r.itemID == id then
			return r
		end
	end
end
check(wishRow(19019).price == 100000, "a wished item shows its auction price")
check(wishRow(19019).trend == nil, "no earlier price, no change")
check(wishRow(7910).price == nil, "an unpriced item has no price")
aucPrices[19019] = 70000
check(wishRow(19019).trend == -30000, "a new price shows the change")
check(wishRow(19019).cheap, "a drop of 20% or more is flagged")
aucPrices[19019] = 72000
check(wishRow(19019).trend == 2000, "a small rise is not cheap")
check(not wishRow(19019).cheap, "so it is not flagged")
Auctionator = realAuc

-- pruning
Loot.Prune(1300 + 91 * 86400)
check(
	#Loot.Rows("", 1300 + 91 * 86400) == 0,
	"old drops are pruned after 90 days"
)

-- sharing the history with the guild
local realAfter = C_Timer.After
local timers = {}
C_Timer.After = function(_, fn)
	timers[#timers + 1] = fn
end
local function runTimers()
	local list = timers
	timers = {}
	for _, fn in ipairs(list) do
		fn()
	end
end
local function drain()
	for _ = 1, 400 do
		ch.Pump()
	end
end
drain()
sent = {}
local NOW = time()
local SWORD = "|cffa335ee|Hitem:12345:0|h[Big Sword]|h|r"
local AXE = "|cffa335ee|Hitem:12346:0|h[Big Axe]|h|r"
check(
	Loot.Record("Bob receives loot: " .. SWORD .. ".", NOW - 5),
	"a new drop is recorded"
)
runTimers()
drain()
check(
	#sent == 1 and sent[1]:sub(1, 2) == "D~",
	"nobody else reported it, so I share it"
)
sent = {}
local function dropMsg(at, guid, id, quality, count, sender)
	ch.Handle(Comm.Pack("D", at, guid, id, quality, count, "Thing"), sender, at)
end
Loot.Record("Bob receives loot: " .. AXE .. ".", NOW - 3)
dropMsg(NOW - 3, BOB, 12346, 4, 1, "Olga")
runTimers()
drain()
check(#sent == 0, "a drop someone else already reported is not repeated")
check(#Loot.Rows("axe") == 1, "and is still one entry")

dropMsg(NOW - 2, OLGA, 777, 4, 1, "Bob")
check(#Loot.Rows("thing") == 1, "a guildmate's report adds a drop")
runTimers()
drain()
check(#sent == 0, "a drop learned from others is never re-shared")
dropMsg(NOW - 2, OLGA, 778, 4, 1, "Stranger")
check(#Loot.Rows("thing") == 1, "a stranger's report is ignored")
dropMsg(NOW - 2, "Player-0-NOBODY", 779, 4, 1, "Bob")
check(#Loot.Rows("thing") == 1, "a drop for a non-member is ignored")
dropMsg(NOW - 5 * 86400, OLGA, 780, 4, 1, "Bob")
check(#Loot.Rows("thing") == 1, "an old report is ignored")
dropMsg(NOW + 99999, OLGA, 781, 4, 1, "Bob")
check(#Loot.Rows("thing") == 1, "a future report is ignored")
dropMsg(NOW - 2, OLGA, 782, 2, 1, "Bob")
check(#Loot.Rows("thing") == 1, "below my minimum quality is ignored")
C_Timer.After = realAfter

-- raid nights: drops no more than six hours apart are one night
local H = 3600
local function drop(at)
	return { at = at }
end
check(#Loot.Nights({}) == 0, "no drops, no nights")
local nights = Loot.Nights({ drop(8 * H), drop(7 * H), drop(H), drop(0) })
check(
	#nights == 1 and nights[1].count == 4,
	"drops within six hours share a night"
)
check(
	nights[1].newest == 8 * H and nights[1].oldest == 0,
	"a night spans its first and last drop"
)
check(#nights[1].rows == 4, "a night keeps its drops, newest first")
check(
	#Loot.Nights({ drop(6 * H), drop(0) }) == 1,
	"six hours apart is one night"
)
check(
	#Loot.Nights({ drop(7 * H), drop(0) }) == 2,
	"over six hours starts a night"
)
nights = Loot.Nights({ drop(20 * H), drop(8 * H), drop(0) })
check(#nights == 3, "each long gap starts a new night")
check(
	#Loot.Nights({ drop(H), drop(-4 * H) }) == 1,
	"a raid that runs past midnight is one night"
)

UnitGUID = realGUID
db.members[ME], db.members[BOB], db.members[OLGA] = nil, nil, nil
db.loot = nil
Loot.Reset()
