-- Floating launcher button: draggable, position saved, opens the main window.
local _, GL = ...

local UI = GL.UI

local Launcher = {}
GL.Launcher = Launcher

local SIZE = 40
local ICON = "Interface\\Icons\\INV_Misc_Book_09"

local button
local mini
local menu
local catcher
local compartment = false
local pulseFrame
local pulseTime = 0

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
	local lines = { { "GuildLedger", UI.TOKENS.accent } }
	if IsInGuild() then
		local total, online = GetNumGuildMembers()
		lines[2] = { string.format("%d / %d online", online or 0, total or 0) }
	else
		lines[2] = { "Not in a guild", UI.TIP.warn }
	end
	lines[3] = {
		cfg().locked and "Left-click: open   Right-click: menu"
			or "Left-click: open   Right-click: menu   Drag: move",
		UI.TIP.muted,
	}
	UI.ShowTooltip(self, "ANCHOR_BOTTOM", lines)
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
	GL.UI.Fill(menu.bg, GL.UI.COLORS.panel)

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

local function toggleMenu(anchor)
	if not menu then
		buildMenu()
	end
	if menu:IsShown() then
		menu:Hide()
		return
	end
	refreshMenuLabels()
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", anchor or button, "BOTTOMLEFT", 0, -4)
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
	if mini then
		mini.dot:SetShown(on and true or false)
	end
end

------------------------------------------------------------------------
-- First-run highlight: both buttons glow until the window has been opened.
------------------------------------------------------------------------

local function addGlow(owner, size)
	local glow = owner:CreateTexture(nil, "OVERLAY")
	glow:SetSize(size, size)
	glow:SetPoint("CENTER")
	glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	glow:SetBlendMode("ADD")
	glow:Hide()
	owner.glow = glow
end

local function setGlow(on)
	for _, owner in ipairs({ button, mini }) do
		if owner and owner.glow then
			owner.glow:SetShown(on)
			owner.glow:SetAlpha(on and 0.8 or 0)
		end
	end
end

local function pulseStep(_, elapsed)
	pulseTime = pulseTime + elapsed
	local alpha = 0.55 + 0.35 * math.sin(pulseTime * 3)
	for _, owner in ipairs({ button, mini }) do
		if owner and owner.glow then
			owner.glow:SetAlpha(alpha)
		end
	end
end

function Launcher.IsPulsing()
	return GL.db.welcome ~= nil and GL.db.welcome.pulse == true
end

function Launcher.StartPulse()
	GL.db.welcome = GL.db.welcome or {}
	GL.db.welcome.pulse = true
	pulseFrame = pulseFrame or CreateFrame("Frame")
	Launcher.frame = pulseFrame
	setGlow(true)
	if GL.db.settings and GL.db.settings.reduceMotion then
		pulseFrame:SetScript("OnUpdate", nil)
	else
		pulseFrame:SetScript("OnUpdate", pulseStep)
	end
end

function Launcher.StopPulse()
	if not Launcher.IsPulsing() then
		return
	end
	GL.db.welcome.pulse = false
	if pulseFrame then
		pulseFrame:SetScript("OnUpdate", nil)
	end
	setGlow(false)
end

------------------------------------------------------------------------
-- Minimap button: rides the edge of the minimap, drag to move it around.
------------------------------------------------------------------------

local DEFAULT_ANGLE = 225
local MINI_SIZE = 31

local function miniAngle()
	return cfg().minimapAngle or DEFAULT_ANGLE
end

local function placeMini()
	local radius = (Minimap:GetWidth() or 140) / 2 + 5
	local a = math.rad(miniAngle())
	mini:ClearAllPoints()
	mini:SetPoint(
		"CENTER",
		Minimap,
		"CENTER",
		math.cos(a) * radius,
		math.sin(a) * radius
	)
end

local function dragMini()
	local cx, cy = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale() or 1
	local mx, my = GetCursorPosition()
	cfg().minimapAngle =
		math.deg((math.atan2 or math.atan)(my / scale - cy, mx / scale - cx))
	placeMini()
end

function Launcher.SetMinimapHidden(hidden)
	cfg().minimapHidden = hidden and true or false
	if mini then
		mini:SetShown(not cfg().minimapHidden)
	end
end

function Launcher.ToggleMinimap()
	Launcher.SetMinimapHidden(not cfg().minimapHidden)
end

local function initMinimap()
	if not Minimap then
		return
	end
	mini = CreateFrame("Button", "GuildLedgerMinimapButton", Minimap)
	mini:SetSize(MINI_SIZE, MINI_SIZE)
	mini:SetFrameStrata("MEDIUM")
	mini:SetFrameLevel(8)
	mini:SetClampedToScreen(true)
	mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	mini:RegisterForDrag("LeftButton")

	mini.back = mini:CreateTexture(nil, "BACKGROUND")
	mini.back:SetSize(20, 20)
	mini.back:SetPoint("TOPLEFT", 7, -5)
	mini.back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	mini.icon = mini:CreateTexture(nil, "ARTWORK")
	mini.icon:SetSize(17, 17)
	mini.icon:SetPoint("TOPLEFT", 7, -6)
	mini.icon:SetTexture(ICON)
	mini.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	mini.border = mini:CreateTexture(nil, "OVERLAY")
	mini.border:SetSize(53, 53)
	mini.border:SetPoint("TOPLEFT")
	mini.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	mini:SetHighlightTexture(
		"Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"
	)
	mini.dot = mini:CreateTexture(nil, "OVERLAY", nil, 7)
	mini.dot:SetSize(10, 10)
	mini.dot:SetPoint("TOPRIGHT", 1, 1)
	mini.dot:SetTexture("Interface\\COMMON\\Indicator-Red")
	mini.dot:Hide()
	addGlow(mini, MINI_SIZE + 14)

	mini:SetScript("OnDragStart", function(self)
		closeMenu()
		UI.HideTooltip()
		self:SetScript("OnUpdate", dragMini)
	end)
	mini:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	mini:SetScript("OnClick", function(self, mouseButton)
		if mouseButton == "RightButton" then
			toggleMenu(self)
		else
			closeMenu()
			GL.Window.Toggle()
		end
	end)
	mini:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "ANCHOR_LEFT", {
			{ "GuildLedger", UI.TOKENS.accent },
			{
				"Left-click: open   Right-click: menu   Drag: move",
				UI.TIP.muted,
			},
		})
	end)
	mini:SetScript("OnLeave", function()
		UI.HideTooltip()
	end)

	placeMini()
	mini:SetShown(not cfg().minimapHidden)
	Launcher.minimapButton = mini
end

------------------------------------------------------------------------
-- The game's addon menu. The .toc names the entry; if this client did not
-- list it, add it by hand.
------------------------------------------------------------------------

function Launcher.HasCompartment()
	return compartment
end

function Launcher.EnsureCompartment()
	local bar = AddonCompartmentFrame
	if not (bar and bar.RegisterAddon) then
		compartment = false
		return
	end
	compartment = true
	for _, info in ipairs(bar.registeredAddons or {}) do
		if info.text == "GuildLedger" then
			return
		end
	end
	pcall(bar.RegisterAddon, bar, {
		text = "GuildLedger",
		icon = ICON,
		registerForAnyClick = true,
		notCheckable = true,
		func = GuildLedger_OnAddonCompartmentClick,
		funcOnEnter = GuildLedger_OnAddonCompartmentEnter,
		funcOnLeave = GuildLedger_OnAddonCompartmentLeave,
	})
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
	addGlow(button, SIZE + 22)

	button:SetScript("OnDragStart", function(self)
		if cfg().locked or InCombatLockdown() then
			return
		end
		closeMenu()
		UI.HideTooltip()
		self:StartMoving()
	end)
	button:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition()
	end)
	button:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			toggleMenu(button)
		else
			closeMenu()
			GL.Window.Toggle()
		end
	end)
	button:SetScript("OnEnter", showTooltip)
	button:SetScript("OnLeave", function()
		UI.HideTooltip()
	end)

	applyPosition()
	if cfg().hidden then
		button:Hide()
	end
	Launcher.button = button

	initMinimap()
	if Launcher.IsPulsing() then
		Launcher.StartPulse()
	end
	local late = CreateFrame("Frame")
	late:RegisterEvent("PLAYER_ENTERING_WORLD")
	late:SetScript("OnEvent", function()
		C_Timer.After(2, Launcher.EnsureCompartment)
	end)
end

-- Key binding (Bindings.xml calls this).
BINDING_HEADER_GUILDLEDGER = "GuildLedger"
BINDING_NAME_GUILDLEDGER_TOGGLE = "Toggle GuildLedger"
function GuildLedger_ToggleWindow()
	GL.Window.Toggle()
end

-- The game's addon menu entry (named in the .toc): a click opens or closes
-- the window, the tooltip says so.
function GuildLedger_OnAddonCompartmentClick()
	GL.Window.Toggle()
end

function GuildLedger_OnAddonCompartmentEnter(_, row)
	if row and GL.UI then
		GL.UI.ShowTooltip(row, "ANCHOR_LEFT", {
			{ "GuildLedger", GL.UI.TIP.title },
			{ "Click to open or close the window.", GL.UI.TIP.muted },
		})
	end
end

function GuildLedger_OnAddonCompartmentLeave()
	if GL.UI then
		GL.UI.HideTooltip()
	end
end
