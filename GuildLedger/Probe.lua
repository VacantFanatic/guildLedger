-- Probe tools: record what the Forever client actually exposes.
-- /glprobe  : roster, build and calendar API snapshot (v1).
-- /glprobe2 : last-online, guild permissions, role APIs, calendar API (v2).
-- /glprobe4 : activity sharing between clients (run it on two at once).
-- /glprobe5 : which calendar calls exist for editing an event.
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
-- v4 probe: does activity sharing work between clients?
------------------------------------------------------------------------

local VERDICT_COLOURS = {
	PASS = "|cff40ff40",
	FAIL = "|cffff4040",
	WARN = "|cffffc040",
	WAIT = "|cff9ca3af",
}

local function reportCheck(title, check)
	local verdict = GL.Activity.Verdict(check)
	GL.Print(title)
	local saved = {}
	for i, line in ipairs(verdict) do
		local colour = VERDICT_COLOURS[line[1]] or ""
		GL.Print(string.format("  %s%s|r  %s", colour, line[1], line[2]))
		saved[i] = line[1] .. " " .. line[2]
	end
	return saved
end

-- Pings the guild and asks for the last week of activity data, then reports
-- what came back after 5 and 12 seconds. Run it on two clients at once: each
-- should see the other answer, with the same data.
function Probe.RunV4()
	local A = GL.Activity
	local check = A.StartCheck()
	local p4 = { takenAt = time(), token = check.token }
	GuildLedgerDB.probe4 = p4
	GL.Print("sync check sent. Results in 5 and 12 seconds.")
	C_Timer.After(5, function()
		reportCheck("sync check after 5 seconds:", check)
	end)
	C_Timer.After(12, function()
		p4.lines = reportCheck("sync check after 12 seconds:", check)
		log("v4 probe saved. Use Reload UI to write it to disk.")
	end)
end

------------------------------------------------------------------------
-- v5 probe: can events be edited?
------------------------------------------------------------------------

local EDIT_FUNCS = {
	"UpdateEvent",
	"EventSetTitle",
	"EventSetDescription",
	"EventSetDate",
	"EventSetTime",
	"EventSetType",
	"EventCanEdit",
	"OpenEvent",
	"GetEventInfo",
}

-- Reports which calendar calls exist for editing an event, and whether the
-- currently open event may be edited. Saved under `probe5`.
function Probe.RunV5()
	local found, lines5 = {}, {}
	for _, name in ipairs(EDIT_FUNCS) do
		local has = C_Calendar ~= nil and type(C_Calendar[name]) == "function"
		found[name] = has
		lines5[#lines5 + 1] = (has and "yes  " or "NO   ") .. name
	end
	local open = GL.Schedule.ReadOpenEvent()
	if open then
		lines5[#lines5 + 1] = "open event: "
			.. tostring(open.info.title)
			.. (open.canEdit and " (you can edit it)" or " (read only)")
		lines5[#lines5 + 1] = "created by: " .. tostring(open.info.invitedBy)
		for _, inv in ipairs(open.invites) do
			if inv.inviteIsMine then
				lines5[#lines5 + 1] = "your invite: status "
					.. tostring(inv.inviteStatus)
					.. ", role "
					.. tostring(inv.modStatus)
			end
		end
		local can, why = GL.Schedule.CanEditOpen(open)
		lines5[#lines5 + 1] = "addon verdict: "
			.. (can and "can edit" or ("cannot edit: " .. why))
	else
		lines5[#lines5 + 1] =
			"no event is open (open one in the sign-up panel, then run again)"
	end
	GuildLedgerDB.probe5 = { takenAt = time(), found = found, lines = lines5 }
	GL.Print("edit probe:")
	for _, line in ipairs(lines5) do
		GL.Print("  " .. line)
	end
	GL.Print(
		found.UpdateEvent and "Editing events should work."
			or "UpdateEvent is missing: the Edit button will show an error."
	)
end

-- Which profession, item and guild bank calls (and Auctionator) exist in
-- this client, for the crafting and bank tabs. Saved under `probe6`.
local ECONOMY_CALLS = {
	"GetNumTradeSkills",
	"GetTradeSkillInfo",
	"GetTradeSkillLine",
	"GetTradeSkillItemLink",
	"GetTradeSkillNumReagents",
	"GetTradeSkillReagentInfo",
	"GetTradeSkillReagentItemLink",
	"GetNumCrafts",
	"GetCraftInfo",
	"GetCraftItemLink",
	"GetItemInfo",
	"GetItemCount",
	"GetMoney",
	"GetGuildBankMoney",
	"GetNumGuildBankTabs",
	"GetGuildBankTabInfo",
	"QueryGuildBankLog",
	"QueryGuildBankTab",
	"GetNumGuildBankMoneyTransactions",
	"GetGuildBankMoneyTransaction",
	"GetNumGuildBankTransactions",
	"GetGuildBankTransaction",
	"GetGuildBankItemLink",
	"GetGuildBankItemInfo",
}

function Probe.RunV6()
	local found, lines6 = {}, {}
	for _, name in ipairs(ECONOMY_CALLS) do
		local has = type(_G[name]) == "function"
		found[name] = has
		lines6[#lines6 + 1] = (has and "yes  " or "NO   ") .. name
	end
	local ui = type(C_TradeSkillUI) == "table"
	found.C_TradeSkillUI = ui
	lines6[#lines6 + 1] = (ui and "yes  " or "NO   ") .. "C_TradeSkillUI"
	found.Auctionator = GL.Prices.Available()
	lines6[#lines6 + 1] = (found.Auctionator and "yes  " or "NO   ")
		.. "Auctionator.API.v1.GetAuctionPriceByItemID"
	GuildLedgerDB.probe6 = { takenAt = time(), found = found, lines = lines6 }
	return found, lines6
end

-- The newer profession and item calls (C_TradeSkillUI, C_Item). Run it with a
-- profession window open to also count the recipes the game lists. Saved
-- under `probe7`.
local PROFESSION_CALLS = {
	"GetAllRecipeIDs",
	"GetRecipeInfo",
	"GetRecipeSchematic",
	"GetRecipeItemLink",
	"GetRecipeNumReagents",
	"GetRecipeReagentInfo",
	"GetRecipeReagentItemLink",
	"GetBaseProfessionInfo",
	"GetProfessionInfoBySkillLineID",
	"GetTradeSkillLine",
	"GetAllProfessionTradeSkillLines",
	"IsTradeSkillReady",
	"IsTradeSkillLinked",
	"OpenTradeSkill",
	"CloseTradeSkill",
	"GetCategories",
	"GetCategoryInfo",
}
local ITEM_CALLS = {
	"GetItemInfo",
	"GetItemCount",
	"GetItemInfoInstant",
	"GetItemNameByID",
	"RequestLoadItemDataByID",
}

-- A short description of a value's shape, for bug reports: types instead of
-- contents, lists as [n]type, tables cut off at `depth` and at 12 keys.
function Probe.Shape(v, depth)
	depth = depth or 4
	if type(v) ~= "table" then
		return type(v)
	end
	if next(v) == nil then
		return "{}"
	end
	if #v > 0 then
		return "[" .. #v .. "]" .. Probe.Shape(v[1], depth)
	end
	if depth <= 0 then
		return "..."
	end
	local keys = {}
	for k in pairs(v) do
		keys[#keys + 1] = tostring(k)
	end
	table.sort(keys)
	local out = {}
	for i, k in ipairs(keys) do
		if i > 12 then
			out[#out + 1] = "..."
			break
		end
		out[#out + 1] = k .. "=" .. Probe.Shape(v[k], depth - 1)
	end
	return "{" .. table.concat(out, ",") .. "}"
end

function Probe.RunV7()
	local found, lines7 = {}, {}
	local function note(key, has)
		found[key] = has
		lines7[#lines7 + 1] = (has and "yes  " or "NO   ") .. key
	end
	for _, name in ipairs(PROFESSION_CALLS) do
		note(
			"C_TradeSkillUI." .. name,
			type(C_TradeSkillUI) == "table"
				and type(C_TradeSkillUI[name]) == "function"
		)
	end
	for _, name in ipairs(ITEM_CALLS) do
		note(
			"C_Item." .. name,
			type(C_Item) == "table" and type(C_Item[name]) == "function"
		)
	end
	if found["C_TradeSkillUI.GetAllRecipeIDs"] then
		local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
		local n = (ok and type(ids) == "table") and #ids or 0
		lines7[#lines7 + 1] = n
			.. " recipe ids listed"
			.. (n == 0 and " (open a profession window, then run again)" or "")
		local first = ok and type(ids) == "table" and ids[1]
		local T = C_TradeSkillUI
		if first and T.GetRecipeSchematic then
			local good, schematic = pcall(T.GetRecipeSchematic, first, false)
			lines7[#lines7 + 1] = "schematic "
				.. first
				.. ": "
				.. Probe.Shape(good and schematic or "error")
		end
		if first and T.GetRecipeInfo then
			local good, info = pcall(T.GetRecipeInfo, first)
			lines7[#lines7 + 1] = "recipe info "
				.. first
				.. ": "
				.. Probe.Shape(good and info or "error")
		end
		if first and T.GetRecipeItemLink then
			local good, link = pcall(T.GetRecipeItemLink, first)
			lines7[#lines7 + 1] = "item link "
				.. first
				.. ": "
				.. Probe.Shape(good and link or "error")
		end
	end
	GuildLedgerDB.probe7 = { takenAt = time(), found = found, lines = lines7 }
	return found, lines7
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

SLASH_GLPROBE41 = "/glprobe4"
SlashCmdList["GLPROBE4"] = function()
	Probe.RunV4()
end

SLASH_GLPROBE51 = "/glprobe5"
SlashCmdList["GLPROBE5"] = function()
	Probe.RunV5()
end

SLASH_GLPROBE61 = "/glprobe6"
SlashCmdList["GLPROBE6"] = function()
	local _, lines6 = Probe.RunV6()
	GL.Print("economy probe (copy this into a bug report):")
	for _, line in ipairs(lines6) do
		GL.Print("  " .. line)
	end
end

SLASH_GLPROBE71 = "/glprobe7"
SlashCmdList["GLPROBE7"] = function()
	local _, lines7 = Probe.RunV7()
	GL.Print("profession probe (copy this into a bug report):")
	for _, line in ipairs(lines7) do
		GL.Print("  " .. line)
	end
end
