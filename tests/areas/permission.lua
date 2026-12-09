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
	check(not Pm.Can("tabRoles"), "members do not get the Role fit tab")
	check(not Pm.Can("tabRaids"), "members do not get the Attendance tab")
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
	-- an event left open in the game makes CanAddEvent say no: close it first
	local eventOpen = true
	local hadClose = C_Calendar.CloseEvent
	C_Calendar.CloseEvent = function()
		eventOpen = false
	end
	C_Calendar.CanAddEvent = function()
		return not eventOpen
	end
	check(
		Pm.Can("createEvent"),
		"a leftover open event does not hide New event"
	)
	-- while the sign-up panel really holds an event, do not close it
	eventOpen = true
	local closedWhileBusy = false
	C_Calendar.CloseEvent = function()
		closedWhileBusy = true
	end
	ns.Schedule.SetBusyForTest(true)
	check(
		Pm.Can("createEvent") and not closedWhileBusy,
		"while an event is in use the check is skipped and nothing is closed"
	)
	ns.Schedule.SetBusyForTest(false)
	C_Calendar.CloseEvent = hadClose
	C_Calendar.CanAddEvent = hadCal
	me = "M1"
	Pm.SetEnabled(false)
	check(Pm.Can("tabRoles"), "switching it off shows everything")
	SlashCmdList["GUILDLEDGER"]("perms")
	check(Pm.Enabled() == true, "/gl perms turns it back on")

	-- the window follows
	db.ui.tab = "roster"
	ns.Window.Toggle()
	check(GuildLedgerWindow.shown == true, "window opens for a member")
	ns.Window.Refresh()
	-- a main button sits on the window; a left menu button on its menu frame
	local function mainButton(label)
		for _, f in ipairs(frames) do
			if
				f.text == label
				and f.scripts.OnClick
				and rawget(f, "parent") == GuildLedgerWindow
			then
				return f
			end
		end
	end
	local function menuButton(label)
		for _, f in ipairs(frames) do
			local parent = rawget(f, "parent")
			if
				f.text == label
				and f.scripts.OnClick
				and parent
				and rawget(parent, "parent") == GuildLedgerWindow
				and parent ~= GuildLedgerWindow
			then
				return f
			end
		end
	end
	local function click(b)
		b.scripts.OnClick(b)
	end
	check(
		mainButton("Guild").shown
			and mainButton("Members").shown
			and mainButton("Events").shown,
		"the three main buttons show"
	)
	check(
		menuButton("Roster").shown == true,
		"members see the Roster tab in the left menu"
	)
	check(menuButton("Alts").shown == true, "the Members menu lists Alts")
	check(
		menuButton("Role fit").shown == false,
		"members do not see the Role fit tab"
	)
	check(
		menuButton("Overview").shown == false,
		"another main button's tabs are not in this menu"
	)
	db.ui.groupTab = nil
	click(mainButton("Guild"))
	check(db.ui.tab == "overview", "a main button opens its first tab")
	check(
		menuButton("Overview").shown == true
			and menuButton("Activity").shown == true
			and menuButton("Log").shown == true
			and menuButton("Roster").shown == false,
		"the left menu follows the main button"
	)
	click(menuButton("Activity"))
	check(
		db.ui.tab == "activity" and ns.ActivityView.panel.shown == true,
		"a menu button opens its tab"
	)
	click(mainButton("Events"))
	check(db.ui.tab == "schedule", "Events opens Schedule first")
	check(
		menuButton("Attendance").shown == false,
		"members do not see the Attendance tab"
	)
	click(menuButton("Polls"))
	click(mainButton("Guild"))
	check(db.ui.tab == "activity", "a main button remembers its last tab")
	click(mainButton("Events"))
	check(db.ui.tab == "polls", "Events remembers Polls")
	check(
		ns.ActivityView.panel.shown == false,
		"only the chosen tab's panel shows"
	)
	db.ui.tab = "roster"
	ns.Window.Toggle()
	me = "OFF"
	ns.Window.Toggle()
	check(menuButton("Role fit").shown == true, "officers see the Role fit tab")
	click(mainButton("Events"))
	check(
		menuButton("Attendance").shown == true,
		"officers see the Attendance tab"
	)
	ns.Window.Toggle()
	db.members = savedMembers
end
RunPermissionTests()
