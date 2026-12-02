-- Recruitment tracker: people you might invite, where each one stands, and
-- what the guild is short of. Local only, stored in GuildLedgerDB.recruits.
local _, GL = ...

local Recruits = {}
GL.Recruits = Recruits

Recruits.NAME_MAX = 40
Recruits.NOTES_MAX = 200
Recruits.STATUSES = {
	{ key = "contacted", label = "Contacted" },
	{ key = "trial", label = "Trial" },
	{ key = "accepted", label = "Accepted" },
	{ key = "declined", label = "Declined" },
}
Recruits.CLASSES = {
	"WARRIOR",
	"PALADIN",
	"HUNTER",
	"ROGUE",
	"PRIEST",
	"SHAMAN",
	"MAGE",
	"WARLOCK",
	"DRUID",
}
Recruits.ROLES = { "tank", "healer", "dps" }

local listeners = {}

local function store()
	return GL.db.recruits
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs when a prospect changes.
function Recruits.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

local function trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Recruits.StatusLabel(key)
	for _, s in ipairs(Recruits.STATUSES) do
		if s.key == key then
			return s.label
		end
	end
	return tostring(key)
end

function Recruits.ClassLabel(classFile)
	if not classFile then
		return ""
	end
	local names = LOCALIZED_CLASS_NAMES_MALE
	if names and names[classFile] then
		return names[classFile]
	end
	return classFile:sub(1, 1) .. classFile:sub(2):lower()
end

local function valid(list, value)
	for _, v in ipairs(list) do
		if v == value then
			return true
		end
	end
	return false
end

local function statusOk(key)
	for _, s in ipairs(Recruits.STATUSES) do
		if s.key == key then
			return true
		end
	end
	return false
end

-- Checks and cleans a form. Returns clean fields, or nil and a message.
function Recruits.Clean(spec)
	local name = trim(spec.name)
	if name == "" then
		return nil, "Enter the character's name."
	end
	if #name > Recruits.NAME_MAX then
		return nil, "Names can be at most " .. Recruits.NAME_MAX .. " letters."
	end
	local notes = trim(spec.notes)
	if #notes > Recruits.NOTES_MAX then
		return nil, "Notes can be at most " .. Recruits.NOTES_MAX .. " letters."
	end
	local level = tonumber(spec.level)
	if spec.level ~= nil and tostring(spec.level) ~= "" and not level then
		return nil, "Level must be a number."
	end
	if level and (level < 1 or level > 100) then
		return nil, "Level must be between 1 and 100."
	end
	local status = spec.status or "contacted"
	if not statusOk(status) then
		return nil, "Unknown status."
	end
	local classFile = spec.class
	if classFile and not valid(Recruits.CLASSES, classFile) then
		classFile = nil
	end
	local role = spec.role
	if role and not valid(Recruits.ROLES, role) then
		role = nil
	end
	return {
		name = name,
		class = classFile,
		level = level and math.floor(level) or nil,
		role = role,
		status = status,
		notes = notes,
	}
end

function Recruits.Get(id)
	return store().items[id]
end

-- Finds a prospect with this name, ignoring case.
function Recruits.FindByName(name)
	local want = trim(name):lower()
	for _, r in pairs(store().items) do
		if r.name:lower() == want then
			return r
		end
	end
	return nil
end

function Recruits.Add(spec, now)
	local clean, err = Recruits.Clean(spec)
	if not clean then
		return nil, err
	end
	if Recruits.FindByName(clean.name) then
		return nil, clean.name .. " is already on the list."
	end
	now = now or time()
	local db = store()
	db.seq = db.seq + 1
	clean.id = "r" .. db.seq
	clean.added, clean.updated = now, now
	db.items[clean.id] = clean
	fire()
	return clean
end

function Recruits.Update(id, spec, now)
	local rec = store().items[id]
	if not rec then
		return nil, "That prospect is gone."
	end
	local clean, err = Recruits.Clean(spec)
	if not clean then
		return nil, err
	end
	local other = Recruits.FindByName(clean.name)
	if other and other.id ~= id then
		return nil, clean.name .. " is already on the list."
	end
	for k, v in pairs(clean) do
		rec[k] = v
	end
	rec.class, rec.level, rec.role = clean.class, clean.level, clean.role
	rec.updated = now or time()
	fire()
	return rec
end

function Recruits.SetStatus(id, status, now)
	local rec = store().items[id]
	if not rec or not statusOk(status) then
		return false
	end
	rec.status, rec.updated = status, now or time()
	fire()
	return true
end

function Recruits.Delete(id)
	if not store().items[id] then
		return false
	end
	store().items[id] = nil
	fire()
	return true
end

-- Prospects with a status (all when nil), most recently touched first.
function Recruits.List(status)
	local out = {}
	for _, r in pairs(store().items) do
		if not status or r.status == status then
			out[#out + 1] = r
		end
	end
	table.sort(out, function(a, b)
		if a.updated ~= b.updated then
			return a.updated > b.updated
		end
		return a.name:lower() < b.name:lower()
	end)
	return out
end

function Recruits.Counts()
	local counts = { total = 0 }
	for _, s in ipairs(Recruits.STATUSES) do
		counts[s.key] = 0
	end
	for _, r in pairs(store().items) do
		counts[r.status] = (counts[r.status] or 0) + 1
		counts.total = counts.total + 1
	end
	return counts
end

-- The roster entry for a prospect who has joined, matched by name.
function Recruits.RosterMatch(rec, roster)
	local want = rec.name:lower()
	for _, e in ipairs(roster or {}) do
		if e.name and e.name:lower() == want then
			return e
		end
	end
	return nil
end

-- How many open prospects (contacted or on trial) cover each role.
function Recruits.Pipeline()
	local out = { tank = 0, healer = 0, dps = 0, unknown = 0 }
	for _, r in pairs(store().items) do
		if r.status == "contacted" or r.status == "trial" then
			local key = r.role or "unknown"
			out[key] = out[key] + 1
		end
	end
	return out
end

-- "Short 2 healers, 1 DPS. In the pipeline: 1 healer." from the Roles fit
-- rows and the pipeline counts.
function Recruits.NeedsText(fit, pipeline)
	if not fit then
		return ""
	end
	local short, covered = {}, {}
	for _, r in ipairs(fit) do
		local function label(n)
			return r.key == "dps" and "DPS" or (r.key .. (n == 1 and "" or "s"))
		end
		if r.short > 0 then
			short[#short + 1] = string.format("%d %s", r.short, label(r.short))
		end
		local p = pipeline[r.key] or 0
		if p > 0 then
			covered[#covered + 1] = string.format("%d %s", p, label(p))
		end
	end
	local text = #short > 0 and ("Short " .. table.concat(short, ", ") .. ".")
		or "The roster covers its targets."
	if #covered > 0 then
		text = text
			.. " In the pipeline: "
			.. table.concat(covered, ", ")
			.. "."
	end
	return text
end
