-- Guild bank: balance, logs, contributions, and sharing the balance.
local ns, check = ...

local B = ns.Bank
local Comm = ns.Comm
local db = GuildLedgerDB
local ME, OFF, BOB = "Player-5-ME", "Player-5-OFF", "Player-5-BOB"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[OFF] = { name = "Olga", rank = "Officer", rankIndex = 1 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
local savedOfficer = db.polls and db.polls.officerRank
ns.Polls.SetOfficerRank(1)
db.bank = nil
B.Reset()

local unpack = table.unpack or unpack
local NOW = 1700000000
local DAY = 86400

-- the game's calls
local money = 125000
local saved = {
	GetGuildBankMoney = GetGuildBankMoney,
	GetNumGuildBankTabs = GetNumGuildBankTabs,
	GetGuildBankTabInfo = GetGuildBankTabInfo,
	GetNumGuildBankMoneyTransactions = GetNumGuildBankMoneyTransactions,
	GetGuildBankMoneyTransaction = GetGuildBankMoneyTransaction,
	GetNumGuildBankTransactions = GetNumGuildBankTransactions,
	GetGuildBankTransaction = GetGuildBankTransaction,
}
GetGuildBankMoney = function()
	return money
end
GetNumGuildBankTabs = function()
	return 2
end
GetGuildBankTabInfo = function(i)
	return i == 1 and "Mats" or "Consumables", "icon", true
end
local moneyLog = {
	{ "deposit", "Alice", 50000, 0, 0, 1, 2 },
	{ "withdraw", "Bob", 2000, 0, 0, 0, 5 },
	{ "deposit", "Alice", 50000, 0, 0, 1, 2 },
	{ "repair", "Bob", 700, 0, 0, 0, 1 },
}
GetNumGuildBankMoneyTransactions = function()
	return #moneyLog
end
GetGuildBankMoneyTransaction = function(i)
	return unpack(moneyLog[i])
end
local itemLog = {
	[1] = {
		{
			"deposit",
			"Alice",
			"|Hitem:2589:0|h[Linen Cloth]|h",
			20,
			1,
			0,
			0,
			0,
			1,
			3,
		},
	},
	[2] = {},
}
GetNumGuildBankTransactions = function(tab)
	return #itemLog[tab]
end
GetGuildBankTransaction = function(tab, i)
	return unpack(itemLog[tab][i])
end

-- balance
B.Capture(NOW - 8 * DAY)
check(db.bank.money == 125000, "the balance is stored")
check(
	db.bank.tabs[1].name == "Mats" and #db.bank.tabs == 2,
	"tab names are stored"
)
money = 175000
B.Capture(NOW)
check(B.Balance() == 175000, "the newest balance is kept")
check(
	B.NetChange(7, NOW) == 50000,
	"net change compares with the oldest snapshot in range"
)
check(B.NetChange(1, NOW) == nil, "no snapshot in range, no change shown")
check(
	B.Balance() == 175000 and B.BalanceAt() == NOW,
	"the balance remembers when it was seen"
)

-- logs
local added = B.CaptureLogs(NOW)
check(added == 5, "every log line is captured (4 money, 1 item)")
check(B.CaptureLogs(NOW) == 0, "capturing again adds nothing")
check(
	B.CaptureLogs(NOW + 600) == 0,
	"a later capture of the same lines adds nothing"
)
local rows = B.LogRows("")
check(#rows == 5, "the log lists every line")
check(rows[1].at >= rows[#rows].at, "newest first")
local two = 0
for _, r in ipairs(rows) do
	if r.name == "Alice" and r.kind == "deposit" and r.amount == 50000 then
		two = two + 1
	end
end
check(two == 2, "two identical deposits stay two lines")
check(#B.LogRows("bob") == 2, "the log filters by member")
check(
	B.LogRows("linen")[1].text:find("Linen Cloth", 1, true),
	"item lines name the item"
)
local top = B.Contributors()
check(
	top[1].name == "Alice" and top[1].deposited == 100000,
	"contributors are ranked by gold deposited"
)
check(
	top[2].name == "Bob" and top[2].withdrawn == 2700,
	"withdrawals and repairs are counted"
)

-- sharing the balance
local sent = {}
local ch = ns.Craft.Channel()
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
local function drain()
	for _ = 1, 20 do
		ch.Pump()
	end
end
drain()
sent = {}
B.Announce()
drain()
check(
	#sent == 1 and sent[1]:sub(1, 2) == "M~",
	"a balance I saw myself is shared"
)
db.bank.money, db.bank.moneyAt, db.bank.seenBy = 1, 1, nil
B.Reset()
ch.Handle(Comm.Pack("M", 90000, NOW), "Bob", NOW)
check(db.bank.money == 1, "a balance from a non-officer is ignored")
ch.Handle(Comm.Pack("M", 90000, NOW), "Olga", NOW)
check(
	db.bank.money == 90000 and db.bank.moneyAt == NOW,
	"an officer's balance is accepted"
)
ch.Handle(Comm.Pack("M", 10, NOW - 50), "Olga", NOW)
check(db.bank.money == 90000, "an older balance is ignored")
sent = {}
B.Announce()
drain()
check(#sent == 0, "a balance I only heard about is not repeated")

for name, fn in pairs(saved) do
	_G[name] = fn
end
ns.Polls.SetOfficerRank(savedOfficer or 1)
UnitGUID = realGUID
db.members[ME], db.members[OFF], db.members[BOB] = nil, nil, nil
db.bank = nil
