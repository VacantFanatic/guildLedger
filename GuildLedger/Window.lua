-- Main window: tab bar plus panels. Roster comes in v0.1; for now it hosts
-- an overview and the Probe tab.
local _, GL = ...

local Window = {}
GL.Window = Window

local WIDTH, HEIGHT = 460, 360
local frame
local panels = {}
local tabButtons = {}

local TABS = {
	{ key = "overview", label = "Overview" },
	{ key = "probe", label = "Probe" },
}

local function selectTab(key)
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
	GL.db.ui.tab = key
end

local function buildOverview(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -64)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -14, 14)

	local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT")
	text:SetJustifyH("LEFT")
	panel.text = text

	panel:SetScript("OnShow", function()
		local lines = { "Roster, alts, activity and scheduler arrive next." }
		if IsInGuild() then
			local total, online = GetNumGuildMembers()
			table.insert(
				lines,
				1,
				string.format(
					"Guild: %d members, %d online.",
					total or 0,
					online or 0
				)
			)
		else
			table.insert(lines, 1, "You are not in a guild.")
		end
		text:SetText(table.concat(lines, "\n\n"))
	end)
	return panel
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
	frame.title:SetText("GuildLedger")

	frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	frame.close:SetPoint("TOPRIGHT", -4, -4)

	local previous
	for _, tab in ipairs(TABS) do
		local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
		b:SetSize(90, 22)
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

	panels.overview = buildOverview(frame)
	panels.probe = GL.Probe.BuildPanel(frame)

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
		selectTab(GL.db.ui.tab or "overview")
	end
end
