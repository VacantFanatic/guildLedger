-- Probe tools: record what the Forever client actually exposes.
-- /glprobe  : roster, build and calendar API snapshot (v1).
-- /glprobe2 : last-online, guild permissions, role APIs, calendar API (v2).
-- The Probe tab in the main window also offers a click-driven calendar test.
-- Results land in WTF/Account/<ACCOUNT>/SavedVariables/GuildLedger.lua after
-- /reload, under the keys `probe` and `probe2`.
local _, GL = ...

local Probe = {}
GL.Probe = Probe

local MAX_LINES = 8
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

-- C_Calendar.OpenCalendar only asks the server for calendar data; it never
-- shows a window. Showing the Blizzard calendar is a separate UI call.
local function showCalendarUI()
	local info = {
		ToggleCalendar = type(ToggleCalendar),
		Calendar_LoadUI = type(Calendar_LoadUI),
		CalendarFrame = CalendarFrame ~= nil,
	}
	probe2().calendarUI = info
	if type(ToggleCalendar) == "function" then
		local r = safe(ToggleCalendar)
		if r.error then
			return "ToggleCalendar error: " .. r.error
		end
		return "Blizzard calendar toggled"
	end
	if type(Calendar_LoadUI) == "function" then
		safe(Calendar_LoadUI)
	end
	if CalendarFrame then
		if CalendarFrame:IsShown() then
			CalendarFrame:Hide()
		elseif type(ShowUIPanel) == "function" then
			ShowUIPanel(CalendarFrame)
		else
			CalendarFrame:Show()
		end
		return "CalendarFrame toggled"
	end
	return "no calendar window found (see probe2.calendarUI)"
end

function Probe.OpenCalendar()
	if not C_Calendar then
		log("C_Calendar is missing.")
		return
	end
	ensureEventFrame()
	local r = safe(C_Calendar.OpenCalendar)
	if r.error then
		log("OpenCalendar error: " .. r.error)
	end
	log(showCalendarUI())
end

------------------------------------------------------------------------
-- Event type and instance catalog
------------------------------------------------------------------------

local catalog = { types = {}, typeIdx = 1, texIdx = 1, loaded = false }
local MAX_SAVED_TITLES = 80

local function entryName(entry, fallback)
	if type(entry) == "table" then
		return entry.displayName or entry.title or entry.name or fallback
	end
	if entry ~= nil then
		-- The type list holds global constant names such as
		-- "CALENDAR_TYPE_RAID"; the global holds the readable text.
		local s = tostring(entry)
		return (type(_G[s]) == "string" and _G[s]) or s
	end
	return fallback
end

local function keysOf(entry)
	local keys = {}
	if type(entry) == "table" then
		for k in pairs(entry) do
			keys[#keys + 1] = tostring(k)
		end
		table.sort(keys)
	end
	return keys
end

-- Used when the game returns no instance lists (as on WoW: Forever 1.60.1).
-- Entries have no texture index, so no texture id is set on the event.
local function staticCatalog()
	local out = {}
	for _, t in ipairs(GL.Instances.TYPES) do
		if t.hasInstances then
			local textures = {}
			for i, inst in ipairs(GL.Instances.For(t.value)) do
				textures[i] = { title = inst.name }
			end
			out[#out + 1] =
				{ name = t.name, value = t.value, textures = textures }
		end
	end
	return out
end

local function collectTextures(typeValue)
	local res = safe(C_Calendar.EventGetTextures, typeValue)
	local out = { error = res.error, items = {} }
	if type(res[1]) == "table" then
		for j, t in ipairs(res[1]) do
			out.items[j] = {
				title = entryName(t, "instance " .. j),
				-- fall back to the list position if no explicit index exists
				index = (type(t) == "table" and t.textureIndex) or j,
			}
		end
		out.firstKeys = keysOf(res[1][1])
	end
	return out
end

-- Asks the game for event types and, per type, its instance list.
local function readNativeCatalog()
	local found, saved = {}, { types = {} }
	local res = safe(C_Calendar.EventGetTypes)
	saved.error = res.error
	local list = res[1]
	if type(list) == "table" then
		saved.typeKeys = keysOf(list[1])
		for i, e in ipairs(list) do
			local value = (type(e) == "table" and e.eventType) or (i - 1)
			local tex = collectTextures(value)
			local titles = {}
			for j = 1, math.min(MAX_SAVED_TITLES, #tex.items) do
				titles[j] = tex.items[j].title
			end
			local name = entryName(e, "type " .. i)
			saved.types[i] = {
				name = name,
				value = value,
				textureCount = #tex.items,
				textureKeys = tex.firstKeys,
				textureError = tex.error,
				titles = titles,
			}
			if #tex.items > 0 then
				found[#found + 1] =
					{ name = name, value = value, textures = tex.items }
			end
		end
	end
	return found, saved
end

local function totalInstances(found)
	local n = 0
	for _, t in ipairs(found) do
		n = n + #t.textures
	end
	return n
end

local function discardDraft()
	if type(C_Calendar.CloseEvent) == "function" then
		safe(C_Calendar.CloseEvent)
	end
end

local function loadCatalog()
	local found, saved = readNativeCatalog()
	local attempts = { { draft = false, instances = totalInstances(found) } }
	-- The lists may only exist while an event is being created. Starting a
	-- draft saves nothing; it is discarded right after reading.
	if
		totalInstances(found) == 0
		and type(C_Calendar.CreateGuildSignUpEvent) == "function"
	then
		local started = safe(C_Calendar.CreateGuildSignUpEvent)
		local found2, saved2 = readNativeCatalog()
		discardDraft()
		attempts[2] = {
			draft = true,
			error = started.error,
			instances = totalInstances(found2),
		}
		if totalInstances(found2) > 0 then
			found, saved = found2, saved2
		end
	end
	saved.attempts = attempts
	saved.source = "game"
	if totalInstances(found) == 0 then
		found = staticCatalog()
		saved.source = "built-in list"
	end
	catalog.types = found
	catalog.typeIdx, catalog.texIdx = 1, 1
	catalog.loaded = true
	probe2().calendarCatalog = saved
	return saved
end

local function currentType()
	return catalog.types[catalog.typeIdx]
end

local function currentTexture()
	local t = currentType()
	return t and t.textures[catalog.texIdx]
end

local function cycle(index, step, count)
	if count < 1 then
		return 1
	end
	return ((index - 1 + step) % count) + 1
end

function Probe.StepType(step)
	catalog.typeIdx = cycle(catalog.typeIdx, step, #catalog.types)
	catalog.texIdx = 1
	if Probe.refreshPicker then
		Probe.refreshPicker()
	end
end

function Probe.StepInstance(step)
	local t = currentType()
	if t then
		catalog.texIdx = cycle(catalog.texIdx, step, #t.textures)
	end
	if Probe.refreshPicker then
		Probe.refreshPicker()
	end
end

function Probe.LoadInstances()
	if not C_Calendar then
		log("C_Calendar is missing.")
		return
	end
	if not (C_Calendar.EventGetTypes and C_Calendar.EventGetTextures) then
		log("EventGetTypes/EventGetTextures not available.")
		return
	end
	local saved = loadCatalog()
	local parts = {}
	for _, t in ipairs(saved.types) do
		parts[#parts + 1] = t.name .. "=" .. t.textureCount
	end
	GL.Print(
		"calendar lists: "
			.. (#parts > 0 and table.concat(parts, ", ") or "no types")
	)
	local last = saved.attempts[#saved.attempts]
	log(
		string.format(
			"Game returned %d instances (draft tried: %s). Using %s.",
			last.instances,
			tostring(#saved.attempts > 1),
			saved.source
		)
	)
	if Probe.refreshPicker then
		Probe.refreshPicker()
	end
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
	local eventType, texture = currentType(), currentTexture()
	if not (eventType and texture) then
		log("Pick an event type and an instance first (Load instances).")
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
	step("EventSetType", C_Calendar.EventSetType, eventType.value)
	if texture.index ~= nil then
		step("EventSetTextureID", C_Calendar.EventSetTextureID, texture.index)
	elseif type(C_Calendar.EventSetDescription) == "function" then
		step(
			"EventSetDescription",
			C_Calendar.EventSetDescription,
			eventType.name .. ": " .. texture.title
		)
	end
	step("EventSetTitle", C_Calendar.EventSetTitle, texture.title)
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
		selection = {
			type = eventType.name,
			typeValue = eventType.value,
			instance = texture.title,
			textureIndex = texture.index,
		},
		steps = steps,
	}
	log(
		added.error and "AddEvent FAILED (see log)"
			or (
				"Created: "
				.. texture.title
				.. ". Check the instance shown in "
				.. "the calendar, then delete the test event."
			)
	)
	C_Timer.After(2, function()
		readBack(when.day)
	end)
end

------------------------------------------------------------------------
-- v3 probe: time zones and what the calendar offers for sign-ups
------------------------------------------------------------------------

local CALENDAR_API_V3 = {
	"SetAbsMonth",
	"SetMonth",
	"GetMonthInfo",
	"OpenEvent",
	"CloseEvent",
	"GetEventInfo",
	"GetNumInvites",
	"EventGetInvite",
	"EventSignUp",
	"EventAvailable",
	"EventTentative",
	"EventDecline",
	"EventGetStatusOptions",
	"EventCanEdit",
	"EventGetCalendarType",
	"RemoveEvent",
	"ContextMenuEventRemove",
	"ContextMenuEventCanRemove",
	"ContextMenuEventSignUp",
}

local function probeTimes()
	local t = {
		localNow = date("%Y-%m-%d %H:%M:%S"),
		localEpoch = time(),
		gameTime = type(GetGameTime) == "function" and safe(GetGameTime)
			or "missing",
		serverTime = type(GetServerTime) == "function" and safe(GetServerTime)
			or "missing",
	}
	if C_DateAndTime then
		for _, name in ipairs({ "GetCurrentCalendarTime", "GetServerTimeLocal" }) do
			local fn = C_DateAndTime[name]
			t[name] = type(fn) == "function" and safe(fn) or "missing"
		end
	else
		t.C_DateAndTime = "missing"
	end
	t.detectedOffset = { GL.Schedule.CalendarOffset() }
	return t
end

local function readOpenedEvent(p3)
	p3.openedEvent = {
		info = safe(C_Calendar.GetEventInfo),
		numInvites = safe(C_Calendar.GetNumInvites),
		firstInvite = safe(C_Calendar.EventGetInvite, 1),
		statusOptions = safe(C_Calendar.EventGetStatusOptions),
		canEdit = safe(C_Calendar.EventCanEdit),
	}
	safe(C_Calendar.CloseEvent)
	log("v3 probe saved. Use Reload UI to write it to disk.")
end

-- Read-only apart from opening (and closing) one existing guild event.
function Probe.RunV3()
	local p3 = { takenAt = time(), times = probeTimes(), api = {} }
	GuildLedgerDB.probe3 = p3
	if not C_Calendar then
		log("C_Calendar is missing.")
		return
	end
	for _, name in ipairs(CALENDAR_API_V3) do
		p3.api[name] = type(C_Calendar[name])
	end
	p3.monthInfo = safe(C_Calendar.GetMonthInfo, 0)
	ensureEventFrame()
	safe(C_Calendar.OpenCalendar)
	local events = GL.Schedule.Native.Upcoming(60)
	p3.upcomingCount = #events
	local first = events[1]
	if not (first and first.ref) then
		log(
			"v3 probe saved without an event; create one first for sign-up data."
		)
		return
	end
	p3.openedFrom = { title = first.title, ref = first.ref }
	p3.openEvent = safe(
		C_Calendar.OpenEvent,
		first.ref.monthOffset,
		first.ref.day,
		first.ref.index
	)
	C_Timer.After(2, function()
		readOpenedEvent(p3)
	end)
end

------------------------------------------------------------------------
-- UI panel
------------------------------------------------------------------------

-- Runs a button handler so a failure is shown instead of swallowed.
local function guarded(label, fn, quiet)
	return function(...)
		if not quiet then
			log(label .. " clicked")
		end
		local ok, err = pcall(fn, ...)
		if not ok then
			log("ERROR in " .. label .. ": " .. tostring(err))
			GL.Print("|cffff4040error in " .. label .. ":|r " .. tostring(err))
		end
	end
end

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
		"1) Run probe v2.  2) Load instances, pick a type and an instance.  "
			.. "3) Create test event (adds a real guild event two days from "
			.. "now; delete it afterwards).  4) Reload UI, then send the "
			.. "SavedVariables file."
	)

	local b1 = makeButton(
		panel,
		"Run probe v2",
		120,
		guarded("Run probe v2", Probe.RunV2)
	)
	b1:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -10)
	local b2 = makeButton(
		panel,
		"Open calendar",
		120,
		guarded("Open calendar", Probe.OpenCalendar)
	)
	b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
	local b3 = makeButton(
		panel,
		"Load instances",
		120,
		guarded("Load instances", Probe.LoadInstances)
	)
	b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)

	local function pickerRow(label, anchor, onStep)
		local prev = makeButton(panel, "<", 26, function()
			onStep(-1)
		end)
		prev:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
		local nextBtn = makeButton(panel, ">", 26, function()
			onStep(1)
		end)
		nextBtn:SetPoint("LEFT", prev, "RIGHT", 330, 0)
		local text =
			panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		text:SetPoint("LEFT", prev, "RIGHT", 6, 0)
		text:SetWidth(318)
		text:SetJustifyH("CENTER")
		text:SetText(label)
		return prev, text
	end

	local typeBtn, typeText =
		pickerRow("Type: -", b1, guarded("Type step", Probe.StepType, true))
	local instBtn, instText = pickerRow(
		"Instance: -",
		typeBtn,
		guarded("Instance step", Probe.StepInstance, true)
	)

	local create = makeButton(
		panel,
		"Create test event",
		150,
		guarded("Create test event", Probe.CreateTestEvent)
	)
	create:SetPoint("TOPLEFT", instBtn, "BOTTOMLEFT", 0, -8)
	local reload = makeButton(panel, "Reload UI", 100, ReloadUI)
	reload:SetPoint("LEFT", create, "RIGHT", 6, 0)
	local v3 = makeButton(
		panel,
		"Run probe v3",
		110,
		guarded("Run probe v3", Probe.RunV3)
	)
	v3:SetPoint("LEFT", reload, "RIGHT", 6, 0)

	function Probe.refreshPicker()
		local t, tex = currentType(), currentTexture()
		typeText:SetText(t and ("Type: " .. t.name) or "Type: (load instances)")
		instText:SetText(
			tex and ("Instance: " .. tex.title) or "Instance: (none picked)"
		)
		if t and tex then
			create:Enable()
		else
			create:Disable()
		end
	end
	Probe.refreshPicker()

	-- Pinned to the bottom edge of the panel so it can never be off-screen.
	local output =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	output:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
	output:SetWidth(560)
	output:SetHeight(110)
	output:SetJustifyH("LEFT")
	output:SetJustifyV("BOTTOM")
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

SLASH_GLPROBE31 = "/glprobe3"
SlashCmdList["GLPROBE3"] = function()
	Probe.RunV3()
end
