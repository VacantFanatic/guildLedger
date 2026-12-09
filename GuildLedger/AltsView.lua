-- Alts tab (suggestions and links) and the "link as alt of..." picker.
local _, GL = ...

local Alts = GL.Alts
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local AltsView = {}
GL.AltsView = AltsView

local PANEL_WIDTH = UI.CONTENT_W
local MAX_ROWS, DEFAULT_ROWS = 40, 14
local visible = DEFAULT_ROWS
local ROW_H = 24
local PICK_ROWS = 8
local PICK_ROW_H = 20
local WHEEL_STEP = 3

local CONFIDENCE_TEXT = { high = "full name", medium = "first name" }

local state = { offset = 0, rows = {}, list = {}, focus = nil }
local ui = { rows = {} }

------------------------------------------------------------------------
-- Model
------------------------------------------------------------------------

-- Builds the rows shown in the tab. kind: header, note, suggestion, link.
function AltsView.BuildModel(list)
	Alts.Annotate(list)
	local rows = {}
	local suggestions = Alts.Suggest(list)
	rows[#rows + 1] = {
		kind = "header",
		text = string.format("Suggestions from notes (%d)", #suggestions),
	}
	if #suggestions == 0 then
		rows[#rows + 1] = {
			kind = "note",
			text = 'None. Notes like "Cailas Alt" are picked up automatically.',
		}
	end
	for _, s in ipairs(suggestions) do
		rows[#rows + 1] = {
			kind = "suggestion",
			s = s,
			text = string.format(
				"%s  is an alt of  %s   (%s match)",
				s.alt.name,
				s.main.name,
				CONFIDENCE_TEXT[s.confidence]
			),
		}
	end

	local linked = {}
	for _, e in ipairs(list) do
		if e.mainName then
			linked[#linked + 1] = e
		end
	end
	table.sort(linked, function(a, b)
		if a.mainName ~= b.mainName then
			return a.mainName:lower() < b.mainName:lower()
		end
		return a.name:lower() < b.name:lower()
	end)
	-- a blank row so the two sections read as separate groups
	rows[#rows + 1] = { kind = "spacer", text = "" }
	rows[#rows + 1] = {
		kind = "header",
		text = string.format("Linked alts (%d)", #linked),
	}
	if #linked == 0 then
		rows[#rows + 1] = {
			kind = "note",
			text = "None yet. Right-click a member on the Roster tab to link.",
		}
	end
	for _, e in ipairs(linked) do
		rows[#rows + 1] = {
			kind = "link",
			alt = e,
			text = string.format("%s  is an alt of  %s", e.name, e.mainName),
		}
	end
	return rows
end

------------------------------------------------------------------------
-- Painting the tab
------------------------------------------------------------------------

-- True when a row is about the focused member (as alt or main).
local function rowIsAbout(m, guid)
	if m.kind == "suggestion" then
		return m.s.alt.guid == guid or m.s.main.guid == guid
	elseif m.kind == "link" then
		return m.alt.guid == guid or m.alt.mainGuid == guid
	end
	return false
end

local function maxOffset()
	return math.max(0, #state.rows - visible)
end

local function paint()
	for i, row in ipairs(ui.rows) do
		local m = i <= visible and state.rows[state.offset + i]
		if not m then
			row.model = nil
			row:Hide()
		else
			row.model = m
			row.stripe:SetShown(
				(m.kind == "suggestion" or m.kind == "link")
					and (state.offset + i) % 2 == 0
			)
			row.label:SetText(m.text)
			UI.RowSelect(row, state.focus ~= nil and rowIsAbout(m, state.focus))
			if m.kind == "header" then
				UI.SetColor(row.label, T.accent)
			elseif m.kind == "note" then
				UI.SetColor(row.label, T.textHint)
			else
				UI.SetColor(row.label, T.text)
			end
			row.primary:ClearAllPoints()
			row.primary:SetPoint(
				"RIGHT",
				row,
				"RIGHT",
				m.kind == "suggestion" and -78 or 0,
				0
			)
			if m.kind == "suggestion" then
				row.primary:SetText("Accept")
				row.primary:Show()
				row.secondary:SetText("Dismiss")
				row.secondary:Show()
			elseif m.kind == "link" then
				row.primary:SetText("Unlink")
				row.primary:Show()
				row.secondary:Hide()
			else
				row.primary:Hide()
				row.secondary:Hide()
			end
			row:Show()
		end
	end
end

-- Scrolls to and marks the rows about one member. Used by the roster
-- profile's "Alts" link; the tab must already be open.
function AltsView.FocusMember(guid)
	state.focus = guid
	AltsView.Reload()
	for i, m in ipairs(state.rows) do
		if rowIsAbout(m, guid) then
			state.offset = math.min(i - 1, maxOffset())
			break
		end
	end
	paint()
end

function AltsView.FocusedGuid()
	return state.focus
end

function AltsView.Reload()
	state.list = Roster.Scan()
	state.rows = AltsView.BuildModel(state.list)
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

function AltsView.GetRows()
	return state.rows
end

local function acceptAllHigh()
	local count = 0
	for _, s in ipairs(Alts.Suggest(state.list)) do
		if s.confidence == "high" and Alts.Link(s.alt.guid, s.main.guid) then
			count = count + 1
		end
	end
	GL.Print(count .. " alt link(s) added.")
end

local function buildRow(parent, index, width)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(width, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	-- shaded by paint() for the suggestion and link rows only
	row.stripe = UI.Stripe(row, 2)
	row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", 4, 0)
	row.label:SetWidth(width - 170)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)

	row.primary = UI.MakeButton(row, 70, function()
		local m = row.model
		if not m then
			return
		end
		if m.kind == "suggestion" then
			Alts.Link(m.s.alt.guid, m.s.main.guid)
		elseif m.kind == "link" then
			Alts.Unlink(m.alt.guid)
		end
	end, UI.BTN_H_SMALL)
	row.primary:SetPoint("RIGHT", row, "RIGHT", -78, 0)

	row.secondary = UI.MakeButton(row, 70, function()
		local m = row.model
		if m and m.kind == "suggestion" then
			Alts.Dismiss(m.s.alt.guid, m.s.main.guid)
		end
	end, UI.BTN_H_SMALL)
	row.secondary:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row:Hide()
	return row
end

function AltsView.Build(parent)
	local panel = UI.ContentPanel(parent)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	local intro =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	intro:SetPoint("TOPLEFT", 0, -7)
	intro:SetText(
		"Alt links are stored in this addon only. Your guild notes are not changed."
	)
	UI.SetColor(intro, T.textMuted)

	local acceptAll = UI.MakeButton(panel, 190, acceptAllHigh)
	acceptAll:SetText("Accept all full-name matches")
	acceptAll:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)

	local width = PANEL_WIDTH
	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -44)
	rows:SetSize(width, visible * ROW_H)
	ui.box = UI.BoxAround(panel, rows, 1)
	for i = 1, MAX_ROWS do
		ui.rows[i] = buildRow(rows, i, width)
	end

	panel:SetScript("OnSizeChanged", function()
		visible =
			UI.ResizeList(panel, rows, ui.rows, 44, 4, ROW_H, DEFAULT_ROWS, 0)
		paint()
	end)
	panel:SetScript("OnShow", AltsView.Reload)
	Alts.Subscribe(function()
		if panel:IsShown() then
			AltsView.Reload()
		end
	end)
	ui.panel = panel
	return panel
end

------------------------------------------------------------------------
-- "Link as alt of..." picker
------------------------------------------------------------------------

local picker
local pick = { entry = nil, all = {}, results = {}, offset = 0 }

local REASONS = {
	self = "a character cannot be its own alt",
	cycle = "that character is already an alt of this one",
}

-- Members that can be chosen as a main: not the entry itself, not alts.
function AltsView.PickerCandidates(needle)
	needle = (needle or ""):lower()
	local out = {}
	if not pick.entry then
		return out
	end
	local l = GL.db.alts
	for _, e in ipairs(pick.all) do
		if
			e.guid ~= pick.entry.guid
			and not l[e.guid]
			and (needle == "" or e.name:lower():find(needle, 1, true))
		then
			out[#out + 1] = e
		end
	end
	table.sort(out, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return out
end

local function choose(candidate)
	local ok, result = Alts.Link(pick.entry.guid, candidate.guid)
	if ok then
		local text = string.format(
			"%s linked as alt of %s.",
			pick.entry.name,
			candidate.name
		)
		if result > 0 then
			text = text .. " " .. result .. " of its alts moved too."
		end
		GL.Print(text)
	else
		GL.Print("cannot link: " .. (REASONS[result] or tostring(result)))
	end
	picker:Hide()
end

local function paintPicker()
	pick.results = AltsView.PickerCandidates(picker.search:GetText())
	local maxOff = math.max(0, #pick.results - PICK_ROWS)
	pick.offset = math.min(pick.offset, maxOff)
	for i, row in ipairs(picker.rows) do
		local e = pick.results[pick.offset + i]
		if e then
			row.entry = e
			row.text:SetText(
				string.format("%s  (%d %s)", e.name, e.level, e.class)
			)
			row:Show()
		else
			row.entry = nil
			row:Hide()
		end
	end
end

local function buildPicker()
	picker = CreateFrame("Frame", "GuildLedgerLinkPicker", UIParent)
	picker:SetSize(300, 62 + PICK_ROWS * PICK_ROW_H + 10)
	picker:SetPoint("CENTER")
	picker:SetFrameStrata("FULLSCREEN_DIALOG")
	picker:SetClampedToScreen(true)
	picker:EnableMouse(true)
	picker:EnableMouseWheel(true)
	local bg = picker:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	UI.Fill(bg, UI.COLORS.panel)

	picker.title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	picker.title:SetPoint("TOPLEFT", 12, -12)

	local close = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	picker.search = UI.MakeEditBox(picker, 270)
	picker.search:SetPoint("TOPLEFT", 14, -34)
	picker.search:SetScript("OnTextChanged", function()
		pick.offset = 0
		paintPicker()
	end)
	picker.search:SetScript("OnEscapePressed", function()
		picker:Hide()
	end)
	picker.search:SetScript("OnEnterPressed", function()
		if pick.results[1] then
			choose(pick.results[1])
		end
	end)

	picker.rows = {}
	for i = 1, PICK_ROWS do
		local row = CreateFrame("Button", nil, picker)
		row:SetSize(272, PICK_ROW_H)
		row:SetPoint("TOPLEFT", 14, -62 - (i - 1) * PICK_ROW_H)
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		row.text =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.text:SetPoint("LEFT", 4, 0)
		row:SetScript("OnClick", function(self)
			if self.entry then
				choose(self.entry)
			end
		end)
		picker.rows[i] = row
	end
	picker:SetScript("OnMouseWheel", function(_, delta)
		local maxOff = math.max(0, #pick.results - PICK_ROWS)
		pick.offset = math.max(0, math.min(maxOff, pick.offset - delta))
		paintPicker()
	end)
	tinsert(UISpecialFrames, "GuildLedgerLinkPicker")
	picker:Hide()
end

function AltsView.OpenPicker(entry, all)
	if not picker then
		buildPicker()
	end
	pick.entry, pick.all, pick.offset = entry, all, 0
	picker.title:SetText("Link " .. entry.name .. " as alt of:")
	picker.search:SetText("")
	paintPicker()
	picker:Show()
	picker.search:SetFocus()
end
