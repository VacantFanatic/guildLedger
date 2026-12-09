-- Main window: tab bar plus one panel per tab.
local _, GL = ...

local UI = GL.UI
local Window = {}
GL.Window = Window

-- The left menu takes UI.NAV_W of the width, so the window is that much wider
-- than the content it frames.
local WIDTH, HEIGHT = 740 + UI.NAV_W, 520
local MIN_W, MIN_H, MAX_W, MAX_H = 700 + UI.NAV_W, 440, 1100 + UI.NAV_W, 860
local DEFAULT_TAB = "roster"
local GROUP_W, GROUP_GAP = 110, 4
local NAV_BUTTON_H, NAV_GAP = UI.BTN_H, 4
local CHIP_W = 150
local GEAR_GLYPH = "Interface\\AddOns\\GuildLedger\\Media\\" .. "ui-gear.tga"
local frame, navFrame
local panels = {}
local groupButtons = {}
local navButtons = {}

-- Every tab, and the main button whose left menu it sits under.
local TABS = {
	{ key = "overview", label = "Overview", group = "guild" },
	{ key = "activity", label = "Activity", group = "guild" },
	{ key = "log", label = "Log", group = "guild" },
	{ key = "roster", label = "Roster", group = "members" },
	{ key = "alts", label = "Alts", group = "members" },
	{
		key = "roles",
		label = "Role fit",
		group = "members",
		feature = "tabRoles",
	},
	{
		key = "review",
		label = "Member review",
		group = "members",
		feature = "review",
	},
	{
		key = "recruits",
		label = "Recruits",
		group = "members",
		feature = "tabRecruits",
	},
	{ key = "schedule", label = "Schedule", group = "events" },
	{
		key = "raids",
		label = "Attendance",
		group = "events",
		feature = "tabRaids",
	},
	{ key = "polls", label = "Polls", group = "events" },
	{ key = "loot", label = "Loot", group = "events" },
	{ key = "crafting", label = "Crafting", group = "economy" },
	{ key = "bank", label = "Bank and gold", group = "economy" },
	{ key = "market", label = "Market", group = "economy" },
}

local GROUPS = {
	{ key = "guild", label = "Guild" },
	{ key = "members", label = "Members" },
	{ key = "events", label = "Events" },
	{ key = "economy", label = "Economy" },
}

local function allowed(tab)
	return not tab.feature or GL.Permissions.Can(tab.feature)
end

local function tabByKey(key)
	for _, tab in ipairs(TABS) do
		if tab.key == key then
			return tab
		end
	end
end

-- The tabs of a main button this character may use, in menu order.
local function groupTabs(group)
	local out = {}
	for _, tab in ipairs(TABS) do
		if tab.group == group and allowed(tab) then
			out[#out + 1] = tab
		end
	end
	return out
end

-- Shows the main buttons that have at least one tab this character may use,
-- and hides the panels of tabs they may not.
local function layoutTabs()
	for _, tab in ipairs(TABS) do
		if not allowed(tab) and panels[tab.key] then
			panels[tab.key]:Hide()
		end
	end
	local previous
	for _, group in ipairs(GROUPS) do
		local b = groupButtons[group.key]
		if #groupTabs(group.key) == 0 then
			b:Hide()
		else
			b:ClearAllPoints()
			if previous then
				b:SetPoint("LEFT", previous, "RIGHT", GROUP_GAP, 0)
			else
				b:SetPoint("TOPLEFT", frame, "TOPLEFT", UI.GUTTER, -44)
			end
			b:Show()
			previous = b
		end
	end
end

-- Lists the tabs of one main button down the left.
local function layoutNav(group)
	for _, b in pairs(navButtons) do
		b:Hide()
	end
	local y = 0
	for _, tab in ipairs(groupTabs(group)) do
		local b = navButtons[tab.key]
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", navFrame, "TOPLEFT", 4, -4 - y)
		b:Show()
		y = y + NAV_BUTTON_H + NAV_GAP
	end
end

local function visibleKey(key)
	local tab = tabByKey(key)
	if tab and allowed(tab) and panels[key] then
		return key
	end
	return DEFAULT_TAB
end

local shownTab

local function selectTab(key)
	key = visibleKey(key)
	if not panels[key] then
		key = DEFAULT_TAB
	end
	-- a sidecar belongs to the tab that opened it
	if shownTab and shownTab ~= key then
		UI.CloseSidecar()
	end
	shownTab = key
	local group = tabByKey(key).group
	for _, tab in ipairs(TABS) do
		local panel = panels[tab.key]
		if panel then
			if tab.key == key then
				panel:Show()
			else
				panel:Hide()
			end
		end
	end
	for _, g in ipairs(GROUPS) do
		UI.SetButtonActive(groupButtons[g.key], g.key == group)
	end
	layoutNav(group)
	for _, tab in ipairs(TABS) do
		UI.SetButtonActive(navButtons[tab.key], tab.key == key)
	end
	GL.db.ui.tab = key
	GL.db.ui.groupTab = GL.db.ui.groupTab or {}
	GL.db.ui.groupTab[group] = key
end

-- A main button opens the tab last used under it, or its first.
local function selectGroup(group)
	local remembered = GL.db.ui.groupTab and GL.db.ui.groupTab[group]
	local tab = remembered and tabByKey(remembered)
	if not (tab and tab.group == group and allowed(tab)) then
		tab = groupTabs(group)[1]
	end
	if tab then
		selectTab(tab.key)
	end
end

-- Tooltip on each tab's search box that names the Ctrl+F shortcut.
local function registerSearchTips()
	for _, panel in pairs(panels) do
		local box = rawget(panel, "searchBox")
		if box then
			box:SetScript("OnEnter", function(self)
				UI.ShowTooltip(self, "ANCHOR_BOTTOM", {
					{ "Search" },
					{ "Shortcut: Ctrl+F", UI.TIP.muted },
				})
			end)
			box:SetScript("OnLeave", UI.HideTooltip)
		end
	end
end

local function build()
	frame = UI.MakePanel("GuildLedgerWindow", WIDTH, HEIGHT, {
		minW = MIN_W,
		minH = MIN_H,
		maxW = MAX_W,
		maxH = MAX_H,
	})
	frame:SetScript("OnSizeChanged", function()
		layoutTabs()
	end)
	frame:SetPoint("CENTER")

	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	frame.title:SetPoint("TOPLEFT", UI.GUTTER, -16)
	frame.title:SetText("GuildLedger")
	-- the version rides small and muted beside the name
	frame.version =
		frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	frame.version:SetPoint("BOTTOMLEFT", frame.title, "BOTTOMRIGHT", 6, 1)
	frame.version:SetText(GL.version or "")
	UI.SetColor(frame.version, UI.TOKENS.textMuted)

	for i, group in ipairs(GROUPS) do
		local b = UI.MakeButton(frame, GROUP_W, function()
			selectGroup(group.key)
		end, UI.BTN_H)
		b:SetText(group.label)
		b:SetScript("OnEnter", function(self)
			UI.ShowTooltip(self, "ANCHOR_BOTTOM", {
				{ group.label },
				{ "Shortcut: Ctrl+" .. i, UI.TIP.muted },
			})
		end)
		b:SetScript("OnLeave", UI.HideTooltip)
		groupButtons[group.key] = b
	end

	-- the left menu: a bordered column under the main buttons
	navFrame = CreateFrame("Frame", nil, frame)
	navFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", UI.GUTTER, UI.CONTENT_TOP)
	navFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", UI.GUTTER, UI.GUTTER)
	navFrame:SetWidth(UI.NAV_W - 12)
	UI.BoxAround(frame, navFrame, 1)
	for _, tab in ipairs(TABS) do
		local b = UI.MakeButton(navFrame, UI.NAV_W - 20, function()
			selectTab(tab.key)
		end, NAV_BUTTON_H)
		b:SetText(tab.label)
		navButtons[tab.key] = b
	end

	GL.Chrome.Dress(frame, navFrame)

	-- header: close (28, TOPRIGHT -2,-2), gear (28) and the status chip, 6px
	-- apart and centred on the close button's line
	local size, gap = UI.HEADER_BTN, UI.HEADER_GAP
	local headerX = -(2 + size + gap)
	local headerY = -2
	local gear = UI.MakeButton(frame, size, function()
		GL.SettingsView.Toggle()
	end, size)
	frame.gear = gear
	gear:SetPoint("TOPRIGHT", frame, "TOPRIGHT", headerX, headerY)
	gear.icon = gear:CreateTexture(nil, "OVERLAY")
	gear.icon:SetPoint("TOPLEFT", 4, -4)
	gear.icon:SetPoint("BOTTOMRIGHT", -4, 4)
	gear.icon:SetTexture(GEAR_GLYPH)
	local function tintGear(color)
		gear.icon:SetVertexColor(color[1], color[2], color[3])
	end
	tintGear(UI.TOKENS.textMuted)
	gear:SetScript("OnEnter", function(self)
		tintGear(UI.TOKENS.accent)
		UI.ShowTooltip(self, "ANCHOR_BOTTOM", { { "Settings" } })
	end)
	gear:SetScript("OnLeave", function()
		tintGear(UI.TOKENS.textMuted)
		UI.HideTooltip()
	end)

	-- who else has the addon ("3 guildmates synced"): a plain status label,
	-- not a button; the troubleshooting report lives in Settings
	frame.pill = CreateFrame("Frame", nil, frame)
	frame.pill:SetSize(CHIP_W, UI.BTN_H)
	frame.pill:SetPoint(
		"TOPRIGHT",
		frame,
		"TOPRIGHT",
		headerX - size - gap,
		headerY - (size - UI.BTN_H) / 2
	)
	frame.pill:EnableMouse(true)
	frame.pill.label =
		frame.pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	frame.pill.label:SetAllPoints()
	frame.pill.label:SetJustifyH("RIGHT")
	UI.SetColor(frame.pill.label, UI.TOKENS.textMuted)
	frame.pill.label:SetText(GL.Craft.PeerText())
	frame.pill:SetScript("OnEnter", function(self)
		local lines = {}
		for i, text in ipairs(GL.Craft.PeerTip()) do
			lines[i] = { text }
		end
		UI.ShowTooltip(self, "ANCHOR_BOTTOM", lines)
	end)
	frame.pill:SetScript("OnLeave", UI.HideTooltip)
	GL.Craft.Subscribe(function()
		frame.pill.label:SetText(GL.Craft.PeerText())
	end)

	panels.overview = GL.OverviewView.Build(frame)
	panels.activity = GL.ActivityView.Build(frame)
	panels.roster = GL.RosterView.Build(frame)
	panels.alts = GL.AltsView.Build(frame)
	panels.roles = GL.RolesView.Build(frame)
	panels.raids = GL.AttendanceView.Build(frame)
	panels.review = GL.ReviewView.Build(frame)
	panels.recruits = GL.RecruitsView.Build(frame)
	panels.schedule = GL.ScheduleView.Build(frame)
	panels.polls = GL.PollsView.Build(frame)
	panels.log = GL.LogView.Build(frame)
	panels.crafting = GL.CraftView.Build(frame)
	panels.bank = GL.BankView.Build(frame)
	panels.market = GL.MarketView.Build(frame)
	panels.loot = GL.LootView.Build(frame)

	registerSearchTips()
	-- Unverified in game: a keyboard-enabled frame normally swallows every
	-- key, so unhandled keys are passed on (this call is also what lets
	-- movement and chat keys work). Focused edit boxes take keys first.
	frame:EnableKeyboard(true)
	frame:SetScript("OnKeyDown", function(self, key)
		self:SetPropagateKeyboardInput(not Window.HandleKey(key))
	end)

	frame:SetScript("OnHide", function()
		UI.CloseSidecar()
		UI.ClosePopups()
	end)

	frame:Hide()
end

-- Re-applies who sees what, for the open window.
function Window.Refresh()
	if frame then
		GL.Settings.Apply()
		frame.pill.label:SetText(GL.Craft.PeerText())
		layoutTabs()
		selectTab(GL.db.ui.tab or DEFAULT_TAB)
		GL.ScheduleView.ApplyPermissions()
		GL.SignupView.ApplyPermissions()
	end
end

-- The panel of a tab, once the window is built.
function Window.Panel(key)
	return panels[key]
end

-- The tabs in menu order (key, label, group), for tests and shortcuts.
function Window.Tabs()
	return TABS
end

-- Window shortcuts: Ctrl+1..4 open a main button, Ctrl+F focuses the search
-- box of the open tab. Returns true when the key was used.
function Window.HandleKey(key)
	if not (IsControlKeyDown and IsControlKeyDown()) then
		return false
	end
	local group = GROUPS[tonumber(key) or 0]
	if group and #groupTabs(group.key) > 0 then
		selectGroup(group.key)
		return true
	end
	local panel = key == "F" and shownTab and panels[shownTab]
	local box = panel and rawget(panel, "searchBox")
	if box then
		box:SetFocus()
		return true
	end
	return false
end

-- Opens the window on a tab (the window stays open if it already is).
function Window.OpenTab(key)
	if not frame then
		build()
	end
	GL.db.ui.tab = key
	if not frame:IsShown() then
		frame:Show()
	end
	GL.Launcher.StopPulse()
	Window.Refresh()
end

-- The left-menu button of a tab (tests read its label and height).
function Window.NavButton(key)
	return navButtons[key]
end

function Window.IsShown()
	return frame ~= nil and frame:IsShown()
end

function Window.Toggle()
	if not frame then
		build()
	end
	if frame:IsShown() then
		frame:Hide()
	else
		frame:Show()
		GL.Launcher.StopPulse()
		Window.Refresh()
	end
end
