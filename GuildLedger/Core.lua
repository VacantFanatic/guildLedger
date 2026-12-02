-- GuildLedger core: shared namespace, saved variables, slash commands.
local ADDON_NAME, GL = ...

GL.name = ADDON_NAME
GL.prefix = "|cff33ff99GuildLedger|r"

local LAUNCHER_DEFAULTS = {
	point = "CENTER",
	relPoint = "CENTER",
	x = 0,
	y = 150,
	locked = false,
	hidden = false,
}

function GL.Print(...)
	print(GL.prefix, ...)
end

local function readVersion()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	if get then
		local ok, value = pcall(get, ADDON_NAME, "Version")
		if ok and value then
			return value
		end
	end
	return "?"
end

local function initDB()
	GuildLedgerDB = GuildLedgerDB or {}
	local db = GuildLedgerDB
	db.launcher = db.launcher or {}
	for key, value in pairs(LAUNCHER_DEFAULTS) do
		if db.launcher[key] == nil then
			db.launcher[key] = value
		end
	end
	db.ui = db.ui or {}
	db.members = db.members or {}
	db.alts = db.alts or {}
	db.altDismissed = db.altDismissed or {}
	db.profiles = db.profiles or {}
	db.attendance = db.attendance or {}
	db.attendance.raids = db.attendance.raids or {}
	db.attendance.seq = db.attendance.seq or 0
	if db.attendance.auto == nil then
		db.attendance.auto = true
	end
	db.attendance.window = db.attendance.window or 8
	db.attendance.view = db.attendance.view or "members"
	db.roles = db.roles or {}
	db.roles.size = db.roles.size or 10
	db.roles.targets = db.roles.targets
		or GL.Instances.DefaultNeeds(db.roles.size)
	db.roles.activeDays = db.roles.activeDays or 14
	db.roles.minLevel = db.roles.minLevel or 0
	db.roles.list = db.roles.list or 1
	if db.roles.skipAway == nil then
		db.roles.skipAway = true
	end
	db.schedule = db.schedule or {}
	db.schedule.reminders = db.schedule.reminders
		or { d1 = true, h1 = true, m10 = true }
	db.schedule.fired = db.schedule.fired or {}
	db.schedule.meta = db.schedule.meta or {}
	db.schedule.pending = db.schedule.pending or {}
	db.polls = db.polls or {}
	db.polls.items = db.polls.items or {}
	db.polls.officerRank = db.polls.officerRank or 1
	db.absences = db.absences or {}
	db.announce = db.announce or {}
	if not db.announce.templates then
		db.announce.templates = {}
		for i, t in ipairs(GL.Announce.DEFAULT_TEMPLATES) do
			db.announce.templates[i] =
				{ id = t.id, name = t.name, text = t.text }
		end
	end
	db.announce.channel = db.announce.channel or "GUILD"
	db.announce = db.announce or {}
	if not db.announce.templates then
		db.announce.templates = {}
		for i, t in ipairs(GL.Announce.DEFAULT_TEMPLATES) do
			db.announce.templates[i] =
				{ id = t.id, name = t.name, text = t.text }
		end
	end
	db.announce.channel = db.announce.channel or "GUILD"
	db.review = db.review or {}
	db.review.rules = db.review.rules or {}
	for key, value in pairs(GL.Review.DEFAULTS) do
		if db.review.rules[key] == nil then
			db.review.rules[key] = value
		end
	end
	db.review.dismissed = db.review.dismissed or {}
	db.blocklist = db.blocklist or {}
	db.blocklist.items = db.blocklist.items or {}
	db.history = db.history or {}
	db.history.days = db.history.days or {}
	db.history.order = db.history.order or {}
	db.settings = db.settings or {}
	for key, value in pairs(GL.Settings.DEFAULTS) do
		if db.settings[key] == nil then
			db.settings[key] = value
		end
	end
	db.recruits = db.recruits or {}
	db.recruits.items = db.recruits.items or {}
	db.recruits.seq = db.recruits.seq or 0
	db.permissions = db.permissions or {}
	if db.permissions.enabled == nil then
		db.permissions.enabled = true
	end
	db.log = db.log or {}
	db.log.entries = db.log.entries or {}
	db.log.seq = db.log.seq or 0
	db.log.seen = db.log.seen or 0
	GL.db = db
end

local function printHelp()
	GL.Print("commands:")
	print("  /gl            toggle the main window")
	print("  /gl button     show or hide the floating button")
	print("  /gl lock       lock or unlock dragging the button")
	print("  /gl reset      reset the button position and window sizes")
	print("  /gl settings   open the settings panel")
	print("  /gl announce   open the announcement composer")
	print("  /gl perms      turn hiding features by rank on or off")
end

SLASH_GUILDLEDGER1 = "/gl"
SLASH_GUILDLEDGER2 = "/guildledger"
SlashCmdList["GUILDLEDGER"] = function(msg)
	local cmd = (msg or ""):match("^%s*(.-)%s*$"):lower()
	if cmd == "" then
		GL.Window.Toggle()
	elseif cmd == "button" then
		GL.Launcher.ToggleHidden()
	elseif cmd == "lock" then
		GL.Launcher.SetLocked(not GL.db.launcher.locked)
	elseif cmd == "reset" then
		GL.Launcher.ResetPosition()
		GL.UI.ResetSizes()
		GL.Print("window sizes reset. Reload the UI to apply them.")
	elseif cmd == "settings" then
		GL.SettingsView.Toggle()
	elseif cmd == "announce" then
		if GL.Permissions.Can("announce") then
			GL.AnnounceView.Open(nil)
		else
			GL.Print("Announcements are for officers.")
		end
	elseif cmd == "perms" then
		local on = not GL.Permissions.Enabled()
		GL.Permissions.SetEnabled(on)
		GL.Print(
			on and "Hiding features by rank is on."
				or "Hiding features by rank is off: everything is visible."
		)
		GL.Window.Refresh()
	else
		printHelp()
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, name)
	if name ~= ADDON_NAME then
		return
	end
	GL.version = readVersion()
	initDB()
	GL.Launcher.Init()
	GL.Changelog.Init()
	GL.Schedule.Init()
	GL.Attendance.Init()
	GL.Polls.Init()
	GL.Announce.Init()
	GL.Print(
		"v" .. GL.version .. " loaded. Click the floating button or type /gl"
	)
end)
