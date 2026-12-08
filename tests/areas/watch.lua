-- The market watchlist: officers choose items, everyone sees their prices.
local ns, check = ...

local W = ns.Watch
local Comm = ns.Comm
local db = GuildLedgerDB
local ME, OFF, BOB = "Player-7-ME", "Player-7-OFF", "Player-7-BOB"
local realGUID = UnitGUID
local who = ME
UnitGUID = function()
	return who
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[OFF] = { name = "Olga", rank = "Officer", rankIndex = 1 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
local savedOfficer = db.polls and db.polls.officerRank
ns.Polls.SetOfficerRank(1)
db.market = nil
W.Reset()

local ch = ns.Craft.Channel()
local sent = {}
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
local function flush()
	for _ = 1, 30 do
		ch.Pump()
	end
end
flush()
sent = {}

check(not W.Add(2589, 100), "a member cannot add to the watchlist")
who = OFF
check(not W.Add(0, 100), "an item id must be positive")
check(not W.Add("junk", 100), "an item id must be a number")
check(W.Add(2589, 100), "an officer adds an item")
check(W.Add("|Hitem:7910:0|h[Star Ruby]|h", 101), "an item link is accepted")
flush()
check(#sent == 2 and sent[1]:sub(1, 2) == "W~", "additions are shared")
check(#W.Rows() == 2, "both items are listed")

-- prices and trend
local realAuc = Auctionator
local prices = { [2589] = 200 }
Auctionator = {
	API = {
		v1 = {
			GetAuctionPriceByItemID = function(_, id)
				return prices[id]
			end,
		},
	},
}
local function row(id)
	for _, r in ipairs(W.Rows()) do
		if r.key == id then
			return r
		end
	end
end
check(row(2589).price == 200, "a row shows the auction price")
check(row(7910).price == nil, "an unpriced item has no price")
prices[2589] = 260
check(row(2589).trend == 60, "a changed price shows the move")
Auctionator = realAuc

-- removal
who = ME
check(not W.Remove(2589, 200), "a member cannot remove")
who = OFF
check(W.Remove(2589, 200), "an officer removes an item")
check(#W.Rows() == 1 and W.Rows()[1].key == 7910, "a removed item is gone")

-- incoming
local function msg(id, stamp, removed, sender, by)
	ch.Handle(Comm.Pack("W", id, by or OFF, stamp, removed), sender, stamp)
end
msg(1234, 300, 0, "Olga")
check(row(1234), "an officer's item arrives")
msg(4321, 301, 0, "Bob", BOB)
check(row(4321) == nil, "a member's item is ignored")
msg(1234, 250, 1, "Olga")
check(row(1234), "an older removal is ignored")
msg(1234, 310, 1, "Olga")
check(row(1234) == nil, "a newer removal wins")
msg(1234, 305, 0, "Olga")
check(row(1234) == nil, "a removal is not undone by an older add")
msg(5555, os.time() + 10000, 0, "Olga")
check(row(5555) == nil, "a future-dated record is dropped")

-- the list is capped
for i = 1, 120 do
	W.Add(100000 + i, 400 + i)
end
local n = #W.Rows()
check(n <= 100, "the watchlist is capped at 100")

-- pruning and resending
W.Prune(400 + 31 * 86400)
check(db.market.watch["2589"] == nil, "old removals are pruned")
flush()
sent = {}
W.Announce()
flush()
check(#sent > 0 and sent[1]:sub(1, 2) == "W~", "my active items are resent")

ns.Polls.SetOfficerRank(savedOfficer or 1)
UnitGUID = realGUID
db.members[ME], db.members[OFF], db.members[BOB] = nil, nil, nil
db.market = nil
W.Reset()
