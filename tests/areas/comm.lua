-- The shared guild message channel and the optional Auctionator prices.
local ns, check = ...

local Comm = ns.Comm

-- packing
local text = Comm.Pack("c", "a~b", "100%", "line\nbreak", 7)
local f = Comm.Unpack(text)
check(f[1] == "c" and f[2] == "a~b", "fields survive packing")
check(
	f[3] == "100%" and f[4] == "line\nbreak",
	"% and control characters survive"
)
check(f[5] == "7", "numbers come back as text")
check(
	#Comm.Fit(Comm.Pack("c", string.rep("x", 400))) <= Comm.MAX,
	"long text is cut to fit"
)
check(Comm.Fit("short") == "short", "short text is untouched")

-- channel: kinds go to their handlers, the outbox sends one at a time
local ch = Comm.New("GuildLedgerEcoTest")
local got = {}
ch.On("c", function(fields, sender)
	got[#got + 1] = fields[2] .. "@" .. tostring(sender)
end)
ch.Handle(Comm.Pack("c", "hello"), "Bob")
check(got[1] == "hello@Bob", "a message reaches the handler of its kind")
ch.Handle(Comm.Pack("z", "nobody"), "Bob")
check(#got == 1, "an unknown kind is ignored")
ch.Handle(string.rep("x", 300), "Bob")
check(#got == 1, "an oversized message is ignored")

local sent = {}
ch.transport = function(msg)
	sent[#sent + 1] = msg
	return true
end
ch.Send("one")
ch.Send("two")
ch.Send("two")
check(ch.Pending() == 2, "an identical queued message is not queued twice")
ch.Pump()
check(#sent == 1 and sent[1] == "one", "the pump sends one message")
ch.Pump()
ch.Pump()
check(#sent == 2 and ch.Pending() == 0, "the pump drains the outbox")
ch.transport = function()
	return false, "no guild"
end
ch.Send("three")
ch.Pump()
check(ch.Status():find("no guild", 1, true), "a failed send is reported")
check(ch.Pending() == 0, "a failed message is dropped, not retried forever")

-- Auctionator prices
local P = ns.Prices
Auctionator = nil
check(not P.Available(), "no Auctionator, no prices")
check(P.Auction(100) == nil, "an auction price is nil without Auctionator")
Auctionator = {
	API = {
		v1 = {
			GetAuctionPriceByItemID = function(caller, id)
				check(caller == "GuildLedger", "the caller id is named")
				if id == 999 then
					error("boom")
				end
				return id == 100 and 5000 or nil
			end,
		},
	},
}
check(P.Available(), "Auctionator is detected")
check(P.Auction(100) == 5000, "the auction price comes from Auctionator")
check(P.Auction(101) == nil, "an unknown item has no price")
check(P.Auction(999) == nil, "a failing call is treated as no price")
local realGetItemInfo = GetItemInfo
GetItemInfo = function()
	return "Item", nil, 1, 1, 1, "", "", 1, "", 1, 250
end
check(P.Vendor(100) == 250, "the vendor price is the item's sell price")
GetItemInfo = realGetItemInfo
Auctionator = nil
check(
	P.Money(12345) == "1g 23s 45c",
	"copper is shown as gold, silver and copper"
)
check(P.Money(0) == "0c", "zero is 0c")
check(P.Money(-250) == "-2s 50c", "a loss keeps its sign")

-- the economy probe
local found, lines = ns.Probe.RunV6()
check(type(found.GetItemInfo) == "boolean", "probe v6 reports item calls")
check(type(found.GetGuildBankMoney) == "boolean", "probe v6 reports bank calls")
check(found.Auctionator == false, "probe v6 sees no Auctionator")
check(#lines > 10, "probe v6 lists every call")
check(
	GuildLedgerDB.probe6 and GuildLedgerDB.probe6.found,
	"probe v6 is saved for a report"
)

-- items through C_Item when the old global is gone
local oldGet = GetItemInfo
GetItemInfo = nil
C_Item = {
	GetItemInfo = function()
		return "Item", nil, 1, 1, 1, "", "", 1, "", 1, 321
	end,
}
check(ns.Prices.Vendor(5) == 321, "vendor price falls back to C_Item")
C_Item = nil
check(ns.Prices.Vendor(5) == nil, "no item API means no vendor price")
GetItemInfo = oldGet

-- probe v7 lists the newer profession and item calls
C_TradeSkillUI = {
	GetAllRecipeIDs = function()
		return { 1, 2, 3 }
	end,
	GetRecipeInfo = function() end,
}
C_Item = { GetItemInfo = function() end }
local found7, lines7 = ns.Probe.RunV7()
check(
	found7["C_TradeSkillUI.GetAllRecipeIDs"] == true,
	"probe v7 sees recipe ids"
)
check(
	found7["C_TradeSkillUI.GetRecipeSchematic"] == false,
	"probe v7 sees a missing call"
)
check(found7["C_Item.GetItemInfo"] == true, "probe v7 sees C_Item")
local joined = table.concat(lines7, "\n")
check(joined:find("3 recipe", 1, true), "probe v7 counts the known recipes")
check(GuildLedgerDB.probe7 and GuildLedgerDB.probe7.found, "probe v7 is saved")
C_TradeSkillUI, C_Item = nil, nil
