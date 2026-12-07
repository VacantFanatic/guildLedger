-- Bank & gold tab. One table, relabelled per view: the overview (who put
-- gold in), the log, and later goals, requests and the market.
local _, GL = ...

local Bank = GL.Bank
local Prices = GL.Prices
local UI = GL.UI
local T = UI.TOKENS
local L = GL.L

local BankView = {}
GL.BankView = BankView

local TAB_W, TAB_H, TAB_GAP = 110, 44, 4
local MODES = { "overview", "log" }

local state = { mode = "overview", list = {}, search = "" }
local ui = {}
local tbl

local COLUMNS = {
	{ key = "c1", label = "", x = 12, w = 130, font = "GameFontHighlight" },
	{ key = "c2", label = "", x = 148, w = 100, color = T.textMuted },
	{ key = "c3", label = "", x = 254, w = 240, flex = 1, color = T.textMuted },
	{ key = "c4", label = "", x = 500, w = 100, color = T.textMuted },
}

local HEADERS = {
	overview = { L["Member"], L["Put in"], L["Taken out"], L["Net"] },
	log = { L["When"], L["Member"], L["What"], "" },
}

function BankView.GetState()
	return state
end

local function signed(copper)
	return (copper >= 0 and "+" or "") .. Prices.Money(copper)
end

-- The balance, when it was seen and how it has moved, in words.
function BankView.Summary()
	if Bank.BalanceAt() == 0 then
		return L["Open the guild bank once to capture its balance and log."]
	end
	local ago = GL.Util.Ago(time() - Bank.BalanceAt())
	local text =
		string.format("Balance %s, seen %s.", Prices.Money(Bank.Balance()), ago)
	for _, days in ipairs({ 7, 30 }) do
		local change = Bank.NetChange(days)
		if change then
			text = text .. string.format(" %d days: %s.", days, signed(change))
		end
	end
	return text
end

local function fill(row, r)
	local c = row.cells
	if state.mode == "overview" then
		c.c1:SetText(r.name)
		c.c2:SetText(Prices.Money(r.deposited))
		c.c3:SetText(Prices.Money(r.withdrawn))
		local net = r.deposited - r.withdrawn
		c.c4:SetText(signed(net))
		UI.SetColor(c.c4, net >= 0 and T.success or T.danger)
	else
		c.c1:SetText(GL.Util.Ago(time() - r.at))
		c.c2:SetText(r.name)
		c.c3:SetText(r.text)
		c.c4:SetText("")
	end
end

local function paint()
	ui.tabs[1].number:SetText(Prices.Money(Bank.Balance()):match("^%S+"))
	ui.tabs[2].number:SetText(tostring(#Bank.LogRows("")))
	for i, mode in ipairs(MODES) do
		UI.SetButtonActive(ui.tabs[i], mode == state.mode)
	end
	for i, key in ipairs({ "c1", "c2", "c3", "c4" }) do
		tbl.headers[key]:SetText(HEADERS[state.mode][i])
	end
	tbl:Paint(state.list, fill)
	ui.search:SetShown(state.mode == "log")
	ui.empty:SetShown(#state.list == 0)
	ui.note:SetText(BankView.Summary())
end

local function refresh()
	if state.mode == "log" then
		state.list = Bank.LogRows(state.search)
	else
		state.list = Bank.Contributors()
	end
	paint()
end

function BankView.SetMode(mode)
	state.mode = mode
	tbl.offset = 0
	refresh()
end

function BankView.SetSearch(text)
	state.search = text or ""
	tbl.offset = 0
	refresh()
end

function BankView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ui.tabs = UI.MakeStatRow(
		panel,
		{
			{ label = L["Balance"], colour = T.accent },
			{ label = L["Log"], colour = T.text },
		},
		TAB_W,
		TAB_H,
		TAB_GAP,
		function(i)
			BankView.SetMode(MODES[i])
		end
	)
	ui.search = UI.MakeEditBox(panel, 200)
	ui.search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -10)
	ui.search:SetScript("OnTextChanged", function(self)
		BankView.SetSearch(self:GetText())
	end)
	ui.search:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	ui.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -54)
	ui.note:SetWidth(UI.CONTENT_W - 8)
	ui.note:SetJustifyH("LEFT")
	UI.SetColor(ui.note, T.textMuted)

	tbl = UI.MakeTable(panel, {
		columns = COLUMNS,
		rowHeight = 26,
		top = -96,
		headerY = -76,
		ruleY = -92,
	})
	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", tbl.holder, "TOPLEFT", 4, -8)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		L["Nothing here yet. Open the guild bank and this fills in."]
	)
	UI.SetColor(ui.empty, T.textMuted)

	panel:SetScript("OnShow", refresh)
	Bank.Subscribe(function()
		if panel:IsShown() then
			refresh()
		end
	end)
	panel:Hide()
	return panel
end
