-- RunPermissionTests
local ns, check, frames, Frame = ...

function RunPermissionTests()
	local Pm = ns.Permissions
	local P = ns.Polls
	local db = GuildLedgerDB
	local savedMembers = db.members
	db.members = {
		GM = { name = "Boss One", rankIndex = 0 },
		OFF = { name = "Offi Cer", rankIndex = 1 },
		M1 = { name = "Mem One", rankIndex = 3 },
	}
	db.polls.officerRank = 1
	local me = "M1"
	UnitGUID = function()
		return me
	end
	check(Pm.Enabled() == true, "hiding by rank starts on")
	check(not Pm.Can("tabRoles"), "members do not get the Roles tab")
	check(not Pm.Can("tabRaids"), "members do not get the Raids tab")
	check(not Pm.Can("tabRecruits"), "members do not get the Recruits tab")
	check(
		not Pm.Can("blocklist"),
		"members cannot reach the do-not-invite list"
	)
	check(not Pm.Can("createEvent"), "members cannot create events")
	check(not Pm.Can("startRaid"), "members cannot start raids")
	check(Pm.Can("noSuchFeature"), "unknown features stay open")
	me = "OFF"
	check(
		Pm.Can("tabRoles") and Pm.Can("createEvent"),
		"officers get everything"
	)
	me = "GM"
	check(Pm.Can("startRaid"), "guild master gets everything")
	me = "NOBODY"
	check(Pm.Can("tabRaids"), "unknown rank stays visible")
	me = "M1"
	P.SetOfficerRank(3)
	check(Pm.Can("tabRoles"), "lowering the officer rank opens features")
	P.SetOfficerRank(1)
	local hadCal = C_Calendar.CanAddEvent
	me = "OFF"
	C_Calendar.CanAddEvent = function()
		return false
	end
	check(not Pm.Can("createEvent"), "the game's own check can deny")
	check(Pm.Can("tabRoles"), "the game check only affects its feature")
	C_Calendar.CanAddEvent = function()
		return true
	end
	check(Pm.Can("createEvent"), "the game's check can allow")
	C_Calendar.CanAddEvent = hadCal
	me = "M1"
	Pm.SetEnabled(false)
	check(Pm.Can("tabRoles"), "switching it off shows everything")
	SlashCmdList["GUILDLEDGER"]("perms")
	check(Pm.Enabled() == true, "/gl perms turns it back on")

	-- the window follows
	ns.Window.Toggle()
	check(GuildLedgerWindow.shown == true, "window opens for a member")
	ns.Window.Refresh()
	local function tabShown(label)
		for _, f in ipairs(frames) do
			if f.text == label and f.scripts.OnClick then
				return f.shown
			end
		end
	end
	check(tabShown("Roster") == true, "members see the Roster tab")
	check(tabShown("Roles") == false, "members do not see the Roles tab")
	ns.Window.Toggle()
	me = "OFF"
	ns.Window.Toggle()
	check(tabShown("Roles") == true, "officers see the Roles tab")
	ns.Window.Toggle()
	db.members = savedMembers
end
RunPermissionTests()
