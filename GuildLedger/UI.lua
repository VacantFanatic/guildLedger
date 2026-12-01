-- Small shared UI helpers: buttons, edit boxes and a right-click popup menu.
local _, GL = ...

local UI = {}
GL.UI = UI

local MENU_W, ITEM_H = 190, 22

function UI.MakeButton(parent, width, onClick, height)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, height or 22)
	if onClick then
		b:SetScript("OnClick", onClick)
	end
	return b
end

-- Uses the standard input template when it exists, otherwise a plain box.
function UI.MakeEditBox(parent, width)
	local ok, box =
		pcall(CreateFrame, "EditBox", nil, parent, "InputBoxTemplate")
	if not ok then
		box = CreateFrame("EditBox", nil, parent)
		local bg = box:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0, 0, 0, 0.5)
		if ChatFontNormal then
			box:SetFontObject(ChatFontNormal)
		else
			box:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
		end
		box:SetTextInsets(6, 6, 0, 0)
	end
	box:SetSize(width, 22)
	box:SetAutoFocus(false)
	box:SetMaxLetters(40)
	return box
end

-- A multi-line text box with a plain dark background.
function UI.MakeTextArea(parent, width, height)
	local box = CreateFrame("EditBox", nil, parent)
	local bg = box:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.5)
	box:SetMultiLine(true)
	if ChatFontNormal then
		box:SetFontObject(ChatFontNormal)
	else
		box:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
	end
	box:SetTextInsets(6, 6, 4, 4)
	box:SetSize(width, height)
	box:SetAutoFocus(false)
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	return box
end

------------------------------------------------------------------------
-- Popup menu opened at the mouse cursor
------------------------------------------------------------------------

local menu
local catcher
local menuButtons = {}

local function closeMenu()
	if menu then
		menu:Hide()
	end
end
UI.CloseMenu = closeMenu

local function ensureMenu()
	if menu then
		return
	end
	catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN")
	catcher:RegisterForClicks("AnyUp")
	catcher:SetScript("OnClick", closeMenu)
	catcher:Hide()

	menu = CreateFrame("Frame", "GuildLedgerPopupMenu", UIParent)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetClampedToScreen(true)
	local bg = menu:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
	menu:SetScript("OnShow", function()
		catcher:Show()
	end)
	menu:SetScript("OnHide", function()
		catcher:Hide()
	end)
	menu:Hide()
end

-- items: array of { text = string, onClick = function }
function UI.OpenMenu(items)
	ensureMenu()
	for i, item in ipairs(items) do
		local b = menuButtons[i]
		if not b then
			b = CreateFrame("Button", nil, menu)
			b:SetSize(MENU_W - 12, ITEM_H)
			b:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -6 - (i - 1) * ITEM_H)
			b:SetHighlightTexture(
				"Interface\\QuestFrame\\UI-QuestTitleHighlight"
			)
			b.text =
				b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			b.text:SetPoint("LEFT", 6, 0)
			menuButtons[i] = b
		end
		b.text:SetText(item.text)
		b:SetScript("OnClick", function()
			closeMenu()
			item.onClick()
		end)
		b:Show()
	end
	for i = #items + 1, #menuButtons do
		menuButtons[i]:Hide()
	end
	menu:SetSize(MENU_W, 12 + #items * ITEM_H)
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale()
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
	menu:Show()
end
