-- Crafting tab: which recipes the guild can make and who can make them, and
-- which professions are well covered.
local _, GL = ...

local Craft = GL.Craft
local Prices = GL.Prices
local UI = GL.UI
local T = UI.TOKENS
local L = GL.L

local CraftView = {}
GL.CraftView = CraftView

local TAB_W, TAB_H, TAB_GAP = 110, 44, 4
local MODES = { "recipes", "coverage", "requests" }

local state = { mode = "recipes", list = {}, search = "" }
local ui = {}
local tbl

local COLUMNS = {
	{
		key = "c1",
		label = "",
		x = 12,
		w = 240,
		flex = 1,
		font = "GameFontHighlight",
	},
	{ key = "c2", label = "", x = 258, w = 120, color = T.textMuted },
	{ key = "c3", label = "", x = 384, w = 110, color = T.textMuted },
	{ key = "c4", label = "", x = 500, w = 100, color = T.textMuted },
}

local HEADERS = {
	recipes = { L["Recipe"], L["Profession"], L["Crafters"], L["Sells for"] },
	coverage = { L["Profession"], L["Crafters"], L["Top skill"], L["Status"] },
	requests = { L["Item"], L["Asked by"], L["Status"], L["Materials"] },
}

local STATUS = {
	ok = { text = "Covered", colour = T.success },
	only = { text = "Only one", colour = T.warning },
	none = { text = "Nobody", colour = T.danger },
}

function CraftView.GetState()
	return state
end

local function onlineMap()
	local online = {}
	for _, e in ipairs(GL.Roster.Scan()) do
		if e.online then
			online[e.guid] = true
		end
	end
	return online
end

local function crafterText(r)
	if r.online > 0 then
		return string.format("%d (%d online)", r.count, r.online)
	end
	return tostring(r.count)
end

local function sellsText(r)
	if not Prices.Available() or r.key < 0 then
		return "-"
	end
	local price = Prices.Auction(r.key)
	return price and Prices.Money(price) or "-"
end

local function requestStatus(r)
	if r.status == "claimed" then
		return "Claimed by " .. (r.claimerName or "?")
	end
	return r.status:sub(1, 1):upper() .. r.status:sub(2)
end

local function fill(row, r)
	local c = row.cells
	if state.mode == "requests" then
		c.c1:SetText(r.itemName)
		c.c2:SetText(r.requesterName)
		c.c3:SetText(requestStatus(r))
		c.c4:SetText(r.mats and "Brings materials" or "Needs materials")
		UI.SetColor(c.c3, r.status == "open" and T.accent or T.textMuted)
		UI.SetColor(c.c4, T.textMuted)
	elseif state.mode == "recipes" then
		c.c1:SetText(r.name)
		c.c2:SetText(r.prof)
		c.c3:SetText(crafterText(r))
		c.c4:SetText(sellsText(r))
		UI.SetColor(c.c4, T.textMuted)
	else
		local s = STATUS[r.status]
		c.c1:SetText(r.prof)
		c.c2:SetText(tostring(r.crafters))
		c.c3:SetText(tostring(r.highest))
		c.c4:SetText(s.text)
		UI.SetColor(c.c4, s.colour)
	end
end

local function paint()
	local counts = Craft.Counts()
	ui.tabs[1].number:SetText(tostring(counts.recipes))
	ui.tabs[2].number:SetText(tostring(#Craft.Coverage()))
	ui.tabs[3].number:SetText(tostring(Craft.OpenCount()))
	for i, mode in ipairs(MODES) do
		UI.SetButtonActive(ui.tabs[i], mode == state.mode)
	end
	for i, key in ipairs({ "c1", "c2", "c3", "c4" }) do
		tbl.headers[key]:SetText(HEADERS[state.mode][i])
	end
	if state.mode == "recipes" and not Prices.Available() then
		tbl.headers.c4:SetText("")
	end
	tbl:Paint(state.list, fill)
	ui.search:SetShown(state.mode == "recipes")
	ui.empty:SetShown(#state.list == 0)
	local sharing = GL.db.settings.shareRecipes ~= false
	ui.note:SetText(
		(
			sharing and L["Your recipes are shared with the guild."]
			or L["You are not sharing your recipes (Settings)."]
		)
			.. " "
			.. (
				Prices.Available() and L["Prices from Auctionator."]
				or L["Install Auctionator to see prices."]
			)
	)
end

local function refresh()
	if state.mode == "recipes" then
		state.list = Craft.RecipeRows(onlineMap(), state.search)
	elseif state.mode == "requests" then
		state.list = Craft.Requests()
	else
		state.list = Craft.Coverage()
	end
	paint()
end

function CraftView.SetMode(mode)
	state.mode = mode
	tbl.offset = 0
	refresh()
end

function CraftView.SetSearch(text)
	state.search = text or ""
	tbl.offset = 0
	refresh()
end

local function whisper(name)
	if ChatFrame_OpenChat then
		ChatFrame_OpenChat("/w " .. name .. " ")
	end
end

-- Clicking a request: what I may do with it, and a whisper to the asker.
function CraftView.RequestMenu(r)
	local items = {}
	local function add(text, fn)
		items[#items + 1] = { text = text, onClick = fn }
	end
	if r.status == "open" and not r.mine then
		add("Claim: I will make it", function()
			Craft.Claim(r.id)
		end)
	end
	local active = r.status == "open" or r.status == "claimed"
	if active and (r.mine or r.claimedByMe) then
		add("Done: it was handed over", function()
			Craft.Complete(r.id)
		end)
	end
	if active and (r.mine or GL.Polls.IsOfficer(UnitGUID("player"))) then
		add("Cancel the request", function()
			Craft.Cancel(r.id)
		end)
	end
	if not r.mine then
		add("Whisper " .. r.requesterName, function()
			whisper(r.requesterName)
		end)
	end
	return items
end

-- Clicking a recipe: ask for it, or a menu of the people who can make it.
function CraftView.OpenCrafters(r)
	if state.mode == "requests" and r then
		local items = CraftView.RequestMenu(r)
		if #items > 0 then
			UI.OpenMenu(items)
		end
		return
	end
	if state.mode ~= "recipes" or not r then
		return
	end
	local items = {
		{
			text = "Request this: I bring materials",
			onClick = function()
				Craft.CreateRequest(r.key, true)
			end,
		},
		{
			text = "Request this: I need materials",
			onClick = function()
				Craft.CreateRequest(r.key, false)
			end,
		},
	}
	for _, who in ipairs(r.crafters) do
		items[#items + 1] = {
			text = string.format(
				"%s (%d)%s",
				who.name,
				who.skill,
				who.online and "" or " - offline"
			),
			onClick = function()
				whisper(who.name)
			end,
		}
	end
	if #items > 0 then
		UI.OpenMenu(items)
	end
end

function CraftView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ui.tabs = UI.MakeStatRow(
		panel,
		{
			{ label = L["Recipes"], colour = T.text },
			{ label = L["Coverage"], colour = T.text },
			{ label = L["Requests"], colour = T.accent },
		},
		TAB_W,
		TAB_H,
		TAB_GAP,
		function(i)
			CraftView.SetMode(MODES[i])
		end
	)
	ui.search = UI.MakeEditBox(panel, 200)
	ui.search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -10)
	ui.search:SetScript("OnTextChanged", function(self)
		CraftView.SetSearch(self:GetText())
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
		onClick = CraftView.OpenCrafters,
	})
	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", tbl.holder, "TOPLEFT", 4, -8)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		L["Nothing here yet. Open a profession window to scan yours; "]
			.. L["other members appear as they open theirs."]
	)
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
