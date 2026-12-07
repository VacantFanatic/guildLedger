-- Bank & gold tab. One table, relabelled per view: the overview (who put
-- gold in), the log, and later goals, requests and the market.
local _, GL = ...

local Bank = GL.Bank
local Goals = GL.Goals
local Market = GL.Market
local Prices = GL.Prices
local UI = GL.UI
local T = UI.TOKENS
local L = GL.L

local BankView = {}
GL.BankView = BankView

local TAB_W, TAB_H, TAB_GAP = 110, 44, 4
local MODES = { "overview", "log", "goals", "requests", "market" }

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
	goals = { L["Goal"], L["Target"], L["Progress"], L["Status"] },
	requests = { L["Member"], L["Gold"], L["Wanted"], L["Status"] },
	market = { L["Item"], L["Sells for"], L["Costs"], L["Profit"] },
}

local function officer()
	return GL.Polls.IsOfficer(UnitGUID("player"))
end

-- Which form the New button opens in this view, if any.
function BankView.NewKind()
	if state.mode == "goals" then
		return officer() and "goal" or nil
	elseif state.mode == "requests" then
		return "request"
	end
end

local function goalStatus(r)
	if r.status == "active" then
		return r.reached and "Reached" or "Active"
	end
	return r.status == "done" and "Done" or "Cancelled"
end

-- What a click on a row may do, for this player.
function BankView.RowMenu(r)
	local items = {}
	local function add(text, fn)
		items[#items + 1] = { text = text, onClick = fn }
	end
	if state.mode == "goals" and officer() and r.status == "active" then
		add("Mark as reached", function()
			Goals.EndGoal(r.id, "done")
		end)
		add("Cancel the goal", function()
			Goals.EndGoal(r.id, "cancelled")
		end)
	elseif state.mode == "market" then
		for i, c in ipairs(r.crafters) do
			if i > 8 then
				break
			end
			add("Whisper " .. c.name, function()
				ChatFrame_OpenChat("/w " .. c.name .. " ")
			end)
		end
	elseif state.mode == "requests" then
		local live = r.status == "open" or r.status == "approved"
		if officer() and r.status == "open" then
			add("Approve", function()
				Goals.Decide(r.id, "approved")
			end)
			add("Deny", function()
				Goals.Decide(r.id, "denied")
			end)
		end
		if officer() and live then
			add("Mark as handed over", function()
				Goals.Decide(r.id, "fulfilled")
			end)
		end
		if live and (r.mine or officer()) then
			add("Cancel the request", function()
				Goals.CancelRequest(r.id)
			end)
		end
	end
	return items
end

function BankView.GetState()
	return state
end

local function signed(copper)
	return (copper >= 0 and "+" or "") .. Prices.Money(copper)
end

-- The balance, when it was seen and how it has moved, in words.
function BankView.Summary()
	if state.mode == "goals" then
		return L["Progress is gold added to the bank since each goal began."]
	elseif state.mode == "market" then
		return Market.Summary()
	elseif state.mode == "requests" then
		return string.format("%d waiting for the bank.", Goals.OpenRequests())
	end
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
	elseif state.mode == "goals" then
		c.c1:SetText(r.title)
		c.c2:SetText(Prices.Money(r.target))
		c.c3:SetText(
			string.format("%s (%d%%)", Prices.Money(r.progress), r.pct)
		)
		c.c4:SetText(goalStatus(r))
		UI.SetColor(c.c4, r.reached and T.success or T.textMuted)
	elseif state.mode == "market" then
		c.c1:SetText(r.name)
		c.c2:SetText(Prices.Money(r.sell))
		c.c3:SetText(Prices.Money(r.cost))
		c.c4:SetText(signed(r.profit))
		UI.SetColor(c.c4, r.profit > 0 and T.success or T.danger)
	elseif state.mode == "requests" then
		c.c1:SetText(r.requesterName)
		c.c2:SetText(r.gold > 0 and Prices.Money(r.gold) or "-")
		c.c3:SetText(r.note)
		c.c4:SetText(r.status:sub(1, 1):upper() .. r.status:sub(2))
		UI.SetColor(c.c4, r.status == "open" and T.accent or T.textMuted)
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
	ui.tabs[3].number:SetText(tostring(Goals.ActiveGoals()))
	ui.tabs[4].number:SetText(tostring(Goals.OpenRequests()))
	ui.tabs[5].number:SetText(tostring(Market.Count()))
	for i, mode in ipairs(MODES) do
		UI.SetButtonActive(ui.tabs[i], mode == state.mode)
	end
	for i, key in ipairs({ "c1", "c2", "c3", "c4" }) do
		tbl.headers[key]:SetText(HEADERS[state.mode][i])
	end
	tbl:Paint(state.list, fill)
	ui.search:SetShown(state.mode == "log")
	local kind = BankView.NewKind()
	ui.new:SetShown(kind ~= nil)
	if kind then
		ui.new:SetText(kind == "goal" and "New goal" or "New request")
	end
	ui.empty:SetText(
		state.mode == "market" and Market.Summary()
			or L["Nothing here yet. Open the guild bank and this fills in."]
	)
	ui.empty:SetShown(#state.list == 0)
	ui.note:SetText(BankView.Summary())
end

local function refresh()
	if state.mode == "log" then
		state.list = Bank.LogRows(state.search)
	elseif state.mode == "goals" then
		state.list = Goals.Goals()
	elseif state.mode == "requests" then
		state.list = Goals.Requests()
	elseif state.mode == "market" then
		state.list = Market.Ideas()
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
			{ label = L["Goals"], colour = T.text },
			{ label = L["Requests"], colour = T.accent },
			{ label = L["Market"], colour = T.success },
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
	ui.new = UI.MakeButton(panel, 110, function()
		local kind = BankView.NewKind()
		if kind then
			GL.BankForm.Open(kind)
		end
	end, 28, "primary")
	ui.new:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -8)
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
		onClick = function(r)
			local items = BankView.RowMenu(r)
			if #items > 0 then
				UI.OpenMenu(items)
			end
		end,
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
	local function again()
		if panel:IsShown() then
			refresh()
		end
	end
	Bank.Subscribe(again)
	Goals.Subscribe(again)
	panel:Hide()
	return panel
end
