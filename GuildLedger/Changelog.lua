-- Change log: compares each roster scan with what we remembered about every
-- member (by GUID) and records joins, leaves, rank changes, level-ups, name
-- changes and note edits. Entries are stored in GuildLedgerDB.log.
--
-- Process(list, now) must run BEFORE Roster.Remember updates the stored
-- members, because it compares the two.
local _, GL = ...

local Changelog = {}
GL.Changelog = Changelog

Changelog.CAP = 500
-- A member must be missing from scans for this long (seconds), over at least
-- two scans, before we report that they left. Partial roster loads at login
-- would otherwise look like mass departures.
Changelog.LEAVE_GRACE = 120
local MIN_LIST_FRACTION = 0.5
local MAX_TEXT = 60

local listeners = {}

-- Filter categories used by the Log tab. The first has no kinds (= all).
Changelog.CATEGORIES = {
	{ key = "all", label = "All changes" },
	{
		key = "members",
		label = "Joins and leaves",
		kinds = { joined = true, left = true, rejoined = true, renamed = true },
	},
	{
		key = "ranks",
		label = "Rank changes",
		kinds = { promoted = true, demoted = true },
	},
	{ key = "levels", label = "Level-ups", kinds = { level = true } },
	{
		key = "notes",
		label = "Note edits",
		kinds = { note = true, officerNote = true },
	},
}

local function log()
	return GL.db.log
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs after new entries were added.
function Changelog.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

function Changelog.Entries()
	return log().entries
end

-- Adds one entry. kind: joined, left, rejoined, promoted, demoted, level,
-- renamed, note, officerNote. from/to carry the old and new value.
function Changelog.Add(kind, guid, name, from, to, now)
	local l = log()
	l.seq = l.seq + 1
	l.entries[#l.entries + 1] = {
		id = l.seq,
		t = now or time(),
		kind = kind,
		guid = guid,
		name = name,
		from = from,
		to = to,
	}
	while #l.entries > Changelog.CAP do
		table.remove(l.entries, 1)
	end
	if (kind == "joined" or kind == "rejoined") and GL.Blocklist then
		local item, matched = GL.Blocklist.Match(name, guid)
		if item then
			GL.Print(
				"|cffff4040"
					.. tostring(name)
					.. " joined the guild.|r "
					.. GL.Blocklist.Describe(item, matched, name)
					.. "."
			)
		end
	end
end

function Changelog.Unseen()
	local l = log()
	return math.max(0, l.seq - l.seen)
end

function Changelog.MarkSeen()
	local l = log()
	if l.seen ~= l.seq then
		l.seen = l.seq
		fire()
	end
end

------------------------------------------------------------------------
-- Detecting changes
------------------------------------------------------------------------

-- Compares the scan with the remembered members and records what changed.
-- Returns the number of entries added. The very first scan (nothing
-- remembered yet) is a baseline and records nothing.
function Changelog.Process(list, now)
	now = now or time()
	local members = GL.db.members
	local baseline = next(members) == nil
	local added = 0
	local function add(kind, e, from, to)
		Changelog.Add(kind, e.guid, e.name, from, to, now)
		added = added + 1
	end

	local seen = {}
	for _, e in ipairs(list) do
		seen[e.guid] = true
		local m = members[e.guid]
		if not m then
			if not baseline then
				add("joined", e)
			end
		else
			if m.left then
				add("rejoined", e)
			end
			if m.name and m.name ~= e.name then
				add("renamed", e, m.name, e.name)
			end
			if m.rankIndex and e.rankIndex ~= m.rankIndex then
				local kind = e.rankIndex < m.rankIndex and "promoted"
					or "demoted"
				add(kind, e, m.rank, e.rank)
			end
			if m.level and e.level > m.level then
				add("level", e, m.level, e.level)
			end
			-- Records saved before notes were remembered have nil notes;
			-- they are filled in silently by Roster.Remember.
			if m.note ~= nil and m.note ~= e.note then
				add("note", e, m.note, e.note)
			end
			if m.officerNote ~= nil and m.officerNote ~= e.officerNote then
				add("officerNote", e, m.officerNote, e.officerNote)
			end
		end
	end

	-- Leaves: only trust the scan when it looks complete.
	local known = 0
	for _, m in pairs(members) do
		if not m.left then
			known = known + 1
		end
	end
	if #list >= 2 and #list >= known * MIN_LIST_FRACTION then
		for guid, m in pairs(members) do
			if not seen[guid] and not m.left then
				m.missing = (m.missing or 0) + 1
				m.missingSince = m.missingSince or now
				if
					m.missing >= 2
					and now - m.missingSince >= Changelog.LEAVE_GRACE
				then
					Changelog.Add("left", guid, m.name or "?", nil, nil, now)
					added = added + 1
					m.left = now
				end
			end
		end
	end

	if added > 0 then
		fire()
	end
	return added
end

------------------------------------------------------------------------
-- Display helpers
------------------------------------------------------------------------

local function clip(text)
	text = tostring(text or "")
	if text == "" then
		return "(empty)"
	end
	if #text > MAX_TEXT then
		return text:sub(1, MAX_TEXT - 3) .. "..."
	end
	return text
end

function Changelog.Describe(entry)
	local k, name = entry.kind, entry.name or "?"
	if k == "joined" then
		return name .. " joined the guild"
	elseif k == "left" then
		return name .. " left or was removed"
	elseif k == "rejoined" then
		return name .. " is back in the guild"
	elseif k == "promoted" or k == "demoted" then
		return string.format("%s %s: %s -> %s", name, k, entry.from, entry.to)
	elseif k == "level" then
		return string.format(
			"%s reached level %d (was %d)",
			name,
			entry.to,
			entry.from
		)
	elseif k == "renamed" then
		return string.format("%s was renamed to %s", entry.from, entry.to)
	elseif k == "note" or k == "officerNote" then
		local label = k == "note" and "note" or "officer note"
		return string.format(
			'%s %s: "%s" -> "%s"',
			name,
			label,
			clip(entry.from),
			clip(entry.to)
		)
	end
	return name .. " " .. tostring(k)
end

-- Newest first, optionally limited to a category key from CATEGORIES.
function Changelog.Filtered(categoryKey)
	local kinds
	for _, c in ipairs(Changelog.CATEGORIES) do
		if c.key == categoryKey then
			kinds = c.kinds
		end
	end
	local out = {}
	local entries = log().entries
	for i = #entries, 1, -1 do
		local e = entries[i]
		if not kinds or kinds[e.kind] then
			out[#out + 1] = e
		end
	end
	return out
end

------------------------------------------------------------------------
-- Background scanning, so changes are caught while you play
------------------------------------------------------------------------

local SCAN_DELAY = 2
local LOGIN_DELAY = 5

function Changelog.Init()
	local pending = false
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("GUILD_ROSTER_UPDATE")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(LOGIN_DELAY, function()
				local request = (C_GuildInfo and C_GuildInfo.GuildRoster)
					or GuildRoster
				if request and IsInGuild() then
					pcall(request)
				end
			end)
			return
		end
		if pending or not IsInGuild() then
			return
		end
		pending = true
		C_Timer.After(SCAN_DELAY, function()
			pending = false
			GL.Roster.Scan()
		end)
	end)

	-- Keep the launcher's attention dot in step with unread entries.
	local function updateDot()
		if GL.Launcher and GL.Launcher.SetAttention then
			GL.Launcher.SetAttention(Changelog.Unseen() > 0)
		end
	end
	Changelog.Subscribe(updateDot)
	updateDot()
end
