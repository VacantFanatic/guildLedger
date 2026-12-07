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

local RAIDS = {
	{ name = "Molten Core", size = 40 },
	{ name = "Onyxia's Lair", size = 40 },
	{ name = "Blackwing Lair", size = 40 },
	{ name = "Zul'Gurub", size = 20 },
	{ name = "Ruins of Ahn'Qiraj", size = 20 },
	{ name = "Temple of Ahn'Qiraj", size = 40 },
	{ name = "Naxxramas", size = 40 },
}

local DUNGEON_NAMES = {
	"Ragefire Chasm",
	"The Deadmines",
	"Wailing Caverns",
	"Shadowfang Keep",
	"Blackfathom Deeps",
	"The Stockade",
	"Gnomeregan",
	"Razorfen Kraul",
	"Scarlet Monastery",
	"Razorfen Downs",
	"Uldaman",
	"Zul'Farrak",
	"Maraudon",
	"The Temple of Atal'Hakkar",
	"Blackrock Depths",
	"Lower Blackrock Spire",
	"Upper Blackrock Spire",
	"Dire Maul",
	"Stratholme",
	"Scholomance",
	-- World of Warcraft: Forever (levels 13-60)
	"Hall of Thanes",
	"Ruins of Lordaeron",
	"Excavation Site",
	"City of Dalaran",
	"Krol'dok Stronghold",
	"The Drowned City",
	"Alcaz Prison",
	"Blackmaw Hold",
	"Shaper's Terrace",
}

local LIST = { [0] = RAIDS, [1] = {} }
for i, name in ipairs(DUNGEON_NAMES) do
	LIST[1][i] = { name = name, size = 5 }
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
