-- Market tab: what the guild can craft and sell, narrowed by filters.
local _, GL = ...

local Craft = GL.Craft
local Market = GL.Market
local Bank = GL.Bank
local Watch = GL.Watch
local Prices = GL.Prices
local UI = GL.UI
local T = UI.TOKENS

local MarketView = {}
GL.MarketView = MarketView

local CHIP_W, CHIP_H, CHIP_GAP, CHIPS_PER_ROW = 96, 24, 4, 6
local CYCLE_W, CYCLE_GAP = 98, 4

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
		{ text = "<10g", value = 100000 },
		{ text = "<50g", value = 500000 },
		{ text = "<200g", value = 2000000 },
	},
	kind = {
		label = "Type",
		default = "any",
		{ text = "all", value = "any" },
		{ text = "consumables", value = "consumable" },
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
		sorts = true,
		default = "profit",
		{ text = "profit", value = "profit" },
		{ text = "margin", value = "margin" },
		{ text = "sells for", value = "sell" },
		{ text = "cost", value = "cost" },
	},
	priceMode = {
		label = "Price",
		default = "median",
		sorts = true,
		{ text = "median", value = "median" },
		{ text = "latest", value = "latest" },
	},
	minTotal = {
		label = "Worth",
		{ text = "any" },
		{ text = "10g+", value = 100000 },
		{ text = "50g+", value = 500000 },
		{ text = "200g+", value = 2000000 },
	},
	tab = {
		label = "Tab",
		{ text = "all" },
		{ text = "1", value = 1 },
		{ text = "2", value = 2 },
		{ text = "3", value = 3 },
		{ text = "4", value = 4 },
		{ text = "5", value = 5 },
		{ text = "6", value = 6 },
		{ text = "7", value = 7 },
		{ text = "8", value = 8 },
	},
	bsort = {
		label = "Sort",
		sorts = true,
		default = "total",
		{ text = "worth", value = "total" },
		{ text = "unit price", value = "unit" },
		{ text = "count", value = "count" },
	},
}
local VIEWS = {
	{ key = "craft", label = "Craft and sell" },
	{ key = "bank", label = "Bank items" },
	{ key = "watch", label = "Watchlist" },
}
local ORDERS = {
	craft = { "minProfit", "minMargin", "maxCost", "kind", "crafter", "sort" },
	bank = { "minTotal", "tab", "bsort" },
	watch = {},
}
local HEADERS = {
	craft = { "Item", "Sells for", "Costs", "Profit", "Margin" },
	bank = { "Item", "Count", "Each", "Worth", "" },
	watch = { "Item", "Sells for", "Vendor", "Change", "" },
}
-- The price mode is not a filter, so it sits beside the search box.
local SEARCH_ROW = { craft = "priceMode" }
local TOP = 34

local state = {
	view = "craft",
	list = {},
	search = "",
	chips = {},
	crafter = "any",
	kind = "any",
	sort = "profit",
	bsort = "total",
	priceMode = "median",
}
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

-- The widgets, for tests.
function MarketView.GetUI()
	return ui
end

local function default(name)
	return OPTIONS[name].default
end

-- How many filters are set in this view (the sort is not a filter).
function MarketView.Active()
	local n = 0
	for _, name in ipairs(ORDERS[state.view]) do
		if not OPTIONS[name].sorts and state[name] ~= default(name) then
			n = n + 1
		end
	end
	if state.view == "craft" and state.prof then
		n = n + 1
	end
	if state.view ~= "watch" and state.search ~= "" then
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
		kind = state.kind,
		sort = state.sort,
		priceMode = state.priceMode,
	}
	if state.crafter == "online" then
		f.online = Craft.OnlineMap()
	end
	return f
end

local function bankFilter()
	return {
		search = state.search,
		minTotal = state.minTotal,
		tab = state.tab,
		sort = state.bsort,
	}
end

local function officer()
	return GL.Polls.IsOfficer(UnitGUID("player"))
end

local function bankSummary()
	if Bank.ItemsAt() == 0 then
		return "Open the guild bank to scan its items."
	end
	if #state.list == 0 then
		return "No priced items match. Reset the filters to see everything."
	end
	local total = 0
	for _, r in ipairs(state.list) do
		total = total + r.total
	end
	return string.format(
		"%d items worth %s at your last auction scan, seen in the bank %s.",
		#state.list,
		Prices.Money(total),
		GL.Util.Ago(time() - Bank.ItemsAt())
	)
end

local function watchSummary()
	if #state.list == 0 then
		return officer() and "Add an item by its ID or by pasting its link."
			or "Officers have not added any items yet."
	end
	return string.format(
		"%d item%s watched. Change is the move since the price last changed here.",
		#state.list,
		#state.list == 1 and "" or "s"
	)
end

function MarketView.Summary()
	if state.view == "watch" then
		return watchSummary()
	end
	if not Market.Available() then
		return Market.Summary()
	end
	if state.view == "bank" then
		return bankSummary()
	end
	local shown = #state.list
	if shown == 0 and MarketView.Active() > 0 then
		return "No items match. Reset the filters to see everything."
	end
	if MarketView.Active() > 0 then
		return string.format(
			"Showing %d of %d items.",
			shown,
			#Market.Ideas({ priceMode = state.priceMode, kind = state.kind })
		)
	end
	return Market.Summary(state.priceMode)
end

-- Who to whisper (craft view), or what an officer may do (watchlist).
function MarketView.RowMenu(r)
	local items = {}
	if state.view == "watch" then
		if officer() then
			items[1] = {
				text = "Remove from the watchlist",
				onClick = function()
					Watch.Remove(r.key)
				end,
			}
		end
		return items
	end
	for i, c in ipairs(r.crafters or {}) do
		if i > 8 then
			break
		end
		items[#items + 1] = {
			text = "Whisper " .. c.name,
			onClick = function()
				GL.Util.OpenWhisper(c.name)
			end,
		}
	end
	return items
end

local function signed(copper)
	return (copper >= 0 and "+" or "") .. Prices.Money(copper)
end

local function money(copper)
	return copper and Prices.Money(copper) or "-"
end

local FILL = {}

function FILL.craft(c, r)
	c.c1:SetText(r.name)
	c.c2:SetText(r.sell and Prices.Money(r.sell) or "no price")
	c.c3:SetText(money(r.cost))
	c.c4:SetText(r.profit and signed(r.profit) or "-")
	local color = T.textMuted
	if r.profit then
		color = r.profit > 0 and T.success or T.danger
	end
	UI.SetColor(c.c4, color)
	c.c5:SetText(r.margin and r.margin < 9999 and r.margin .. "%" or "-")
end

function FILL.bank(c, r)
	c.c1:SetText(r.name)
	c.c2:SetText(tostring(r.count))
	c.c3:SetText(Prices.Money(r.unit))
	c.c4:SetText(Prices.Money(r.total))
	UI.SetColor(c.c4, T.text)
	c.c5:SetText("")
end

function FILL.watch(c, r)
	c.c1:SetText(r.name)
	c.c2:SetText(money(r.price))
	c.c3:SetText(money(r.vendor))
	c.c4:SetText(r.trend and signed(r.trend) or "-")
	UI.SetColor(c.c4, (r.trend or 0) >= 0 and T.textMuted or T.danger)
	c.c5:SetText("")
end

local function fill(row, r)
	FILL[state.view](row.cells, r)
end

local function paintChips()
	local show = state.view == "craft"
	for i, chip in ipairs(state.chips) do
		local b = ui.chips[i]
		if b then
			b:SetText(
				chip.prof and (chip.label .. " " .. chip.crafters) or "All"
			)
			UI.SetButtonActive(b, chip.prof == state.prof)
			b:SetShown(show)
		end
	end
	for i = #state.chips + 1, #ui.chips do
		ui.chips[i]:Hide()
	end
end

-- Cycle buttons for this view sit in a row; the others are hidden.
local function paintCycle(name, x, y, shown)
	shown[name] = true
	local opt = OPTIONS[name]
	local text
	for _, o in ipairs(opt) do
		if o.value == state[name] then
			text = o.text
		end
	end
	local b = ui.cycles[name]
	b:SetText(opt.label .. ": " .. (text or opt[1].text))
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", x, y)
	local fs = b.GetFontString and b:GetFontString()
	if fs then
		local set = not opt.sorts and state[name] ~= default(name)
		UI.SetColor(fs, set and T.warning or T.text)
	end
end

local function paintCycles()
	local shown = {}
	for i, name in ipairs(ORDERS[state.view]) do
		paintCycle(
			name,
			(i - 1) * (CYCLE_W + CYCLE_GAP),
			-(state.view == "craft" and 94 + TOP or 60 + TOP),
			shown
		)
	end
	local beside = SEARCH_ROW[state.view]
	if beside then
		paintCycle(beside, 208, -60 - TOP, shown)
	end
	for name, b in pairs(ui.cycles) do
		b:SetShown(shown[name] == true)
	end
end

local function paintViews()
	for i, v in ipairs(VIEWS) do
		UI.SetButtonActive(ui.views[i], v.key == state.view)
	end
	for i, key in ipairs({ "c1", "c2", "c3", "c4", "c5" }) do
		tbl.headers[key]:SetText(HEADERS[state.view][i])
	end
	ui.search:SetShown(state.view ~= "watch")
	ui.add:SetShown(state.view == "watch" and officer())
	ui.reset:SetShown(MarketView.Active() > 0)
end

local function paint()
	state.chips = Market.Chips()
	paintViews()
	paintChips()
	paintCycles()
	tbl:Paint(state.list, fill)
	ui.empty:SetText(MarketView.Summary())
	ui.empty:SetShown(#state.list == 0)
	ui.note:SetText(MarketView.Summary())
	ui.note:SetShown(#state.list > 0)
end

local function refresh()
	if state.view == "bank" then
		state.list = Market.BankItems(bankFilter())
	elseif state.view == "watch" then
		state.list = Watch.Rows()
	else
		state.list = Market.Ideas(filter())
	end
	paint()
end

local function set(name, value)
	state[name] = value
	tbl.offset = 0
	refresh()
end

function MarketView.SetView(view)
	set("view", view)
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
	for name, opt in pairs(OPTIONS) do
		state[name] = opt.default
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
			-TOP - row * (CHIP_H + CHIP_GAP)
		)
		b:Hide()
		ui.chips[i] = b
	end
end

local function buildControls(panel)
	ui.views = {}
	for i, v in ipairs(VIEWS) do
		local b = UI.MakeButton(panel, 130, function()
			MarketView.SetView(v.key)
		end, UI.BTN_H)
		b:SetText(v.label)
		b:SetPoint("TOPLEFT", panel, "TOPLEFT", (i - 1) * 134, 0)
		ui.views[i] = b
	end
	ui.search = UI.MakeEditBox(panel, 200, "Search items")
	panel.searchBox = ui.search -- Ctrl+F target (Window.lua)
	ui.search:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -60 - TOP)
	ui.search:SetScript("OnTextChanged", function(self)
		MarketView.SetSearch(self:GetText())
	end)
	ui.search:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	ui.reset = UI.MakeButton(panel, 110, MarketView.Reset, 28)
	ui.reset:SetText("Reset filters")
	ui.reset:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -60 - TOP)
	ui.add = UI.MakeButton(panel, 110, function()
		GL.BankForm.Open("watch")
	end, 28, "primary")
	ui.add:SetText("Add item")
	ui.add:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -60 - TOP)
	ui.cycles = {}
	for name in pairs(OPTIONS) do
		local b = UI.MakeButton(panel, CYCLE_W, function()
			MarketView.Cycle(name)
		end, UI.BTN_H)
		ui.cycles[name] = b
	end
end

function MarketView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ui.panel = panel
	buildChips(panel)
	buildControls(panel)
	ui.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -128 - TOP)
	ui.note:SetWidth(UI.CONTENT_W - 8)
	ui.note:SetJustifyH("LEFT")
	UI.SetColor(ui.note, T.textMuted)
	tbl = UI.MakeTable(panel, {
		flexText = { ui.note, 8 },
		columns = COLUMNS,
		rowHeight = 26,
		top = -170 - TOP,
		headerY = -150 - TOP,
		ruleY = -166 - TOP,
		onClick = function(r)
			local items = MarketView.RowMenu(r)
			if #items > 0 then
				UI.OpenMenu(items)
			end
		end,
	})
	ui.empty = UI.EmptyMessage(panel, tbl.holder)
	ui.tbl = tbl -- the rows, for tests
	panel:SetScript("OnShow", refresh)
	local function again()
		if panel:IsShown() then
			refresh()
		end
	end
	Craft.Subscribe(again)
	GL.Bank.Subscribe(again)
	Watch.Subscribe(again)
	panel:Hide()
	return panel
end
