-- Event types and the built-in instance list. The game returns no instance
-- lists on WoW: Forever (see probe results), so this list is ours. The
-- instance name becomes the event title and goes into the description.
local _, GL = ...

local Instances = {}
GL.Instances = Instances

-- values match the game's calendar event types
Instances.TYPES = {
	{ name = "Raid", value = 0, hasInstances = true },
	{ name = "Dungeon", value = 1, hasInstances = true },
	{ name = "Other", value = 4, hasInstances = false },
}

-- min and max are the level range shown in the dropdown; raids are level 60.
local function raid(name, size)
	return { name = name, size = size, min = 60, max = 60 }
end

local RAIDS = {
	raid("Molten Core", 40),
	raid("Onyxia's Lair", 40),
	raid("Blackwing Lair", 40),
	raid("Zul'Gurub", 20),
	raid("Ruins of Ahn'Qiraj", 20),
	raid("Temple of Ahn'Qiraj", 40),
	raid("Naxxramas", 40),
}

-- { name, min level, max level }. The classic ranges are the usual guide
-- values; World of Warcraft: Forever ones follow Blizzard's dungeon preview.
local DUNGEONS = {
	{ "Ragefire Chasm", 13, 18 },
	{ "The Deadmines", 18, 23 },
	{ "Wailing Caverns", 17, 24 },
	{ "Shadowfang Keep", 22, 30 },
	{ "Blackfathom Deeps", 24, 32 },
	{ "The Stockade", 24, 32 },
	{ "Gnomeregan", 29, 38 },
	{ "Razorfen Kraul", 30, 40 },
	{ "Scarlet Monastery", 34, 45 },
	{ "Razorfen Downs", 40, 50 },
	{ "Uldaman", 42, 52 },
	{ "Zul'Farrak", 44, 54 },
	{ "Maraudon", 46, 55 },
	{ "The Temple of Atal'Hakkar", 50, 56 },
	{ "Blackrock Depths", 52, 60 },
	{ "Lower Blackrock Spire", 55, 60 },
	{ "Upper Blackrock Spire", 58, 60 },
	{ "Dire Maul", 58, 60 },
	{ "Stratholme", 58, 60 },
	{ "Scholomance", 58, 60 },
	-- World of Warcraft: Forever
	{ "Hall of Thanes", 13, 18 },
	{ "Ruins of Lordaeron", 15, 20 },
	{ "Excavation Site: Wetlands", 24, 29 },
	{ "City of Dalaran", 28, 33 },
	{ "The Drowned City", 35, 40 },
	{ "Krol'dok Stronghold", 40, 45 },
	{ "Alcaz Prison", 48, 53 },
	{ "Blackmaw Hold", 55, 60 },
	{ "Shaper's Terrace", 58, 60 },
}

table.sort(DUNGEONS, function(a, b)
	if a[2] ~= b[2] then
		return a[2] < b[2]
	end
	if a[3] ~= b[3] then
		return a[3] < b[3]
	end
	return a[1] < b[1]
end)

local LIST = { [0] = RAIDS, [1] = {} }
for i, d in ipairs(DUNGEONS) do
	LIST[1][i] = { name = d[1], size = 5, min = d[2], max = d[3] }
end

-- "Hall of Thanes (13-18)", or "Molten Core (60)" for a single level.
function Instances.Label(inst)
	local range = inst.min == inst.max and tostring(inst.min)
		or (inst.min .. "-" .. inst.max)
	return inst.name .. " (" .. range .. ")"
end

-- Instances for an event type value; empty for types without instances.
function Instances.For(typeValue)
	return LIST[typeValue] or {}
end

function Instances.TypeName(typeValue)
	for _, t in ipairs(Instances.TYPES) do
		if t.value == typeValue then
			return t.name
		end
	end
	return "Event"
end

-- A starting point for role needs by group size (editable in the dialog).
function Instances.DefaultNeeds(size)
	local tank, healer
	if size >= 40 then
		tank, healer = 4, 10
	elseif size >= 20 then
		tank, healer = 2, 5
	elseif size >= 10 then
		tank, healer = 2, 3
	else
		tank, healer = 1, 1
	end
	return {
		tank = tank,
		healer = healer,
		dps = math.max(0, size - tank - healer),
	}
end
