-- Loot history and wishlists. The history is the drops of guild members in
-- this character's group (items of the minimum quality or better), newest
-- first, 90 days. Whoever sees a drop first tells the guild, so everyone ends
-- up with the same log. Each member's wishlist (up to 20 items) is shared as
-- well, so a drop shows who wanted it.
-- Stored in GuildLedgerDB.loot: log[] = { at, who (guid), itemID, name,
-- quality, count, shared }, wish[guid] = { at, items = { itemID } },
-- minQuality.
-- Messages (prefix GuildLedgerEco):
--   L at "id,id,..."  a wishlist; only the sender's own is accepted, newest
--                     `at` wins.
--   D at who itemID quality count name  a drop; any guild member may report
--                     one about a member, up to three days old.
local _, GL = ...

local Comm = GL.Comm
local Craft = GL.Craft
local Prices = GL.Prices

local Loot = {}
GL.Loot = Loot

local ch = Craft.Channel()
local DAY = 86400
local MAX_LOG = 500
local MAX_WISH = 20
local KEEP_DAYS = 90
local LOGIN_DELAY = 19

local events = GL.Util.Events()
Loot.Subscribe = events.Subscribe

function Loot.Reset() end

local function store()
	local s = GL.db.loot or {}
	GL.db.loot = s
	s.log = s.log or {}
	s.wish = s.wish or {}
	return s
end

local function me()
	return UnitGUID and UnitGUID("player") or nil
end

local function nameOf(guid)
	local m = GL.db.members[guid]
	return m and m.name or "?"
end

------------------------------------------------------------------------
-- Reading the chat line
------------------------------------------------------------------------

-- Turns a game string such as "%s receives loot: %s." into a pattern.
local function pattern(fmt)
	local p = fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. p .. "$"
end

-- { global, fallback, another player's, has a count }; stacks come first
-- because the plain forms would swallow the count.
local FORMS = {
	{ "LOOT_ITEM_MULTIPLE", "%s receives loot: %sx%d.", true, true },
	{ "LOOT_ITEM", "%s receives loot: %s.", true, false },
	{ "LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d.", false, true },
	{ "LOOT_ITEM_SELF", "You receive loot: %s.", false, false },
}

-- name, link, count, mine; nil when the line is not a drop.
function Loot.Parse(msg)
	if type(msg) ~= "string" then
		return nil
	end
	for _, form in ipairs(FORMS) do
		local fmt = _G[form[1]] or form[2]
		local a, b, c = msg:match(pattern(fmt))
		if a then
			local who, link, n
			if form[3] then
				who, link, n = a, b, c
			else
				link, n = a, b
			end
			if who or form[3] == false then
				return who, link, tonumber(n) or 1, not form[3]
			end
		end
	end
	return nil
end

local QUALITY = {
	ff9d9d9d = 0,
	ffffffff = 1,
	ff1eff00 = 2,
	ff0070dd = 3,
	ffa335ee = 4,
	ffff8000 = 5,
}

function Loot.Quality(link)
	local colour = type(link) == "string"
		and link:match("^|c(%x%x%x%x%x%x%x%x)")
	return colour and QUALITY[colour:lower()] or nil
end

------------------------------------------------------------------------
-- History
------------------------------------------------------------------------

function Loot.MinQuality()
	return store().minQuality or 3
end

function Loot.SetMinQuality(q)
	if not (type(q) == "number" and q >= 0 and q <= 5 and q % 1 == 0) then
		return false
	end
	store().minQuality = q
	events.fire()
	return true
end

local LABELS = {
	[0] = "Poor or better",
	[1] = "Common or better",
	[2] = "Uncommon or better",
	[3] = "Rare or better",
	[4] = "Epic or better",
	[5] = "Legendary only",
}

function Loot.QualityLabel(q)
	return LABELS[q] or LABELS[3]
end

-- Uncommon, rare, epic, then round again.
function Loot.CycleMinQuality()
	local q = Loot.MinQuality()
	return Loot.SetMinQuality(q >= 4 and 2 or q + 1 < 2 and 2 or q + 1)
end

local function itemName(link)
	return link:match("%[(.-)%]") or "an item"
end

-- The entry already kept for this member, item and minute, if any.
local function seenAlready(s, who, itemID, at)
	local bucket = math.floor(at / 60)
	for i = #s.log, 1, -1 do
		local e = s.log[i]
		if at - e.at > 120 then
			break
		end
		if
			e.who == who
			and e.itemID == itemID
			and math.floor(e.at / 60) == bucket
		then
			return e
		end
	end
	return nil
end

-- Keeps an entry once. A repeat only notes that the guild has it. Returns
-- the new entry, or nil.
local function add(e, shared)
	local s = store()
	local old = seenAlready(s, e.who, e.itemID, e.at)
	if old then
		old.shared = old.shared or shared
		return nil
	end
	e.shared = shared or nil
	s.log[#s.log + 1] = e
	while #s.log > MAX_LOG do
		table.remove(s.log, 1)
	end
	events.fire()
	return e
end

-- Tells the guild about a drop I saw, unless someone else gets there first:
-- every client waits a few seconds and stays quiet if the drop has already
-- been reported.
local function share(e)
	C_Timer.After(2 + math.random() * 8, function()
		if not e.shared then
			e.shared = true
			ch.Send(
				Comm.Pack(
					"D",
					e.at,
					e.who,
					e.itemID,
					e.quality,
					e.count,
					e.name
				)
			)
		end
	end)
end

-- Records a drop from a chat line. Returns the entry, or nil when it was
-- skipped (not a drop, below the minimum, not a guild member, a repeat).
function Loot.Record(msg, at)
	local name, link, count, mine = Loot.Parse(msg)
	if not link then
		return nil
	end
	local quality = Loot.Quality(link)
	local itemID = Craft.ParseItemID(link)
	if not (itemID and quality and quality >= Loot.MinQuality()) then
		return nil
	end
	local who = mine and me() or Craft.GuidOf(name)
	if not who then
		return nil
	end
	local e = add({
		at = at or time(),
		who = who,
		itemID = itemID,
		name = itemName(link),
		quality = quality,
		count = count,
	})
	if e then
		share(e)
	end
	return e
end

-- A drop a guildmate reported: from a member, about a member, in the last
-- three days.
ch.On("D", function(f, sender)
	local at, who, itemID = tonumber(f[2]), f[3], tonumber(f[4])
	local quality, count = tonumber(f[5]), tonumber(f[6])
	if not (at and who and itemID and quality and count and f[7]) then
		return
	end
	if not (Craft.GuidOf(sender) and GL.db.members[who]) then
		return
	end
	if at > time() + 300 or time() - at > 3 * DAY then
		return
	end
	if quality < Loot.MinQuality() or quality > 5 or count < 1 then
		return
	end
	add({
		at = at,
		who = who,
		itemID = itemID,
		name = f[7]:sub(1, 60),
		quality = quality,
		count = count,
	}, true)
end)

-- Names of members whose list holds the item, A to Z.
function Loot.WishersOf(itemID)
	local out = {}
	for guid, w in pairs(store().wish) do
		for _, id in ipairs(w.items) do
			if id == itemID then
				out[#out + 1] = nameOf(guid)
				break
			end
		end
	end
	table.sort(out)
	return out
end

-- The history, newest first, narrowed by a member's name or item words.
function Loot.Rows(filter)
	local needle = (filter or ""):lower()
	local out = {}
	for _, e in ipairs(store().log) do
		local who = nameOf(e.who)
		if
			needle == ""
			or who:lower():find(needle, 1, true)
			or e.name:lower():find(needle, 1, true)
		then
			out[#out + 1] = {
				at = e.at,
				who = e.who,
				whoName = who,
				itemID = e.itemID,
				name = e.name,
				quality = e.quality,
				count = e.count,
				wanted = table.concat(Loot.WishersOf(e.itemID), ", "),
			}
		end
	end
	table.sort(out, function(a, b)
		return a.at > b.at
	end)
	return out
end

-- A raid night: drops no more than this many seconds apart.
local NIGHT_GAP = 6 * 3600

-- Splits newest-first drops into raid nights. Each night has its newest and
-- oldest drop times (its key is the oldest), its count and its rows.
function Loot.Nights(rows)
	local out = {}
	local last
	for _, r in ipairs(rows) do
		if not last or last.oldest - r.at > NIGHT_GAP then
			last = { newest = r.at, oldest = r.at, count = 0, rows = {} }
			out[#out + 1] = last
		end
		last.oldest = r.at
		last.count = last.count + 1
		last.rows[last.count] = r
	end
	return out
end

function Loot.Prune(at)
	at = at or time()
	local s = store()
	local kept = {}
	for _, e in ipairs(s.log) do
		if at - e.at <= KEEP_DAYS * DAY then
			kept[#kept + 1] = e
		end
	end
	s.log = kept
end

------------------------------------------------------------------------
-- Wishlists
------------------------------------------------------------------------

local function parse(item)
	local id = type(item) == "number" and item
		or Craft.ParseItemID(tostring(item))
		or tonumber(item)
	id = id and math.floor(id)
	return id and id > 0 and id or nil
end

local function mine()
	local guid = me()
	if not guid then
		return nil
	end
	local w = store().wish[guid]
	if not w then
		w = { at = 0, items = {} }
		store().wish[guid] = w
	end
	return w
end

local function shareWish(w)
	ch.Send(Comm.Pack("L", w.at, table.concat(w.items, ",")))
end

local function touch(w, at)
	w.at = math.max(at or time(), w.at + 1)
	shareWish(w)
	events.fire()
end

function Loot.WishAdd(item, at)
	local id, w = parse(item), mine()
	if not (id and w) then
		return false
	end
	for _, have in ipairs(w.items) do
		if have == id then
			return true
		end
	end
	if #w.items >= MAX_WISH then
		return false
	end
	w.items[#w.items + 1] = id
	touch(w, at)
	return true
end

function Loot.WishRemove(item, at)
	local id, w = parse(item), mine()
	if not (id and w) then
		return false
	end
	for i, have in ipairs(w.items) do
		if have == id then
			table.remove(w.items, i)
			touch(w, at)
			return true
		end
	end
	return false
end

-- My own list, with item names.
function Loot.Wishes()
	local w = mine()
	local out = {}
	for _, id in ipairs(w and w.items or {}) do
		out[#out + 1] = { itemID = id, name = Craft.RecipeName(id) }
	end
	return out
end

ch.On("L", function(f, sender)
	local stamp, list = tonumber(f[2]), f[3]
	if not stamp or stamp > time() + 300 then
		return
	end
	local guid = Craft.GuidOf(sender)
	if not guid then
		return
	end
	local old = store().wish[guid]
	if old and old.at >= stamp then
		return
	end
	local items = {}
	for id in (list or ""):gmatch("%d+") do
		if #items < MAX_WISH then
			items[#items + 1] = tonumber(id)
		end
	end
	store().wish[guid] = { at = stamp, items = items }
	events.fire()
end)

-- Every wished-for item, most wanted first: { itemID, name, count, who,
-- price, trend (change since the price last moved), cheap (down 20%+) }.
function Loot.WishRows()
	local by = {}
	for _, w in pairs(store().wish) do
		for _, id in ipairs(w.items) do
			by[id] = true
		end
	end
	local out = {}
	for id in pairs(by) do
		local who = Loot.WishersOf(id)
		local seen = store().prices
		seen = seen or {}
		store().prices = seen
		local rec = seen[tostring(id)] or {}
		seen[tostring(id)] = rec
		local price = Prices.Auction(id)
		if price and rec.price and price ~= rec.price then
			rec.prev = rec.price
		end
		rec.price = price or rec.price
		out[#out + 1] = {
			itemID = id,
			name = Craft.RecipeName(id),
			count = #who,
			who = table.concat(who, ", "),
			price = price,
			trend = price and rec.prev and price - rec.prev or nil,
			cheap = price ~= nil
				and rec.prev ~= nil
				and price * 5 <= rec.prev * 4,
		}
	end
	table.sort(out, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.name < b.name
	end)
	return out
end

-- My list again, for members who missed it.
function Loot.Announce()
	Loot.Prune()
	local w = mine()
	if w and #w.items > 0 then
		shareWish(w)
	end
end

function Loot.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("CHAT_MSG_LOOT")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function(_, event, msg)
		if event == "CHAT_MSG_LOOT" then
			Loot.Record(msg)
		else
			C_Timer.After(LOGIN_DELAY, Loot.Announce)
		end
	end)
	Loot.frame = frame
end
