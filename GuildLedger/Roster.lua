-- Roster data layer: reads the guild roster and provides filtering, sorting
-- and formatting. Filter, Sort, Summary and LastSeen work on plain tables so
-- they can be tested outside the game.
local _, GL = ...

local Roster = {}
GL.Roster = Roster

local HOURS_PER_DAY = 24
local HOURS_PER_MONTH = 730
local HOURS_PER_YEAR = 8760
local DAYS_SHOWN_AS_DAYS = 60

Roster.WARN_DAYS = 14
Roster.BAD_DAYS = 30

-- GetGuildRosterLastOnline returns years, months, days, hours.
function Roster.HoursSince(years, months, days, hours)
	return (years or 0) * HOURS_PER_YEAR
		+ (months or 0) * HOURS_PER_MONTH
		+ (days or 0) * HOURS_PER_DAY
		+ (hours or 0)
end

-- Reads one roster row into a plain table, or nil if the slot is empty.
-- Fields from GetGuildRosterInfo: name, rankName, rankIndex, level,
-- className, zone, note, officerNote, isOnline, status, classFile,
-- achievementPoints, achievementRank, isMobile, canSoR, repStanding, guid.
function Roster.ReadMember(index)
	local name, rankName, rankIndex, level, className, zone, note, officerNote, online, _, classFile, achPoints, _, isMobile, _, _, guid =
		GetGuildRosterInfo(index)
	if not name then
		return nil
	end
	local hours
	if not online and GetGuildRosterLastOnline then
		hours = Roster.HoursSince(GetGuildRosterLastOnline(index))
	end
	return {
		index = index,
		guid = guid or name,
		name = name,
		rank = rankName or "",
		rankIndex = rankIndex or 99,
		level = level or 0,
		class = className or "",
		classFile = classFile,
		zone = zone or "",
		note = note or "",
		officerNote = officerNote or "",
		online = online and true or false,
		mobile = isMobile and true or false,
		hoursOffline = hours,
		-- -1 means "no achievements" on this client
		achievementPoints = (achPoints and achPoints >= 0) and achPoints or nil,
	}
end

-- Remembers each member by GUID so we keep a first-seen date, and so names,
-- levels and ranks survive between sessions for the change log later.
function Roster.Remember(list, now)
	now = now or time()
	local members = GL.db.members
	for _, e in ipairs(list) do
		local m = members[e.guid]
		if not m then
			m = { firstSeen = now }
			members[e.guid] = m
		end
		m.name = e.name
		m.class = e.classFile or e.class
		m.level = e.level
		m.rank = e.rank
		m.rankIndex = e.rankIndex
		m.lastScan = now
		m.classFile = e.classFile
		m.note = e.note
		m.officerNote = e.officerNote
		m.missing, m.missingSince, m.left = nil, nil, nil
	end
end

function Roster.Scan()
	local list = {}
	local total = GetNumGuildMembers() or 0
	for i = 1, total do
		local e = Roster.ReadMember(i)
		if e then
			list[#list + 1] = e
		end
	end
	-- The change log compares against the remembered members, so it must
	-- run before Remember overwrites them.
	if GL.Changelog then
		GL.Changelog.Process(list)
	end
	Roster.Remember(list)
	return list
end

------------------------------------------------------------------------
-- Filtering and sorting
------------------------------------------------------------------------

local function haystack(e)
	return table
		.concat({
			e.name,
			e.rank,
			e.class,
			e.zone,
			e.note,
			e.officerNote,
			e.tagText or "",
			e.role or "",
			e.localNote or "",
		}, " ")
		:lower()
end

-- opts: search (text), onlineOnly (bool), rankIndex (number),
-- inactiveDays (number: offline for at least this many days).
function Roster.Filter(list, opts)
	opts = opts or {}
	local needle = (opts.search or ""):lower()
	local out = {}
	for _, e in ipairs(list) do
		local keep = true
		if opts.onlineOnly and not e.online then
			keep = false
		end
		if keep and opts.rankIndex and e.rankIndex ~= opts.rankIndex then
			keep = false
		end
		if keep and opts.role and (e.role or "unknown") ~= opts.role then
			keep = false
		end
		if keep and opts.inactiveDays then
			keep = not e.online
				and e.hoursOffline ~= nil
				and e.hoursOffline >= opts.inactiveDays * HOURS_PER_DAY
		end
		if keep and needle ~= "" then
			keep = haystack(e):find(needle, 1, true) ~= nil
		end
		if keep then
			out[#out + 1] = e
		end
	end
	return out
end

local function lastValue(e)
	if e.online then
		return -1
	end
	return e.hoursOffline or math.huge
end

local SORT_VALUES = {
	name = function(e)
		return e.name:lower()
	end,
	level = function(e)
		return e.level or 0
	end,
	rank = function(e)
		return e.rankIndex or 99
	end,
	zone = function(e)
		return (e.zone or ""):lower()
	end,
	last = lastValue,
	role = function(e)
		local order = { tank = 1, healer = 2, dps = 3 }
		return order[e.role] or 4
	end,
	-- alts sort below mains; mains sort by how many alts they have
	alts = function(e)
		if e.mainName then
			return -1
		end
		return e.altCount or 0
	end,
}

-- Sorts in place. Ties fall back to name, then GUID, so the order is stable.
function Roster.Sort(list, key, ascending)
	local value = SORT_VALUES[key] or SORT_VALUES.name
	table.sort(list, function(a, b)
		local va, vb = value(a), value(b)
		if va ~= vb then
			if ascending then
				return va < vb
			end
			return va > vb
		end
		local na, nb = a.name:lower(), b.name:lower()
		if na ~= nb then
			return na < nb
		end
		return tostring(a.guid) < tostring(b.guid)
	end)
	return list
end

------------------------------------------------------------------------
-- Summaries and formatting
------------------------------------------------------------------------

function Roster.Summary(list, inactiveDays)
	local summary = { total = #list, online = 0, inactive = 0 }
	local limit = (inactiveDays or Roster.BAD_DAYS) * HOURS_PER_DAY
	for _, e in ipairs(list) do
		if e.online then
			summary.online = summary.online + 1
		elseif e.hoursOffline and e.hoursOffline >= limit then
			summary.inactive = summary.inactive + 1
		end
	end
	return summary
end

-- Returns display text and a severity: "online", "warn", "bad" or nil.
function Roster.LastSeen(e)
	if e.online then
		return "online", "online"
	end
	local h = e.hoursOffline
	if not h then
		return "?", nil
	end
	local text
	if h < 1 then
		text = "<1h"
	elseif h < HOURS_PER_DAY then
		text = string.format("%dh", math.floor(h))
	elseif h < DAYS_SHOWN_AS_DAYS * HOURS_PER_DAY then
		text = string.format("%dd", math.floor(h / HOURS_PER_DAY))
	elseif h < HOURS_PER_YEAR then
		text = string.format("%dmo", math.floor(h / HOURS_PER_MONTH))
	else
		text = string.format("%dy", math.floor(h / HOURS_PER_YEAR))
	end
	local severity
	if h >= Roster.BAD_DAYS * HOURS_PER_DAY then
		severity = "bad"
	elseif h >= Roster.WARN_DAYS * HOURS_PER_DAY then
		severity = "warn"
	end
	return text, severity
end

-- Distinct ranks present in the list, ordered by rank index.
function Roster.Ranks(list)
	local seen, ranks = {}, {}
	for _, e in ipairs(list) do
		if not seen[e.rankIndex] then
			seen[e.rankIndex] = true
			ranks[#ranks + 1] = { index = e.rankIndex, name = e.rank }
		end
	end
	table.sort(ranks, function(a, b)
		return a.index < b.index
	end)
	return ranks
end
