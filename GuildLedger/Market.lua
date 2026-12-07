-- What the guild could craft and sell. Reagents are read from my own
-- profession windows (they are not shared), prices come from Auctionator.
local _, GL = ...

local Prices = GL.Prices
local Craft = GL.Craft

local Market = {}
GL.Market = Market

local AH_CUT = 0.05

local function mats()
	local s = GL.db.crafting
	s.mats = s.mats or {}
	return s.mats
end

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
	mats()[tostring(key)] = list
	return true
end

function Market.Available()
	return Prices.Available()
end

-- Reagent cost in copper, or nil when any price is unknown.
local function costOf(list)
	local total = 0
	for _, m in ipairs(list) do
		local price = Prices.Auction(m.id) or Prices.Vendor(m.id)
		if not price then
			return nil
		end
		total = total + price * m.n
	end
	return total
end

-- Craftable items worth pricing: { key, name, prof, sell, cost, profit,
-- crafters }, best profit first.
function Market.Ideas(online)
	local out = {}
	if not Market.Available() then
		return out
	end
	for _, row in ipairs(Craft.RecipeRows(online or {}, "", nil)) do
		local list = row.key > 0 and mats()[tostring(row.key)]
		local sell = list and Prices.Auction(row.key)
		local cost = sell and costOf(list)
		if cost then
			out[#out + 1] = {
				key = row.key,
				name = row.name,
				prof = row.prof,
				sell = sell,
				cost = cost,
				profit = math.floor(sell * (1 - AH_CUT)) - cost,
				crafters = row.crafters,
			}
		end
	end
	table.sort(out, function(a, b)
		if a.profit ~= b.profit then
			return a.profit > b.profit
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

function Market.Summary()
	if not Market.Available() then
		return "Install Auctionator to see prices here."
	end
	local n = #Market.Ideas()
	if n == 0 then
		return "Open a profession window to read its reagents, then scan the auction house."
	end
	return string.format(
		"%d item%s priced. Profit is after the 5%% auction cut, from your last scan.",
		n,
		n == 1 and "" or "s"
	)
end
