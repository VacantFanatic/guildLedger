-- Raid attendance: snapshots of who was in the group, linked to a calendar
-- event, and attendance rates computed from them.
--
-- A raid record: { id, t, title, eventId, source, present, signedUp } where
-- present is { [guid] = { name, classFile, level } } and signedUp is
-- { [guid] = true } (who had signed up or answered tentative when the
-- snapshot was taken). Records live in GuildLedgerDB.attendance.raids,
-- oldest first.
--
-- Rates count a raid for a member only if it happened after they joined (a
-- little slack), and count a person once: a raid attended on an alt counts
-- for the main when alt grouping is on.
local _, GL = ...

local Attendance = {}
GL.Attendance = Attendance

Attendance.CAP = 200
Attendance.WINDOWS = { 8, 20, 0 } -- 0 = every recorded raid
local AUTO_DELAY = 600 -- seconds after the start before auto-recording
local TICK_SECONDS = 30
local JOIN_SLACK = 3600
local GOOD, OK = 80, 50

Attendance.GOOD_PCT = GOOD
Attendance.OK_PCT = OK

local events = GL.Util.Events()

local function store()
	return GL.db.attendance
end

local fire = events.fire

-- Register a function that runs when raids or settings change.
Attendance.Subscribe = events.Subscribe

function Attendance.Settings()
	return store()
end

function Attendance.Raids()
	return store().raids
end

function Attendance.Get(id)
	for _, raid in ipairs(store().raids) do
		if raid.id == id then
			return raid
		end
	end
	return nil
end

function Attendance.FindByEvent(eventId)
	if not eventId then
		return nil
	end
	for _, raid in ipairs(store().raids) do
		if raid.eventId == eventId then
			return raid
		end
	end
	return nil
end

function Attendance.CycleWindow()
	local s = store()
	for i, w in ipairs(Attendance.WINDOWS) do
		if w == s.window then
			s.window = Attendance.WINDOWS[i % #Attendance.WINDOWS + 1]
			fire()
			return
		end
	end
	s.window = Attendance.WINDOWS[1]
	fire()
end

-- Sets how many recent raids the percentages cover (one of WINDOWS).
function Attendance.SetWindow(window)
	for _, w in ipairs(Attendance.WINDOWS) do
		if w == window then
			store().window = window
			fire()
			return true
		end
	end
	return false
end

function Attendance.SetAuto(on)
	store().auto = on and true or false
	fire()
end

function Attendance.ToggleAuto()
	store().auto = not store().auto
	fire()
end

function Attendance.SetView(view)
	store().view = view
	fire()
end

------------------------------------------------------------------------
-- Reading the group
------------------------------------------------------------------------

-- Everyone in your party or raid: { { guid, name, classFile, level }, ... },
-- or nil and a message when you are not in a group.
function Attendance.ReadGroup()
	if not (IsInGroup and IsInGroup()) then
		return nil, "You are not in a party or raid."
	end
	local units = {}
	local function add(token)
		if UnitExists and not UnitExists(token) then
			return
		end
		local guid = UnitGUID(token)
		if guid then
			local _, classFile = UnitClass(token)
			units[#units + 1] = {
				guid = guid,
				name = UnitName(token),
				classFile = classFile,
				level = UnitLevel(token),
			}
		end
	end
	if IsInRaid and IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			add("raid" .. i)
		end
	else
		add("player")
		for i = 1, GetNumGroupMembers() - 1 do
			add("party" .. i)
		end
	end
	if #units == 0 then
		return nil, "The game did not list your group."
	end
	return units
end

------------------------------------------------------------------------
-- Recording
------------------------------------------------------------------------

-- units: { { guid, name, classFile, level } }. info: title, eventId, t (when
-- the raid started), signedUp ({ [guid] = true }) and source. A second
-- capture for the same event adds whoever joined later and never removes
-- anyone. Returns the raid and whether it was an update.
function Attendance.Record(units, info, now)
	now = now or time()
	local s = store()
	local raid = Attendance.FindByEvent(info.eventId)
	local updated = raid ~= nil
	if not raid then
		s.seq = s.seq + 1
		raid = {
			id = s.seq,
			t = info.t or now,
			title = info.title or "Raid",
			eventId = info.eventId,
			source = info.source or "manual",
			present = {},
			signedUp = {},
		}
		s.raids[#s.raids + 1] = raid
		table.sort(s.raids, function(a, b)
			if a.t ~= b.t then
				return a.t < b.t
			end
			return a.id < b.id
		end)
		while #s.raids > Attendance.CAP do
			table.remove(s.raids, 1)
		end
	end
	for _, u in ipairs(units) do
		if u.guid then
			raid.present[u.guid] =
				{ name = u.name, classFile = u.classFile, level = u.level }
		end
	end
	for guid in pairs(info.signedUp or {}) do
		raid.signedUp[guid] = true
	end
	fire()
	return raid, updated
end

-- Reads the group and records it. Returns the raid, an error message (when
-- nothing was recorded) and whether it updated an earlier record.
function Attendance.RecordGroup(info, now)
	local units, err = Attendance.ReadGroup()
	if not units then
		return nil, err
	end
	local raid, updated = Attendance.Record(units, info, now)
	return raid, nil, updated
end

-- Marks a member present (with their details) or absent in a record.
function Attendance.SetPresent(raidId, guid, present, who)
	local raid = Attendance.Get(raidId)
	if not raid then
		return false
	end
	if present then
		raid.present[guid] = who or raid.present[guid] or { name = "?" }
	else
		raid.present[guid] = nil
	end
	fire()
	return true
end

function Attendance.Delete(raidId)
	local raids = store().raids
	for i, raid in ipairs(raids) do
		if raid.id == raidId then
			table.remove(raids, i)
			fire()
			return true
		end
	end
	return false
end

------------------------------------------------------------------------
-- Numbers
------------------------------------------------------------------------

-- When a member joined: the log's join entry, else the first time we saw
-- them, else 0.
function Attendance.JoinedAt(guid)
	local entries = GL.Changelog.Entries()
	for i = #entries, 1, -1 do
		local e = entries[i]
		if e.guid == guid and e.kind == "joined" then
			return e.t
		end
	end
	local m = GL.db.members[guid]
	return (m and m.firstSeen) or 0
end

-- guildGuids: { [guid] = true } for the current roster.
-- Returns present, inGuild, guests, signedUp and the guids signed up but
-- not present.
function Attendance.Summary(raid, guildGuids)
	local s =
		{ present = 0, inGuild = 0, guests = 0, signedUp = 0, absent = {} }
	for guid in pairs(raid.present) do
		s.present = s.present + 1
		if guildGuids[guid] then
			s.inGuild = s.inGuild + 1
		else
			s.guests = s.guests + 1
		end
	end
	for guid in pairs(raid.signedUp) do
		s.signedUp = s.signedUp + 1
		if not raid.present[guid] then
			s.absent[#s.absent + 1] = guid
		end
	end
	return s
end

-- Attendance per person over the last `window` raids (0 or nil = all).
-- roster: entries with guid, name, classFile, level. ctx: alts and joinedAt
-- (a function guid -> time; defaults to JoinedAt). opts: window, groupAlts.
-- Returns rows sorted by rate, and the raids that were counted. Each row:
-- key, name, classFile, level, attended, eligible, pct, last, recent (one of
-- "yes", "no" or "na" per counted raid, oldest first).
function Attendance.Compute(raids, roster, ctx, opts)
	opts = opts or {}
	ctx = ctx or {}
	local alts = (opts.groupAlts ~= false) and ctx.alts or {}
	local joinedAt = ctx.joinedAt or Attendance.JoinedAt
	local isAway = ctx.isAway or (GL.Absences and GL.Absences.IsAway)

	local list = raids
	local window = opts.window or 0
	if window > 0 and #raids > window then
		list = {}
		for i = #raids - window + 1, #raids do
			list[#list + 1] = raids[i]
		end
	end

	local persons = {}
	for _, e in ipairs(roster) do
		local key = alts[e.guid] or e.guid
		local p = persons[key]
		if not p then
			p = { key = key, chars = {}, joined = math.huge }
			persons[key] = p
		end
		p.chars[#p.chars + 1] = e
		p.joined = math.min(p.joined, joinedAt(e.guid))
	end

	local rows = {}
	for key, p in pairs(persons) do
		local attended, eligible, last = 0, 0, nil
		local recent = {}
		for i, raid in ipairs(list) do
			local away = false
			if isAway then
				for _, c in ipairs(p.chars) do
					if isAway(c.guid, raid.t) then
						away = true
					end
				end
			end
			if raid.t >= p.joined - JOIN_SLACK and not away then
				eligible = eligible + 1
				local here = false
				for _, c in ipairs(p.chars) do
					if raid.present[c.guid] then
						here = true
					end
				end
				if here then
					attended = attended + 1
					last = raid.t
				end
				recent[i] = here and "yes" or "no"
			else
				recent[i] = "na"
			end
		end
		if eligible > 0 then
			local shown = p.chars[1]
			for _, c in ipairs(p.chars) do
				if c.guid == key then
					shown = c
				end
			end
			rows[#rows + 1] = {
				key = key,
				name = shown.name,
				classFile = shown.classFile,
				level = shown.level,
				attended = attended,
				eligible = eligible,
				pct = math.floor(attended / eligible * 100 + 0.5),
				last = last,
				recent = recent,
			}
		end
	end
	table.sort(rows, function(a, b)
		if a.pct ~= b.pct then
			return a.pct > b.pct
		end
		if a.eligible ~= b.eligible then
			return a.eligible > b.eligible
		end
		return a.name:lower() < b.name:lower()
	end)
	return rows, list
end

------------------------------------------------------------------------
-- Finding the event, and auto-record
------------------------------------------------------------------------

-- The scheduled event closest to now (within an hour either side), so a
-- record made by hand gets the right title and date. Returns nil if none.
function Attendance.NearestEvent(now)
	local best
	for _, ev in ipairs(GL.Schedule.Native.Upcoming(1, now)) do
		local gap = math.abs(ev.ts - now)
		if gap <= 3600 and (not best or gap < math.abs(best.ts - now)) then
			best = ev
		end
	end
	return best
end

-- Ten minutes after a scheduled event starts, record your group once, if
-- you are in one. Returns the new raid, or nil.
function Attendance.CheckAuto(now)
	now = now or time()
	if not store().auto or not (IsInGroup and IsInGroup()) then
		return nil
	end
	for _, ev in ipairs(GL.Schedule.Native.Upcoming(1, now)) do
		if now >= ev.ts + AUTO_DELAY and not Attendance.FindByEvent(ev.id) then
			local units = Attendance.ReadGroup()
			if units and #units >= 2 then
				local raid = Attendance.Record(units, {
					eventId = ev.id,
					title = ev.title,
					t = ev.ts,
					source = "auto",
				}, now)
				GL.Print(
					string.format(
						"Attendance recorded for %s: %d in the group.",
						ev.title,
						#units
					)
				)
				return raid
			end
		end
	end
	return nil
end

function Attendance.Init()
	local frame = CreateFrame("Frame")
	local since = 0
	frame:SetScript(
		"OnUpdate",
		GL.Perf.Wrap("Attendance tick", function(_, elapsed)
			since = since + elapsed
			if since >= TICK_SECONDS then
				since = 0
				pcall(Attendance.CheckAuto)
			end
		end)
	)
	Attendance.frame = frame
end
