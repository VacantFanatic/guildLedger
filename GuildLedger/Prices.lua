-- Item prices. Auctionator is optional: with it installed the auction price
-- is its last scan; without it every price is nil and callers show a hint.
local _, GL = ...

local Prices = {}
GL.Prices = Prices

local CALLER = "GuildLedger"

local function api()
	return Auctionator and Auctionator.API and Auctionator.API.v1
end

function Prices.Available()
	local v1 = api()
	return v1 ~= nil and type(v1.GetAuctionPriceByItemID) == "function"
end

-- Price history for the median: per item, a list of { d = day, p = copper }
-- kept in db.prices. A sample is added when the scan price changes, at most
-- one per day (a second change the same day replaces it). Local only, never
-- sent to the guild.
local HISTORY_DAYS = 14
local MIN_SAMPLES = 3

local function today()
	return math.floor((time and time() or 0) / 86400)
end

local function record(itemID, price)
	local db = GL.db
	if not db then
		return
	end
	db.prices = db.prices or {}
	local list = db.prices[itemID]
	if not list then
		list = {}
		db.prices[itemID] = list
	end
	local day = today()
	local last = list[#list]
	if last and last.p == price then
		return
	end
	if last and last.d == day then
		last.p = price
	else
		list[#list + 1] = { d = day, p = price }
	end
	while #list > 0 and list[1].d <= day - HISTORY_DAYS do
		table.remove(list, 1)
	end
end

-- Drops stale samples and empty lists for every item; called once at login so
-- items that are never read again do not keep old samples in SavedVariables.
function Prices.Prune()
	local prices = GL.db and GL.db.prices
	if not prices then
		return
	end
	local cutoff = today() - HISTORY_DAYS
	for id, list in pairs(prices) do
		while #list > 0 and list[1].d <= cutoff do
			table.remove(list, 1)
		end
		if #list == 0 then
			prices[id] = nil
		end
	end
end

-- Latest auction price in copper, or nil. A plain read: it records nothing.
function Prices.Auction(itemID)
	if not Prices.Available() then
		return nil
	end
	local ok, price = pcall(api().GetAuctionPriceByItemID, CALLER, itemID)
	if ok and type(price) == "number" and price > 0 then
		return price
	end
	return nil
end

-- Median of the kept samples in copper, or nil with fewer than three.
function Prices.Median(itemID)
	local list = GL.db and GL.db.prices and GL.db.prices[itemID]
	if not list or #list < MIN_SAMPLES then
		return nil
	end
	local values = {}
	for i, sample in ipairs(list) do
		values[i] = sample.p
	end
	table.sort(values)
	local n = #values
	if n % 2 == 1 then
		return values[(n + 1) / 2]
	end
	return math.floor((values[n / 2] + values[n / 2 + 1]) / 2)
end

-- The price to plan with: the median when mode is "median" and enough
-- history exists, otherwise the latest scan. Nil when there is no scan price.
function Prices.Smoothed(itemID, mode)
	local latest = Prices.Auction(itemID)
	if latest then
		record(itemID, latest) -- only the planning price feeds the history
	end
	if latest and mode ~= "latest" then
		return Prices.Median(itemID) or latest
	end
	return latest
end

-- GetItemInfo moved to C_Item in newer clients.
local function itemInfo(itemID)
	local fn = GetItemInfo or (C_Item and C_Item.GetItemInfo)
	if not fn then
		return nil
	end
	local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(fn, itemID)
	return ok and sell or nil
end

-- What a vendor pays, in copper, or nil while the item is not cached.
function Prices.Vendor(itemID)
	local sell = itemInfo(itemID)
	if type(sell) == "number" then
		return sell
	end
	return nil
end

-- 12345 -> "1g 23s 45c"; zero parts are left out.
function Prices.Money(copper)
	copper = math.floor(tonumber(copper) or 0)
	local sign = copper < 0 and "-" or ""
	copper = math.abs(copper)
	local g = math.floor(copper / 10000)
	local s = math.floor(copper / 100) % 100
	local c = copper % 100
	local parts = {}
	if g > 0 then
		parts[#parts + 1] = g .. "g"
	end
	if s > 0 then
		parts[#parts + 1] = s .. "s"
	end
	if c > 0 or #parts == 0 then
		parts[#parts + 1] = c .. "c"
	end
	return sign .. table.concat(parts, " ")
end
