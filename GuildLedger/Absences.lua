-- Away notices: who told you they will be away, and when. Local only.
-- Dates are stored as "YYYY-MM-DD" text, so they sort and compare simply.
local _, GL = ...

local Absences = {}
GL.Absences = Absences

Absences.NOTE_MAX = 80
local DAY = 86400
local KEEP_DAYS = 60

local listeners = {}

local function store()
	return GL.db.absences
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs when an absence is added or removed.
function Absences.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

-- "2026-12-20" for a time, or the text itself if it already is one.
function Absences.DayOf(when)
	if type(when) == "string" then
		return when
	end
	return date("%Y-%m-%d", when or time())
end

function Absences.ValidDay(text)
	if type(text) ~= "string" then
		return false
	end
	local y, m, d = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
	if not y then
		return false
	end
	m, d = tonumber(m), tonumber(d)
	return m >= 1 and m <= 12 and d >= 1 and d <= 31
end

-- A day table { year, month, day } as text.
function Absences.DayText(t)
	return string.format("%04d-%02d-%02d", t.year, t.month, t.day)
end

local function prune(now)
	local cut = Absences.DayOf((now or time()) - KEEP_DAYS * DAY)
	for guid, list in pairs(store()) do
		for i = #list, 1, -1 do
			if list[i].to < cut then
				table.remove(list, i)
			end
		end
		if #list == 0 then
			store()[guid] = nil
		end
	end
end

function Absences.Add(guid, from, to, note, now)
	if not guid or guid == "" then
		return nil, "Pick a member first."
	end
	if not Absences.ValidDay(from) or not Absences.ValidDay(to) then
		return nil, "Pick both dates."
	end
	if to < from then
		return nil, "The end date is before the start date."
	end
	note = tostring(note or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if #note > Absences.NOTE_MAX then
		return nil, "Notes can be at most " .. Absences.NOTE_MAX .. " letters."
	end
	prune(now)
	local list = store()[guid] or {}
	store()[guid] = list
	local entry = { from = from, to = to, note = note }
	list[#list + 1] = entry
	table.sort(list, function(a, b)
		return a.from < b.from
	end)
	fire()
	return entry
end

function Absences.Remove(guid, entry)
	local list = store()[guid]
	if not list then
		return false
	end
	for i, e in ipairs(list) do
		if e == entry then
			table.remove(list, i)
			if #list == 0 then
				store()[guid] = nil
			end
			fire()
			return true
		end
	end
	return false
end

-- A member's notices, earliest first.
function Absences.For(guid)
	return store()[guid] or {}
end

local function covering(guid, day)
	for _, e in ipairs(store()[guid] or {}) do
		if e.from <= day and day <= e.to then
			return e
		end
	end
	return nil
end

-- The notice covering this day for a member or the main they are linked to,
-- or nil. when: a time or "YYYY-MM-DD".
function Absences.IsAway(guid, when)
	if not guid then
		return nil
	end
	local day = Absences.DayOf(when)
	local found = covering(guid, day)
	if found then
		return found
	end
	local main = GL.Alts and GL.Alts.MainOf(guid)
	if main then
		return covering(main, day)
	end
	return nil
end

-- Notices that are running or start within `days` days, soonest first.
-- Rows: guid, name, from, to, note.
function Absences.Upcoming(days, now)
	now = now or time()
	local today = Absences.DayOf(now)
	local last = Absences.DayOf(now + days * DAY)
	local out = {}
	for guid, list in pairs(store()) do
		local m = GL.db.members[guid]
		for _, e in ipairs(list) do
			if e.to >= today and e.from <= last then
				out[#out + 1] = {
					guid = guid,
					name = m and m.name or "?",
					from = e.from,
					to = e.to,
					note = e.note,
				}
			end
		end
	end
	table.sort(out, function(a, b)
		if a.from ~= b.from then
			return a.from < b.from
		end
		return a.name:lower() < b.name:lower()
	end)
	return out
end

-- "Away until 12-20".
function Absences.UntilText(entry)
	return "Away until " .. entry.to:sub(6)
end
