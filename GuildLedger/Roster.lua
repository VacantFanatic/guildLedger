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
	-- luacheck: push ignore 631
	local name, rankName, rankIndex, level, className, zone, note, officerNote, online, _, classFile, achPoints, _, isMobile, _, _, guid =
		GetGuildRosterInfo(index)
	-- luacheck: pop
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
	if GL.History then
		GL.History.Record(list)
	end
	if GL.Activity then
		GL.Activity.Record(list)
	end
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

-- Online, or seen within `days` days.
function Roster.IsActive(e, days)
	return e.online or (e.hoursOffline ~= nil and e.hoursOffline < days * 24)
end

-- Rank index of a guild member by guid (0 is the guild master), or nil when
-- they are not (or no longer) in the guild.
function Roster.RankOf(guid)
	local m = GL.db.members[guid]
	if m and not m.left then
		return m.rankIndex
	end
	return nil
end

-- Where a member would go when moved one rank up or down. Rank 0 is the
-- guild master and a bigger number is a lower rank; you can only change
-- members below your own rank, and only to a rank below yours. Returns the
-- new rank index, or nil and the reason. An unknown own rank (nil) is left
-- for the game to judge.
function Roster.RankChange(target, mine, maxIndex, direction)
	if mine ~= nil and target <= mine then
		return nil, "You can only change ranks below your own."
	end
	if direction == "promote" then
		local new = target - 1
		if new < 1 then
			return nil, "Nobody can be promoted to guild master here."
		end
		if mine ~= nil and new <= mine then
			return nil, "You can only promote to ranks below yours."
		end
		return new
	end
	local new = target + 1
	if maxIndex ~= nil and new > maxIndex then
		return nil, "Already at the lowest rank."
	end
	return new
end

-- The name of a rank index: the guild's own list when the game has it, else
-- a name seen on the roster.
function Roster.RankName(index, list)
	if type(GuildControlGetRankName) == "function" then
		local name = GuildControlGetRankName(index + 1)
		if name and name ~= "" then
			return name
		end
	end
	for _, e in ipairs(list or {}) do
		if e.rankIndex == index then
			return e.rank
		end
	end
	return "rank " .. index
end

-- The lowest rank index in the guild.
function Roster.MaxRankIndex(list)
	if type(GuildControlGetNumRanks) == "function" then
		local n = GuildControlGetNumRanks()
		if type(n) == "number" and n > 0 then
			return n - 1
		end
	end
	local max
	for _, e in ipairs(list or {}) do
		if
			e.rankIndex
			and e.rankIndex < 99
			and (not max or e.rankIndex > max)
		then
			max = e.rankIndex
		end
	end
	return max
end

-- Moves a member one rank "promote" or "demote". Returns true, or false and
-- a message.
function Roster.ChangeRank(name, direction)
	local call = direction == "promote" and GuildPromote or GuildDemote
	local can = direction == "promote" and CanGuildPromote or CanGuildDemote
	if type(call) ~= "function" then
		return false, "Changing ranks is not available in this client."
	end
	if type(can) == "function" then
		local okCan, allowed = pcall(can)
		if okCan and allowed == false then
			return false,
				"Your guild rank does not allow "
					.. (direction == "promote" and "promoting." or "demoting.")
		end
	end
	local ok, err = pcall(call, name)
	if not ok then
		return false, direction .. " failed: " .. tostring(err)
	end
	return true
end

-- Members at or above this rank index count as officers.
function Roster.OfficerRank()
	return GL.db.polls.officerRank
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

Roster.EXPORT_FORMATS = {
	{ key = "csv", label = "CSV" },
	{ key = "text", label = "Plain text" },
}

local EXPORT_HEADERS =
	{ "Name", "Class", "Level", "Rank", "Last seen", "Days offline", "Note" }

local function exportCells(e)
	local seen = Roster.LastSeen(e)
	local days = ""
	if e.online then
		days = "0"
	elseif e.hoursOffline then
		days = tostring(math.floor(e.hoursOffline / HOURS_PER_DAY))
	end
	return {
		e.name or "",
		e.class or "",
		tostring(e.level or ""),
		e.rank or "",
		seen,
		days,
		e.note or "",
	}
end

local function csvCell(value)
	if value:find('[,"\n\r]') then
		return '"' .. value:gsub('"', '""') .. '"'
	end
	return value
end

-- The rows as text to copy out of the game. format: "csv" or "text".
-- Skips rows that are only shown for context (alt grouping).
function Roster.ExportText(list, format)
	local rows = {}
	for _, e in ipairs(list) do
		if not e.contextOnly then
			rows[#rows + 1] = exportCells(e)
		end
	end
	local lines = {}
	if format == "text" then
		local widths = {}
		for i, h in ipairs(EXPORT_HEADERS) do
			widths[i] = #h
		end
		for _, r in ipairs(rows) do
			for i, v in ipairs(r) do
				widths[i] = math.max(widths[i], #v)
			end
		end
		local function line(cells)
			local parts = {}
			for i, v in ipairs(cells) do
				parts[i] = i == #cells and v
					or (v .. string.rep(" ", widths[i] - #v))
			end
			return table.concat(parts, "  ")
		end
		lines[1] = line(EXPORT_HEADERS)
		for _, r in ipairs(rows) do
			lines[#lines + 1] = line(r)
		end
	else
		local function line(cells)
			local parts = {}
			for i, v in ipairs(cells) do
				parts[i] = csvCell(v)
			end
			return table.concat(parts, ",")
		end
		lines[1] = line(EXPORT_HEADERS)
		for _, r in ipairs(rows) do
			lines[#lines + 1] = line(r)
		end
	end
	return table.concat(lines, "\n"), #rows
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
