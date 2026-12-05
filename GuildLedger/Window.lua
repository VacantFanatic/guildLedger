-- Main window: tab bar plus one panel per tab.
local _, GL = ...

local UI = GL.UI
local Window = {}
GL.Window = Window

local WIDTH, HEIGHT = 740, 520
local MIN_W, MIN_H, MAX_W, MAX_H = 700, 440, 1100, 860
local DEFAULT_TAB = "roster"
local frame
local panels = {}
local tabButtons = {}

local TABS = {
	{ key = "overview", label = "Overview" },
	{ key = "activity", label = "Activity" },
	{ key = "roster", label = "Roster" },
	{ key = "alts", label = "Alts" },
	{ key = "roles", label = "Roles", feature = "tabRoles" },
	{ key = "raids", label = "Raids", feature = "tabRaids" },
	{ key = "review", label = "Review", feature = "review" },
	{ key = "recruits", label = "Recruits", feature = "tabRecruits" },
	{ key = "schedule", label = "Schedule" },
	{ key = "polls", label = "Polls" },
	{ key = "log", label = "Log" },
}

local function allowed(tab)
	return not tab.feature or GL.Permissions.Can(tab.feature)
end

-- Shows the tabs this character may use, spread across the content width.
local function layoutTabs()
	local TAB_GAP = 4
	local visible = {}
	for _, tab in ipairs(TABS) do
		if allowed(tab) then
			visible[#visible + 1] = tab
		else
			tabButtons[tab.key]:Hide()
			if panels[tab.key] then
				panels[tab.key]:Hide()
			end
		end
	end
	local inner = frame:GetWidth()
	if type(inner) ~= "number" or inner <= 0 then
		inner = WIDTH
	end
	inner = inner - 2 * UI.GUTTER
	local width = math.floor((inner - TAB_GAP * (#visible - 1)) / #visible)
	local previous
	for _, tab in ipairs(visible) do
		local b = tabButtons[tab.key]
		b:SetWidth(width)
		b:ClearAllPoints()
		if previous then
			b:SetPoint("LEFT", previous, "RIGHT", TAB_GAP, 0)
		else
			b:SetPoint("TOPLEFT", frame, "TOPLEFT", UI.GUTTER, -44)
		end
		b:Show()
		previous = b
	end
end

local function visibleKey(key)
	for _, tab in ipairs(TABS) do
		if tab.key == key and allowed(tab) and panels[key] then
			return key
		end
	end
	return DEFAULT_TAB
end

local function selectTab(key)
	key = visibleKey(key)
	if not panels[key] then
		key = DEFAULT_TAB
	end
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
	for _, tab in ipairs(TABS) do
		if tabButtons[tab.key] then
			UI.SetButtonActive(tabButtons[tab.key], tab.key == key)
		end
	end
	GL.db.ui.tab = key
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
	frame.title:SetText("GuildLedger " .. (GL.version or ""))

	for _, tab in ipairs(TABS) do
		local b = UI.MakeButton(frame, 60, nil, 24)
		b:SetText(tab.label)
		b:SetScript("OnClick", function()
			selectTab(tab.key)
		end)
		b:SetScript("OnEnter", function(self)
			UI.ShowTooltip(self, "ANCHOR_BOTTOM", { { tab.label } })
		end)
		b:SetScript("OnLeave", UI.HideTooltip)
		tabButtons[tab.key] = b
	end

	local gear = UI.MakeButton(frame, 24, function()
		GL.SettingsView.Toggle()
	end, 24)
	gear:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -32, -10)
	gear.icon = gear:CreateTexture(nil, "OVERLAY")
	gear.icon:SetPoint("TOPLEFT", 3, -3)
	gear.icon:SetPoint("BOTTOMRIGHT", -3, 3)
	gear.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
	gear:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "ANCHOR_BOTTOM", { { "Settings" } })
	end)
	gear:SetScript("OnLeave", UI.HideTooltip)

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
		layoutTabs()
		selectTab(GL.db.ui.tab or DEFAULT_TAB)
		GL.ScheduleView.ApplyPermissions()
		GL.SignupView.ApplyPermissions()
	end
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
	Window.Refresh()
end

function Window.Toggle()
	if not frame then
		build()
	end
	if frame:IsShown() then
		frame:Hide()
	else
		frame:Show()
		Window.Refresh()
	end
end
