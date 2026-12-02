-- Member profile data: local tags and notes (stored by GUID), plus a model
-- that gathers everything we know about one member for the profile panel.
-- Local data lives in GuildLedgerDB.profiles = { [guid] = { tags, note } }.
local _, GL = ...

local Profile = {}
GL.Profile = Profile

Profile.MAX_TAGS = 8
Profile.MAX_TAG_LEN = 16
Profile.MAX_NOTE = 300
local MAX_HISTORY = 6

local listeners = {}

local function profiles()
	return GL.db.profiles
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs after a tag or note changed.
function Profile.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

-- Returns the stored profile or an empty table (never stored, do not edit).
function Profile.Get(guid)
	return profiles()[guid] or {}
end

local function ensure(guid)
	local p = profiles()[guid]
	if not p then
		p = {}
		profiles()[guid] = p
	end
	return p
end

-- Drops a profile that no longer holds anything.
local function prune(guid)
	local p = profiles()[guid]
	if p and not p.note and not (p.tags and #p.tags > 0) then
		profiles()[guid] = nil
	end
end

local function normalizeTag(text)
	text = (text or ""):gsub("|", ""):lower():gsub("%s+", " ")
	text = text:gsub("^ ", ""):gsub(" $", "")
	return text:sub(1, Profile.MAX_TAG_LEN)
end

-- Returns true and the stored tag, or false and a reason
-- ("empty", "duplicate" or "limit").
function Profile.AddTag(guid, text)
	local tag = normalizeTag(text)
	if tag == "" then
		return false, "empty"
	end
	local tags = Profile.Get(guid).tags or {}
	for _, t in ipairs(tags) do
		if t == tag then
			return false, "duplicate"
		end
	end
	if #tags >= Profile.MAX_TAGS then
		return false, "limit"
	end
	local p = ensure(guid)
	p.tags = p.tags or {}
	table.insert(p.tags, tag)
	fire()
	return true, tag
end

function Profile.RemoveTag(guid, tag)
	local p = profiles()[guid]
	if not (p and p.tags) then
		return false
	end
	for i, t in ipairs(p.tags) do
		if t == tag then
			table.remove(p.tags, i)
			if #p.tags == 0 then
				p.tags = nil
			end
			prune(guid)
			fire()
			return true
		end
	end
	return false
end

-- An empty or blank note clears it.
function Profile.SetNote(guid, text)
	text = (text or ""):sub(1, Profile.MAX_NOTE)
	if text:match("%S") then
		ensure(guid).note = text
	elseif profiles()[guid] then
		profiles()[guid].note = nil
		prune(guid)
	end
	fire()
end

-- Which role a tag names, if any ("tank", "healer" or "dps").
local function roleOfTag(tag)
	if tag:find("tank", 1, true) then
		return "tank"
	end
	if tag:find("heal", 1, true) then
		return "healer"
	end
	if tag:find("dps", 1, true) or tag:find("damage", 1, true) then
		return "dps"
	end
	return nil
end

-- The role set by your tags for this member, or nil.
function Profile.RoleTag(guid)
	for _, tag in ipairs(Profile.Get(guid).tags or {}) do
		local role = roleOfTag(tag)
		if role then
			return role
		end
	end
	return nil
end

-- Sets (or with nil, clears) the member's role. The role lives in the tags
-- ("tank", "healer", "dps"), so search and sign-ups see it too. Returns true,
-- or false and a reason from AddTag.
function Profile.SetRole(guid, role)
	local p = profiles()[guid]
	if p and p.tags then
		for i = #p.tags, 1, -1 do
			if roleOfTag(p.tags[i]) then
				table.remove(p.tags, i)
			end
		end
		if #p.tags == 0 then
			p.tags = nil
		end
	end
	if role then
		return Profile.AddTag(guid, role)
	end
	prune(guid)
	fire()
	return true
end

-- Sets tagText and localNote on roster entries so search can use them.
function Profile.Annotate(list)
	for _, e in ipairs(list) do
		local p = profiles()[e.guid]
		e.tagText = (p and p.tags) and table.concat(p.tags, " ") or ""
		e.localNote = (p and p.note) or ""
		e.away = GL.Absences.IsAway(e.guid, time()) ~= nil
		-- role: your tag first, then a guess from the class
		e.role, e.roleSource = GL.Signups.RoleOf(e.classFile, e.tagText, nil)
	end
end

------------------------------------------------------------------------
-- The model behind the panel
------------------------------------------------------------------------

local function className(file, fallback)
	if
		file
		and LOCALIZED_CLASS_NAMES_MALE
		and LOCALIZED_CLASS_NAMES_MALE[file]
	then
		return LOCALIZED_CLASS_NAMES_MALE[file]
	end
	if file and file ~= "" then
		return file:sub(1, 1):upper() .. file:sub(2):lower()
	end
	return fallback or ""
end

-- Gathers what we know about a member. `list` is the current roster (with
-- Roster.ReadMember fields). Members who left are described from what was
-- remembered. Returns nil for a GUID we have never seen.
function Profile.Build(guid, list)
	local byGuid = {}
	for _, e in ipairs(list or {}) do
		byGuid[e.guid] = e
	end
	local e, m = byGuid[guid], GL.db.members[guid]
	if not e and not m then
		return nil
	end
	local function nameOf(g)
		if byGuid[g] then
			return byGuid[g].name
		end
		local known = GL.db.members[g]
		return known and known.name or "?"
	end
	local stored = Profile.Get(guid)
	local model = {
		guid = guid,
		entry = e,
		inRoster = e ~= nil,
		name = e and e.name or m.name or "?",
		level = e and e.level or m.level or 0,
		class = e and e.class or className(m.classFile or m.class),
		classFile = e and e.classFile or (m and (m.classFile or m.class)),
		rank = e and e.rank or (m and m.rank) or "",
		zone = e and e.zone or "",
		note = e and e.note or (m and m.note) or "",
		officerNote = e and e.officerNote or (m and m.officerNote) or "",
		firstSeen = m and m.firstSeen,
		leftAt = m and m.left,
		tags = {},
		localNote = stored.note or "",
		rankHistory = {},
		altNames = {},
	}
	for _, t in ipairs(stored.tags or {}) do
		model.tags[#model.tags + 1] = t
	end

	model.away = GL.Absences.IsAway(guid, time())
	local main = GL.Alts.MainOf(guid)
	if main then
		model.mainName = nameOf(main)
	end
	for alt, mainGuid in pairs(GL.db.alts) do
		if mainGuid == guid then
			model.altNames[#model.altNames + 1] = nameOf(alt)
		end
	end
	table.sort(model.altNames)

	-- Newest first; the log only goes back to when the addon started.
	local entries = GL.Changelog.Entries()
	for i = #entries, 1, -1 do
		local c = entries[i]
		if c.guid == guid then
			local isRank = c.kind == "promoted" or c.kind == "demoted"
			if isRank and #model.rankHistory < MAX_HISTORY then
				model.rankHistory[#model.rankHistory + 1] =
					{ t = c.t, kind = c.kind, from = c.from, to = c.to }
			elseif c.kind == "joined" and not model.joinedAt then
				model.joinedAt = c.t
			end
		end
	end
	return model
end

local function day(t)
	return date("%Y-%m-%d", t)
end

-- Turns a model into the text lines the panel shows.
function Profile.Lines(model)
	local lines = {}
	lines.subtitle =
		string.format("Level %d %s - %s", model.level, model.class, model.rank)

	if model.inRoster then
		if model.entry.online then
			lines.status = "Online"
				.. (model.zone ~= "" and (" - " .. model.zone) or "")
		else
			local text = GL.Roster.LastSeen(model.entry)
			if text == "?" then
				lines.status = "Last seen: unknown"
			elseif text == "<1h" then
				lines.status = "Last seen: under an hour ago"
			else
				lines.status = "Last seen: " .. text .. " ago"
			end
		end
	elseif model.leftAt then
		lines.status = "Left the guild " .. day(model.leftAt)
	else
		lines.status = "Not in the guild roster"
	end

	if model.joinedAt then
		lines.joined = "Joined: " .. day(model.joinedAt)
	elseif model.firstSeen then
		lines.joined = "First seen by GuildLedger: " .. day(model.firstSeen)
	else
		lines.joined = "Join date unknown"
	end

	lines.away = model.away and GL.Absences.UntilText(model.away) or ""
	if model.mainName then
		lines.alts = "Alt of " .. model.mainName
	elseif #model.altNames > 0 then
		lines.alts = "Alts: " .. table.concat(model.altNames, ", ")
	else
		lines.alts = "No alts linked"
	end

	lines.history = {}
	for _, h in ipairs(model.rankHistory) do
		lines.history[#lines.history + 1] = string.format(
			"%s  %s -> %s  (%s)",
			date("%m-%d", h.t),
			h.from,
			h.to,
			h.kind
		)
	end
	if #lines.history == 0 then
		lines.history[1] = "No rank changes recorded yet"
	end

	lines.notes = {}
	if model.note ~= "" then
		lines.notes[#lines.notes + 1] = "Note: " .. model.note
	end
	if model.officerNote ~= "" then
		lines.notes[#lines.notes + 1] = "Officer: " .. model.officerNote
	end
	if #lines.notes == 0 then
		lines.notes[1] = "No guild notes"
	end
	return lines
end
