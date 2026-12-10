-- What the guild could craft and sell. Reagents are read from my own
-- profession windows (they are not shared), prices come from Auctionator.
local _, GL = ...

local Prices = GL.Prices
local Comm = GL.Comm
local Craft = GL.Craft

local Market = {}
GL.Market = Market

local AH_CUT = 0.05

local function mats()
	local s = GL.db.crafting
	s.mats = s.mats or {}
	return s.mats
end

local ch = Craft.Channel()
local MAX_REAGENTS = 8

local function sameMats(a, b)
	if not (a and b) or #a ~= #b then
		return false
	end
	for i, m in ipairs(a) do
		if m.id ~= b[i].id or m.n ~= b[i].n then
			return false
		end
	end
	return true
end

-- What a recipe needs, as { { id, n } }, or nil when it is not known.
function Market.Mats(key)
	return mats()[tostring(key)]
end

local function share(key, list)
	local parts = {}
	for _, m in ipairs(list) do
		parts[#parts + 1] = m.id .. ":" .. m.n
	end
	ch.Send(Comm.Pack("T", key, table.concat(parts, ",")))
end

-- "2000:4,2001:2" to a list, or nil when anything in it is out of range.
local function parseMats(text)
	local list = {}
	for id, n in tostring(text):gmatch("(%d+):(%d+)") do
		id, n = tonumber(id), tonumber(n)
		if id < 1 or id > 1e8 or n < 1 or n > 999 then
			return nil
		end
		list[#list + 1] = { id = id, n = n }
	end
	return #list > 0 and #list <= MAX_REAGENTS and list or nil
end

-- A guildmate's reagents for a recipe someone in the guild can make. What I
-- read myself, or already hold, is never replaced.
ch.On("T", function(f, sender)
	local key = tonumber(f[2])
	local list = key and key > 0 and parseMats(f[3])
	if not (list and Craft.GuidOf(sender) and Craft.KnownKey(key)) then
		return
	end
	if not Market.Mats(key) then
		mats()[tostring(key)] = list
	end
end)

-- Stores what the recipe needs, under the item it makes. Returns whether
-- anything was read.
function Market.ReadMats(recipeID, key)
	local T = C_TradeSkillUI
	if not (T and T.GetRecipeSchematic) then
		return false
	end
	local ok, schematic = pcall(T.GetRecipeSchematic, recipeID, false)
	if not ok or type(schematic) ~= "table" then
		return false
	end
	local list = {}
	for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
		local first = slot.reagents and slot.reagents[1]
		if first and first.itemID and (slot.quantityRequired or 0) > 0 then
			list[#list + 1] = { id = first.itemID, n = slot.quantityRequired }
		end
	end
	if #list == 0 then
		return false
	end
	if not sameMats(Market.Mats(key), list) then
		mats()[tostring(key)] = list
		share(key, list)
	end
	return true
end

function Market.Available()
	return Prices.Available()
end

-- Reagent cost in copper, or nil when any price is unknown. Mode is
-- "median" (default) or "latest", see Prices.Smoothed.
local function costOf(list, mode)
	local total = 0
	for _, m in ipairs(list) do
		local price = Prices.Smoothed(m.id, mode) or Prices.Vendor(m.id)
		if not price then
			return nil
		end
		total = total + price * m.n
	end
	return total
end

-- Orders ideas by one field (best first when desc). An idea with no value
-- for the field goes last.
local function byField(field, desc)
	return function(a, b)
		local x, y = a[field], b[field]
		if x == nil or y == nil then
			return x ~= nil and y == nil
		end
		if desc then
			return x > y
		end
		return x < y
	end
end

local SORTS = {
	profit = byField("profit", true),
	margin = byField("margin", true),
	sell = byField("sell", true),
	cost = byField("cost", false),
}

local function craftable(idea, filter)
	if filter.crafter == "online" then
		for _, c in ipairs(idea.crafters) do
			if filter.online and filter.online[c.guid] then
				return true
			end
		end
		return false
	elseif filter.crafter == "me" then
		for _, c in ipairs(idea.crafters) do
			if c.guid == UnitGUID("player") then
				return true
			end
		end
		return false
	end
	return true
end

-- Sale price and reagent cost of a recipe, nil when unknown. Only items with
-- known reagents are priced, or any item for the consumables filter, so the
-- other kinds read no prices they do not show.
local function quote(row, filter)
	if row.key <= 0 then
		return nil, nil
	end
	local list = mats()[tostring(row.key)]
	if not list and filter.kind ~= "consumable" then
		return nil, nil
	end
	local sell = Prices.Smoothed(row.key, filter.priceMode)
	return sell, sell and list and costOf(list, filter.priceMode)
end

-- The idea for a recipe. Profit and margin are nil without a cost.
local function ideaOf(row, sell, cost)
	local profit = cost and math.floor(sell * (1 - AH_CUT)) - cost
	return {
		key = row.key,
		name = row.name,
		prof = row.prof,
		sell = sell,
		cost = cost,
		profit = profit,
		margin = profit
			and (cost > 0 and math.floor(profit * 100 / cost) or 9999),
		crafters = row.crafters,
	}
end

-- Does the idea pass every filter that is set?
local function passes(idea, f)
	if f.kind == "consumable" and Craft.ItemClass(idea.key) ~= 0 then
		return false
	end
	if not idea.profit and (f.minProfit or f.minMargin or f.maxCost) then
		return false
	end
	return (not f.minProfit or idea.profit >= f.minProfit)
		and (not f.minMargin or idea.margin >= f.minMargin)
		and (not f.maxCost or idea.cost <= f.maxCost)
		and craftable(idea, f)
end

-- Craftable items worth pricing: { key, name, prof, sell, cost, profit,
-- margin, crafters }. Filter (all optional): prof, search, minProfit,
-- minMargin (percent), maxCost, kind ("any", "consumable"), crafter ("any", "online", "me"), online
-- (guid set), sort ("profit", "margin", "sell", "cost"), priceMode
-- ("median" of recent scans, the default, or "latest" scan).
function Market.Ideas(filter)
	filter = filter or {}
	local out = {}
	if not Market.Available() then
		return out
	end
	for _, row in
		ipairs(
			Craft.RecipeRows(filter.online or {}, filter.search, filter.prof)
		)
	do
		local sell, cost = quote(row, filter)
		-- Consumables are listed even when unpriced ("no price"); other
		-- kinds need a cost to show a profit.
		if cost or filter.kind == "consumable" then
			local idea = ideaOf(row, sell, cost)
			if passes(idea, filter) then
				out[#out + 1] = idea
			end
		end
	end
	local order = SORTS[filter.sort] or SORTS.profit
	table.sort(out, function(a, b)
		local x, y = order(a, b), order(b, a)
		if x ~= y then
			return x
		end
		return a.name < b.name
	end)
	return out
end

-- Chips for the view: All, then each profession with its crafter count.
function Market.Chips()
	local chips = { { prof = nil, label = "All" } }
	for _, c in ipairs(Craft.Coverage()) do
		chips[#chips + 1] =
			{ prof = c.prof, label = c.prof, crafters = c.crafters }
	end
	return chips
end

local BANK_SORTS = {
	total = function(a, b)
		return a.total > b.total
	end,
	unit = function(a, b)
		return a.unit > b.unit
	end,
	count = function(a, b)
		return a.count > b.count
	end,
}

-- Items in the guild bank with an auction price, worth most first. Filter
-- (optional): minTotal (copper), tab, search, sort ("total", "unit", "count").
function Market.BankItems(filter)
	filter = filter or {}
	local out = {}
	if not Market.Available() then
		return out
	end
	local needle = (filter.search or ""):lower()
	for id, t in pairs(GL.Bank.ItemTotals()) do
		local count = filter.tab and (t.tabs[filter.tab] or 0) or t.n
		local unit = count > 0 and Prices.Auction(id)
		local name = t.name or Craft.RecipeName(id)
		if unit and (needle == "" or name:lower():find(needle, 1, true)) then
			local total = unit * count
			if total >= (filter.minTotal or 0) then
				out[#out + 1] = {
					key = id,
					name = name,
					count = count,
					unit = unit,
					total = total,
					tabs = t.tabs,
				}
			end
		end
	end
	local order = BANK_SORTS[filter.sort] or BANK_SORTS.total
	table.sort(out, function(a, b)
		local x, y = order(a, b), order(b, a)
		if x ~= y then
			return x
		end
		return a.name < b.name
	end)
	return out
end

-- How many ideas earn money.
function Market.Count()
	local n = 0
	for _, idea in ipairs(Market.Ideas()) do
		if idea.profit > 0 then
			n = n + 1
		end
	end
	return n
end

function Market.Summary(mode)
	if not Market.Available() then
		return "Install Auctionator to see prices here."
	end
	local n = #Market.Ideas({ priceMode = mode })
	if n == 0 then
		return "Open a profession window to read its reagents, then scan the auction house."
	end
	return string.format(
		"%d item%s priced. Profit is after the 5%% auction cut, from %s.",
		n,
		n == 1 and "" or "s",
		mode == "latest" and "your last scan"
			or "the median of your recent scans"
	)
end
