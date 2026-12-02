-- Do-not-invite list: names you want to avoid, and why. Local only.
local _, GL = ...

local Blocklist = {}
GL.Blocklist = Blocklist

Blocklist.NAME_MAX = 40
Blocklist.REASON_MAX = 100

local listeners = {}

local function store()
	return GL.db.blocklist
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs when the list changes.
function Blocklist.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

local function trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Blocklist.Find(name)
	return store().items[trim(name):lower()]
end

function Blocklist.Add(name, reason, now)
	name, reason = trim(name), trim(reason)
	if name == "" then
		return nil, "Enter the character's name."
	end
	if #name > Blocklist.NAME_MAX then
		return nil, "Names can be at most " .. Blocklist.NAME_MAX .. " letters."
	end
	if #reason > Blocklist.REASON_MAX then
		return nil,
			"Reasons can be at most " .. Blocklist.REASON_MAX .. " letters."
	end
	if Blocklist.Find(name) then
		return nil, name .. " is already on the list."
	end
	local item = { name = name, reason = reason, added = now or time() }
	store().items[name:lower()] = item
	fire()
	return item
end

function Blocklist.Remove(name)
	local key = trim(name):lower()
	if not store().items[key] then
		return false
	end
	store().items[key] = nil
	fire()
	return true
end

-- Listed names, A to Z.
function Blocklist.List()
	local out = {}
	for _, item in pairs(store().items) do
		out[#out + 1] = item
	end
	table.sort(out, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return out
end

local function nameOf(guid)
	local m = GL.db.members[guid]
	return m and m.name
end

-- The names of a character and everyone linked to them as main or alt.
local function group(guid)
	local root = GL.Alts.MainOf(guid) or guid
	local names = { nameOf(root) }
	for _, alt in ipairs(GL.Alts.AltsByMain()[root] or {}) do
		names[#names + 1] = nameOf(alt)
	end
	return names
end

-- The list entry for a name, or for any character linked to this guid.
-- Returns the entry and the listed name that matched, or nil.
function Blocklist.Match(name, guid)
	local direct = Blocklist.Find(name)
	if direct then
		return direct, direct.name
	end
	if guid then
		for _, n in ipairs(group(guid)) do
			local item = Blocklist.Find(n)
			if item then
				return item, item.name
			end
		end
	end
	return nil
end

-- A short line saying why someone is listed.
function Blocklist.Describe(item, matchedName, name)
	local text = "On your do-not-invite list"
	if matchedName and name and matchedName:lower() ~= name:lower() then
		text = text .. " (linked to " .. matchedName .. ")"
	end
	if item.reason ~= "" then
		text = text .. ": " .. item.reason
	end
	return text
end
