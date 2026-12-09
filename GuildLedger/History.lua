-- Daily snapshots of the guild (members, online, inactive), kept for 90 days,
-- and the counts the Overview tab draws.
local _, GL = ...

local History = {}
GL.History = History

History.DAYS_KEPT = 90
local DAY = 86400
local LEVEL_STEP = 10

local function store()
	return GL.db.history
end

local function dayKey(t)
	return date("%Y-%m-%d", t)
end
History.DayKey = dayKey

-- "12 Nov": day then month, no leading zero (month in the client's language).
function History.ShortDate(t)
	return string.format("%d %s", tonumber(date("%d", t)), date("%b", t))
end

-- Notes today's numbers from a roster list. The busiest online count of the
-- day is kept; total and inactive are the latest.
function History.Record(list, now)
	now = now or time()
	if #list == 0 then
		return nil
	end
	local s = GL.Roster.Summary(list)
	local db = store()
	local key = dayKey(now)
	local day = db.days[key]
	if not day then
		day = { total = 0, online = 0, inactive = 0 }
		db.days[key] = day
		db.order[#db.order + 1] = key
		table.sort(db.order)
	end
	day.total, day.inactive = s.total, s.inactive
	day.online = math.max(day.online, s.online)
	while #db.order > History.DAYS_KEPT do
		db.days[table.remove(db.order, 1)] = nil
	end
	return day
end

-- The last n days ending today, oldest first. A day with no snapshot is nil.
function History.Series(field, n, now)
	now = now or time()
	local out = {}
	for i = n - 1, 0, -1 do
		local day = store().days[dayKey(now - i * DAY)]
		out[#out + 1] = day and day[field] or false
	end
	return out
end

-- Change between the first and last known value in the last n days, or nil
-- with fewer than two snapshots.
function History.Trend(field, n, now)
	local first, last, count
	count = 0
	for _, v in ipairs(History.Series(field, n, now)) do
		if v then
			first = first or v
			last = v
			count = count + 1
		end
	end
	if count < 2 then
		return nil
	end
	return last - first
end

-- Joins and leaves in the change log during the last `days` days.
function History.Events(days, now)
	now = now or time()
	local out = { joined = 0, left = 0 }
	local since = now - days * DAY
	for _, e in ipairs(GL.Changelog.Entries()) do
		if e.t >= since then
			if e.kind == "joined" or e.kind == "rejoined" then
				out.joined = out.joined + 1
			elseif e.kind == "left" then
				out.left = out.left + 1
			end
		end
	end
	return out
end

local function sortedPairsByCount(counts)
	local rows = {}
	for k, v in pairs(counts) do
		rows[#rows + 1] = { key = k, count = v }
	end
	table.sort(rows, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return tostring(a.key) < tostring(b.key)
	end)
	return rows
end

-- Counts for the Overview: classes (most first), levels in steps of 10, and
-- roles from a Roles.Compose result (nil to skip).
function History.Breakdown(list, composed)
	local classes, levels = {}, {}
	for _, e in ipairs(list) do
		local c = e.classFile or e.class or "?"
		classes[c] = (classes[c] or 0) + 1
		local bucket = math.floor(math.max(1, e.level or 1) / LEVEL_STEP)
		levels[bucket] = (levels[bucket] or 0) + 1
	end
	local levelRows = {}
	local top = 0
	for b in pairs(levels) do
		top = math.max(top, b)
	end
	for b = 0, top do
		local from = math.max(1, b * LEVEL_STEP)
		levelRows[#levelRows + 1] = {
			label = b == 0 and "1-9"
				or string.format("%d-%d", from, from + LEVEL_STEP - 1),
			count = levels[b] or 0,
		}
	end
	local roles
	if composed then
		roles = {
			{ label = "Tanks", count = composed.counts.tank },
			{ label = "Healers", count = composed.counts.healer },
			{ label = "DPS", count = composed.counts.dps },
		}
	end
	return {
		classes = sortedPairsByCount(classes),
		levels = levelRows,
		roles = roles,
	}
end

-- Names to look at first: officers (rank at or above the cut) offline for
-- at least `days` days, longest away first.
function History.Attention(list, officerRank, days, limit)
	local out = {}
	for _, e in ipairs(list) do
		if
			not e.online
			and e.rankIndex <= officerRank
			and e.hoursOffline
			and e.hoursOffline >= days * 24
		then
			out[#out + 1] = e
		end
	end
	table.sort(out, function(a, b)
		return a.hoursOffline > b.hoursOffline
	end)
	local trimmed = {}
	for i = 1, math.min(limit or 3, #out) do
		trimmed[i] = out[i]
	end
	return trimmed, #out
end
