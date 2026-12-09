-- Sign-up model: turns the invites of an opened calendar event plus the
-- guild roster into counts, roles, role fit and a "not signed up" list.
--
-- Facts from in-game probes (WoW: Forever 1.60.1):
--   * An opened guild event lists only the people who responded (the
--     creator is "Confirmed"); everyone else has to come from the roster.
--   * Each invite has name, guid, level, className, classFilename,
--     inviteStatus, inviteIsMine, modStatus and notes, but no role.
--   * GetEventInfo returns the description we wrote, including the
--     "Needs: N tanks, N healers, N DPS" line.
local _, GL = ...

local Signups = {}
GL.Signups = Signups

local DEFAULT_INACTIVE_DAYS = 14

-- Calendar status codes (Enum.CalendarStatus) -> text and a group:
-- yes (coming), maybe, no, none (no real answer).
local STATUS = {
	[0] = { "Invited", "none" },
	[1] = { "Available", "yes" },
	[2] = { "Declined", "no" },
	[3] = { "Confirmed", "yes" },
	[4] = { "Out", "no" },
	[5] = { "Standby", "maybe" },
	[6] = { "Signed up", "yes" },
	[7] = { "Not signed up", "none" },
	[8] = { "Tentative", "maybe" },
}

Signups.GROUP_ORDER = { yes = 1, maybe = 2, no = 3, none = 4 }

function Signups.StatusInfo(code)
	local s = STATUS[code]
	if s then
		return s[1], s[2]
	end
	return "Status " .. tostring(code), "none"
end

------------------------------------------------------------------------
-- Roles
------------------------------------------------------------------------

-- Classes with one sensible role. Hybrids are left for tags or notes.
local CLASS_ROLES = {
	ROGUE = "dps",
	MAGE = "dps",
	WARLOCK = "dps",
	HUNTER = "dps",
	PRIEST = "healer",
}

local function textRole(text)
	text = (text or ""):lower()
	if text:find("tank", 1, true) then
		return "tank"
	end
	if text:find("heal", 1, true) then
		return "healer"
	end
	if text:find("dps", 1, true) or text:find("damage", 1, true) then
		return "dps"
	end
	return nil
end

-- Returns role ("tank", "healer", "dps" or nil) and where it came from
-- ("tag", "note" or "class"). Your own tags win, then the sign-up note.
function Signups.RoleOf(classFile, tagText, notes)
	local role = textRole(tagText)
	if role then
		return role, "tag"
	end
	role = textRole(notes)
	if role then
		return role, "note"
	end
	role = CLASS_ROLES[classFile]
	if role then
		return role, "class"
	end
	return nil, nil
end

-- Counts of an open event's invites by group: { yes, maybe, no, none }.
function Signups.Counts(invites)
	local counts = { yes = 0, maybe = 0, no = 0, none = 0 }
	for _, inv in ipairs(invites or {}) do
		local _, group = Signups.StatusInfo(inv.inviteStatus)
		counts[group] = (counts[group] or 0) + 1
	end
	return counts
end

-- Reads "Needs: 4 tanks, 10 healers, 26 DPS" from an event description.
function Signups.ParseNeeds(description)
	local t, h, d = (description or ""):lower():match(
		"needs:%s*(%d+)%s*tanks?%s*,%s*(%d+)%s*healers?%s*,%s*(%d+)%s*dps"
	)
	if t then
		return { tank = tonumber(t), healer = tonumber(h), dps = tonumber(d) }
	end
	return nil
end

local FIT_ROLES = {
	{ key = "tank", label = "Tanks" },
	{ key = "healer", label = "Healers" },
	{ key = "dps", label = "DPS" },
}

-- needs and have: { tank, healer, dps }. Returns per-role
-- { key, label, need, have, short } rows.
function Signups.RoleFit(needs, have)
	local rows = {}
	for _, r in ipairs(FIT_ROLES) do
		local need, got = needs[r.key] or 0, have[r.key] or 0
		rows[#rows + 1] = {
			key = r.key,
			label = r.label,
			need = need,
			have = got,
			short = math.max(0, need - got),
			-- how full the bar is, 0 to 1
			fraction = need > 0 and math.min(1, got / need) or 1,
		}
	end
	return rows
end

-- "Tanks 2/4 - Healers 5/10 - DPS 14/26"
function Signups.FitText(fit)
	local parts = {}
	for _, r in ipairs(fit) do
		parts[#parts + 1] = string.format("%s %d/%d", r.label, r.have, r.need)
	end
	return table.concat(parts, " - ")
end

------------------------------------------------------------------------
-- The model
------------------------------------------------------------------------

local function tagText(profiles, guid)
	local p = profiles[guid]
	return (p and p.tags) and table.concat(p.tags, " ") or ""
end

-- data: { info, invites } as read from the opened event. ctx: roster (list of
-- entries), alts ({ [altGuid] = mainGuid }), profiles ({ [guid] = ... }) and
-- an optional inactiveDays. Returns:
--   counts   { yes, maybe, no, none }
--   rows     invites sorted by answer then name
--   roles    role counts of the people who are coming (yes)
--   needs    parsed from the description, or nil
--   fit      RoleFit rows, or nil
--   mine     the row of the player looking at it, or nil
--   notSignedUp  active roster members with no answer (alts of someone who
--                answered do not count)
function Signups.Build(data, ctx)
	local roster = ctx.roster or {}
	local alts = ctx.alts or {}
	local profiles = ctx.profiles or {}
	local activeDays = ctx.inactiveDays or DEFAULT_INACTIVE_DAYS

	local byGuid = {}
	for _, e in ipairs(roster) do
		byGuid[e.guid] = e
	end

	local model = {
		counts = { yes = 0, maybe = 0, no = 0, none = 0 },
		rows = {},
		roles = { tank = 0, healer = 0, dps = 0, unassigned = 0 },
		notSignedUp = {},
		away = {},
	}
	local answered = {}
	local myGuid = UnitGUID and UnitGUID("player")
	local myName = UnitName and UnitName("player")
	for _, inv in ipairs(data.invites or {}) do
		local statusText, group = Signups.StatusInfo(inv.inviteStatus)
		-- A sign-up made in the game's own calendar can reach us before the
		-- client has resolved the character: fill the gaps from the roster.
		local member = inv.guid and byGuid[inv.guid]
		local classFile = inv.classFilename or (member and member.classFile)
		local role, source =
			Signups.RoleOf(classFile, tagText(profiles, inv.guid), inv.notes)
		local name = inv.name or (member and member.name) or "?"
		local isMine = inv.inviteIsMine
			or (myGuid ~= nil and inv.guid == myGuid)
			or (myName ~= nil and inv.name == myName)
		local row = {
			name = name,
			guid = inv.guid,
			classFile = classFile,
			className = inv.className,
			level = inv.level or (member and member.level) or 0,
			status = inv.inviteStatus,
			statusText = statusText,
			group = group,
			role = role,
			roleSource = source,
			notes = inv.notes or "",
			mine = isMine and true or false,
			inGuild = byGuid[inv.guid] ~= nil,
		}
		model.rows[#model.rows + 1] = row
		model.counts[group] = model.counts[group] + 1
		if group == "yes" then
			local key = role or "unassigned"
			model.roles[key] = model.roles[key] + 1
		end
		if group ~= "none" and inv.guid then
			answered[inv.guid] = true
		end
		if row.mine then
			model.mine = row
		end
	end
	table.sort(model.rows, function(a, b)
		local ga, gb =
			Signups.GROUP_ORDER[a.group], Signups.GROUP_ORDER[b.group]
		if ga ~= gb then
			return ga < gb
		end
		return a.name:lower() < b.name:lower()
	end)

	model.needs = Signups.ParseNeeds(data.info and data.info.description)
	if model.needs then
		model.fit = Signups.RoleFit(model.needs, model.roles)
	end

	-- A person (a main and its alts) has answered if any of them did.
	local function personOf(guid)
		return alts[guid] or guid
	end
	local answeredPeople = {}
	for guid in pairs(answered) do
		answeredPeople[personOf(guid)] = true
	end
	for _, e in ipairs(roster) do
		local active = GL.Roster.IsActive(e, activeDays)
		if
			active
			and not answered[e.guid]
			and not answeredPeople[personOf(e.guid)]
		then
			if ctx.isAway and ctx.isAway(e.guid) then
				model.away[#model.away + 1] = e
			else
				model.notSignedUp[#model.notSignedUp + 1] = e
			end
		end
	end
	table.sort(model.notSignedUp, function(a, b)
		if a.rankIndex ~= b.rankIndex then
			return (a.rankIndex or 99) < (b.rankIndex or 99)
		end
		return a.name:lower() < b.name:lower()
	end)
	return model
end
