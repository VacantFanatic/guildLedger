-- Reads the file the Battle.net companion tool writes (Data/Import.lua):
-- the web profile of each guild member. The addon works without it.
local _, GL = ...

local Import = {}
GL.Import = Import

Import.STALE_DAYS = 7
local DAY = 86400

function Import.Data()
	local d = _G["GuildLedgerImport"]
	if type(d) == "table" and type(d.members) == "table" then
		return d
	end
	return nil
end

-- True when the file holds a real snapshot.
function Import.HasData()
	local d = Import.Data()
	return d ~= nil and (d.generated or 0) > 0
end

-- The web record for a character name, or nil.
function Import.Lookup(name)
	local d = Import.Data()
	if not (d and name) then
		return nil
	end
	return d.members[tostring(name):lower()]
end

local function ago(seconds)
	local days = math.floor(seconds / DAY)
	if days >= 1 then
		return days .. (days == 1 and " day" or " days") .. " ago"
	end
	return "today"
end

function Import.AgeSeconds(now)
	local d = Import.Data()
	if not (d and (d.generated or 0) > 0) then
		return nil
	end
	return math.max(0, (now or time()) - d.generated)
end

function Import.Count()
	local d = Import.Data()
	local n = 0
	for _ in pairs(d and d.members or {}) do
		n = n + 1
	end
	return n
end

-- One line for the settings panel.
function Import.Summary(now)
	local age = Import.AgeSeconds(now)
	if not age then
		return "Battle.net data: none. Run the companion tool to add it."
	end
	local text = string.format(
		"Battle.net data: %d characters, updated %s",
		Import.Count(),
		ago(age)
	)
	if age > Import.STALE_DAYS * DAY then
		text = text .. ". Run the tool again."
	end
	return text
end

-- A line for a member's profile panel, or "" with no data. level is what the
-- game says now.
function Import.ProfileLine(name, level, now)
	if not Import.HasData() then
		return ""
	end
	local rec = Import.Lookup(name)
	local age = ago(Import.AgeSeconds(now))
	if not rec then
		return "Web profile: not found (needs level 10 and a logout)"
	end
	if rec.status == "hidden" then
		return "Web profile: hidden by the player"
	end
	local parts = {}
	if rec.ilvl then
		parts[#parts + 1] = "item level " .. rec.ilvl
	end
	if rec.equipped and rec.equipped ~= rec.ilvl then
		parts[#parts + 1] = "equipped " .. rec.equipped
	end
	if rec.status == "none" or #parts == 0 then
		parts[#parts + 1] = "no item level"
	end
	local text =
		string.format("Web profile: %s (%s)", table.concat(parts, ", "), age)
	if rec.level and level and rec.level ~= level then
		text = text .. string.format(". It says level %d.", rec.level)
	end
	return text
end
