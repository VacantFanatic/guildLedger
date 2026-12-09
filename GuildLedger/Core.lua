-- GuildLedger core: shared namespace, saved variables, slash commands.
local ADDON_NAME, GL = ...

GL.name = ADDON_NAME

local LAUNCHER_DEFAULTS = {
	point = "CENTER",
	relPoint = "CENTER",
	x = 0,
	y = 150,
	locked = false,
	hidden = false,
}

-- Chat prefix in the accent colour (plain until the UI has loaded).
function GL.Prefix()
	local UI = GL.UI
	if UI and UI.TOKENS then
		return UI.ColorCode(UI.TOKENS.accent) .. "GuildLedger|r"
	end
	return "GuildLedger"
end

function GL.Print(...)
	print(GL.Prefix(), ...)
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
	local fresh = GuildLedgerDB == nil or next(GuildLedgerDB) == nil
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
	db.activity = db.activity or {}
	db.activity.slots = db.activity.slots or {}
	db.settings = db.settings or {}
	for key, value in pairs(GL.Settings.DEFAULTS) do
		if db.settings[key] == nil then
			db.settings[key] = value
		end
	end
	-- Players who already had data skip the first-run setup.
	db.setup = db.setup or { seen = not fresh }
	db.crafting = db.crafting or {}
	db.crafting.members = db.crafting.members or {}
	db.crafting.names = db.crafting.names or {}
	db.prices = db.prices or {}
	db.goals = db.goals or {}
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
	GL.UI.ApplyLook(db.settings.look)
	GL.Locale.Use(GetLocale())
end

SLASH_GUILDLEDGER1 = "/gl"
SLASH_GUILDLEDGER2 = "/guildledger"
SlashCmdList["GUILDLEDGER"] = function(msg)
	GL.Commands.Run(msg)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, name)
	if name ~= ADDON_NAME then
		return
	end
	GL.version = readVersion()
	initDB()
	GL.Prices.Prune()
	GL.Launcher.Init()
	GL.Changelog.Init()
	GL.Schedule.Init()
	GL.Attendance.Init()
	GL.Polls.Init()
	GL.Activity.Init()
	GL.HistorySync.Init()
	GL.Recruits.Init()
	GL.Announce.Init()
	GL.Setup.Init()
	GL.Craft.Init()
	GL.Bank.Init()
	GL.Goals.Init()
	GL.Watch.Init()
	GL.Loot.Init()
	GL.Welcome.Init()
	GL.Print(
		"v" .. GL.version .. " loaded. Click the floating button or type /gl"
	)
end)
