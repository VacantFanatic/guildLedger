-- Changing a member's rank: the rules, the game calls and the profile buttons.
local ns, check = ...

local R = ns.Roster
local PV = ns.ProfileView
local db = GuildLedgerDB

-- the rules (rank 0 is the guild master; a bigger number is a lower rank)
local function change(target, mine, max, direction)
	return R.RankChange(target, mine, max, direction)
end
check(change(3, 1, 4, "promote") == 2, "promoting moves one rank up")
check(change(3, 1, 4, "demote") == 4, "demoting moves one rank down")
local new, why = change(3, 2, 4, "promote")
check(
	new == nil and why:find("below yours", 1, true),
	"not above your own rank"
)
new, why = change(1, 1, 4, "demote")
check(new == nil and why ~= nil, "you cannot change someone at your rank")
new, why = change(0, 1, 4, "demote")
check(new == nil and why ~= nil, "nobody above you can be changed")
new, why = change(4, 1, 4, "demote")
check(
	new == nil and why:find("lowest", 1, true),
	"the lowest rank cannot go lower"
)
new, why = change(1, 0, 4, "promote")
check(new == nil and why ~= nil, "nobody is promoted to guild master")
check(change(2, 0, 4, "promote") == 1, "the guild master can promote to rank 1")
check(
	change(3, nil, 4, "promote") == 2,
	"an unknown own rank is left to the game"
)

-- the game calls
local sent = {}
GuildPromote = function(name)
	sent[#sent + 1] = "promote " .. name
end
GuildDemote = function(name)
	sent[#sent + 1] = "demote " .. name
end
CanGuildPromote = function()
	return true
end
CanGuildDemote = function()
	return false
end
local ok, err = R.ChangeRank("Great Mog", "promote")
check(ok == true and sent[1] == "promote Great Mog", "promote calls the game")
ok, err = R.ChangeRank("Great Mog", "demote")
check(
	ok == false and err:find("does not allow", 1, true) and #sent == 1,
	"the game's own permission can deny"
)
CanGuildDemote = function()
	return true
end
GuildDemote = nil
ok, err = R.ChangeRank("Great Mog", "demote")
check(
	ok == false and err:find("not available", 1, true),
	"a missing call is reported"
)
GuildDemote = function(name)
	sent[#sent + 1] = "demote " .. name
end

-- the profile buttons
db.members = {
	ME = { name = "Boss One", rankIndex = 1, rank = "Officer" },
	P1 = {
		name = "Great Mog",
		rankIndex = 3,
		rank = "Member",
		classFile = "DRUID",
	},
	P2 = { name = "Other Boss", rankIndex = 0, rank = "Guild Master" },
}
UnitGUID = function()
	return "ME"
end
GuildControlGetNumRanks = function()
	return 5
end
GuildControlGetRankName = function(i)
	return ({ "Guild Master", "Officer", "Veteran", "Member", "Initiate" })[i]
end
sent = {}
PV.Open("P1")
local state = PV.RankState()
check(
	state.canPromote
		and state.canDemote
		and state.promoteTo == "Veteran"
		and state.demoteTo == "Initiate",
	"the panel offers the ranks around the member's"
)
PV.ChangeRank("promote")
check(
	#sent == 0 and PV.RankMessage():find("again", 1, true),
	"the first click only asks"
)
check(
	PV.RankMessage():find("Great Mog", 1, true)
		and PV.RankMessage():find("Veteran", 1, true),
	"the confirmation names the member and the new rank"
)
local promoteBtn = PV.RankButtons()
check(
	promoteBtn:GetText():find("Confirm", 1, true)
		and promoteBtn:GetText():find("Veteran", 1, true)
		and promoteBtn.style == "danger",
	"the armed button names the new rank, says confirm and turns red"
)
PV.ChangeRank("promote")
check(
	sent[1] == "promote Great Mog" and PV.RankMessage():find("Veteran", 1, true),
	"the second click promotes and says to which rank"
)
PV.Open("P2")
state = PV.RankState()
check(
	not state.canPromote and not state.canDemote and state.reason ~= nil,
	"a rank above yours cannot be changed"
)
PV.ChangeRank("demote")
check(#sent == 1, "a blocked change sends nothing")
UnitGUID = function()
	return "P1"
end
PV.Open("P1")
check(PV.RankState().canPromote == false, "you cannot change your own rank")
PV.Close()
