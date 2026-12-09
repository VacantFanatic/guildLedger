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
--   Q id key by mats status claimedBy at to   a craft request
-- Requests: db.crafting.requests[id], status open -> claimed -> done, or
-- cancelled; the newest `at` wins, and who may make each change is checked.
-- `to` is the crafter asked (a guid), or "" for anyone who can make it.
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
local ITEMS_DELAY = 0.5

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

local PEER_SECONDS = 900
local HELLO_EVERY = 600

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

-- The profession-window heading (Legs, Enchant Weapon...) learned from my
-- own scans; "Other" when this recipe was never scanned here.
function Craft.RecipeHeading(key)
	local cats = store().cats
	return cats and cats[tostring(key)] or "Other"
end

local function headingOf(T, ri)
	if not (ri.categoryID and T.GetCategoryInfo) then
		return nil
	end
	local ok, info = pcall(T.GetCategoryInfo, ri.categoryID)
	local name = ok and type(info) == "table" and info.name
	return type(name) == "string" and name ~= "" and name or nil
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
	local cats = store().cats or {}
	store().cats = cats
	for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
		local ri = T.GetRecipeInfo(id)
		if ri and ri.learned and #recipes < MAX_RECIPES then
			local link = T.GetRecipeItemLink and T.GetRecipeItemLink(id)
			local key = Craft.ParseItemID(link) or -id
			recipes[#recipes + 1] = key
			if key > 0 and GL.Market then
				GL.Market.ReadMats(id, key)
			end
			if ri.name then
				names[tostring(key)] = ri.name
			end
			local heading = headingOf(T, ri)
			if heading then
				cats[tostring(key)] = heading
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

-- Spell and skill-line ids the game's trade link needs, by profession name.
local TRADE = {
	Alchemy = { 2259, 171 },
	Blacksmithing = { 2018, 164 },
	Enchanting = { 7411, 333 },
	Engineering = { 4036, 202 },
	Leatherworking = { 2108, 165 },
	Tailoring = { 3908, 197 },
	Cooking = { 2550, 185 },
	["First Aid"] = { 3273, 129 },
}

-- The link that opens a guildmate's own profession window, or nil.
function Craft.TradeLink(guid, prof)
	local t = TRADE[prof]
	return t and guid and ("trade:%s:%d:%d"):format(guid, t[1], t[2]) or nil
end

-- Asks the game to open it. The server decides whether it is served.
function Craft.ViewProfession(guid, prof)
	local link = Craft.TradeLink(guid, prof)
	if not (link and type(SetItemRef) == "function") then
		return false
	end
	return pcall(SetItemRef, link, "[" .. prof .. "]", "LeftButton")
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

local resendMine

-- Tells the guild what I have. Called after a scan, at login and hourly.
function Craft.Announce()
	local me = myGuid()
	local member = me and store().members[me]
	if not sharing() then
		return
	end
	Craft.PruneRequests()
	resendMine()
	for prof, rec in pairs(member and member.profs or {}) do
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
-- Requests
------------------------------------------------------------------------

local REQUEST_DAYS, FINISHED_DAYS = 14, 3
local STATUSES = { open = true, claimed = true, done = true, cancelled = true }

local function reqs()
	local s = store()
	s.requests = s.requests or {}
	return s.requests
end

local function sendRequest(r)
	ch.Send(
		Comm.Pack(
			"Q",
			r.id,
			r.key,
			r.by,
			r.mats and 1 or 0,
			r.status,
			r.claimedBy or "",
			r.at,
			r.to or ""
		)
	)
end

local function memberName(guid)
	local m = GL.db.members[guid]
	return m and m.name or "?"
end

local function isOfficer(guid)
	return guid ~= nil and GL.Polls.IsOfficer(guid) or false
end

-- "Name-Realm" or "Name" to a member's guid.
local function guidOf(sender)
	if not sender then
		return nil
	end
	local name = sender:match("^[^-]+"):lower()
	for guid, m in pairs(GL.db.members) do
		if m.name and m.name:lower() == name then
			return guid
		end
	end
end

Craft.GuidOf = guidOf

-- Are these two guids the same person (one is the other, or they share a
-- main)?
local function samePerson(a, b)
	if not (a and b) or a == "" or b == "" then
		return false
	end
	if a == b then
		return true
	end
	local mainOf = GL.Alts and GL.Alts.MainOf
	if not mainOf then
		return false
	end
	return (mainOf(a) or a) == (mainOf(b) or b)
end

Craft.SamePerson = samePerson

-- Can I, on this character or one of my alts, make `key`?
local function iHold(key)
	local me = myGuid()
	for guid, m in pairs(store().members) do
		if samePerson(guid, me) then
			for _, rec in pairs(m.profs) do
				for _, k in ipairs(rec.recipes) do
					if k == key then
						return true
					end
				end
			end
		end
	end
	return false
end

-- Is this request waiting on me: asked of me (or an alt), or asked of
-- anyone and I can make it? Never my own.
local function forMe(r, me)
	me = me or myGuid()
	if not me or samePerson(r.by, me) then
		return false
	end
	if r.to and r.to ~= "" then
		return samePerson(r.to, me)
	end
	return iHold(r.key)
end

Craft.ForMe = forMe

-- `to`: the crafter's guid, or nil to ask anyone who can make it.
function Craft.CreateRequest(key, mats, at, to)
	local me = myGuid()
	if not (me and type(key) == "number") then
		return nil
	end
	if to ~= nil and (type(to) ~= "string" or samePerson(to, me)) then
		return nil
	end
	local s = store()
	s.reqSeq = (s.reqSeq or 0) + 1
	local r = {
		id = s.reqSeq .. "@" .. me,
		key = key,
		by = me,
		mats = mats and true or false,
		status = "open",
		claimedBy = "",
		at = at or now(),
		to = to or "",
	}
	reqs()[r.id] = r
	sendRequest(r)
	events.fire()
	return r
end

local function change(id, status, claimedBy, at, allowed)
	local r = reqs()[id]
	if not (r and allowed(r)) then
		return false
	end
	r.status = status
	r.claimedBy = claimedBy or r.claimedBy
	r.at = math.max(at or now(), r.at + 1)
	sendRequest(r)
	events.fire()
	return true
end

function Craft.Claim(id, at)
	local me = myGuid()
	return change(id, "claimed", me, at, function(r)
		return r.status == "open" and r.by ~= me
	end)
end

function Craft.Complete(id, at)
	local me = myGuid()
	return change(id, "done", nil, at, function(r)
		return (r.status == "open" or r.status == "claimed")
			and (r.by == me or r.claimedBy == me or isOfficer(me))
	end)
end

function Craft.Cancel(id, at)
	local me = myGuid()
	return change(id, "cancelled", nil, at, function(r)
		return (r.status == "open" or r.status == "claimed")
			and (r.by == me or isOfficer(me))
	end)
end

-- May `sender` (a member guid) make this change to the request?
local function authorised(r, existing, sender)
	if r.status == "open" then
		return existing == nil and sender == r.by
	elseif r.status == "claimed" then
		return sender ~= nil and sender == r.claimedBy and sender ~= r.by
	end
	local claimed = existing and existing.claimedBy or r.claimedBy
	if r.status == "done" then
		return sender == r.by or sender == claimed or isOfficer(sender)
	end
	return sender == r.by or isOfficer(sender)
end

local function beep()
	local kit = SOUNDKIT
	local sound = kit and (kit.READY_CHECK or kit.RAID_WARNING)
	if PlaySound and sound and GL.db.settings.requestSound ~= false then
		pcall(PlaySound, sound)
	end
end

-- `isNew`: the first time I hear of this request.
local function announceRequest(r, isNew)
	local me = myGuid()
	if r.status == "open" and isNew and forMe(r, me) then
		local verb = r.to ~= "" and "asked you to make" or "asked for"
		GL.Print(
			string.format(
				"%s %s %s. Open the Crafting tab to claim it.",
				memberName(r.by),
				verb,
				Craft.RecipeName(r.key)
			)
		)
		beep()
	elseif r.status == "claimed" and r.by == me and r.claimedBy ~= me then
		GL.Print(
			string.format(
				"%s will make your %s.",
				memberName(r.claimedBy),
				Craft.RecipeName(r.key)
			)
		)
	end
end

ch.On("Q", function(f, sender)
	local id, key, by = f[2], tonumber(f[3]), f[4]
	local status, claimed, stamp = f[6], f[7] or "", tonumber(f[8])
	if not (id and key and by and stamp and STATUSES[status]) then
		return
	end
	if not GL.db.members[by] or stamp > now() + 300 then
		return
	end
	local existing = reqs()[id]
	if existing and existing.at >= stamp then
		return
	end
	local r = {
		id = id,
		key = key,
		by = by,
		mats = f[5] == "1",
		status = status,
		claimedBy = claimed,
		at = stamp,
		-- older versions leave `to` out: keep what we knew
		to = (f[9] and f[9] ~= "") and f[9] or (existing and existing.to or ""),
	}
	if not authorised(r, existing, guidOf(sender)) then
		return
	end
	reqs()[id] = r
	announceRequest(r, existing == nil)
	events.fire()
end)

-- Open ones for me first, then other open ones (newest first), then
-- claimed, then finished.
function Craft.Requests()
	local me = myGuid()
	local rank = { open = 1, claimed = 2, done = 3, cancelled = 3 }
	local out = {}
	for _, r in pairs(reqs()) do
		local to = r.to or ""
		local waiting = forMe(r, me)
		out[#out + 1] = {
			rank = rank[r.status]
				- ((r.status == "open" and waiting) and 1 or 0),
			to = to,
			toName = to ~= "" and memberName(to) or nil,
			forMe = waiting,
			id = r.id,
			key = r.key,
			status = r.status,
			mats = r.mats,
			at = r.at,
			by = r.by,
			claimedBy = r.claimedBy,
			itemName = Craft.RecipeName(r.key),
			requesterName = memberName(r.by),
			claimerName = r.claimedBy ~= "" and memberName(r.claimedBy) or nil,
			mine = r.by == me,
			claimedByMe = r.claimedBy == me,
		}
	end
	table.sort(out, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.at > b.at
	end)
	return out
end

function Craft.OpenCount()
	local n = 0
	for _, r in pairs(reqs()) do
		if r.status == "open" then
			n = n + 1
		end
	end
	return n
end

-- Open requests waiting on me (see forMe).
function Craft.ForMeCount()
	local me, n = myGuid(), 0
	for _, r in pairs(reqs()) do
		if r.status == "open" and forMe(r, me) then
			n = n + 1
		end
	end
	return n
end

function Craft.PruneRequests(at)
	at = at or now()
	for id, r in pairs(reqs()) do
		local age = at - r.at
		local finished = r.status == "done" or r.status == "cancelled"
		if
			age > REQUEST_DAYS * 86400
			or (finished and age > FINISHED_DAYS * 86400)
		then
			reqs()[id] = nil
		end
	end
end

-- My own open and claimed requests again, for members who missed them.
function resendMine()
	local me, n = myGuid(), 0
	for _, r in pairs(reqs()) do
		local active = r.status == "open" or r.status == "claimed"
		if active and (r.by == me or r.claimedBy == me) and n < 10 then
			sendRequest(r)
			n = n + 1
		end
	end
end

------------------------------------------------------------------------
-- Queries
------------------------------------------------------------------------

-- Guild members who are online right now, as a guid set.
function Craft.OnlineMap()
	local online = {}
	for _, e in ipairs(GL.Roster.Scan()) do
		if e.online then
			online[e.guid] = true
		end
	end
	return online
end

local function mainOf(guid)
	return GL.Alts and GL.Alts.MainOf(guid) or guid
end

-- One row per recipe: { key, name, prof, crafters, count, online }.
-- online: { [guid] = true }. Crafters list online ones first, then by skill.
-- Quality and binding of an item (bind: 0 none, 1 pickup, 2 equip, 3 use,
-- 4 quest), or nil while the game has not cached it.
function Craft.ItemFacts(key)
	local fn = key > 0 and ((C_Item and C_Item.GetItemInfo) or GetItemInfo)
	if not fn then
		return nil
	end
	local ok, _, _, quality, _, _, _, _, _, _, _, _, _, _, bind = pcall(fn, key)
	if ok and type(quality) == "number" then
		return quality, bind
	end
	return nil
end

-- The item's class (0 consumable, 2 weapon, 4 armour, ...), known from the
-- item id alone; nil when the client cannot say.
function Craft.ItemClass(key)
	local fn = key > 0
		and ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)
	if not fn then
		return nil
	end
	local ok, _, _, _, _, _, class = pcall(fn, key)
	return ok and type(class) == "number" and class or nil
end

local function passes(row, opts)
	local quality, bind = Craft.ItemFacts(row.key)
	local want = opts.binding
	if want == "hidebop" and bind == 1 then
		return false
	elseif want == "boe" and bind ~= 2 then
		return false
	elseif want == "bop" and bind ~= 1 then
		return false
	elseif want == "unknown" and bind ~= nil then
		return false
	end
	return not (opts.rarity and quality and quality < opts.rarity)
end

-- opts (optional): binding ("hidebop", "all", "boe", "bop", "unknown") and
-- rarity (minimum quality). Also returns how many recipes matched the search
-- but were hidden by opts, so an empty list can say the filters did it.
function Craft.RecipeRows(online, search, onlyProf, opts)
	local byKey, order = {}, {}
	for guid, m in pairs(store().members) do
		local member = GL.db.members[guid]
		for prof, rec in pairs(m.profs) do
			for _, key in
				ipairs(onlyProf and onlyProf ~= prof and {} or rec.recipes)
			do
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
	local out, hidden = {}, 0
	for _, row in ipairs(order) do
		row.name = Craft.RecipeName(row.key)
		row.heading = Craft.RecipeHeading(row.key)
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
		local found = needle == ""
			or row.name:lower():find(needle, 1, true)
			or row.prof:lower():find(needle, 1, true)
		if found and opts and not passes(row, opts) then
			hidden = hidden + 1
		elseif found then
			out[#out + 1] = row
		end
	end
	table.sort(out, function(a, b)
		if a.prof ~= b.prof then
			return a.prof < b.prof
		end
		if a.heading ~= b.heading then
			return a.heading < b.heading
		end
		return a.name < b.name
	end)
	return out, hidden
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

-- True when any member's recipe list holds this key.
function Craft.KnownKey(key)
	for _, m in pairs(store().members) do
		for _, rec in pairs(m.profs) do
			for _, k in ipairs(rec.recipes) do
				if k == key then
					return true
				end
			end
		end
	end
	return false
end

-- Others running the addon, as the header status chip labels it.
function Craft.PeerText()
	local n = ch.Peers(PEER_SECONDS)
	if n == 0 then
		return "No guildmates online"
	end
	return n == 1 and "1 guildmate synced" or n .. " guildmates synced"
end

-- Tooltip lines for the header chip: what it counts, and where the report is.
function Craft.PeerTip()
	return {
		"Other guildmates running GuildLedger who are online now.",
		"The troubleshooting report is in Settings.",
	}
end

ch.On("H", function()
	events.fire()
end)

function Craft.Hello()
	ch.Send(Comm.Pack("H", GL.version or ""))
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
	frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	local scanDue, itemsDue
	frame:SetScript("OnEvent", function(_, event)
		if event == "GET_ITEM_INFO_RECEIVED" then
			itemsDue = itemsDue or GetTime() + ITEMS_DELAY
		elseif event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(LOGIN_DELAY, Craft.Announce)
			C_Timer.After(LOGIN_DELAY, Craft.Hello)
		else
			scanDue = GetTime() + SCAN_DELAY
		end
	end)
	local sinceAnnounce, sinceHello = 0, 0
	frame:SetScript(
		"OnUpdate",
		GL.Perf.Wrap("Craft tick", function(_, elapsed)
			sinceAnnounce = sinceAnnounce + elapsed
			sinceHello = sinceHello + elapsed
			if sinceHello >= HELLO_EVERY then
				sinceHello = 0
				Craft.Hello()
			end
			if scanDue and GetTime() >= scanDue then
				scanDue = nil
				if Craft.ScanOwn() then
					Craft.Announce()
				end
			end
			if itemsDue and GetTime() >= itemsDue then
				itemsDue = nil
				events.fire() -- items loaded: lists recolor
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
