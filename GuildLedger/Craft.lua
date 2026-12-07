-- Guild crafting: who can make what. Each player's recipes are read when
-- they open a profession and shared over guild addon messages; the newest
-- scan of each (member, profession) wins. Stored in GuildLedgerDB.crafting:
--   members[guid].profs[profession] = { skill, max, recipes = {key...}, at }
--   names[key] = recipe name learned from my own scans
-- A recipe key is its item id, or minus the recipe id when it makes no item.
--
-- Messages (prefix GuildLedgerEco), fields after the kind letter:
--   V guid prof at              "this is what I have" (my own, hourly)
--   N guid prof at              "I lack this or have an older one"
--   R guid prof skill max at i n list   the recipe list, chunk i of n
local _, GL = ...

local Comm = GL.Comm

local Craft = {}
GL.Craft = Craft

Craft.PREFIX = "GuildLedgerEco"
local MAX_RECIPES = 600
local LOGIN_DELAY = 12
local ANNOUNCE_EVERY = 3600
local ASK_HOLD, RESEND_HOLD = 300, 120
local SCAN_DELAY = 1.5

local ch = Comm.New(Craft.PREFIX)
local jitter = function()
	return math.random() * 5
end
local pendingSend, recentSent, asked, assembling = {}, {}, {}, {}

function Craft.Channel()
	return ch
end

function Craft.SetJitter(fn)
	jitter = fn
end

function Craft.ResetSync()
	pendingSend, recentSent, asked, assembling = {}, {}, {}, {}
end

local function store()
	GL.db.crafting = GL.db.crafting or { members = {}, names = {} }
	return GL.db.crafting
end

local function myGuid()
	return UnitGUID and UnitGUID("player") or nil
end

local function now()
	return time()
end

local events = GL.Util.Events()
Craft.Subscribe = events.Subscribe

------------------------------------------------------------------------
-- Names and keys
------------------------------------------------------------------------

function Craft.ParseItemID(link)
	local id = type(link) == "string" and link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

function Craft.RecipeName(key)
	local known = store().names[tostring(key)]
	if known then
		return known
	end
	if key > 0 and C_Item and C_Item.GetItemNameByID then
		local name = C_Item.GetItemNameByID(key)
		if name then
			return name
		end
		if C_Item.RequestLoadItemDataByID then
			pcall(C_Item.RequestLoadItemDataByID, key)
		end
		return "Item #" .. key
	end
	if key < 0 and C_Spell and C_Spell.GetSpellName then
		local name = C_Spell.GetSpellName(-key)
		if name then
			return name
		end
	end
	return "Recipe #" .. math.abs(key)
end

------------------------------------------------------------------------
-- Scanning my own professions
------------------------------------------------------------------------

local function sameList(a, b)
	if #a ~= #b then
		return false
	end
	local seen = {}
	for _, v in ipairs(a) do
		seen[v] = true
	end
	for _, v in ipairs(b) do
		if not seen[v] then
			return false
		end
	end
	return true
end

-- Reads the open profession window. Returns the record, or nil when the
-- game is not ready, the window shows someone else's skills, or nothing is
-- open.
function Craft.ScanOwn(at)
	local T = C_TradeSkillUI
	local me = myGuid()
	if not (T and me and T.GetBaseProfessionInfo and T.GetAllRecipeIDs) then
		return nil
	end
	if T.IsTradeSkillReady and not T.IsTradeSkillReady() then
		return nil
	end
	if T.IsTradeSkillLinked and T.IsTradeSkillLinked() then
		return nil
	end
	local info = T.GetBaseProfessionInfo()
	local prof = info and info.professionName
	if not prof or prof == "" then
		return nil
	end
	local recipes, names = {}, store().names
	for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
		local ri = T.GetRecipeInfo(id)
		if ri and ri.learned and #recipes < MAX_RECIPES then
			local link = T.GetRecipeItemLink and T.GetRecipeItemLink(id)
			local key = Craft.ParseItemID(link) or -id
			recipes[#recipes + 1] = key
			if ri.name then
				names[tostring(key)] = ri.name
			end
		end
	end
	local rec = {
		prof = prof,
		skill = info.skillLevel or 0,
		max = info.maxSkillLevel or 0,
		recipes = recipes,
		at = at or now(),
	}
	local member = store().members[me] or { profs = {} }
	store().members[me] = member
	local old = member.profs[prof]
	if old and old.skill == rec.skill and sameList(old.recipes, recipes) then
		rec.at = old.at
	end
	member.profs[prof] =
		{ skill = rec.skill, max = rec.max, recipes = recipes, at = rec.at }
	events.fire()
	return rec
end

-- Keeps a received record when it is newer than the one held. Only guild
-- members the addon has seen are accepted.
function Craft.Merge(guid, prof, skill, max, recipes, at)
	if not GL.db.members[guid] then
		return false
	end
	local members = store().members
	members[guid] = members[guid] or { profs = {} }
	local old = members[guid].profs[prof]
	if old and old.at >= at then
		return false
	end
	members[guid].profs[prof] = {
		skill = skill,
		max = max,
		recipes = recipes,
		at = at,
	}
	events.fire()
	return true
end

------------------------------------------------------------------------
-- Sharing
------------------------------------------------------------------------

local function sharing()
	return GL.db.settings.shareRecipes ~= false
end

local function keyOf(guid, prof)
	return guid .. "|" .. prof
end

local function held(guid, prof)
	local m = store().members[guid]
	return m and m.profs[prof]
end

local function encodeKey(n)
	local sign = n < 0 and "-" or ""
	n = math.abs(n)
	if n == 0 then
		return "0"
	end
	local digits = ""
	while n > 0 do
		local d = n % 36
		digits = ("0123456789abcdefghijklmnopqrstuvwxyz"):sub(d + 1, d + 1)
			.. digits
		n = (n - d) / 36
	end
	return sign .. digits
end

local function decodeKey(token)
	local neg = token:sub(1, 1) == "-"
	local n = tonumber(neg and token:sub(2) or token, 36)
	if not n then
		return nil
	end
	return neg and -n or n
end

-- The record as short R messages.
function Craft.Chunks(guid, prof, rec)
	local header =
		Comm.Pack("R", guid, prof, rec.skill, rec.max, rec.at, 99, 99, "")
	local budget = Comm.MAX - #header
	local groups, current, size = {}, {}, 0
	for _, key in ipairs(rec.recipes) do
		local token = encodeKey(key)
		if size + #token + 1 > budget and #current > 0 then
			groups[#groups + 1] = current
			current, size = {}, 0
		end
		current[#current + 1] = token
		size = size + #token + 1
	end
	groups[#groups + 1] = current
	local out = {}
	for i, group in ipairs(groups) do
		out[i] = Comm.Pack(
			"R",
			guid,
			prof,
			rec.skill,
			rec.max,
			rec.at,
			i,
			#groups,
			table.concat(group, ",")
		)
	end
	return out
end

-- Tells the guild what I have. Called after a scan, at login and hourly.
function Craft.Announce()
	local me = myGuid()
	local member = me and store().members[me]
	if not (member and sharing()) then
		return
	end
	for prof, rec in pairs(member.profs) do
		ch.Send(Comm.Pack("V", me, prof, rec.at))
	end
end

ch.On("V", function(f, _, at)
	local guid, prof, theirs = f[2], f[3], tonumber(f[4])
	at = at or now()
	if not (guid and prof and theirs and GL.db.members[guid]) then
		return
	end
	local mine = held(guid, prof)
	if mine and mine.at >= theirs then
		return
	end
	local key = keyOf(guid, prof)
	if asked[key] and at - asked[key] < ASK_HOLD then
		return
	end
	asked[key] = at
	ch.Send(Comm.Pack("N", guid, prof, theirs))
end)

ch.On("N", function(f, _, at)
	local guid, prof, wanted = f[2], f[3], tonumber(f[4])
	at = at or now()
	if not (guid and prof and wanted) then
		return
	end
	if guid == myGuid() and not sharing() then
		return
	end
	local mine = held(guid, prof)
	local key = keyOf(guid, prof)
	if not mine or mine.at < wanted or pendingSend[key] then
		return
	end
	if recentSent[key] and at - recentSent[key] < RESEND_HOLD then
		return
	end
	pendingSend[key] = { due = at + jitter(), guid = guid, prof = prof }
end)

ch.On("R", function(f)
	local guid, prof = f[2], f[3]
	local skill, max, stamp = tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
	local i, n = tonumber(f[7]), tonumber(f[8])
	if not (guid and prof and skill and max and stamp and i and n) then
		return
	end
	if n < 1 or n > 40 or i < 1 or i > n or not GL.db.members[guid] then
		return
	end
	local key = keyOf(guid, prof)
	local mine = held(guid, prof)
	-- someone else is already answering with what we would send
	if pendingSend[key] and mine and stamp >= mine.at then
		pendingSend[key] = nil
	end
	if mine and mine.at >= stamp then
		return
	end
	local id = key .. "@" .. stamp
	local a = assembling[id] or { parts = {}, count = 0, n = n }
	assembling[id] = a
	if not a.parts[i] then
		a.parts[i] = f[9] or ""
		a.count = a.count + 1
	end
	if a.count < a.n then
		return
	end
	assembling[id] = nil
	local recipes = {}
	for part = 1, a.n do
		for token in a.parts[part]:gmatch("[^,]+") do
			local k = decodeKey(token)
			if k and #recipes < MAX_RECIPES then
				recipes[#recipes + 1] = k
			end
		end
	end
	Craft.Merge(guid, prof, skill, max, recipes, stamp)
end)

-- Sends the answers whose delay has passed.
function Craft.Tick(at)
	at = at or now()
	for key, p in pairs(pendingSend) do
		if at >= p.due then
			pendingSend[key] = nil
			local rec = held(p.guid, p.prof)
			if rec then
				for _, text in ipairs(Craft.Chunks(p.guid, p.prof, rec)) do
					ch.Send(text)
				end
				recentSent[key] = at
			end
		end
	end
end

------------------------------------------------------------------------
-- Queries
------------------------------------------------------------------------

local function mainOf(guid)
	return GL.Alts and GL.Alts.MainOf(guid) or guid
end

-- One row per recipe: { key, name, prof, crafters, count, online }.
-- online: { [guid] = true }. Crafters list online ones first, then by skill.
function Craft.RecipeRows(online, search)
	local byKey, order = {}, {}
	for guid, m in pairs(store().members) do
		local member = GL.db.members[guid]
		for prof, rec in pairs(m.profs) do
			for _, key in ipairs(rec.recipes) do
				local row = byKey[key]
				if not row then
					row = { key = key, prof = prof, crafters = {}, online = 0 }
					byKey[key] = row
					order[#order + 1] = row
				end
				local isOn = online and online[guid] and true or false
				row.crafters[#row.crafters + 1] = {
					guid = guid,
					name = member and member.name or "?",
					skill = rec.skill,
					online = isOn,
				}
				if isOn then
					row.online = row.online + 1
				end
			end
		end
	end
	local needle = search and search:lower() or ""
	local out = {}
	for _, row in ipairs(order) do
		row.name = Craft.RecipeName(row.key)
		row.count = #row.crafters
		table.sort(row.crafters, function(a, b)
			if a.online ~= b.online then
				return a.online
			end
			if a.skill ~= b.skill then
				return a.skill > b.skill
			end
			return a.name < b.name
		end)
		if
			needle == ""
			or row.name:lower():find(needle, 1, true)
			or row.prof:lower():find(needle, 1, true)
		then
			out[#out + 1] = row
		end
	end
	table.sort(out, function(a, b)
		if a.prof ~= b.prof then
			return a.prof < b.prof
		end
		return a.name < b.name
	end)
	return out
end

-- Per profession: crafters (an alt and its main count once), the highest
-- skill, and a status: "ok", "only" (one crafter) or "none".
function Craft.Coverage()
	local profs = {}
	for guid, m in pairs(store().members) do
		for prof, rec in pairs(m.profs) do
			local p = profs[prof] or { prof = prof, people = {}, highest = 0 }
			profs[prof] = p
			local who = mainOf(guid)
			p.people[who] = true
			p.highest = math.max(p.highest, rec.skill or 0)
		end
	end
	local out = {}
	for _, p in pairs(profs) do
		local n = 0
		for _ in pairs(p.people) do
			n = n + 1
		end
		out[#out + 1] = {
			prof = p.prof,
			crafters = n,
			highest = p.highest,
			status = n >= 2 and "ok" or "only",
		}
	end
	table.sort(out, function(a, b)
		return a.prof < b.prof
	end)
	return out
end

function Craft.Counts()
	local people, keys, nPeople, nKeys = {}, {}, 0, 0
	for guid, m in pairs(store().members) do
		for _, rec in pairs(m.profs) do
			if not people[guid] then
				people[guid] = true
				nPeople = nPeople + 1
			end
			for _, key in ipairs(rec.recipes) do
				if not keys[key] then
					keys[key] = true
					nKeys = nKeys + 1
				end
			end
		end
	end
	return { crafters = nPeople, recipes = nKeys }
end

------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------

function Craft.Init()
	ch.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
	local scanDue
	frame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(LOGIN_DELAY, Craft.Announce)
		else
			scanDue = GetTime() + SCAN_DELAY
		end
	end)
	local sinceAnnounce = 0
	frame:SetScript(
		"OnUpdate",
		GL.Perf.Wrap("Craft tick", function(_, elapsed)
			sinceAnnounce = sinceAnnounce + elapsed
			if scanDue and GetTime() >= scanDue then
				scanDue = nil
				if Craft.ScanOwn() then
					Craft.Announce()
				end
			end
			if sinceAnnounce >= ANNOUNCE_EVERY then
				sinceAnnounce = 0
				Craft.Announce()
			end
			Craft.Tick()
		end)
	)
	Craft.frame = frame
end
