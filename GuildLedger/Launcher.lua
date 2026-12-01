-- Floating launcher button: draggable, position saved, opens the main window.
local _, GL = ...

local Launcher = {}
GL.Launcher = Launcher

local SIZE = 40
local ICON = "Interface\\Icons\\INV_Misc_Book_09"

local button
local menu
local catcher

local function cfg()
	return GL.db.launcher
end

local function applyPosition()
	local c = cfg()
	button:ClearAllPoints()
	button:SetPoint(c.point, UIParent, c.relPoint, c.x, c.y)
end

local function savePosition()
	local point, _, relPoint, x, y = button:GetPoint(1)
	local c = cfg()
	c.point, c.relPoint, c.x, c.y = point, relPoint, x, y
end

local function closeMenu()
	if menu then
		menu:Hide()
	end
end

local function showTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:AddLine("GuildLedger", 0.2, 1, 0.6)
	if IsInGuild() then
		local total, online = GetNumGuildMembers()
		GameTooltip:AddLine(
			string.format("%d / %d online", online or 0, total or 0),
			1,
			1,
			1
		)
	else
		GameTooltip:AddLine("Not in a guild", 1, 0.5, 0.5)
	end
	local hint = cfg().locked and "Left-click: open   Right-click: menu"
		or "Left-click: open   Right-click: menu   Drag: move"
	GameTooltip:AddLine(hint, 0.7, 0.7, 0.7)
	GameTooltip:Show()
end

local function makeMenuItem(parent, index, onClick)
	local item = CreateFrame("Button", nil, parent)
	item:SetSize(140, 22)
	item:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -6 - (index - 1) * 22)
	item:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	item.text = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	item.text:SetPoint("LEFT", 6, 0)
	item:SetScript("OnClick", function()
		closeMenu()
		onClick()
	end)
	return item
end

local function refreshMenuLabels()
	menu.lock.text:SetText(
		cfg().locked and "Unlock position" or "Lock position"
	)
end

local function buildMenu()
	catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN")
	catcher:RegisterForClicks("AnyUp")
	catcher:SetScript("OnClick", closeMenu)
	catcher:Hide()

	menu = CreateFrame("Frame", "GuildLedgerLauncherMenu", UIParent)
	menu:SetSize(152, 78)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetClampedToScreen(true)
	menu.bg = menu:CreateTexture(nil, "BACKGROUND")
	menu.bg:SetAllPoints()
	menu.bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)

	menu.lock = makeMenuItem(menu, 1, function()
		Launcher.SetLocked(not cfg().locked)
	end)
	menu.reset = makeMenuItem(menu, 2, function()
		Launcher.ResetPosition()
	end)
	menu.reset.text:SetText("Reset position")
	menu.hide = makeMenuItem(menu, 3, function()
		Launcher.SetHidden(true)
		GL.Print("button hidden. Type /gl button to show it again.")
	end)
	menu.hide.text:SetText("Hide button")

	menu:SetScript("OnShow", function()
		catcher:Show()
	end)
	menu:SetScript("OnHide", function()
		catcher:Hide()
	end)
	menu:Hide()
end

local function toggleMenu()
	if not menu then
		buildMenu()
	end
	if menu:IsShown() then
		menu:Hide()
		return
	end
	refreshMenuLabels()
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
	menu:Show()
end

function Launcher.SetLocked(locked)
	cfg().locked = locked and true or false
	GL.Print(cfg().locked and "button locked." or "button unlocked.")
end

function Launcher.SetHidden(hidden)
	cfg().hidden = hidden and true or false
	if cfg().hidden then
		button:Hide()
	else
		button:Show()
	end
end

function Launcher.ToggleHidden()
	Launcher.SetHidden(not cfg().hidden)
end

function Launcher.ResetPosition()
	local c = cfg()
	c.point, c.relPoint, c.x, c.y = "CENTER", "CENTER", 0, 150
	applyPosition()
	GL.Print("button position reset.")
end

-- Shows or hides the small red dot meaning "something needs attention".
function Launcher.SetAttention(on)
	button.dot:SetShown(on and true or false)
end

function Launcher.Init()
	button = CreateFrame("Button", "GuildLedgerLauncher", UIParent)
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetMovable(true)
	button:SetClampedToScreen(true)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")

	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints()
	button.icon:SetTexture(ICON)

	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")

	button.dot = button:CreateTexture(nil, "OVERLAY")
	button.dot:SetSize(12, 12)
	button.dot:SetPoint("TOPRIGHT", 3, 3)
	button.dot:SetTexture("Interface\\COMMON\\Indicator-Red")
	button.dot:Hide()

	button:SetScript("OnDragStart", function(self)
		if cfg().locked or InCombatLockdown() then
			return
		end
		closeMenu()
		GameTooltip:Hide()
		self:StartMoving()
	end)
	button:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition()
	end)
	button:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			toggleMenu()
		else
			closeMenu()
			GL.Window.Toggle()
		end
	end)
	button:SetScript("OnEnter", showTooltip)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	applyPosition()
	if cfg().hidden then
		button:Hide()
	end
	Launcher.button = button
end
