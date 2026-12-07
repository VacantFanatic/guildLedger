-- Market tab: what the guild can craft and sell, narrowed by filters.
local _, GL = ...

local Craft = GL.Craft
local Market = GL.Market
local Prices = GL.Prices
local UI = GL.UI
local T = UI.TOKENS

local MarketView = {}
GL.MarketView = MarketView

local CHIP_W, CHIP_H, CHIP_GAP, CHIPS_PER_ROW = 96, 24, 4, 6
local CYCLE_W, CYCLE_GAP = 116, 6

-- Each cycle button steps through these; a nil value means "any".
local OPTIONS = {
	minProfit = {
		label = "Profit",
		{ text = "any" },
		{ text = "1g+", value = 10000 },
		{ text = "5g+", value = 50000 },
		{ text = "20g+", value = 200000 },
		{ text = "50g+", value = 500000 },
	},
	minMargin = {
		label = "Margin",
		{ text = "any" },
		{ text = "25%+", value = 25 },
		{ text = "50%+", value = 50 },
		{ text = "100%+", value = 100 },
	},
	maxCost = {
		label = "Cost",
		{ text = "any" },
		{ text = "under 10g", value = 100000 },
		{ text = "under 50g", value = 500000 },
		{ text = "under 200g", value = 2000000 },
	},
	crafter = {
		label = "Crafter",
		default = "any",
		{ text = "anyone", value = "any" },
		{ text = "online", value = "online" },
		{ text = "me", value = "me" },
	},
	sort = {
		label = "Sort",
		default = "profit",
		{ text = "profit", value = "profit" },
		{ text = "margin", value = "margin" },
		{ text = "sells for", value = "sell" },
		{ text = "cost", value = "cost" },
	},
}
local ORDER = { "minProfit", "minMargin", "maxCost", "crafter", "sort" }

local state = { list = {}, search = "", chips = {}, crafter = "any" }
state.sort = "profit"
local ui = {}
local tbl

local COLUMNS = {
	{
		key = "c1",
		label = "Item",
		x = 12,
		w = 210,
		flex = 1,
		font = "GameFontHighlight",
	},
	{ key = "c2", label = "Sells for", x = 228, w = 100, color = T.textMuted },
	{ key = "c3", label = "Costs", x = 334, w = 100, color = T.textMuted },
	{ key = "c4", label = "Profit", x = 440, w = 90, color = T.textMuted },
	{ key = "c5", label = "Margin", x = 536, w = 64, color = T.textMuted },
}

function MarketView.GetState()
	return state
end

local function default(name)
	return OPTIONS[name].default
end

-- How many filters are set (the sort is not a filter).
function MarketView.Active()
	local n = 0
	for _, name in ipairs({ "minProfit", "minMargin", "maxCost", "crafter" }) do
		if state[name] ~= default(name) then
			n = n + 1
		end
	end
	if state.prof then
		n = n + 1
	end
	if state.search ~= "" then
		n = n + 1
	end
	return n
end

local function filter()
	local f = {
		prof = state.prof,
		search = state.search,
		minProfit = state.minProfit,
		minMargin = state.minMargin,
		maxCost = state.maxCost,
		crafter = state.crafter,
		sort = state.sort,
	}
	if state.crafter == "online" then
		f.online = Craft.OnlineMap()
	end
	return f
end

function MarketView.Summary()
	if not Market.Available() then
		return Market.Summary()
	end
	local shown = #state.list
	if shown == 0 and MarketView.Active() > 0 then
		return "No items match. Reset the filters to see everything."
	end
	if MarketView.Active() > 0 then
		return string.format(
			"Showing %d of %d priced items.",
			shown,
			#Market.Ideas()
		)
	end
	return Market.Summary()
end

function MarketView.RowMenu(r)
	local items = {}
	for i, c in ipairs(r.crafters) do
		if i > 8 then
			break
		end
		items[#items + 1] = {
			text = "Whisper " .. c.name,
			onClick = function()
				ChatFrame_OpenChat("/w " .. c.name .. " ")
			end,
		}
	end
	return items
end

local function signed(copper)
	return (copper >= 0 and "+" or "") .. Prices.Money(copper)
end

local function fill(row, r)
	local c = row.cells
	c.c1:SetText(r.name)
	c.c2:SetText(Prices.Money(r.sell))
	c.c3:SetText(Prices.Money(r.cost))
	c.c4:SetText(signed(r.profit))
	UI.SetColor(c.c4, r.profit > 0 and T.success or T.danger)
	c.c5:SetText(r.margin >= 9999 and "-" or r.margin .. "%")
end

local function paintChips()
	for i, chip in ipairs(state.chips) do
		local b = ui.chips[i]
		if b then
			b:SetText(
				chip.prof and (chip.label .. " " .. chip.crafters) or "All"
			)
			UI.SetButtonActive(b, chip.prof == state.prof)
			b:Show()
		end
	end
	for i = #state.chips + 1, #ui.chips do
		ui.chips[i]:Hide()
	end
end

local function paintCycles()
	for _, name in ipairs(ORDER) do
		local opt = OPTIONS[name]
		local text
		for _, o in ipairs(opt) do
			if o.value == state[name] then
				text = o.text
			end
		end
		local b = ui.cycles[name]
		b:SetText(opt.label .. ": " .. (text or "any"))
		local fs = b.GetFontString and b:GetFontString()
		if fs then
			local set = name ~= "sort" and state[name] ~= default(name)
			UI.SetColor(fs, set and T.warning or T.text)
		end
	end
end

local function paint()
	state.chips = Market.Chips()
	paintChips()
	paintCycles()
	tbl:Paint(state.list, fill)
	ui.reset:SetShown(MarketView.Active() > 0)
	ui.empty:SetText(MarketView.Summary())
	ui.empty:SetShown(#state.list == 0)
	ui.note:SetText(MarketView.Summary())
end

local function refresh()
	state.list = Market.Ideas(filter())
	paint()
end

local function set(name, value)
	state[name] = value
	tbl.offset = 0
	refresh()
end

function MarketView.SetProfession(prof)
	set("prof", prof)
end

function MarketView.SetSearch(text)
	set("search", text or "")
end

-- Steps a filter to its next value, wrapping round to "any".
function MarketView.Cycle(name)
	local opt = OPTIONS[name]
	local at = 1
	for i, o in ipairs(opt) do
		if o.value == state[name] then
			at = i
		end
	end
	set(name, opt[at % #opt + 1].value)
end

function MarketView.Reset()
	state.prof, state.search = nil, ""
	for _, name in ipairs(ORDER) do
		state[name] = default(name)
	end
	ui.search:SetText("")
	set("sort", "profit")
end

local function buildChips(panel)
	ui.chips = {}
	for i = 1, CHIPS_PER_ROW * 2 do
		local b = UI.MakeButton(panel, CHIP_W, function()
			local chip = state.chips[i]
			if chip then
				MarketView.SetProfession(chip.prof)
			end
		end, CHIP_H)
		local col, row =
			(i - 1) % CHIPS_PER_ROW, math.floor((i - 1) / CHIPS_PER_ROW)
		b:SetPoint(
			"TOPLEFT",
			panel,
			"TOPLEFT",
			col * (CHIP_W + CHIP_GAP),
			-row * (CHIP_H + CHIP_GAP)
		)
		b:Hide()
		ui.chips[i] = b
	end
end

local function buildControls(panel)
	ui.search = UI.MakeEditBox(panel, 200)
	ui.search:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -60)
	ui.search:SetScript("OnTextChanged", function(self)
		MarketView.SetSearch(self:GetText())
	end)
	ui.search:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	ui.reset = UI.MakeButton(panel, 110, MarketView.Reset, 28)
	ui.reset:SetText("Reset filters")
	ui.reset:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -60)
	ui.cycles = {}
	for i, name in ipairs(ORDER) do
		local b = UI.MakeButton(panel, CYCLE_W, function()
			MarketView.Cycle(name)
		end, 26)
		b:SetPoint(
			"TOPLEFT",
			panel,
			"TOPLEFT",
			(i - 1) * (CYCLE_W + CYCLE_GAP),
			-94
		)
		ui.cycles[name] = b
	end
end

function MarketView.Build(parent)
	local panel = UI.ContentPanel(parent)
	buildChips(panel)
	buildControls(panel)
	ui.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -128)
	ui.note:SetWidth(UI.CONTENT_W - 8)
	ui.note:SetJustifyH("LEFT")
	UI.SetColor(ui.note, T.textMuted)
	tbl = UI.MakeTable(panel, {
		columns = COLUMNS,
		rowHeight = 26,
		top = -170,
		headerY = -150,
		ruleY = -166,
		onClick = function(r)
			local items = MarketView.RowMenu(r)
			if #items > 0 then
				UI.OpenMenu(items)
			end
		end,
	})
	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", tbl.holder, "TOPLEFT", 4, -8)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	UI.SetColor(ui.empty, T.textMuted)
	panel:SetScript("OnShow", refresh)
	Craft.Subscribe(function()
		if panel:IsShown() then
			refresh()
		end
	end)
	panel:Hide()
	return panel
end
