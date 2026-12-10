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

local CHIP_W, CHIP_H, CHIP_GAP, CHIPS_PER_ROW = 96, 24, 4, 6

local state = {
	mode = "recipes",
	list = {},
	display = {},
	search = "",
	chips = {},
	binding = "hidebop",
}
local ui = {}
local tbl

local BINDINGS = { "hidebop", "all", "boe", "bop", "unknown" }
local BINDING_TEXT = {
	hidebop = "hide BoP",
	all = "all",
	boe = "BoE only",
	bop = "BoP only",
	unknown = "unknown",
}
local RARITIES = { 0, 2, 3, 4 }
local RARITY_TEXT = { [0] = "any", "common+", "uncommon+", "rare+", "epic+" }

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
	requests = { L["Item"], L["Asked by"], L["Status"], L["Materials"] },
}

function CraftView.GetState()
	return state
end

local onlineMap = Craft.OnlineMap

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

-- Open requests say who they wait on: me, a named crafter, or anyone.
function CraftView.RequestStatus(r)
	if r.status == "claimed" then
		return "Claimed by " .. (r.claimerName or "?")
	end
	if r.status == "open" and r.forMe then
		return "For you"
	end
	if r.status == "open" and r.toName then
		return "For " .. r.toName
	end
	return r.status:sub(1, 1):upper() .. r.status:sub(2)
end

local function statusColor(r)
	if r.status ~= "open" then
		return T.textMuted
	end
	return r.forMe and T.success or T.accent
end

-- The item's quality colour as { r, g, b }, or nil to keep the default.
function CraftView.NameColor(r)
	local quality = r.key and Craft.ItemFacts(r.key)
	if not quality then
		return nil
	end
	local colors = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if colors then
		return { colors.r, colors.g, colors.b }
	end
	if GetItemQualityColor then
		local red, green, blue = GetItemQualityColor(quality)
		return red and { red, green, blue } or nil
	end
	return nil
end

local function fillHeader(row, h)
	local c = row.cells
	c.c1:SetText((h.collapsed and "+ " or "- ") .. h.label)
	c.c2:SetText("")
	c.c3:SetText(tostring(h.count))
	c.c4:SetText("")
	UI.SetColor(c.c1, T.accent)
	UI.SetColor(c.c3, T.textMuted)
end

local function fill(row, r)
	local c = row.cells
	if r.header then
		fillHeader(row, r)
	elseif state.mode == "requests" then
		c.c1:SetText(r.itemName)
		c.c2:SetText(r.requesterName)
		c.c3:SetText(CraftView.RequestStatus(r))
		c.c4:SetText(r.mats and "Brings materials" or "Needs materials")
		UI.SetColor(c.c3, statusColor(r))
		UI.SetColor(c.c4, T.textMuted)
	elseif state.mode == "recipes" then
		c.c1:SetText(r.name)
		UI.SetColor(c.c1, CraftView.NameColor(r) or T.text)
		c.c2:SetText(r.prof)
		c.c3:SetText(crafterText(r))
		c.c4:SetText(sellsText(r))
		UI.SetColor(c.c4, T.textMuted)
	end
end

-- One chip per profession (and All), with how many people can craft it.
local function buildChips()
	local chips = { { prof = nil, label = "All", status = "ok" } }
	for _, c in ipairs(Craft.Coverage()) do
		chips[#chips + 1] = {
			prof = c.prof,
			label = c.prof,
			crafters = c.crafters,
			highest = c.highest,
			status = c.status,
		}
	end
	return chips
end

-- The line under the chips: what is selected, in words.
function CraftView.Summary()
	if state.mode == "requests" then
		local text = string.format("%d open request(s).", Craft.OpenCount())
		local mine = Craft.ForMeCount()
		if mine > 0 then
			text = text .. string.format(" %d for you.", mine)
		end
		return text
	end
	if state.prof then
		for _, chip in ipairs(state.chips) do
			if chip.prof == state.prof then
				return string.format(
					"%s: %d crafter%s, top skill %d.%s",
					chip.prof,
					chip.crafters,
					chip.crafters == 1 and "" or "s",
					chip.highest,
					chip.status == "only" and " Only one person can make these."
						or ""
				)
			end
		end
		return state.prof .. ": nobody has shared this profession yet."
	end
	local counts = Craft.Counts()
	return string.format(
		"%d recipes from %d crafters.",
		counts.recipes,
		counts.crafters
	)
end

local function paintChips()
	for i, chip in ipairs(state.chips) do
		local b = ui.chips[i]
		if b then
			local text = chip.prof and (chip.label .. " " .. chip.crafters)
				or chip.label
			b:SetText(text)
			UI.SetButtonActive(
				b,
				state.mode == "recipes" and chip.prof == state.prof
			)
			local fs = b.GetFontString and b:GetFontString()
			if fs then
				UI.SetColor(fs, chip.status == "only" and T.warning or T.text)
			end
			b:Show()
		end
	end
	for i = #state.chips + 1, #ui.chips do
		ui.chips[i]:Hide()
	end
end

-- Why the list is empty: the filters hid everything, the search found
-- nothing, or nothing has been scanned yet.
function CraftView.EmptyText()
	if state.mode == "requests" then
		return L["No craft requests yet. Click a recipe to ask a crafter."]
	end
	local n = state.hidden or 0
	if n > 0 then
		return string.format(
			L["%d %s hidden by the filters. Set Quality: any and Binding: all to see them."],
			n,
			n == 1 and L["recipe"] or L["recipes"]
		)
	end
	if state.search ~= "" then
		return L["No recipes match your search."]
	end
	return L["Nothing here yet. Open a profession window to scan yours; "]
		.. L["other members appear as they open theirs."]
end

local function paint()
	state.chips = buildChips()
	paintChips()
	UI.SetButtonActive(ui.requestsBtn, state.mode == "requests")
	ui.requestsBtn:SetText(CraftView.RequestsLabel())
	for i, key in ipairs({ "c1", "c2", "c3", "c4" }) do
		tbl.headers[key]:SetText(HEADERS[state.mode][i])
	end
	if state.mode == "recipes" and not Prices.Available() then
		tbl.headers.c4:SetText("")
	end
	tbl:Paint(state.display, fill)
	ui.search:SetShown(state.mode == "recipes")
	ui.binding:SetShown(state.mode == "recipes")
	ui.rarity:SetShown(state.mode == "recipes")
	ui.binding:SetText("Binding: " .. BINDING_TEXT[state.binding])
	ui.rarity:SetText("Quality: " .. RARITY_TEXT[state.rarity or 0])
	ui.empty:SetText(CraftView.EmptyText())
	ui.empty:SetShown(#state.display == 0)
	local sharing = GL.db.settings.shareRecipes ~= false
	ui.note:SetText(
		CraftView.Summary()
			.. (
				sharing and ""
				or "  You are not sharing your recipes (Settings)."
			)
	)
end

local function prefs()
	GL.db.ui.craft = GL.db.ui.craft or {}
	return GL.db.ui.craft
end

local function groupKey(r)
	return r.prof .. "\n" .. r.heading
end

-- The table's rows: a header before each profession heading, then its
-- recipes unless the heading is collapsed.
local function buildDisplay(list)
	if state.mode ~= "recipes" then
		return list
	end
	local collapsed = prefs().collapsed or {}
	local out, last = {}, nil
	for _, r in ipairs(list) do
		local key = groupKey(r)
		if key ~= last then
			last = key
			out[#out + 1] = {
				header = true,
				key = key,
				label = state.prof and r.heading
					or (r.prof .. " - " .. r.heading),
				count = 0,
				collapsed = collapsed[key] and true or false,
			}
		end
		local head = out[#out]
		head.count = head.count + 1
		if not head.collapsed then
			out[#out + 1] = r
		end
	end
	return out
end

local function refresh()
	state.hidden = 0
	if state.mode == "recipes" then
		state.list, state.hidden = Craft.RecipeRows(
			onlineMap(),
			state.search,
			state.prof,
			{ binding = state.binding, rarity = state.rarity }
		)
	else
		state.list = Craft.Requests()
	end
	state.display = buildDisplay(state.list)
	paint()
end

-- Folds or unfolds a heading; the choice is remembered.
function CraftView.ToggleHeading(h)
	local saved = prefs()
	saved.collapsed = saved.collapsed or {}
	saved.collapsed[h.key] = (not saved.collapsed[h.key]) or nil
	refresh()
end

-- The item's tooltip as plain lines, read from a hidden tooltip so that
-- nothing shows under the cursor. Without an id, or before the client has
-- the item, the lines are the recipe name and its heading.
local scanTip
function CraftView.ItemLines(r)
	local lines = {}
	if r.key > 0 then
		scanTip = scanTip
			or CreateFrame(
				"GameTooltip",
				"GuildLedgerItemScan",
				UIParent,
				"GameTooltipTemplate"
			)
		scanTip:SetOwner(UIParent, "ANCHOR_NONE")
		scanTip:ClearLines()
		scanTip:SetItemByID(r.key)
		local n = scanTip:NumLines()
		for i = 1, type(n) == "number" and n or 0 do
			local line = _G["GuildLedgerItemScanTextLeft" .. i]
			local text = line and line:GetText()
			if text and text ~= "" then
				lines[#lines + 1] = text
			end
		end
	end
	if #lines == 0 then
		lines =
			{ r.name or Craft.RecipeName(r.key), r.prof .. " - " .. r.heading }
	end
	return lines
end

function CraftView.SetMode(mode)
	state.mode = mode
	tbl.offset = 0
	refresh()
end

-- Picks a profession chip; nil is All. Also leaves the Requests view.
function CraftView.SetProfession(prof)
	state.prof = prof
	state.mode = "recipes"
	tbl.offset = 0
	refresh()
end

function CraftView.SetSearch(text)
	state.search = text or ""
	tbl.offset = 0
	refresh()
end

local function whisper(name)
	GL.Util.OpenWhisper(name)
end

-- Steps the binding or quality filter and remembers the choice.
function CraftView.Cycle(name)
	if name == "binding" then
		state.binding = GL.Util.nextIn(BINDINGS, state.binding)
		prefs().binding = state.binding
	else
		local at = GL.Util.nextIn(RARITIES, state.rarity or 0)
		state.rarity = at ~= 0 and at or nil
		prefs().rarity = state.rarity
	end
	tbl.offset = 0
	refresh()
end

function CraftView.ResetFilters()
	state.binding, state.rarity = "hidebop", nil
	GL.db.ui.craft = nil
	tbl.offset = 0
	refresh()
end

-- One line per reagent: how many it needs and how many you carry. Nil when
-- the reagents are not known yet.
function CraftView.MaterialLines(r)
	local list = GL.Market.Mats(r.key)
	if not list then
		return nil
	end
	local lines = {}
	for _, m in ipairs(list) do
		local have = 0
		local count = (C_Item and C_Item.GetItemCount) or GetItemCount
		if count then
			have = count(m.id) or 0
		end
		lines[#lines + 1] = string.format(
			"%d x %s   |cff%s(you have %d)|r",
			m.n,
			Craft.RecipeName(m.id),
			have >= m.n and "4ade80" or "fbbf24",
			have
		)
	end
	return lines
end

local function openMaterials(r)
	local lines = CraftView.MaterialLines(r)
	if not lines then
		return
	end
	if not ui.materials then
		ui.materials = UI.MakePanel(
			"GuildLedgerMaterials",
			340,
			240,
			{ resizable = false }
		)
		ui.matHead = UI.PanelTitle(ui.materials, "")
		ui.matBody =
			ui.materials:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		ui.matBody:SetPoint("TOPLEFT", 16, -52)
		ui.matBody:SetWidth(300)
		ui.matBody:SetJustifyH("LEFT")
	end
	ui.matHead:SetText(r.name or Craft.RecipeName(r.key))
	ui.matBody:SetText(table.concat(lines, "\n"))
	UI.OpenSidecar(ui.materials)
end

-- A small window with the item's tooltip text. It docks beside the main
-- window like the other side panels, and the user can drag it elsewhere.
local function openItem(r)
	if not ui.item then
		ui.item =
			UI.MakePanel("GuildLedgerItem", 340, 300, { resizable = false })
		ui.itemHead = UI.PanelTitle(ui.item, "")
		ui.itemScroll, ui.itemBody = UI.MakeScrollBody(ui.item, 52, 16)
		ui.itemText =
			ui.itemBody:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		ui.itemText:SetPoint("TOPLEFT", ui.itemBody, "TOPLEFT", 0, 0)
		ui.itemText:SetWidth(300)
		ui.itemText:SetJustifyH("LEFT")
	end
	ui.itemHead:SetText(r.name or Craft.RecipeName(r.key))
	ui.itemText:SetText(table.concat(CraftView.ItemLines(r), "\n"))
	local h = ui.itemText:GetStringHeight()
	ui.itemScroll:SetContentHeight(type(h) == "number" and h or 0)
	UI.OpenSidecar(ui.item)
end

-- The Requests button: what waits on me, else every open request.
function CraftView.RequestsLabel()
	local mine = Craft.ForMeCount()
	if mine > 0 then
		return "For you " .. mine
	end
	return "Requests " .. Craft.OpenCount()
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
function CraftView.OpenCrafters(r, _, button)
	if r and r.header then
		if button ~= "RightButton" then
			CraftView.ToggleHeading(r)
		end
		return
	end
	if state.mode == "recipes" and r and button == "RightButton" then
		UI.OpenMenu({
			CraftView.MaterialLines(r) and {
				text = "View materials needed",
				onClick = function()
					openMaterials(r)
				end,
			} or {
				text = "Materials not known yet",
				onClick = function() end,
			},
			{
				text = "View item",
				onClick = function()
					openItem(r)
				end,
			},
		})
		return
	end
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
			text = "Ask anyone: I bring materials",
			onClick = function()
				Craft.CreateRequest(r.key, true)
			end,
		},
		{
			text = "Ask anyone: I need materials",
			onClick = function()
				Craft.CreateRequest(r.key, false)
			end,
		},
	}
	if CraftView.MaterialLines(r) then
		table.insert(items, 1, {
			text = "Materials and what I carry",
			onClick = function()
				openMaterials(r)
			end,
		})
	end
	for _, who in ipairs(r.crafters) do
		items[#items + 1] = {
			text = string.format(
				"%s (%d)%s",
				who.name,
				who.skill,
				who.online and "" or " - offline"
			),
			onClick = function()
				UI.OpenMenu(CraftView.CrafterMenu(r, who))
			end,
		}
	end
	if #items > 0 then
		UI.OpenMenu(items)
	end
end

-- One crafter of a recipe: ask them for it, whisper them, or view their
-- profession.
function CraftView.CrafterMenu(r, who)
	local items = {}
	local function add(text, fn)
		items[#items + 1] = { text = text, onClick = fn }
	end
	if not Craft.SamePerson(who.guid, UnitGUID("player")) then
		add("Ask " .. who.name .. ": I bring materials", function()
			Craft.CreateRequest(r.key, true, nil, who.guid)
		end)
		add("Ask " .. who.name .. ": I need materials", function()
			Craft.CreateRequest(r.key, false, nil, who.guid)
		end)
	end
	add("Whisper " .. who.name, function()
		whisper(who.name)
	end)
	if who.online and Craft.TradeLink(who.guid, r.prof) then
		add("View " .. who.name .. "'s " .. r.prof, function()
			Craft.ViewProfession(who.guid, r.prof)
		end)
	end
	return items
end

function CraftView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ui.chips = {}
	for i = 1, CHIPS_PER_ROW * 2 do
		local b = UI.MakeButton(panel, CHIP_W, function()
			local chip = state.chips[i]
			if chip then
				CraftView.SetProfession(chip.prof)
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
	ui.requestsBtn = UI.MakeButton(panel, 110, function()
		CraftView.SetMode(state.mode == "requests" and "recipes" or "requests")
	end, 28, "primary")
	ui.requestsBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -60)
	local saved = prefs()
	state.binding = saved.binding or state.binding
	state.rarity = saved.rarity
	ui.binding = UI.MakeButton(panel, 130, function()
		CraftView.Cycle("binding")
	end, 28)
	ui.binding:SetPoint("TOPLEFT", panel, "TOPLEFT", 208, -60)
	ui.rarity = UI.MakeButton(panel, 130, function()
		CraftView.Cycle("rarity")
	end, 28)
	ui.rarity:SetPoint("TOPLEFT", panel, "TOPLEFT", 344, -60)
	ui.search = UI.MakeEditBox(panel, 200, "Search")
	panel.searchBox = ui.search -- Ctrl+F target (Window.lua)
	ui.search:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -60)
	ui.search:SetScript("OnTextChanged", function(self)
		CraftView.SetSearch(self:GetText())
	end)
	ui.search:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	ui.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -94)
	ui.note:SetWidth(UI.CONTENT_W - 8)
	ui.note:SetJustifyH("LEFT")
	UI.SetColor(ui.note, T.textMuted)

	tbl = UI.MakeTable(panel, {
		flexText = { ui.note, 8 },
		columns = COLUMNS,
		rowHeight = 26,
		top = -136,
		headerY = -116,
		ruleY = -132,
		onClick = CraftView.OpenCrafters,
	})
	ui.empty = UI.EmptyMessage(panel, tbl.holder, CraftView.EmptyText())

	panel:SetScript("OnShow", refresh)
	Craft.Subscribe(function()
		if panel:IsShown() then
			refresh()
		end
	end)
	panel:Hide()
	return panel
end
