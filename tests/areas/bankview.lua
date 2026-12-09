-- The Bank and gold tab: overview and log.
local ns, check = ...

local V = ns.BankView
local B = ns.Bank
local db = GuildLedgerDB
local U = ns.Util

check(U.Ago(30) == "just now", "under a minute is just now")
check(U.Ago(5 * 60) == "5 min ago", "minutes")
check(U.Ago(3 * 3600) == "3 h ago", "hours")
check(U.Ago(2 * 86400 + 100) == "2 d ago", "days")

local NOW = time()
db.bank = {
	money = 175000,
	moneyAt = NOW - 7200,
	seenBy = "me",
	tabs = { { name = "Mats" }, { name = "Consumables" } },
	snaps = { [math.floor((NOW - 8 * 86400) / 86400)] = 125000 },
	log = {
		{
			key = "a",
			at = NOW - 3600,
			kind = "deposit",
			name = "Alice",
			amount = 50000,
			money = true,
		},
		{
			key = "b",
			at = NOW - 7200,
			kind = "withdraw",
			name = "Bob",
			amount = 2000,
			money = true,
		},
	},
	logKeys = { a = true, b = true },
}

ns.Window.OpenTab("bank")
check(db.ui.tab == "bank", "the window opens on the bank tab")
check(V.GetState().mode == "overview", "the bank starts on the overview")
check(#V.GetState().list == 2, "the overview lists contributors")
check(V.Summary():find("17g 50s", 1, true), "the summary states the balance")
check(V.Summary():find("2 h ago", 1, true), "the summary says when it was seen")
check(V.Summary():find("+5g", 1, true), "the summary shows the 7 day change")
V.SetMode("log")
check(#V.GetState().list == 2, "the log lists both lines")
V.SetSearch("alice")
check(#V.GetState().list == 1, "the log is searchable")
V.SetSearch("")
db.bank = nil
V.SetMode("overview")
check(
	V.Summary():find("Open the guild bank", 1, true),
	"an empty bank says how to fill it"
)
ns.Commands.Run("bank")
check(db.ui.tab == "bank", "/gl bank opens the tab")
db.ui.tab = "roster"
