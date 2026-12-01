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

------------------------------------------------------------------------
-- List picker: a searchable list of choices in a small popup
------------------------------------------------------------------------

local LIST_ROWS, LIST_ROW_H = 8, 20
local listPicker
local lp = { items = {}, results = {}, offset = 0, onChoose = nil }

local function paintList()
	local needle = (listPicker.search:GetText() or ""):lower()
	lp.results = {}
	for _, item in ipairs(lp.items) do
		if needle == "" or item.text:lower():find(needle, 1, true) then
			lp.results[#lp.results + 1] = item
		end
	end
	local maxOff = math.max(0, #lp.results - LIST_ROWS)
	lp.offset = math.min(lp.offset, maxOff)
	for i, row in ipairs(listPicker.rows) do
		local item = lp.results[lp.offset + i]
		if item then
			row.item = item
			row.text:SetText(item.text)
			row:Show()
		else
			row.item = nil
			row:Hide()
		end
	end
end

local function chooseFromList(item)
	listPicker:Hide()
	if lp.onChoose then
		lp.onChoose(item)
	end
end

local function buildListPicker()
	listPicker = CreateFrame("Frame", "GuildLedgerListPicker", UIParent)
	listPicker:SetSize(300, 62 + LIST_ROWS * LIST_ROW_H + 10)
	listPicker:SetPoint("CENTER")
	listPicker:SetFrameStrata("TOOLTIP")
	listPicker:SetClampedToScreen(true)
	listPicker:EnableMouse(true)
	listPicker:EnableMouseWheel(true)
	local bg = listPicker:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.08, 0.98)

	listPicker.title =
		listPicker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	listPicker.title:SetPoint("TOPLEFT", 12, -12)
	local close = CreateFrame("Button", nil, listPicker, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	listPicker.search = UI.MakeEditBox(listPicker, 270)
	listPicker.search:SetPoint("TOPLEFT", 14, -34)
	listPicker.search:SetScript("OnTextChanged", function()
		lp.offset = 0
		paintList()
	end)
	listPicker.search:SetScript("OnEscapePressed", function()
		listPicker:Hide()
	end)
	listPicker.search:SetScript("OnEnterPressed", function()
		if lp.results[1] then
			chooseFromList(lp.results[1])
		end
	end)

	listPicker.rows = {}
	for i = 1, LIST_ROWS do
		local row = CreateFrame("Button", nil, listPicker)
		row:SetSize(272, LIST_ROW_H)
		row:SetPoint("TOPLEFT", 14, -62 - (i - 1) * LIST_ROW_H)
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		row.text =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.text:SetPoint("LEFT", 4, 0)
		row:SetScript("OnClick", function(self)
			if self.item then
				chooseFromList(self.item)
			end
		end)
		listPicker.rows[i] = row
	end
	listPicker:SetScript("OnMouseWheel", function(_, delta)
		local maxOff = math.max(0, #lp.results - LIST_ROWS)
		lp.offset = math.max(0, math.min(maxOff, lp.offset - delta))
		paintList()
	end)
	tinsert(UISpecialFrames, "GuildLedgerListPicker")
	listPicker:Hide()
end

-- items: array of { text = string, value = anything }. onChoose(item) runs
-- when one is clicked (or Enter picks the first match).
function UI.OpenListPicker(title, items, onChoose)
	if not listPicker then
		buildListPicker()
	end
	lp.items, lp.onChoose, lp.offset = items, onChoose, 0
	listPicker.title:SetText(title)
	listPicker.search:SetText("")
	paintList()
	listPicker:Show()
	listPicker.search:SetFocus()
end

-- For the tests: the items currently matching the search box.
function UI.ListPickerResults()
	return lp.results
end

-- For the tests: pick an item as if it had been clicked.
function UI.ChooseListItem(item)
	chooseFromList(item)
end
