-- RunNavTests: tab names and order, window shortcuts, profile cross-links.
local ns, check, frames = ...

function RunNavTests()
	local db = GuildLedgerDB
	local Pm = ns.Permissions
	Pm.SetEnabled(false) -- every tab shows
	db.ui.groupTab = nil
	db.ui.tab = "roster"
	ns.Window.Toggle()
	ns.Window.Refresh()
	local win = GuildLedgerWindow

	-- names and order
	local order, byKey = {}, {}
	for i, t in ipairs(ns.Window.Tabs()) do
		order[i] = t.key
		byKey[t.key] = t
	end
	check(byKey.raids.label == "Attendance", "Raids tab is named Attendance")
	check(byKey.roles.label == "Role fit", "Roles tab is named Role fit")
	check(byKey.review.label == "Member review", "Review is Member review")
	local function at(key)
		for i, k in ipairs(order) do
			if k == key then
				return i
			end
		end
	end
	check(
		at("raids") == at("schedule") + 1 and byKey.raids.group == "events",
		"Attendance sits right after Schedule in Events"
	)
	check(byKey.recruits.group == "members", "Recruits stays in Members")

	-- Ctrl+1..4 switch the four groups
	local ctrl = true
	IsControlKeyDown = function()
		return ctrl
	end
	local propagate
	win.SetPropagateKeyboardInput = function(_, v)
		propagate = v
	end
	local function press(key)
		propagate = nil
		win.scripts.OnKeyDown(win, key)
	end
	check(win.scripts.OnKeyDown ~= nil, "the window handles key presses")
	press("3")
	check(
		db.ui.tab == "schedule" and propagate == false,
		"Ctrl+3 opens Events and swallows the key"
	)
	press("4")
	check(byKey[db.ui.tab].group == "economy", "Ctrl+4 opens Economy")
	press("1")
	check(byKey[db.ui.tab].group == "guild", "Ctrl+1 opens Guild")
	press("2")
	check(byKey[db.ui.tab].group == "members", "Ctrl+2 opens Members")
	local before = db.ui.tab
	press("5")
	check(
		db.ui.tab == before and propagate == true,
		"Ctrl+5 does nothing and the key passes on"
	)
	ctrl = false
	press("3")
	check(
		db.ui.tab == before and propagate == true,
		"a bare number is left to the game"
	)

	-- Ctrl+F focuses the search of the open tab
	ctrl = true
	local focused
	local box = rawget(ns.Window.Panel("roster"), "searchBox")
	check(box ~= nil, "the Roster tab registers its search box")
	box.SetFocus = function()
		focused = "roster"
	end
	db.ui.tab = "roster"
	ns.Window.Refresh()
	press("F")
	check(
		focused == "roster" and propagate == false,
		"Ctrl+F focuses the Roster search"
	)
	db.ui.tab = "overview"
	ns.Window.Refresh()
	focused = nil
	press("F")
	check(
		focused == nil and propagate == true,
		"Ctrl+F on a tab without search passes on"
	)
	for _, key in ipairs({ "bank", "crafting", "loot", "market" }) do
		check(
			rawget(ns.Window.Panel(key), "searchBox") ~= nil,
			key .. " registers its search box"
		)
	end

	-- tooltips show the shortcut
	local lines
	local realTip = ns.UI.ShowTooltip
	ns.UI.ShowTooltip = function(_, _, l)
		lines = l
	end
	local function hover(f)
		lines = nil
		f.scripts.OnEnter(f)
		local out = {}
		for _, l in ipairs(lines or {}) do
			out[#out + 1] = l[1]
		end
		return table.concat(out, " ")
	end
	local members
	for _, f in ipairs(frames) do
		if f.text == "Members" and rawget(f, "parent") == win then
			members = f
		end
	end
	check(
		hover(members):find("Ctrl+2", 1, true),
		"a group button tooltip shows its shortcut"
	)
	check(
		hover(box):find("Ctrl+F", 1, true),
		"the search box tooltip shows Ctrl+F"
	)
	ns.UI.ShowTooltip = realTip

	-- roster profile cross-links
	db.members = {
		M1 = { name = "Mog", rankIndex = 3, classFile = "DRUID" },
		M2 = { name = "Zed", rankIndex = 3, classFile = "DRUID" },
	}
	ns.ProfileView.Open("M2")
	ns.ProfileView.ShowAttendance()
	check(
		db.ui.tab == "raids"
			and ns.Attendance.Settings().view == "members"
			and ns.AttendanceView.FocusedGuid() == "M2",
		"the profile opens Attendance on that member"
	)
	ns.ProfileView.Open("M2")
	ns.ProfileView.ShowAlts()
	check(
		db.ui.tab == "alts" and ns.AltsView.FocusedGuid() == "M2",
		"the profile opens Alts on that member"
	)
	win:Hide()
	Pm.SetEnabled(true)
end
RunNavTests()
