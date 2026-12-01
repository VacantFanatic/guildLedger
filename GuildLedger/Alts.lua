-- Alt/main links: local store, note-based suggestions and grouping.
-- Links live in GuildLedgerDB.alts as { [altGuid] = mainGuid }. A main has no
-- entry. Everything that reads the roster takes plain entry tables (see
-- Roster.ReadMember) so it can be tested outside the game.
local _, GL = ...

local Alts = {}
GL.Alts = Alts

local listeners = {}

-- Note phrases in which the named character is the MAIN of the note's owner.
local TEMPLATES = {
	"%s alt",
	"%s's alt",
	"alt of %s",
	"alt for %s",
	"alt to %s",
	"alt: %s",
	"alt - %s",
	"main: %s",
	"main - %s",
	"main is %s",
}

local function links()
	return GL.db.alts
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs after any link change.
function Alts.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

function Alts.MainOf(guid)
	return links()[guid]
end

-- Returns { [mainGuid] = { altGuid, ... } } (alt order is not defined).
function Alts.AltsByMain()
	local out = {}
	for alt, main in pairs(links()) do
		out[main] = out[main] or {}
		table.insert(out[main], alt)
	end
	return out
end

-- Returns true and the number of alts that moved with it, or false and a
-- reason ("self" or "cycle").
function Alts.Link(altGuid, mainGuid)
	if not altGuid or not mainGuid or altGuid == mainGuid then
		return false, "self"
	end
	local l = links()
	-- Linking to an alt means linking to that alt's main.
	local target = l[mainGuid] or mainGuid
	if target == altGuid then
		return false, "cycle"
	end
	local moved = 0
	-- A main that becomes an alt takes its own alts along.
	for guid, main in pairs(l) do
		if main == altGuid then
			l[guid] = target
			moved = moved + 1
		end
	end
	l[altGuid] = target
	fire()
	return true, moved
end

function Alts.Unlink(altGuid)
	if links()[altGuid] == nil then
		return false
	end
	links()[altGuid] = nil
	fire()
	return true
end

function Alts.Dismiss(altGuid, mainGuid)
	GL.db.altDismissed[altGuid .. ":" .. mainGuid] = true
	fire()
end

------------------------------------------------------------------------
-- Annotating roster entries
------------------------------------------------------------------------

-- Sets altCount, altNames, mainGuid and mainName on every entry. A link only
-- counts when both characters are in the list.
function Alts.Annotate(list)
	local byGuid = {}
	for _, e in ipairs(list) do
		byGuid[e.guid] = e
		e.altCount, e.altNames, e.mainGuid, e.mainName = 0, {}, nil, nil
	end
	for altGuid, mainGuid in pairs(links()) do
		local alt, main = byGuid[altGuid], byGuid[mainGuid]
		if alt and main then
			alt.mainGuid, alt.mainName = mainGuid, main.name
			main.altCount = main.altCount + 1
			main.altNames[#main.altNames + 1] = alt.name
		end
	end
	for _, e in ipairs(list) do
		table.sort(e.altNames)
	end
end

------------------------------------------------------------------------
-- Suggestions from notes
------------------------------------------------------------------------

local function normalize(text)
	return (text:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function firstName(entry)
	return (entry.name:lower():match("^(%S+)")) or ""
end

local function isLetter(ch)
	return ch ~= "" and ch:match("%a") ~= nil
end

-- True when `text` contains one of the TEMPLATES filled with `name`, with
-- no letters touching either end (so "cailas alts" does not count).
local function mentions(text, name)
	for _, tpl in ipairs(TEMPLATES) do
		local prefix, suffix = tpl:match("^(.-)%%s(.*)$")
		local needle = prefix .. name .. suffix
		local init = 1
		while true do
			local s, e = text:find(needle, init, true)
			if not s then
				break
			end
			local before = s > 1 and text:sub(s - 1, s - 1) or ""
			local after = text:sub(e + 1, e + 1)
			if not isLetter(before) and not isLetter(after) then
				return true
			end
			init = s + 1
		end
	end
	return false
end

-- Returns { { alt = entry, main = entry, confidence = "high"|"medium" }, ... }
-- high: the note names the full character name; medium: only the first
-- name, which must be unique in the guild.
function Alts.Suggest(list)
	local l, dismissed = links(), GL.db.altDismissed
	local byGuid, firstCount = {}, {}
	for _, e in ipairs(list) do
		byGuid[e.guid] = e
		local f = firstName(e)
		firstCount[f] = (firstCount[f] or 0) + 1
	end
	local out, seen = {}, {}
	for _, e in ipairs(list) do
		local text = normalize((e.note or "") .. " | " .. (e.officerNote or ""))
		if not l[e.guid] and text ~= "|" then
			for _, cand in ipairs(list) do
				if cand.guid ~= e.guid then
					local confidence
					if mentions(text, normalize(cand.name)) then
						confidence = "high"
					elseif
						firstCount[firstName(cand)] == 1
						and mentions(text, firstName(cand))
					then
						confidence = "medium"
					end
					if confidence then
						local main = byGuid[l[cand.guid] or cand.guid] or cand
						local key = e.guid .. ":" .. main.guid
						if
							main.guid ~= e.guid
							and not dismissed[key]
							and not seen[key]
						then
							seen[key] = true
							out[#out + 1] = {
								alt = e,
								main = main,
								confidence = confidence,
							}
						end
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.confidence ~= b.confidence then
			return a.confidence == "high"
		end
		return a.alt.name:lower() < b.alt.name:lower()
	end)
	return out
end

------------------------------------------------------------------------
-- Grouping for the roster table
------------------------------------------------------------------------

-- Orders rows so each alt sits right under its main. `all` is the whole
-- roster, `shown` the entries that passed the filters, and `sortFn(list)`
-- sorts a list in place. A main that did not match the filters but has a
-- matching alt is pulled in (contextOnly = true). Sets depth on entries.
function Alts.GroupByMain(all, shown, sortFn)
	local l = links()
	local byGuid, shownSet, needed = {}, {}, {}
	for _, e in ipairs(all) do
		byGuid[e.guid] = e
		e.depth, e.contextOnly = 0, false
	end
	for _, e in ipairs(shown) do
		shownSet[e.guid] = true
		needed[e.guid] = true
		local main = l[e.guid]
		if main and byGuid[main] then
			needed[main] = true
		end
	end
	local top, children = {}, {}
	for _, e in ipairs(all) do
		if needed[e.guid] then
			local main = l[e.guid]
			if main and byGuid[main] then
				if shownSet[e.guid] then
					children[main] = children[main] or {}
					table.insert(children[main], e)
				end
			else
				top[#top + 1] = e
				e.contextOnly = not shownSet[e.guid]
			end
		end
	end
	sortFn(top)
	local out = {}
	for _, main in ipairs(top) do
		out[#out + 1] = main
		local kids = children[main.guid]
		if kids then
			table.sort(kids, function(a, b)
				return a.name:lower() < b.name:lower()
			end)
			for _, kid in ipairs(kids) do
				kid.depth = 1
				out[#out + 1] = kid
			end
		end
	end
	return out
end
