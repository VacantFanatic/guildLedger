-- The market watchlist: items officers want everyone to keep an eye on.
-- Stored in GuildLedgerDB.market.watch[itemID] = { id, by, at, removed },
-- plus price and prev, which stay on this machine. Removals are kept as
-- records so they sync. Message W (prefix GuildLedgerEco): id by at removed.
-- Only officers' messages are trusted; the newest `at` wins.
local _, GL = ...

local Comm = GL.Comm
local Craft = GL.Craft
local Prices = GL.Prices

local Watch = {}
GL.Watch = Watch

local ch = Craft.Channel()
local DAY = 86400
local MAX_ITEMS = 100
local LOGIN_DELAY = 17
local RESEND = 30

local events = GL.Util.Events()
Watch.Subscribe = events.Subscribe

function Watch.Reset() end

local function store()
	local m = GL.db.market or {}
	GL.db.market = m
	m.watch = m.watch or {}
	return m.watch
end

local function me()
	return UnitGUID and UnitGUID("player") or nil
end

local function officer(guid)
	return guid ~= nil and GL.Polls.IsOfficer(guid) or false
end

local function liveCount()
	local n = 0
	for _, e in pairs(store()) do
		if not e.removed then
			n = n + 1
		end
	end
	return n
end

local function send(e)
	ch.Send(Comm.Pack("W", e.id, e.by, e.at, e.removed and 1 or 0))
end

-- An item id, or an item link, as a positive whole number.
local function parse(item)
	local id = type(item) == "number" and item
		or Craft.ParseItemID(tostring(item))
		or tonumber(item)
	id = id and math.floor(id)
	return id and id > 0 and id or nil
end

function Watch.Add(item, at)
	local who, id = me(), parse(item)
	if not (officer(who) and id) then
		return false
	end
	local old = store()[tostring(id)]
	if not (old and not old.removed) and liveCount() >= MAX_ITEMS then
		return false
	end
	at = math.max(at or time(), old and old.at + 1 or 0)
	local e = old or {}
	e.id, e.by, e.at, e.removed = id, who, at, false
	store()[tostring(id)] = e
	send(e)
	events.fire()
	return true
end

function Watch.Remove(item, at)
	local id = parse(item)
	local e = id and store()[tostring(id)]
	if not (e and not e.removed and officer(me())) then
		return false
	end
	e.removed = true
	e.at = math.max(at or time(), e.at + 1)
	send(e)
	events.fire()
	return true
end

ch.On("W", function(f, sender)
	local id, by, stamp, removed = tonumber(f[2]), f[3], tonumber(f[4]), f[5]
	if not (id and id > 0 and by and stamp) or stamp > time() + 300 then
		return
	end
	if not officer(Craft.GuidOf(sender)) then
		return
	end
	local old = store()[tostring(id)]
	if old and old.at >= stamp then
		return
	end
	local gone = tonumber(removed) == 1
	if
		not gone
		and not (old and not old.removed)
		and liveCount() >= MAX_ITEMS
	then
		return
	end
	local e = old or {}
	e.id, e.by, e.at, e.removed = id, by, stamp, gone
	store()[tostring(id)] = e
	events.fire()
end)

-- Items on the list with prices, A to Z. trend is the move since the price
-- last changed here (nil until it has).
function Watch.Rows()
	local out = {}
	for _, e in pairs(store()) do
		if not e.removed then
			local price = Prices.Auction(e.id)
			if price and e.price and price ~= e.price then
				e.prev = e.price
			end
			e.price = price or e.price
			out[#out + 1] = {
				key = e.id,
				name = Craft.RecipeName(e.id),
				price = price,
				vendor = Prices.Vendor(e.id),
				trend = price and e.prev and price - e.prev or nil,
				by = e.by,
				at = e.at,
			}
		end
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	return out
end

function Watch.Prune(at)
	at = at or time()
	for key, e in pairs(store()) do
		if e.removed and at - e.at > 30 * DAY then
			store()[key] = nil
		end
	end
end

-- My own items again, for members who missed them.
function Watch.Announce()
	Watch.Prune()
	local who, n = me(), 0
	for _, e in pairs(store()) do
		if not e.removed and e.by == who and n < RESEND then
			send(e)
			n = n + 1
		end
	end
end

function Watch.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function()
		C_Timer.After(LOGIN_DELAY, Watch.Announce)
	end)
	Watch.frame = frame
end
