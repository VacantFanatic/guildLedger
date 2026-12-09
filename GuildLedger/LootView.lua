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

local state = { mode = "history", list = {}, search = "" }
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

local function fill(row, r)
	local c = row.cells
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

local function paint()
	ui.tabs[1].number:SetText(tostring(#Loot.Rows("")))
	ui.tabs[2].number:SetText(tostring(#Loot.WishRows()))
	for i, mode in ipairs(MODES) do
		UI.SetButtonActive(ui.tabs[i], mode == state.mode)
	end
	for i, key in ipairs({ "c1", "c2", "c3", "c4" }) do
		tbl.headers[key]:SetText(HEADERS[state.mode][i])
	end
	tbl:Paint(state.list, fill)
	ui.search:SetShown(state.mode == "history")
	ui.new:SetShown(state.mode == "wishlist")
	ui.empty:SetShown(#state.list == 0)
	ui.note:SetText(LootView.Summary())
end

local function refresh()
	if state.mode == "wishlist" then
		state.list = Loot.WishRows()
	else
		state.list = Loot.Rows(state.search)
	end
	paint()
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
	ui.search = UI.MakeEditBox(panel, 200)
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
			UI.OpenMenu(LootView.RowMenu(r))
		end,
	})
	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", tbl.holder, "TOPLEFT", 4, -8)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		L["Nothing here yet. Epic drops from guild members in your group show up as they happen."]
	)
	UI.SetColor(ui.empty, T.textMuted)

	panel:SetScript("OnShow", refresh)
	Loot.Subscribe(function()
		if panel:IsShown() then
			refresh()
		end
	end)
	panel:Hide()
	return panel
end
