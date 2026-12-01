-- Main window: tab bar plus panels (Roster, Alts, Probe).
local _, GL = ...

local UI = GL.UI
local Window = {}
GL.Window = Window

local WIDTH, HEIGHT = 640, 520
local DEFAULT_TAB = "roster"
local frame
local panels = {}
local tabButtons = {}

local TABS = {
	{ key = "roster", label = "Roster" },
	{ key = "alts", label = "Alts" },
	{ key = "roles", label = "Roles" },
	{ key = "raids", label = "Raids" },
	{ key = "schedule", label = "Schedule" },
	{ key = "polls", label = "Polls" },
	{ key = "log", label = "Log" },
	{ key = "probe", label = "Probe" },
}

local function selectTab(key)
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
	frame = UI.MakePanel("GuildLedgerWindow", WIDTH, HEIGHT)
	frame:SetPoint("CENTER")

	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	frame.title:SetPoint("TOPLEFT", UI.GUTTER, -16)
	frame.title:SetText("GuildLedger " .. (GL.version or ""))

	-- Tabs span the content width, edge to edge with the panels below.
	local TAB_GAP = 4
	local tabWidth = math.floor((UI.CONTENT_W - TAB_GAP * (#TABS - 1)) / #TABS)
	local previous
	for _, tab in ipairs(TABS) do
		local b = UI.MakeButton(frame, tabWidth, nil, 24)
		if previous then
			b:SetPoint("LEFT", previous, "RIGHT", TAB_GAP, 0)
		else
			b:SetPoint("TOPLEFT", UI.GUTTER, -44)
		end
		b:SetText(tab.label)
		b:SetScript("OnClick", function()
			selectTab(tab.key)
		end)
		tabButtons[tab.key] = b
		previous = b
	end

	panels.roster = GL.RosterView.Build(frame)
	panels.alts = GL.AltsView.Build(frame)
	panels.roles = GL.RolesView.Build(frame)
	panels.raids = GL.AttendanceView.Build(frame)
	panels.schedule = GL.ScheduleView.Build(frame)
	panels.polls = GL.PollsView.Build(frame)
	panels.log = GL.LogView.Build(frame)
	panels.probe = GL.Probe.BuildPanel(frame)

	frame:SetScript("OnHide", function()
		UI.CloseSidecar()
		UI.ClosePopups()
	end)

	frame:Hide()
end

function Window.Toggle()
	if not frame then
		build()
	end
	if frame:IsShown() then
		frame:Hide()
	else
		frame:Show()
		selectTab(GL.db.ui.tab or DEFAULT_TAB)
	end
end
