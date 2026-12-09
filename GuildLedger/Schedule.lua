-- Scheduler: event specs, recurrence, calendar time, the native calendar
-- backend, a queue for creating a series, and reminders.
--
-- Facts from in-game probes (WoW: Forever 1.60.1):
--   * Guild events can be created from a click with CreateGuildSignUpEvent,
--     EventSetType, EventSetDescription, EventSetTitle, EventSetDate(month,
--     day, year), EventSetTime(hour, minute), AddEvent.
--   * Events are read back with GetNumDayEvents(monthOffset, day) and
--     GetDayEvent(monthOffset, day, index).
--   * The game supplies no instance lists, so the title carries the instance.
-- Not verified yet: creating several events in a row from one click (so a
-- series is created one event per click), sign-ups, and deleting events.
local _, GL = ...

local Schedule = {}
GL.Schedule = Schedule

local DAY = 86400
local QUARTER_HOUR = 900
local TICK_SECONDS = 30
local LOGIN_DELAY = 5
local REFRESH_SECONDS = 600
local CONFIRM_TIMEOUT = 5
local LOAD_TIMEOUT = 8
local REMOVE_TIMEOUT = 4
local LOAD_CHECK_SECONDS = 1
local SIGNUP_REFRESH_SECONDS = 300
local FIRED_KEEP = 7 * DAY
local UPCOMING_DAYS = 30

Schedule.TITLE_MAX = 30
Schedule.DESC_MAX = 255

Schedule.REPEATS = {
	{ key = "none", label = "Does not repeat", count = 1, stepDays = 0 },
	{ key = "weekly4", label = "Weekly, 4 times", count = 4, stepDays = 7 },
	{ key = "weekly8", label = "Weekly, 8 times", count = 8, stepDays = 7 },
	{ key = "weekly12", label = "Weekly, 12 times", count = 12, stepDays = 7 },
	{
		key = "biweekly4",
		label = "Every 2 weeks, 4 times",
		count = 4,
		stepDays = 14,
	},
}

-- Ordered from the earliest warning to the latest.
Schedule.REMINDERS = {
	{ key = "d1", label = "24h", secs = DAY },
	{ key = "h1", label = "1h", secs = 3600 },
	{ key = "m10", label = "10m", secs = 600 },
}

local events = GL.Util.Events()
local awaiting
local loadState
local refreshActive
local removing
local openListeners = {}
local signupCache = {}
Schedule.status = ""

local function store()
	return GL.db.schedule
end

local fire = events.fire

-- Register a function that runs when events, the queue or the status change.
Schedule.Subscribe = events.Subscribe

function Schedule.SetStatus(text)
	Schedule.status = text or ""
	fire()
end

------------------------------------------------------------------------
-- Time
------------------------------------------------------------------------

-- Treats a table of calendar fields as local wall-clock time.
function Schedule.WallToLocal(w)
	return time({
		year = w.year,
		month = w.month,
		day = w.day or w.monthDay,
		hour = w.hour or 0,
		min = w.minute or 0,
		sec = 0,
	})
end

-- How far the calendar's clock is ahead of yours, in seconds (rounded to a
-- quarter hour), and whether it could be detected. Uses the calendar's own
-- idea of "now", so it holds whatever time zone the calendar works in.
function Schedule.CalendarOffset(now)
	if not (C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) then
		return 0, false
	end
	local ok, c = pcall(C_DateAndTime.GetCurrentCalendarTime)
	if not ok or type(c) ~= "table" or not c.year then
		return 0, false
	end
	local diff = Schedule.WallToLocal(c) - (now or time())
	return math.floor(diff / QUARTER_HOUR + 0.5) * QUARTER_HOUR, true
end

-- A wall-time table ({ year, month, day, hour, minute }) from the `time`
-- field of an opened event (monthDay instead of day), or nil.
function Schedule.WallFromInfo(t)
	if type(t) ~= "table" or not t.year then
		return nil
	end
	return {
		year = t.year,
		month = t.month,
		day = t.monthDay or t.day,
		hour = t.hour or 0,
		minute = t.minute or 0,
	}
end

-- Real moment of an event given in calendar wall time.
function Schedule.WallToTimestamp(wall, offset)
	return Schedule.WallToLocal(wall) - (offset or 0)
end

-- "20:00" or "20:00 (17:00 local)" when the clocks differ.
function Schedule.TimeText(wall, offset)
	local text = string.format("%02d:%02d", wall.hour, wall.minute)
	if offset and offset ~= 0 then
		local ts = Schedule.WallToTimestamp(wall, offset)
		text = text .. " (" .. date("%H:%M", ts) .. " local)"
	end
	return text
end

-- "Tue 12-02" for a wall-time table.
function Schedule.DateText(wall)
	return date("%a %m-%d", Schedule.WallToLocal(wall))
end

local function plural(n, word)
	return string.format("%d %s%s", n, word, n == 1 and "" or "s")
end

function Schedule.FormatOffset(offset)
	local hours = math.abs(offset) / 3600
	local text = (hours == math.floor(hours)) and string.format("%d", hours)
		or string.format("%.2f", hours):gsub("0+$", "")
	if offset == 0 then
		return "Calendar time matches your clock."
	end
	return string.format(
		"Calendar time is %sh %s your clock.",
		text,
		offset > 0 and "ahead of" or "behind"
	)
end

-- "9 minutes", "1h 5m", "23h" for a number of seconds.
function Schedule.FormatUntil(secs)
	if secs < 90 then
		return "under a minute"
	end
	if secs < 3600 then
		return plural(math.floor(secs / 60 + 0.5), "minute")
	end
	local h = math.floor(secs / 3600)
	local m = math.floor((secs % 3600) / 60)
	if m > 0 then
		return string.format("%dh %dm", h, m)
	end
	return string.format("%dh", h)
end

------------------------------------------------------------------------
-- Specs and recurrence
------------------------------------------------------------------------

local trim = GL.Util.trim

-- spec: type (event type value), title, instance, size, needs, description,
-- year, month, day, hour, minute. Returns true, or false and a message.
function Schedule.Validate(spec, now, offset)
	local title = trim(spec.title)
	if title == "" then
		return false, "Give the event a title."
	end
	if #title > Schedule.TITLE_MAX then
		return false,
			"Titles can be at most " .. Schedule.TITLE_MAX .. " characters."
	end
	local y, m, d =
		tonumber(spec.year), tonumber(spec.month), tonumber(spec.day)
	if not (y and m and d) then
		return false, "Enter the date as month, day and year."
	end
	local check = date("*t", time({ year = y, month = m, day = d, hour = 12 }))
	if
		not (m >= 1 and m <= 12)
		or check.year ~= y
		or check.month ~= m
		or check.day ~= d
	then
		return false, "That date does not exist."
	end
	local h, mi = tonumber(spec.hour), tonumber(spec.minute)
	if not (h and mi) or h < 0 or h > 23 or mi < 0 or mi > 59 then
		return false, "Enter a time between 00:00 and 23:59."
	end
	local ts = Schedule.WallToTimestamp(
		{ year = y, month = m, day = d, hour = h, minute = mi },
		offset
	)
	if ts < (now or time()) - 60 then
		return false, "That time has already passed."
	end
	return true
end

local function findRepeat(key)
	for _, r in ipairs(Schedule.REPEATS) do
		if r.key == key then
			return r
		end
	end
	return Schedule.REPEATS[1]
end

-- The dated occurrences of a spec for a repeat key from REPEATS.
function Schedule.Expand(spec, repeatKey)
	local rep = findRepeat(repeatKey)
	local out = {}
	for i = 0, rep.count - 1 do
		-- noon keeps day arithmetic clear of daylight-saving edges
		local t = time({
			year = spec.year,
			month = spec.month,
			day = spec.day + rep.stepDays * i,
			hour = 12,
		})
		local d = date("*t", t)
		out[#out + 1] = {
			year = d.year,
			month = d.month,
			day = d.day,
			hour = spec.hour,
			minute = spec.minute,
		}
	end
	return out
end

-- The text put in the calendar event's description.
function Schedule.Description(spec)
	local parts = {}
	if spec.instance and spec.instance ~= "" then
		local line = GL.Instances.TypeName(spec.type) .. ": " .. spec.instance
		if (spec.size or 0) > 0 then
			line = line .. " (" .. spec.size .. "-man)"
		end
		parts[#parts + 1] = line
	end
	local n = spec.needs
	if n and ((n.tank or 0) + (n.healer or 0) + (n.dps or 0)) > 0 then
		parts[#parts + 1] = string.format(
			"Needs: %d tanks, %d healers, %d DPS",
			n.tank or 0,
			n.healer or 0,
			n.dps or 0
		)
	end
	if trim(spec.description) ~= "" then
		parts[#parts + 1] = trim(spec.description)
	end
	return table.concat(parts, "\n"):sub(1, Schedule.DESC_MAX)
end

------------------------------------------------------------------------
-- Native calendar backend
------------------------------------------------------------------------

local Native = {}
Schedule.Native = Native

function Native.Available()
	return C_Calendar ~= nil
		and type(C_Calendar.CreateGuildSignUpEvent) == "function"
		and type(C_Calendar.AddEvent) == "function"
end

local function discardDraft()
	if C_Calendar and type(C_Calendar.CloseEvent) == "function" then
		pcall(C_Calendar.CloseEvent)
	end
end

-- Runs calendar calls in order: { name, fn, optional }. A missing or failing
-- required call stops the run (after onFail) and returns false and a message.
local function runCalls(calls, onFail)
	for _, call in ipairs(calls) do
		local name, fn, optional = call[1], call[2], call[3]
		if type(C_Calendar[name]) ~= "function" then
			if not optional then
				onFail()
				return false, name .. " is not available in this client."
			end
		else
			local ok, err = pcall(fn)
			if not ok then
				onFail()
				return false, name .. " failed: " .. tostring(err)
			end
		end
	end
	return true
end

-- Creates one event. AddEvent has to run inside a click handler, so this
-- must be called from a button. Returns true, or false and a message.
function Native.CreateOne(spec, occ)
	local calls = {
		{
			"CreateGuildSignUpEvent",
			function()
				C_Calendar.CreateGuildSignUpEvent()
			end,
		},
		{
			"EventSetType",
			function()
				C_Calendar.EventSetType(spec.type)
			end,
		},
		{
			"EventSetDescription",
			function()
				C_Calendar.EventSetDescription(Schedule.Description(spec))
			end,
			true,
		},
		{
			"EventSetTitle",
			function()
				C_Calendar.EventSetTitle(trim(spec.title))
			end,
		},
		{
			"EventSetDate",
			function()
				C_Calendar.EventSetDate(occ.month, occ.day, occ.year)
			end,
		},
		{
			"EventSetTime",
			function()
				C_Calendar.EventSetTime(occ.hour, occ.minute)
			end,
		},
		{
			"AddEvent",
			function()
				C_Calendar.AddEvent()
			end,
		},
	}
	return runCalls(calls, discardDraft)
end

-- The calendar's own idea of today: { year, month, day }.
function Schedule.Today(now)
	if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
		local ok, c = pcall(C_DateAndTime.GetCurrentCalendarTime)
		if ok and type(c) == "table" and c.year then
			return { year = c.year, month = c.month, day = c.monthDay }
		end
	end
	local t = date("*t", now or time())
	return { year = t.year, month = t.month, day = t.day }
end

-- The month the game's calendar is showing (the API counts months from
-- there, and the player can page away from the current month).
local function viewedMonth()
	if C_Calendar and type(C_Calendar.GetMonthInfo) == "function" then
		local ok, info = pcall(C_Calendar.GetMonthInfo, 0)
		if ok and type(info) == "table" and info.month and info.year then
			return info.year, info.month
		end
	end
	return nil
end

local function monthIndex(y, m)
	return y * 12 + m
end

-- What the last scan saw, for the empty-list hint and the saved variables.
function Schedule.ScanText()
	local s = Schedule.lastScan
	if not s then
		return ""
	end
	return string.format(
		"Last scan: %d calendar entries, %d guild events, %d in range. Viewing %s.",
		s.entries,
		s.guild,
		s.inRange,
		s.viewed or "unknown month"
	)
end

-- Guild events in the next `days` days (and the last hour), earliest first.
-- Each: id, title, type, ts, wall, by, clubID, ref.
function Native.Upcoming(days, now, offset)
	local out = {}
	if
		not (
			C_Calendar
			and type(C_Calendar.GetNumDayEvents) == "function"
			and type(C_Calendar.GetDayEvent) == "function"
		)
	then
		return out
	end
	now = now or time()
	if offset == nil then
		offset = Schedule.CalendarOffset(now)
	end
	local from, to = now - 3600, now + (days or UPCOMING_DAYS) * DAY

	-- This month and the next, as month offsets from the viewed month.
	local today = Schedule.Today(now)
	local vy, vm = viewedMonth()
	local base = vy
			and (monthIndex(today.year, today.month) - monthIndex(vy, vm))
		or 0
	local scan = {
		at = now,
		viewed = vy and string.format("%04d-%02d", vy, vm) or nil,
		offsets = { base, base + 1 },
		entries = 0,
		guild = 0,
		inRange = 0,
	}

	for _, monthOffset in ipairs(scan.offsets) do
		for day = 1, 31 do
			local okN, n = pcall(C_Calendar.GetNumDayEvents, monthOffset, day)
			for i = 1, (okN and tonumber(n) or 0) do
				scan.entries = scan.entries + 1
				local okE, info =
					pcall(C_Calendar.GetDayEvent, monthOffset, day, i)
				local st = okE and type(info) == "table" and info.startTime
				if st and info.calendarType == "GUILD_EVENT" then
					scan.guild = scan.guild + 1
					local wall = {
						year = st.year,
						month = st.month,
						day = st.monthDay,
						hour = st.hour,
						minute = st.minute,
					}
					local ts = Schedule.WallToTimestamp(wall, offset)
					if ts >= from and ts <= to then
						scan.inRange = scan.inRange + 1
						out[#out + 1] = {
							id = info.eventID,
							title = info.title or "?",
							type = info.eventType,
							ts = ts,
							wall = wall,
							by = info.invitedBy,
							clubID = info.clubID,
							-- where to find it again with OpenEvent
							ref = {
								monthOffset = monthOffset,
								day = day,
								index = i,
							},
						}
					end
				end
			end
		end
	end
	Schedule.lastScan = scan
	if GL.db and GL.db.schedule then
		GL.db.schedule.lastScan = scan
	end
	table.sort(out, function(a, b)
		if a.ts ~= b.ts then
			return a.ts < b.ts
		end
		return a.title < b.title
	end)
	return out
end

local function sameWall(a, b)
	return a.year == b.year
		and a.month == b.month
		and a.day == b.day
		and a.hour == b.hour
		and a.minute == b.minute
end

-- The existing event with this title at this time, if any.
function Native.Find(spec, occ, now)
	for _, ev in ipairs(Native.Upcoming(60, now)) do
		if ev.title == trim(spec.title) and sameWall(ev.wall, occ) then
			return ev
		end
	end
	return nil
end

------------------------------------------------------------------------
-- The creation queue (one event per click)
------------------------------------------------------------------------

function Schedule.Pending()
	return store().pending
end

function Schedule.PendingCount()
	return #store().pending
end

function Schedule.Enqueue(spec, occurrences)
	for _, occ in ipairs(occurrences) do
		table.insert(store().pending, { spec = spec, occ = occ })
	end
	fire()
end

function Schedule.ClearPending()
	store().pending = {}
	awaiting = nil
	fire()
end

local function describeItem(item)
	return string.format(
		"%s on %s %s",
		trim(item.spec.title),
		Schedule.DateText(item.occ),
		string.format("%02d:%02d", item.occ.hour, item.occ.minute)
	)
end

-- Remembers the extra details for a created event (size, needs) under its
-- game id, which is only known once the event shows up in the calendar.
local function adopt(item)
	local ev = Native.Find(item.spec, item.occ)
	if ev and ev.id then
		store().meta[ev.id] = {
			instance = item.spec.instance,
			size = item.spec.size,
			needs = item.spec.needs,
		}
	end
end

-- Creates the next queued event. Call from a click handler.
function Schedule.CreateNext(now)
	local item = store().pending[1]
	if not item then
		return false, "Nothing is waiting to be created."
	end
	if not Native.Available() then
		Schedule.SetStatus("The game's calendar is not available.")
		return false, "The game's calendar is not available."
	end
	if awaiting and GetTime() - awaiting.since <= CONFIRM_TIMEOUT then
		local message = "Still waiting for the game to confirm the last event."
		Schedule.SetStatus(message)
		return false, message
	end
	-- Do not create a duplicate of something already on the calendar.
	if Native.Find(item.spec, item.occ, now) then
		table.remove(store().pending, 1)
		adopt(item)
		Schedule.SetStatus(describeItem(item) .. " is already on the calendar.")
		return true, "exists"
	end
	local ok, err = Native.CreateOne(item.spec, item.occ)
	if not ok then
		Schedule.SetStatus(
			"Could not create " .. describeItem(item) .. ": " .. err
		)
		return false, err
	end
	awaiting = { item = item, since = GetTime() }
	Schedule.SetStatus("Sent " .. describeItem(item) .. " to the calendar...")
	return true, "sent"
end

-- The game confirmed a new event (CALENDAR_NEW_EVENT).
function Schedule.OnNewEvent()
	if awaiting then
		local item = awaiting.item
		awaiting = nil
		if store().pending[1] == item then
			table.remove(store().pending, 1)
		end
		adopt(item)
		local left = #store().pending
		Schedule.SetStatus(
			"Created "
				.. describeItem(item)
				.. (left > 0 and (". " .. left .. " more waiting.") or ".")
		)
	else
		fire()
	end
end

-- Called regularly: gives up waiting for a confirmation that never came.
function Schedule.CheckAwaiting()
	if awaiting and GetTime() - awaiting.since > CONFIRM_TIMEOUT then
		local item = awaiting.item
		awaiting = nil
		Schedule.SetStatus(
			"The game did not confirm "
				.. describeItem(item)
				.. ". Check the calendar before trying again."
		)
	end
end

function Schedule.Meta(id)
	return store().meta[id]
end

------------------------------------------------------------------------
-- Reminders
------------------------------------------------------------------------

function Schedule.ReminderEnabled(key)
	return store().reminders[key] and true or false
end

function Schedule.SetReminder(key, on)
	store().reminders[key] = on and true or false
	fire()
end

function Schedule.ToggleReminder(key)
	store().reminders[key] = not store().reminders[key]
	fire()
end

-- list: list from Native.Upcoming. Returns reminders to show now. When
-- several are due for one event only the most urgent is returned, but all
-- are listed in `due` so the caller can mark them as handled.
function Schedule.DueReminders(list, now, enabled, fired)
	local out = {}
	for _, ev in ipairs(list) do
		if ev.ts > now then
			local due = {}
			for _, r in ipairs(Schedule.REMINDERS) do
				local key = ev.id .. ":" .. r.key
				if
					enabled[r.key]
					and now >= ev.ts - r.secs
					and not fired[key]
				then
					due[#due + 1] = r
				end
			end
			if #due > 0 then
				local best = due[1]
				for _, r in ipairs(due) do
					if r.secs < best.secs then
						best = r
					end
				end
				out[#out + 1] = { event = ev, reminder = best, due = due }
			end
		end
	end
	return out
end

local function announce(text)
	GL.Print(GL.UI.ColorCode(GL.UI.TOKENS.warning) .. text .. "|r")
	if UIErrorsFrame and UIErrorsFrame.AddMessage then
		UIErrorsFrame:AddMessage(text, 1, 0.82, 0)
	end
	if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
		pcall(PlaySound, SOUNDKIT.RAID_WARNING)
	end
end

-- One reminder pass. Returns the number of reminders shown.
function Schedule.CheckReminders(now)
	now = now or time()
	local s = store()
	local offset = Schedule.CalendarOffset(now)
	local upcoming = Native.Upcoming(2, now, offset)
	local shown = 0
	for _, item in
		ipairs(Schedule.DueReminders(upcoming, now, s.reminders, s.fired))
	do
		local ev = item.event
		for _, r in ipairs(item.due) do
			s.fired[ev.id .. ":" .. r.key] = now
		end
		announce(
			string.format(
				"Reminder: %s starts in %s (%s).",
				ev.title,
				Schedule.FormatUntil(ev.ts - now),
				Schedule.TimeText(ev.wall, offset)
			)
		)
		shown = shown + 1
	end
	for key, at in pairs(s.fired) do
		if at < now - FIRED_KEEP then
			s.fired[key] = nil
		end
	end
	return shown
end

------------------------------------------------------------------------
-- Opening the game's own calendar and background work
------------------------------------------------------------------------

------------------------------------------------------------------------
-- Opening an event: sign-ups, responding and deleting
------------------------------------------------------------------------

-- The event with this id as the calendar lists it now (fresh position).
function Native.FindById(id, now)
	for _, ev in ipairs(Native.Upcoming(60, now)) do
		if ev.id == id then
			return ev
		end
	end
	return nil
end

local function callOpen(name, ...)
	local fn = C_Calendar and C_Calendar[name]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, result = pcall(fn, ...)
	if ok then
		return result
	end
	return nil
end

-- Reads the event the game currently has open: { info, invites, canEdit }.
function Schedule.ReadOpenEvent()
	local info = callOpen("GetEventInfo")
	if type(info) ~= "table" then
		return nil
	end
	local invites = {}
	for i = 1, tonumber(callOpen("GetNumInvites")) or 0 do
		local invite = callOpen("EventGetInvite", i)
		if type(invite) == "table" then
			invites[#invites + 1] = invite
		end
	end
	return {
		info = info,
		invites = invites,
		canEdit = callOpen("EventCanEdit") and true or false,
	}
end

-- Opens an event so its sign-ups can be read. onDone(data, errorMessage)
-- runs when the game has sent it (CALENDAR_OPEN_EVENT). One at a time.
function Schedule.LoadEvent(eventId, onDone)
	if not (C_Calendar and type(C_Calendar.OpenEvent) == "function") then
		onDone(nil, "The game's calendar cannot open events here.")
		return false
	end
	if loadState and GetTime() - loadState.since <= LOAD_TIMEOUT then
		onDone(nil, "Still loading another event. Try again in a moment.")
		return false
	end
	local ev = Native.FindById(eventId)
	if not ev then
		onDone(nil, "That event is no longer on the calendar.")
		return false
	end
	local ok, err = pcall(
		C_Calendar.OpenEvent,
		ev.ref.monthOffset,
		ev.ref.day,
		ev.ref.index
	)
	if not ok then
		onDone(nil, "Could not open the event: " .. tostring(err))
		return false
	end
	loadState = { id = eventId, event = ev, onDone = onDone, since = GetTime() }
	return true
end

-- CALENDAR_OPEN_EVENT: the event we asked for is ready to read.
function Schedule.OnOpenEvent()
	local st = loadState
	if not st then
		return
	end
	loadState = nil
	local data = Schedule.ReadOpenEvent()
	if data then
		data.event = st.event
		st.onDone(data)
	else
		st.onDone(nil, "The game did not return the event details.")
	end
end

-- Called regularly: gives up on an event that never arrived.
function Schedule.CheckLoading()
	if loadState and GetTime() - loadState.since > LOAD_TIMEOUT then
		local cb = loadState.onDone
		loadState = nil
		cb(nil, "The game did not send the event details. Try again.")
	end
end

-- Whether we may edit or delete the open event, from everything the game
-- tells us. Returns true, or false and a reason to show the user.
function Schedule.CanEditOpen(data)
	if not data then
		return false, "Open an event first."
	end
	if data.canEdit then
		return true
	end
	local ref = data.event and data.event.ref
	if ref then
		for _, name in ipairs({
			"ContextMenuEventCanEdit",
			"ContextMenuEventCanRemove",
		}) do
			if callOpen(name, ref.monthOffset, ref.day, ref.index) then
				return true
			end
		end
	end
	for _, inv in ipairs(data.invites or {}) do
		if
			inv.inviteIsMine
			and (inv.modStatus == "CREATOR" or inv.modStatus == "MODERATOR")
		then
			return true
		end
	end
	local info = data.info or {}
	local me = UnitName and UnitName("player")
	if me and info.invitedBy == me then
		return true
	end
	local creator = info.invitedBy
	if not creator then
		for _, inv in ipairs(data.invites or {}) do
			if inv.modStatus == "CREATOR" then
				creator = inv.name
			end
		end
	end
	return false,
		(
			creator
				and ("Only " .. creator .. " (the creator) or an officer")
			or "Only the creator or an officer"
		) .. " with calendar rights can change this event."
end

local busyForTest

-- Whether an event is open for a reason of ours: the sign-up panel shows
-- one, or one is loading or being read in the background.
function Schedule.EventBusy()
	if busyForTest ~= nil then
		return busyForTest
	end
	return loadState ~= nil
		or refreshActive == true
		or (GL.SignupView ~= nil and GL.SignupView.Current() ~= nil)
end

function Schedule.SetBusyForTest(value)
	busyForTest = value
end

function Schedule.CloseOpenEvent()
	loadState = nil
	if C_Calendar and type(C_Calendar.CloseEvent) == "function" then
		pcall(C_Calendar.CloseEvent)
	end
end

-- Register a function that runs when the open event's invites change.
function Schedule.SubscribeInvites(fn)
	openListeners[#openListeners + 1] = fn
end

-- CALENDAR_UPDATE_INVITE_LIST
function Schedule.OnInviteListChanged()
	for _, fn in ipairs(openListeners) do
		fn()
	end
end

local RESPONSES = {
	signup = "EventSignUp",
	tentative = "EventTentative",
	decline = "EventDecline",
}

-- Answers the open event for the current player. kind: "signup",
-- "tentative" or "decline". Call from a click handler.
local RESPOND_WAIT = 4
local responding

-- Sends an answer and watches that the game really shows it. onDone(status,
-- data) runs with "saved" once your invite shows the answer, "reopened"
-- (and the event's fresh data) when we had to reopen a stale event and
-- answer again, or "failed" when the game never took it. Returns true, or
-- false and a message.
function Schedule.TrackResponse(eventId, kind, group, onDone)
	responding = {
		id = eventId,
		kind = kind,
		group = group,
		since = GetTime(),
		tries = 0,
		onDone = onDone,
	}
	local ok, err = Schedule.Respond(kind)
	if not ok then
		responding = nil
		return false, err
	end
	return true
end

local function finishResponse(status)
	local r = responding
	responding = nil
	if GL.db and GL.db.schedule then
		GL.db.schedule.lastRespond =
			{ at = time(), kind = r.kind, status = status, tries = r.tries }
	end
	r.onDone(status)
end

-- The open event shows our answer: `group` is yes, maybe or no.
function Schedule.ConfirmResponse(group)
	if responding and responding.group == group then
		finishResponse("saved")
	end
end

-- Called regularly. The first time an answer is not shown in time, the
-- event is reopened (a stale open event can ignore a changed answer) and
-- the answer sent again; the second time it is reported as failed.
function Schedule.CheckResponding()
	local r = responding
	if not r or GetTime() - r.since <= RESPOND_WAIT then
		return
	end
	if r.tries >= 1 then
		finishResponse("failed")
		return
	end
	r.tries = 1
	r.since = GetTime()
	Schedule.CloseOpenEvent()
	Schedule.LoadEvent(r.id, function(data)
		if responding ~= r then
			return
		end
		if not data then
			finishResponse("failed")
			return
		end
		r.since = GetTime()
		r.onDone("reopened", data)
		local ok = Schedule.Respond(r.kind)
		if not ok then
			finishResponse("failed")
		end
	end)
end

function Schedule.Respond(kind)
	local name = RESPONSES[kind]
	local fn = name and C_Calendar and C_Calendar[name]
	if type(fn) ~= "function" then
		return false, "That answer is not available in this client."
	end
	local ok, err = pcall(fn)
	if not ok then
		return false, name .. " failed: " .. tostring(err)
	end
	return true
end

-- Deletes the open event. method 1 uses RemoveEvent; method 2 selects the
-- event as the calendar's context menu does and removes it that way. ref is
-- the event's { monthOffset, day, index } (needed for method 2). Call from a
-- click handler. Returns true, or false and a message; what happened is also
-- saved in schedule.lastRemove for diagnosis.
function Schedule.RemoveOpenEvent(method, ref)
	method = method or 1
	local ok, err
	if method == 1 then
		local fn = C_Calendar and C_Calendar.RemoveEvent
		if type(fn) ~= "function" then
			ok, err = false, "Deleting events is not available in this client."
		else
			local called, result = pcall(fn)
			ok = called
			err = called and nil or ("RemoveEvent failed: " .. tostring(result))
		end
	else
		local select = C_Calendar and C_Calendar.ContextMenuSelectEvent
		local remove = C_Calendar and C_Calendar.ContextMenuEventRemove
		if
			type(remove) ~= "function"
			or type(select) ~= "function"
			or not ref
		then
			ok, err = false, "The other delete method is not available."
		else
			local okSelect, errSelect =
				pcall(select, ref.monthOffset, ref.day, ref.index)
			if not okSelect then
				ok, err =
					false,
					"ContextMenuSelectEvent failed: " .. tostring(errSelect)
			else
				local called, result = pcall(remove)
				ok = called
				err = called and nil
					or ("ContextMenuEventRemove failed: " .. tostring(result))
			end
		end
	end
	if GL.db and GL.db.schedule then
		GL.db.schedule.lastRemove = {
			at = time(),
			method = method,
			ok = ok,
			err = err,
		}
	end
	return ok, err
end

-- Whether the game can save changes to an event that is open.
function Schedule.EditAvailable()
	return C_Calendar ~= nil
		and type(C_Calendar.UpdateEvent) == "function"
		and type(C_Calendar.EventSetTitle) == "function"
end

-- Saves new values (spec, occ as for creating) to the event the game has
-- open and that we may edit. The event keeps its sign-ups. Call from a click
-- handler. Returns true, or false and a message.
function Schedule.UpdateOpenEvent(eventId, spec, occ)
	if not Schedule.EditAvailable() then
		return false,
			"This game client cannot edit events. Change it in the game calendar instead."
	end
	if not callOpen("EventCanEdit") then
		return false, "You are not allowed to edit this event."
	end
	local calls = {
		{
			"EventSetDescription",
			function()
				C_Calendar.EventSetDescription(Schedule.Description(spec))
			end,
			true,
		},
		{
			"EventSetTitle",
			function()
				C_Calendar.EventSetTitle(trim(spec.title))
			end,
		},
		{
			"EventSetDate",
			function()
				C_Calendar.EventSetDate(occ.month, occ.day, occ.year)
			end,
		},
		{
			"EventSetTime",
			function()
				C_Calendar.EventSetTime(occ.hour, occ.minute)
			end,
		},
		{
			"UpdateEvent",
			function()
				C_Calendar.UpdateEvent()
			end,
		},
	}
	local ok, err = runCalls(calls, function() end)
	if not ok then
		return false, err
	end
	store().meta[eventId] = {
		instance = spec.instance,
		size = spec.size,
		needs = spec.needs,
	}
	return true
end

local function finishRemoval(gone)
	local watch = removing
	removing = nil
	if watch then
		watch.onDone(gone)
	end
end

-- Waits for the calendar to show that an event is gone. onDone(true) when
-- it disappeared, onDone(false) when it is still there after a few seconds.
function Schedule.WatchRemoval(eventId, onDone)
	removing = { id = eventId, since = GetTime(), onDone = onDone }
end

-- The calendar's lists changed: see whether the event we deleted is gone.
function Schedule.OnCalendarUpdated()
	if removing and not Native.FindById(removing.id) then
		finishRemoval(true)
	end
end

-- Called regularly: stops waiting and reports what we can see.
function Schedule.CheckRemoving()
	if removing and GetTime() - removing.since > REMOVE_TIMEOUT then
		finishRemoval(Native.FindById(removing.id) == nil)
	end
end

-- Remembers the last sign-up counts per event for the list on the tab.
function Schedule.CacheSignups(eventId, counts, needs, now)
	signupCache[eventId] = {
		yes = counts.yes,
		maybe = counts.maybe,
		no = counts.no,
		needs = needs,
		at = now or time(),
	}
	fire()
end

-- "1 yes · 2 maybe" (or "none yet") for an event whose sign-ups were read
-- this session; nil when we have not read them.
function Schedule.SignupSummary(eventId)
	local c = signupCache[eventId]
	if not c then
		return nil
	end
	if c.yes + c.maybe == 0 then
		return "none yet"
	end
	local parts = {}
	if c.yes > 0 then
		parts[#parts + 1] = c.yes .. " yes"
	end
	if c.maybe > 0 then
		parts[#parts + 1] = c.maybe .. " maybe"
	end
	return table.concat(parts, " \194\183 ")
end

-- When an event's sign-ups were last read (a timestamp), or nil.
function Schedule.SignupAge(eventId)
	local c = signupCache[eventId]
	return c and c.at
end

-- The role needs of an event: the ones we saved when creating it, else the
-- ones read from its description when it was opened, else nil.
function Schedule.NeedsFor(eventId)
	local meta = store().meta[eventId]
	if meta and meta.needs then
		return meta.needs
	end
	local c = signupCache[eventId]
	return c and c.needs or nil
end

local refreshQueue

local function refreshNext()
	local ev = table.remove(refreshQueue, 1)
	if not ev then
		refreshActive = false
		fire()
		return
	end
	Schedule.LoadEvent(ev.id, function(data)
		if not data then
			-- Busy or not loadable: stop; the next refresh tries again.
			refreshActive, refreshQueue = false, {}
			return
		end
		Schedule.CacheSignups(
			ev.id,
			GL.Signups.Counts(data.invites),
			GL.Signups.ParseNeeds(data.info and data.info.description)
		)
		Schedule.CloseOpenEvent()
		refreshNext()
	end)
end

-- Reads the sign-ups of the given events (default: the upcoming ones) one
-- at a time so the list shows live counts. Does nothing while a sign-up
-- panel holds the game's open event. Returns true when a run started.
function Schedule.RefreshSignups(list, panelOpen)
	if refreshActive or panelOpen or loadState then
		return false
	end
	refreshQueue = {}
	for _, ev in ipairs(list or Native.Upcoming(30, time())) do
		refreshQueue[#refreshQueue + 1] = ev
	end
	if #refreshQueue == 0 then
		return false
	end
	refreshActive = true
	refreshNext()
	return refreshActive
end

function Schedule.RequestData()
	if C_Calendar and type(C_Calendar.OpenCalendar) == "function" then
		pcall(C_Calendar.OpenCalendar)
	end
end

function Schedule.OpenBlizzardCalendar()
	Schedule.RequestData()
	if type(ToggleCalendar) == "function" then
		pcall(ToggleCalendar)
		return true
	end
	return false
end

function Schedule.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("CALENDAR_NEW_EVENT")
	frame:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
	frame:RegisterEvent("CALENDAR_UPDATE_GUILD_EVENTS")
	frame:RegisterEvent("CALENDAR_OPEN_EVENT")
	frame:RegisterEvent("CALENDAR_UPDATE_INVITE_LIST")
	frame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(LOGIN_DELAY, Schedule.RequestData)
		elseif event == "CALENDAR_NEW_EVENT" then
			Schedule.OnNewEvent()
		elseif event == "CALENDAR_OPEN_EVENT" then
			Schedule.OnOpenEvent()
		elseif event == "CALENDAR_UPDATE_INVITE_LIST" then
			Schedule.OnInviteListChanged()
		else
			Schedule.OnCalendarUpdated()
			fire()
		end
	end)

	local sinceTick, sinceRefresh, sinceLoad, sinceSignups = 0, 0, 0, 0
	frame:SetScript(
		"OnUpdate",
		GL.Perf.Wrap("Schedule tick", function(_, elapsed)
			sinceTick = sinceTick + elapsed
			sinceRefresh = sinceRefresh + elapsed
			sinceLoad = sinceLoad + elapsed
			if sinceLoad >= LOAD_CHECK_SECONDS then
				sinceLoad = 0
				Schedule.CheckLoading()
				Schedule.CheckRemoving()
				Schedule.CheckResponding()
			end
			if sinceTick >= TICK_SECONDS then
				sinceTick = 0
				Schedule.CheckAwaiting()
				Schedule.CheckReminders()
			end
			if sinceRefresh >= REFRESH_SECONDS then
				sinceRefresh = 0
				Schedule.RequestData()
			end
			sinceSignups = sinceSignups + elapsed
			if sinceSignups >= SIGNUP_REFRESH_SECONDS then
				sinceSignups = 0
				Schedule.RefreshSignups(
					nil,
					GL.SignupView and GL.SignupView.Current() ~= nil
				)
			end
		end)
	)
	Schedule.frame = frame
end
