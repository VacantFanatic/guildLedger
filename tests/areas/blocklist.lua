-- RunBlocklistTests
local ns, check, frames, Frame = ...

function RunBlocklistTests()
	local B = ns.Blocklist
	local V = ns.BlocklistView
	local db = GuildLedgerDB
	local savedMembers, savedAlts = db.members, db.alts
	db.blocklist = { items = {} }
	db.members = {
		MAIN = { name = "Bad Main" },
		ALT = { name = "Bad Alt" },
		OTHER = { name = "Good Guy" },
	}
	db.alts = { ALT = "MAIN" }
	local fired = 0
	B.Subscribe(function()
		fired = fired + 1
	end)
	check(B.Add("  ") == nil, "a name is needed")
	local _, why = B.Add(("x"):rep(41))
	check(why:find("at most 40", 1, true), "name length")
	_, why = B.Add("A", ("r"):rep(101))
	check(why:find("at most 100", 1, true), "reason length")
	local item = B.Add(" Bad Main ", " stole from the bank ", 5)
	check(
		item.name == "Bad Main" and item.reason == "stole from the bank",
		"entry stored trimmed"
	)
	check(fired == 1, "listeners notified")
	local dup, dupWhy = B.Add("BAD MAIN")
	check(
		dup == nil and dupWhy:find("already on the list", 1, true),
		"duplicates refused, case ignored"
	)
	check(B.Find("bad main") ~= nil, "find ignores case")
	check(B.Match("Bad Main") ~= nil, "match by name")
	check(B.Match("Nobody") == nil, "no match for an unlisted name")
	local m, matched = B.Match("Bad Alt", "ALT")
	check(m ~= nil and matched == "Bad Main", "an alt of a listed main matches")
	check(B.Match("Good Guy", "OTHER") == nil, "unlinked members are clear")
	db.blocklist.items["bad alt"] = nil
	local viaAlt = B.Match("Bad Main", "MAIN")
	check(viaAlt ~= nil, "the main matches itself")
	check(
		B.Describe(item, "Bad Main", "Bad Alt")
			== "On your do-not-invite list (linked to Bad Main): stole from the bank",
		"description for a linked character"
	)
	check(
		B.Describe({ reason = "" }, "X", "X") == "On your do-not-invite list",
		"description without a reason"
	)
	B.Add("Zed")
	local list = B.List()
	check(#list == 2 and list[1].name == "Bad Main", "list sorted A to Z")

	-- join warning and log line
	db.log = { entries = {}, seq = 0, seen = 0 }
	ns.Changelog.Add("joined", "ALT", "Bad Alt", nil, nil, 100)
	check(#db.log.entries == 1, "the join is still logged")

	-- the panel
	local panel = V
	V.Open("Typed Name")
	check(GuildLedgerBlocklist.shown == true, "panel opens")
	check(B.Remove("zed") and not B.Remove("zed"), "remove once")
	local it = B.Add("Row Test", "r")
	V.Remove(it)
	check(B.Find("Row Test") ~= nil, "first remove click only asks")
	V.Remove(it)
	check(B.Find("Row Test") == nil, "second click removes")
	check(panel.GetState().message == "", "no message after a clean remove")
	GuildLedgerBlocklist:Hide()

	-- recruits warn first
	local RV = ns.RecruitsView
	db.recruits = { items = {}, seq = 0 }
	RV.Build(CreateFrame("Frame"))
	RV.OpenForm(nil)
	local f = GuildLedgerRecruit
	check(f ~= nil, "recruit form exists")
	GuildLedgerBlocklist:Hide()
	db.members, db.alts = savedMembers, savedAlts
end
RunBlocklistTests()
