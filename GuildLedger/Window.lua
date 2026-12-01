-- Main window: tab bar plus panels (Roster, Alts, Probe).
local _, GL = ...

local UI = GL.UI
local Window = {}
GL.Window = Window

local WIDTH, HEIGHT = 640, 480
local DEFAULT_TAB = "roster"
local frame
local panels = {}
local tabButtons = {}

local TABS = {
	{ key = "roster", label = "Roster" },
	{ key = "alts", label = "Alts" },
	{ key = "schedule", label = "Schedule" },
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
	local template = BackdropTemplateMixin and "BackdropTemplate" or nil
	frame = CreateFrame("Frame", "GuildLedgerWindow", UIParent, template)
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

	if frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true,
			tileSize = 32,
			edgeSize = 32,
			insets = { left = 8, right = 8, top = 8, bottom = 8 },
		})
	else
		frame.bg = frame:CreateTexture(nil, "BACKGROUND")
		frame.bg:SetAllPoints()
		frame.bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
	end

	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	frame.title:SetPoint("TOPLEFT", 18, -16)
	frame.title:SetText("GuildLedger " .. (GL.version or ""))

	frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	frame.close:SetPoint("TOPRIGHT", -4, -4)

	local previous
	for _, tab in ipairs(TABS) do
		local b = UI.MakeButton(frame, 90, nil, 24)
		if previous then
			b:SetPoint("LEFT", previous, "RIGHT", 4, 0)
		else
			b:SetPoint("TOPLEFT", 18, -40)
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
	panels.schedule = GL.ScheduleView.Build(frame)
	panels.log = GL.LogView.Build(frame)
	panels.probe = GL.Probe.BuildPanel(frame)

	frame:SetScript("OnHide", function()
		UI.CloseSidecar()
		UI.ClosePopups()
	end)

	-- Escape closes the window.
	tinsert(UISpecialFrames, "GuildLedgerWindow")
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
