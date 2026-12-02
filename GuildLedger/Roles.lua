-- Roster role fit: how your active members split into tanks, healers and
-- DPS against a target group, and who still needs a role. A member's role
-- is your tag if you set one, otherwise a guess from the class (see
-- Signups.RoleOf); members with neither count as unknown.
local _, GL = ...

local Roles = {}
GL.Roles = Roles

Roles.ORDER = { "tank", "healer", "dps" }
Roles.SIZES = { 5, 10, 20, 40 }
Roles.ACTIVE_STEPS = { 7, 14, 30 }
Roles.LEVEL_STEPS = { 0, 20, 30, 40, 50, 60 }
Roles.LISTS = {
	{ key = "unknown", label = "Needs a role" },
	{ key = "tank", label = "Tanks" },
	{ key = "healer", label = "Healers" },
	{ key = "dps", label = "DPS" },
}

local listeners = {}

local function settings()
	return GL.db.roles
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs when the settings change.
function Roles.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

function Roles.Settings()
	return settings()
end

local function nextIn(list, value)
	for i, v in ipairs(list) do
		if v == value then
			return list[i % #list + 1]
		end
	end
	return list[1]
end

-- Picks a group size: its default role split becomes the target.
function Roles.SetSize(size)
	settings().size = size
	settings().targets = GL.Instances.DefaultNeeds(size)
	fire()
end

function Roles.CycleSize()
	Roles.SetSize(nextIn(Roles.SIZES, settings().size))
end

function Roles.CycleActive()
	settings().activeDays = nextIn(Roles.ACTIVE_STEPS, settings().activeDays)
	fire()
end

function Roles.CycleLevel()
	settings().minLevel = nextIn(Roles.LEVEL_STEPS, settings().minLevel)
	fire()
end

function Roles.ToggleAlts()
	settings().includeAlts = not settings().includeAlts
	fire()
end

function Roles.ToggleSkipAway()
	settings().skipAway = not settings().skipAway
	fire()
end

function Roles.CycleList()
	settings().list = settings().list % #Roles.LISTS + 1
	fire()
end

-- Sets one role's target (a whole number from 0 to 99).
function Roles.SetTarget(role, count)
	count = math.max(0, math.min(99, math.floor(tonumber(count) or 0)))
	settings().targets[role] = count
	fire()
end

-- A member's role: your tag, else a guess from the class, else nil.
function Roles.RoleFor(entry, profiles)
	local p = profiles and profiles[entry.guid]
	local tagText = (p and p.tags) and table.concat(p.tags, " ") or ""
	return GL.Signups.RoleOf(entry.classFile, tagText, nil)
end

-- list: roster entries. opts: activeDays, minLevel, includeAlts, targets,
-- alts ({ [altGuid] = mainGuid }) and profiles. Returns:
--   counts   { tank, healer, dps, unknown } of the members counted
--   members  the same split as sorted lists of entries (with .role set)
--   total    members counted
--   skippedAlts  alts left out because includeAlts is off
--   fit      role fit rows against targets (nil without targets)
function Roles.Compose(list, opts)
	opts = opts or {}
	local alts = opts.alts or {}
	local limit = (opts.activeDays or 14) * 24
	local model = {
		counts = { tank = 0, healer = 0, dps = 0, unknown = 0 },
		members = { tank = {}, healer = {}, dps = {}, unknown = {} },
		total = 0,
		skippedAlts = 0,
		skippedAway = 0,
	}
	for _, e in ipairs(list) do
		local active = e.online
			or (e.hoursOffline ~= nil and e.hoursOffline < limit)
		if active and (e.level or 0) >= (opts.minLevel or 0) then
			if opts.skipAway and opts.isAway and opts.isAway(e.guid) then
				model.skippedAway = model.skippedAway + 1
			elseif alts[e.guid] and not opts.includeAlts then
				model.skippedAlts = model.skippedAlts + 1
			else
				local role, source = Roles.RoleFor(e, opts.profiles)
				e.role, e.roleSource = role, source
				local key = role or "unknown"
				model.counts[key] = model.counts[key] + 1
				table.insert(model.members[key], e)
				model.total = model.total + 1
			end
		end
	end
	for _, group in pairs(model.members) do
		table.sort(group, function(a, b)
			return a.name:lower() < b.name:lower()
		end)
	end
	if opts.targets then
		model.fit = GL.Signups.RoleFit(opts.targets, model.counts)
	end
	return model
end

-- "Short: 2 healers, 1 DPS" or "Covers the target."
function Roles.ShortText(fit)
	if not fit then
		return ""
	end
	local parts = {}
	for _, r in ipairs(fit) do
		if r.short > 0 then
			local label = r.key == "dps" and "DPS"
				or (r.key .. (r.short == 1 and "" or "s"))
			parts[#parts + 1] = string.format("%d %s", r.short, label)
		end
	end
	if #parts == 0 then
		return "Covers the target."
	end
	return "Short: " .. table.concat(parts, ", ")
end
