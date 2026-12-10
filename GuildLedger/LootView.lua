-- Loot tab: what dropped and who got it, and what each member is wishing for.
-- One table, relabelled per view.
local _, GL = ...

local Loot = GL.Loot
local UI = GL.UI
local T = UI.TOKENS
local L = GL.L

local LootView = {}
GL.LootView = LootView

local TAB_W, TAB_H, TAB_GAP = 110, 44, 4
local MODES = { "history", "wishlist" }
local QUALITY_COLOUR =
	{ [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000" }

local state = {
	mode = "history",
	list = {},
	display = {},
	nights = {},
	night = nil,
	search = "",
}
local ui = {}
local tbl

local COLUMNS = {
	{ key = "c1", label = "", x = 12, w = 90, color = T.textMuted },
	{ key = "c2", label = "", x = 108, w = 110, font = "GameFontHighlight" },
	{ key = "c3", label = "", x = 224, w = 230, flex = 1 },
	{ key = "c4", label = "", x = 460, w = 150, color = T.textMuted },
}

local HEADERS = {
	history = { L["When"], L["Member"], L["Item"], L["Wanted by"] },
	wishlist = { L["Wanted"], L["Sells for"], L["Item"], L["Members"] },
}

function LootView.GetState()
	return state
end

local function isMine(itemID)
	for _, w in ipairs(Loot.Wishes()) do
		if w.itemID == itemID then
			return true
		end
	end
	return false
end

-- What a click on a row may do.
function LootView.RowMenu(r)
	local items = {}
	if isMine(r.itemID) then
		items[1] = {
			text = "Remove from my wishlist",
			onClick = function()
				Loot.WishRemove(r.itemID)
			end,
		}
	else
		items[1] = {
			text = "Add to my wishlist",
			onClick = function()
				Loot.WishAdd(r.itemID)
			end,
		}
	end
	return items
end

function LootView.Summary()
	if state.mode == "wishlist" then
		return string.format(
			"%d items wanted. Your list holds up to 20 and is shared with the guild.",
			#state.list
		)
	end
	local n = #Loot.Rows("")
	if n == 0 then
		return L["Drops from guild members in your group are recorded here."]
	end
	return string.format(
		"%d drop%s of quality %d or better, shared with the guild and kept for 90 days.",
		n,
		n == 1 and "" or "s",
		Loot.MinQuality()
	)
end

local function itemText(name, quality)
	local colour = QUALITY_COLOUR[quality]
	return colour and ("|c" .. colour .. name .. "|r") or name
end

local function fillHeader(row, h)
	local c = row.cells
	c.c1:SetText(h.label)
	c.c2:SetText(h.span)
	c.c3:SetText(GL.Util.plural(h.count, "drop"))
	c.c4:SetText("")
	UI.SetColor(c.c1, T.accent)
	UI.SetColor(c.c3, T.textMuted)
end

local function fill(row, r)
	local c = row.cells
	if r.header then
		return fillHeader(row, r)
	end
	if state.mode == "wishlist" then
		c.c1:SetText(tostring(r.count))
		c.c2:SetText(r.price and GL.Prices.Money(r.price) or "-")
		UI.SetColor(c.c2, r.cheap and T.success or T.textMuted)
		c.c3:SetText(r.cheap and (r.name .. " (cheap)") or r.name)
		c.c4:SetText(r.who)
		return
	end
	c.c1:SetText(GL.Util.Ago(time() - r.at))
	c.c2:SetText(r.whoName)
	UI.SetColor(c.c2, T.text)
	local text = itemText(r.name, r.quality)
	c.c3:SetText(r.count > 1 and (text .. " x" .. r.count) or text)
	c.c4:SetText(r.wanted)
end

-- "Fri 11 Dec", the day the night's first drop fell on.
local function nightLabel(night)
	return date("%a %d %b", night.oldest)
end

local function nightText(night)
	return nightLabel(night) .. " - " .. GL.Util.plural(night.count, "drop")
end

local function selectedNight()
	for _, night in ipairs(state.nights) do
		if night.oldest == state.night then
			return night
		end
	end
end

local function nightItems()
	local items = { { text = L["All raid nights"], value = nil } }
	for i, night in ipairs(state.nights) do
		items[i + 1] = { text = nightText(night), value = night.oldest }
	end
	return items
end

local function paint()
	ui.tabs[1].number:SetText(tostring(#Loot.Rows("")))
	ui.tabs[2].number:SetText(tostring(#Loot.WishRows()))
	for i, mode in ipairs(MODES) do
		UI.SetButtonActive(ui.tabs[i], mode == state.mode)
	end
	for i, key in ipairs({ "c1", "c2", "c3", "c4" }) do
		tbl.headers[key]:SetText(HEADERS[state.mode][i])
	end
	tbl:Paint(state.display, fill)
	local night = selectedNight()
	ui.night:SetText(night and nightText(night) or L["All raid nights"])
	ui.night.selectedValue = night and night.oldest or nil
	ui.night:SetShown(state.mode == "history")
	ui.search:SetShown(state.mode == "history")
	ui.new:SetShown(state.mode == "wishlist")
	ui.empty:SetShown(#state.list == 0)
	ui.note:SetText(LootView.Summary())
end

-- The drops of the chosen raid night, newest first (all of them if none).
local function inNight(rows)
	local night = selectedNight()
	if not night then
		return rows
	end
	local out = {}
	for _, r in ipairs(rows) do
		if r.at >= night.oldest and r.at <= night.newest then
			out[#out + 1] = r
		end
	end
	return out
end

-- Rows under a header per raid night. Nights come from the whole history,
-- so a search does not split one night in two.
local function buildDisplay(rows)
	local out, i = {}, 1
	for _, night in ipairs(state.nights) do
		local mine = {}
		while rows[i] and rows[i].at >= night.oldest do
			if rows[i].at <= night.newest then
				mine[#mine + 1] = rows[i]
			end
			i = i + 1
		end
		if #mine > 0 then
			out[#out + 1] = {
				header = true,
				label = nightLabel(night),
				span = date("%H:%M", night.oldest)
					.. " - "
					.. date("%H:%M", night.newest),
				count = #mine,
			}
			for _, r in ipairs(mine) do
				out[#out + 1] = r
			end
		end
	end
	return out
end

local function refresh()
	if state.mode == "wishlist" then
		state.list = Loot.WishRows()
		state.display = state.list
	else
		state.nights = Loot.Nights(Loot.Rows(""))
		if not selectedNight() then
			state.night = nil
		end
		state.list = inNight(Loot.Rows(state.search))
		state.display = buildDisplay(state.list)
	end
	paint()
end

function LootView.SetNight(key)
	state.night = key
	tbl.offset = 0
	refresh()
end

function LootView.SetMode(mode)
	state.mode = mode
	tbl.offset = 0
	refresh()
end

function LootView.SetSearch(text)
	state.search = text or ""
	tbl.offset = 0
	refresh()
end

function LootView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ui.tabs = UI.MakeStatRow(
		panel,
		{
			{ label = L["History"], colour = T.accent },
			{ label = L["Wishlists"], colour = T.text },
		},
		TAB_W,
		TAB_H,
		TAB_GAP,
		function(i)
			LootView.SetMode(MODES[i])
		end
	)
	ui.night = UI.MakeDropdown(panel, 170, nightItems, function(item)
		LootView.SetNight(item.value)
	end)
	ui.night:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -208, -8)
	ui.search = UI.MakeEditBox(panel, 200, "Search")
	panel.searchBox = ui.search -- Ctrl+F target (Window.lua)
	ui.search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -10)
	ui.search:SetScript("OnTextChanged", function(self)
		LootView.SetSearch(self:GetText())
	end)
	ui.search:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	ui.new = UI.MakeButton(panel, 130, function()
		GL.BankForm.Open("wish")
	end, 28, "primary")
	ui.new:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -8)
	ui.new:SetText("Wish for an item")
	ui.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -54)
	ui.note:SetWidth(UI.CONTENT_W - 8)
	ui.note:SetJustifyH("LEFT")
	UI.SetColor(ui.note, T.textMuted)

	tbl = UI.MakeTable(panel, {
		flexText = { ui.note, 8 },
		columns = COLUMNS,
		rowHeight = 26,
		top = -96,
		headerY = -76,
		ruleY = -92,
		onClick = function(r)
			if not r.header then
				UI.OpenMenu(LootView.RowMenu(r))
			end
		end,
	})
	ui.empty = UI.EmptyMessage(
		panel,
		tbl.holder,
		L["Nothing here yet. Epic drops from guild members in your group show up as they happen."]
	)

	panel:SetScript("OnShow", refresh)
	Loot.Subscribe(function()
		if panel:IsShown() then
			refresh()
		end
	end)
	panel:Hide()
	return panel
end
