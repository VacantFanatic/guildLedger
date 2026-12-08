-- RunRecruitTests
local ns, check, frames, Frame = ...

function RunRecruitTests()
	local R = ns.Recruits
	local V = ns.RecruitsView
	GuildLedgerDB.recruits = { items = {}, seq = 0 }
	local fired = 0
	R.Subscribe(function()
		fired = fired + 1
	end)

	check(R.Add({ name = "  " }) == nil, "a prospect needs a name")
	local _, why = R.Add({ name = "X", level = "abc" })
	check(why == "Level must be a number.", "level must be a number")
	_, why = R.Add({ name = "X", level = 500 })
	check(why == "Level must be between 1 and 100.", "level range")
	_, why = R.Add({ name = "X", status = "nope" })
	check(why == "Unknown status.", "status must be known")
	_, why = R.Add({ name = ("n"):rep(41) })
	check(why and why:find("at most 40", 1, true), "name length limit")

	local a = R.Add({
		name = " Mirelle Dawn ",
		class = "PRIEST",
		level = "58",
		role = "healer",
		notes = "Met in Ironforge",
	}, 1000)
	check(a and a.name == "Mirelle Dawn" and a.level == 58, "prospect added")
	check(a.status == "contacted" and a.id == "r1", "defaults and id")
	check(fired == 1, "adding notifies listeners")
	local dup, dupWhy = R.Add({ name = "mirelle dawn" })
	check(
		dup == nil and dupWhy:find("already on the list", 1, true),
		"duplicate names refused regardless of case"
	)
	local b =
		R.Add({ name = "Aldo Stone", class = "WARRIOR", role = "tank" }, 2000)
	local c = R.Add({ name = "Fenwick", class = "BOGUS", role = "chef" }, 3000)
	check(c.class == nil and c.role == nil, "unknown class and role dropped")

	check(R.SetStatus(b.id, "trial", 4000), "status changes")
	check(b.status == "trial" and b.updated == 4000, "status and time stored")
	check(not R.SetStatus(b.id, "bogus"), "bad status refused")
	check(not R.SetStatus("zzz", "trial"), "missing prospect refused")

	local list = R.List()
	check(
		#list == 3 and list[1].id == b.id and list[3].id == a.id,
		"list is most recently touched first"
	)
	check(#R.List("trial") == 1, "list filters by status")
	local counts = R.Counts()
	check(
		counts.total == 3 and counts.trial == 1 and counts.contacted == 2,
		"counts by status"
	)
	local pipe = R.Pipeline()
	check(
		pipe.healer == 1 and pipe.tank == 1 and pipe.unknown == 1,
		"pipeline counts open prospects by role"
	)
	R.SetStatus(c.id, "declined")
	check(R.Pipeline().unknown == 0, "declined prospects leave the pipeline")

	local edited, editErr = R.Update(a.id, { name = "Aldo Stone" })
	check(
		edited == nil and editErr:find("already on the list", 1, true),
		"renaming onto another prospect refused"
	)
	edited = R.Update(a.id, {
		name = "Mirelle Dawn",
		class = "PRIEST",
		level = "",
		role = "dps",
		status = "accepted",
		notes = "changed",
	}, 5000)
	check(
		edited.role == "dps" and edited.level == nil and edited.updated == 5000,
		"update replaces the fields"
	)
	check(R.Update("zzz", { name = "Q" }) == nil, "update of a missing id")

	check(
		R.RosterMatch(a, { { name = "mirelle dawn", guid = "G" } }).guid == "G",
		"roster match by name"
	)
	check(R.RosterMatch(a, {}) == nil, "no roster match")

	local fit = ns.Signups.RoleFit(
		{ tank = 2, healer = 5, dps = 10 },
		{ tank = 2, healer = 3, dps = 9 }
	)
	check(
		R.NeedsText(fit, { tank = 0, healer = 1, dps = 0 })
			== "Short 2 healers, 1 DPS. In the pipeline: 1 healer.",
		"needs text"
	)
	check(
		R.NeedsText(ns.Signups.RoleFit({ tank = 1 }, { tank = 1 }), {})
			== "The roster covers its targets.",
		"needs text when covered"
	)
	check(R.NeedsText(nil, {}) == "", "needs text without targets")

	-- the view
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	check(#V.GetState().list == 3, "tab lists everyone")
	V.SetFilter(3)
	check(#V.GetState().list == 0 or V.GetState().filter == 3, "filter tab")
	V.SetFilter(1)
	V.OpenForm(nil)
	V.Save()
	check(
		V.GetState().message == "Enter the character's name.",
		"form explains a missing name"
	)
	V.OpenForm(b.id)
	check(V.ReadForm().name == "Aldo Stone", "form fills in the prospect")
	check(V.ReadForm().status == "trial", "form keeps the status")
	V.Delete()
	check(R.Get(b.id) ~= nil, "first delete click only asks")
	V.Delete()
	check(R.Get(b.id) == nil, "second delete click deletes")
	check(R.Delete("nope") == false, "deleting a missing prospect")

	-- quick add: roster menu, game menus, /gl prospect
	local savedUnit = {
		exists = UnitExists,
		name = UnitName,
		class = UnitClass,
		level = UnitLevel,
		isPlayer = UnitIsPlayer,
		menu = Menu,
	}
	local units = {
		target = {
			name = "Zed Quick",
			class = "ROGUE",
			level = 33,
			player = true,
			realm = "",
		},
		npc = { name = "Guard", class = "WARRIOR", level = 60, player = false },
		far = {
			name = "Far Away",
			class = "MAGE",
			level = -1,
			player = true,
			realm = "Elsewhere",
		},
	}
	UnitExists = function(u)
		return units[u] ~= nil
	end
	UnitIsPlayer = function(u)
		return units[u] and units[u].player
	end
	UnitName = function(u)
		return units[u].name, units[u].realm
	end
	UnitClass = function(u)
		return units[u].class, units[u].class
	end
	UnitLevel = function(u)
		return units[u].level
	end
	local before = #R.List()
	local rec = R.AddFromUnit("target")
	check(
		rec
			and rec.name == "Zed Quick"
			and rec.class == "ROGUE"
			and rec.level == 33
			and rec.status == "contacted",
		"a targeted player is added with class and level"
	)
	check(#R.List() == before + 1, "one prospect was added")
	local dup, why = R.AddFromUnit("target")
	check(
		dup == nil and why:find("already on the list", 1, true),
		"adding the same player twice is refused"
	)
	check(R.AddFromUnit("npc") == nil, "non-players cannot be added")
	check(R.AddFromUnit("nobody") == nil, "no target adds nothing")
	local far = R.AddFromUnit("far")
	check(
		far and far.name == "Far Away-Elsewhere" and far.level == nil,
		"a realm is kept in the name and an unknown level is dropped"
	)
	local quick =
		R.AddQuick({ name = "Roster Guy", classFile = "DRUID", level = 20 })
	check(
		quick and quick.class == "DRUID" and quick.level == 20,
		"the roster entry's details carry over"
	)
	SlashCmdList.GUILDLEDGER("prospect")
	check(
		R.FindByName("Zed Quick") ~= nil and #R.List() == before + 3,
		"/gl prospect uses the current target (already listed here)"
	)

	-- the game menus
	local hooks = {}
	Menu = {
		ModifyMenu = function(tag, fn)
			hooks[tag] = fn
		end,
	}
	check(
		R.InitMenus() == #R.MENU_TAGS and hooks.MENU_UNIT_TARGET ~= nil,
		"the unit menus are extended"
	)
	local added = {}
	local root = {
		CreateDivider = function() end,
		CreateButton = function(_, text, fn)
			added[#added + 1] = { text = text, fn = fn }
		end,
	}
	units.mouse = {
		name = "Mouse Over",
		class = "PRIEST",
		level = 12,
		player = true,
		realm = "",
	}
	hooks.MENU_UNIT_PLAYER(nil, root, { unit = "mouse" })
	check(
		#added == 1 and added[1].text == "Add to prospects",
		"a player's menu gets Add to prospects"
	)
	added[1].fn()
	check(
		R.FindByName("Mouse Over")
			and R.FindByName("Mouse Over").class == "PRIEST",
		"choosing it adds that player"
	)
	added = {}
	hooks.MENU_UNIT_PLAYER(nil, root, { name = "Chat Name", server = "" })
	check(#added == 1, "a menu with only a name (chat) still offers it")
	added[1].fn()
	check(R.FindByName("Chat Name") ~= nil, "a name-only add works")
	added = {}
	hooks.MENU_UNIT_PLAYER(nil, root, {})
	check(#added == 0, "a menu without a player offers nothing")
	Menu = nil
	check(R.InitMenus() == 0, "no Menu system means no menu hooks")
	UnitExists, UnitName, UnitClass =
		savedUnit.exists, savedUnit.name, savedUnit.class
	UnitLevel, UnitIsPlayer, Menu =
		savedUnit.level, savedUnit.isPlayer, savedUnit.menu
end
RunRecruitTests()
