-- Probe tools: record what the Forever client actually exposes.
-- /glprobe  : roster, build and calendar API snapshot (v1).
-- /glprobe2 : last-online, guild permissions, role APIs, calendar API (v2).
-- The Probe tab in the main window also offers a click-driven calendar test.
-- Results land in WTF/Account/<ACCOUNT>/SavedVariables/GuildLedger.lua after
-- /reload, under the keys `probe` and `probe2`.
local _, GL = ...

local Probe = {}
GL.Probe = Probe

local MAX_LINES = 14
local lines = {}

local function pack(...)
	return { n = select("#", ...), ... }
end

-- Calls fn(...) safely and returns its results as a table, or { error = ... }.
local function safe(fn, ...)
	local res = pack(pcall(fn, ...))
	if not res[1] then
		return { error = tostring(res[2]) }
	end
	local out = {}
	for i = 2, res.n do
		out[i - 1] = res[i]
	end
	return out
end

local function probe2()
	GuildLedgerDB.probe2 = GuildLedgerDB.probe2 or {}
	return GuildLedgerDB.probe2
end

local function log(text)
	lines[#lines + 1] = text
	if #lines > MAX_LINES then
		table.remove(lines, 1)
	end
	if Probe.output then
		Probe.output:SetText(table.concat(lines, "\n"))
	end
	local p2 = probe2()
	p2.log = p2.log or {}
	if #p2.log < 200 then
		p2.log[#p2.log + 1] = date("%H:%M:%S ") .. text
	end
end

local function requestRoster()
	local req = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
	if req then
		pcall(req)
	end
end

------------------------------------------------------------------------
-- v1 probe
------------------------------------------------------------------------

local function probeBuild()
	local version, build, buildDate, interface = GetBuildInfo()
	return {
		version = version,
		build = build,
		date = buildDate,
		interface = interface,
	}
end

local function probeRoster()
	local out = { count = 0, sample = {} }
	local getNum = (C_GuildInfo and C_GuildInfo.GetNumGuildMembers)
		or GetNumGuildMembers
	if not getNum then
		out.error = "no GetNumGuildMembers"
		return out
	end
	local total = safe(getNum)
	out.count = total[1]
	for i = 1, math.min(5, tonumber(total[1]) or 0) do
		out.sample[i] = safe(GetGuildRosterInfo, i)
	end
	return out
end

local CALENDAR_FUNCS = {
	"OpenCalendar",
	"CreateGuildSignUpEvent",
	"CreateGuildAnnouncementEvent",
	"EventSetTitle",
	"EventSetDate",
	"EventSetTime",
	"AddEvent",
	"GetNumGuildEvents",
	"GetDayEvent",
	"GetNumDayEvents",
	"EventSignUp",
	"GetDate",
	"GetMonthInfo",
}

local function probeCalendar()
	local out = { hasCCalendar = C_Calendar ~= nil }
	if not C_Calendar then
		return out
	end
	for _, name in ipairs(CALENDAR_FUNCS) do
		out[name] = type(C_Calendar[name])
	end
	return out
end

local function runProbe()
	GuildLedgerDB.probe = {
		takenAt = time(),
		build = probeBuild(),
		inGuild = IsInGuild(),
		roster = probeRoster(),
		calendar = probeCalendar(),
	}
	GL.Print("probe v1 saved. /reload to flush to disk.")
end

------------------------------------------------------------------------
-- v2 probe
------------------------------------------------------------------------

local PERMISSION_FUNCS = {
	"CanEditOfficerNote",
	"CanEditPublicNote",
	"CanViewOfficerNote",
	"CanGuildInvite",
	"CanGuildPromote",
	"CanGuildDemote",
	"CanGuildRemove",
	"CanEditMOTD",
	"CanEditGuildInfo",
	"CanEditGuildEvent",
	"IsGuildLeader",
}

local ROLE_FUNCS = {
	"UnitGroupRolesAssigned",
	"GetSpecialization",
	"GetSpecializationInfo",
	"GetSpecializationRole",
	"GetInspectSpecialization",
	"GetTalentTabInfo",
	"GetNumTalentTabs",
	"IsInRaid",
	"GetNumGroupMembers",
	"GetRaidRosterInfo",
}

local function lookup(name)
	if C_GuildInfo and C_GuildInfo[name] then
		return C_GuildInfo[name], "C_GuildInfo"
	end
	return _G[name], "global"
end

local function probeLastOnline()
	local out = {}
	local total = tonumber((safe(GetNumGuildMembers))[1]) or 0
	for i = 1, math.min(5, total) do
		out[i] = {
			name = (safe(GetGuildRosterInfo, i))[1],
			-- years, months, days, hours since last seen (nil/0 if online)
			lastOnline = safe(GetGuildRosterLastOnline, i),
		}
	end
	return out
end

local function probePermissions()
	local out = {}
	for _, name in ipairs(PERMISSION_FUNCS) do
		local fn, where = lookup(name)
		out[name] = {
			where = where,
			type = type(fn),
			result = type(fn) == "function" and safe(fn) or nil,
		}
	end
	return out
end

local function probeRoles()
	local out = { exists = {} }
	for _, name in ipairs(ROLE_FUNCS) do
		out.exists[name] = type(_G[name])
	end
	if type(UnitGroupRolesAssigned) == "function" then
		out.playerRole = safe(UnitGroupRolesAssigned, "player")
	end
	if type(GetSpecialization) == "function" then
		out.playerSpec = safe(GetSpecialization)
	end
	out.playerClass = safe(UnitClass, "player")
	return out
end

local function probeGuildInfo()
	return {
		guildInfo = safe(GetGuildInfo, "player"),
		motd = safe(GetGuildRosterMOTD),
		numMembers = safe(GetNumGuildMembers),
	}
end

local function runProbe2()
	local p2 = probe2()
	p2.takenAt = time()
	p2.build = probeBuild()
	p2.guild = probeGuildInfo()
	p2.lastOnline = probeLastOnline()
	p2.permissions = probePermissions()
	p2.roles = probeRoles()
	p2.calendar = probeCalendar()
	log("v2 probe saved. Use Reload UI to write it to disk.")
end

function Probe.RunV2()
	requestRoster()
	log("requesting roster, running probe in 2s...")
	C_Timer.After(2, runProbe2)
end

------------------------------------------------------------------------
-- Calendar test (the only probe step that changes anything in game)
------------------------------------------------------------------------

local CALENDAR_EVENTS = {
	"CALENDAR_UPDATE_EVENT_LIST",
	"CALENDAR_UPDATE_EVENT",
	"CALENDAR_NEW_EVENT",
	"CALENDAR_UPDATE_GUILD_EVENTS",
	"CALENDAR_ACTION_PENDING",
	"CALENDAR_UPDATE_ERROR",
	"CALENDAR_UPDATE_ERROR_WITH_COUNT",
	"CALENDAR_UPDATE_ERROR_WITH_PLAYER_NAME",
	"CALENDAR_OPEN_EVENT",
	"CALENDAR_CLOSE_EVENT",
	"ADDON_ACTION_FORBIDDEN",
	"ADDON_ACTION_BLOCKED",
}

local eventFrame
local MAX_EVENTS = 100

local function stringify(...)
	local parts = {}
	for i = 1, select("#", ...) do
		local ok, s = pcall(tostring, (select(i, ...)))
		parts[i] = ok and s or "?"
	end
	return parts
end

local function ensureEventFrame()
	if eventFrame then
		return
	end
	eventFrame = CreateFrame("Frame")
	for _, ev in ipairs(CALENDAR_EVENTS) do
		pcall(eventFrame.RegisterEvent, eventFrame, ev)
	end
	eventFrame:SetScript("OnEvent", function(_, event, ...)
		local p2 = probe2()
		p2.calendarEvents = p2.calendarEvents or {}
		if #p2.calendarEvents < MAX_EVENTS then
			p2.calendarEvents[#p2.calendarEvents + 1] = {
				t = GetTime(),
				event = event,
				args = stringify(...),
			}
		end
		if event ~= "CALENDAR_UPDATE_EVENT_LIST" then
			log("event: " .. event)
		end
	end)
end

function Probe.OpenCalendar()
	if not C_Calendar then
		log("C_Calendar is missing.")
		return
	end
	ensureEventFrame()
	local r = safe(C_Calendar.OpenCalendar)
	log(
		r.error and ("OpenCalendar error: " .. r.error) or "OpenCalendar called"
	)
end

local function readBack(day)
	local p2 = probe2()
	p2.calendarReadback = {
		numGuildEvents = safe(C_Calendar.GetNumGuildEvents),
		-- wiki order: (monthOffset, monthDay, index)
		getDayEvent_wikiOrder = safe(C_Calendar.GetDayEvent, 0, day, 1),
		numDayEvents = safe(C_Calendar.GetNumDayEvents, 0, day),
	}
	log("calendar read-back saved")
end

-- Must run inside a click handler so AddEvent sees a hardware event.
function Probe.CreateTestEvent()
	if not C_Calendar then
		log("C_Calendar is missing.")
		return
	end
	ensureEventFrame()
	local when = date("*t", time() + 2 * 86400)
	local steps = {}
	local function step(name, fn, ...)
		local r = safe(fn, ...)
		steps[#steps + 1] = { step = name, result = r }
		if r.error then
			log(name .. " ERROR: " .. r.error)
		end
		return r
	end
	step("CreateGuildSignUpEvent", C_Calendar.CreateGuildSignUpEvent)
	step("EventSetTitle", C_Calendar.EventSetTitle, "GuildLedger test")
	step(
		"EventSetDate",
		C_Calendar.EventSetDate,
		when.month,
		when.day,
		when.year
	)
	step("EventSetTime", C_Calendar.EventSetTime, 20, 0)
	local added = step("AddEvent", C_Calendar.AddEvent)
	probe2().calendarCreate = {
		takenAt = time(),
		date = { month = when.month, day = when.day, year = when.year },
		steps = steps,
	}
	log(
		added.error and "AddEvent FAILED (see log)"
			or "AddEvent returned OK. Delete the test event in the calendar."
	)
	C_Timer.After(2, function()
		readBack(when.day)
	end)
end

------------------------------------------------------------------------
-- UI panel
------------------------------------------------------------------------

local function makeButton(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 24)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

function Probe.BuildPanel(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -64)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -14, 14)

	local intro =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	intro:SetPoint("TOPLEFT")
	intro:SetWidth(420)
	intro:SetJustifyH("LEFT")
	intro:SetText(
		"1) Run probe v2.  2) Open calendar.  3) Create test event "
			.. "(adds a real guild calendar event two days from now; delete it "
			.. "afterwards).  4) Reload UI, then send the SavedVariables file."
	)

	local b1 = makeButton(panel, "Run probe v2", 120, Probe.RunV2)
	b1:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -10)
	local b2 = makeButton(panel, "Open calendar", 120, Probe.OpenCalendar)
	b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
	local b3 =
		makeButton(panel, "Create test event", 130, Probe.CreateTestEvent)
	b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)
	local b4 = makeButton(panel, "Reload UI", 100, ReloadUI)
	b4:SetPoint("TOPLEFT", b1, "BOTTOMLEFT", 0, -6)

	local output =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	output:SetPoint("TOPLEFT", b4, "BOTTOMLEFT", 0, -10)
	output:SetWidth(420)
	output:SetJustifyH("LEFT")
	output:SetJustifyV("TOP")
	output:SetText(table.concat(lines, "\n"))
	Probe.output = output
	return panel
end

------------------------------------------------------------------------
-- slash commands
------------------------------------------------------------------------

SLASH_GLPROBE1 = "/glprobe"
SlashCmdList["GLPROBE"] = function()
	requestRoster()
	-- roster data arrives asynchronously; give it a moment
	C_Timer.After(2, runProbe)
end

SLASH_GLPROBE21 = "/glprobe2"
SlashCmdList["GLPROBE2"] = function()
	Probe.RunV2()
end
