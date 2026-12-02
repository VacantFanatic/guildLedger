-- Log tab: the change log, newest first, with a category filter.
local _, GL = ...

local Changelog = GL.Changelog
local UI = GL.UI
local T = UI.TOKENS

local LogView = {}
GL.LogView = LogView

local VISIBLE = 12
local ROW_H = 28
local ROWS_TOP = -56
local PANEL_WIDTH = UI.CONTENT_W
local WHEEL_STEP = 3

local KIND_COLORS = {
	joined = T.success,
	rejoined = T.success,
	left = T.danger,
	promoted = T.info,
	demoted = T.warning,
	level = T.textMuted,
	renamed = UI.TW.amber300,
	note = UI.TW.gray300,
	officerNote = T.info,
}

-- Column x positions: a colour bar, when, what kind of change, who, details.
local COL = {
	when = { x = 12, w = 84 },
	kind = { x = 104, w = 90 },
	who = { x = 200, w = 150 },
	detail = { x = 356, w = PANEL_WIDTH - 364 },
}

local KIND_LABELS = {
	joined = "Joined",
	rejoined = "Back",
	left = "Left",
	promoted = "Promoted",
	demoted = "Demoted",
	level = "Level up",
	renamed = "Renamed",
	note = "Note",
	officerNote = "Officer note",
}

-- Splits an entry into the cells of a row: kind label, member, details.
function LogView.Cells(e)
	local kind = KIND_LABELS[e.kind] or tostring(e.kind)
	local who, detail = e.name or "?", ""
	if e.kind == "promoted" or e.kind == "demoted" then
		detail = string.format("%s -> %s", tostring(e.from), tostring(e.to))
	elseif e.kind == "level" then
		detail = string.format("%s -> %s", tostring(e.from), tostring(e.to))
	elseif e.kind == "renamed" then
		who, detail = tostring(e.from), "now " .. tostring(e.to)
	elseif e.kind == "note" or e.kind == "officerNote" then
		detail = string.format(
			'"%s" -> "%s"',
			tostring(e.from or ""),
			tostring(e.to or "")
		)
	end
	return kind, who, detail
end

local state = { category = 1, offset = 0, rows = {} }
local ui = { rows = {} }

local function category()
	return Changelog.CATEGORIES[state.category]
end

local function maxOffset()
	return math.max(0, #state.rows - VISIBLE)
end

local function paint()
	for i, row in ipairs(ui.rows) do
		local e = state.rows[state.offset + i]
		if e then
			row.entry = e
			local kind, who, detail = LogView.Cells(e)
			local flagged
			if e.kind == "joined" or e.kind == "rejoined" then
				local item, matched = GL.Blocklist.Match(e.name, e.guid)
				if item then
					flagged = true
					detail = GL.Blocklist.Describe(item, matched, e.name)
				end
			end
			row.time:SetText(date("%m-%d %H:%M", e.t))
			row.kind:SetText(kind)
			row.who:SetText(who)
			row.detail:SetText(detail)
			local c = KIND_COLORS[e.kind] or T.text
			UI.SetColor(row.detail, flagged and T.danger or T.textMuted)
			UI.SetColor(row.kind, c)
			UI.Fill(row.bar, c)
			row:Show()
		else
			row.entry = nil
			row:Hide()
		end
	end
	ui.footer:SetText(
		string.format(
			"%d shown of %d entries",
			#state.rows,
			#Changelog.Entries()
		)
	)
	ui.filterBtn:SetText(category().label)
	if #state.rows == 0 then
		ui.empty:Show()
	else
		ui.empty:Hide()
	end
end

function LogView.Reload()
	state.rows = Changelog.Filtered(category().key)
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

function LogView.CycleCategory()
	state.category = state.category % #Changelog.CATEGORIES + 1
	state.offset = 0
	LogView.Reload()
end

function LogView.GetRows()
	return state.rows
end

local function showTooltip(row)
	local e = row.entry
	if not e then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:AddLine(date("%Y-%m-%d %H:%M:%S", e.t), 0.7, 0.7, 0.7)
	GameTooltip:AddLine(Changelog.Describe(e), 1, 1, 1, true)
	if (e.kind == "note" or e.kind == "officerNote") and (e.from or e.to) then
		GameTooltip:AddLine(
			"Before: " .. tostring(e.from or ""),
			0.8,
			0.5,
			0.5,
			true
		)
		GameTooltip:AddLine(
			"After: " .. tostring(e.to or ""),
			0.5,
			0.8,
			0.5,
			true
		)
	end
	GameTooltip:Show()
end

local function cell(row, col, template, colour)
	local fs = row:CreateFontString(nil, "OVERLAY", template)
	fs:SetPoint("LEFT", col.x, 0)
	fs:SetWidth(col.w)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	UI.SetColor(fs, colour)
	return fs
end

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(PANEL_WIDTH, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	row:EnableMouse(true)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.hover = row:CreateTexture(nil, "BORDER")
	row.hover:SetAllPoints()
	row.hover:SetColorTexture(1, 1, 1, 0.07)
	row.hover:Hide()
	row.bar = row:CreateTexture(nil, "ARTWORK")
	row.bar:SetPoint("LEFT", row, "LEFT", 0, 0)
	row.bar:SetSize(3, ROW_H - 12)
	row.time = cell(row, COL.when, "GameFontHighlightSmall", T.textFaint)
	row.kind = cell(row, COL.kind, "GameFontNormalSmall", T.text)
	row.who = cell(row, COL.who, "GameFontHighlight", T.text)
	row.detail = cell(row, COL.detail, "GameFontHighlightSmall", T.textMuted)
	row:SetScript("OnMouseUp", function(self)
		if self.entry and self.entry.guid then
			GL.ProfileView.Open(self.entry.guid)
		end
	end)
	row:SetScript("OnEnter", function(self)
		self.hover:Show()
		showTooltip(self)
	end)
	row:SetScript("OnLeave", function(self)
		self.hover:Hide()
		GameTooltip:Hide()
	end)
	row:Hide()
	return row
end

function LogView.Build(parent)
	local panel = UI.ContentPanel(parent)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	ui.filterBtn = UI.MakeButton(panel, 170, LogView.CycleCategory)
	ui.filterBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)

	local hint =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("LEFT", ui.filterBtn, "RIGHT", 10, 0)
	hint:SetText("Click an entry to open that member. Hover for details.")
	UI.SetColor(hint, T.textFaint)

	for _, h in ipairs({
		{ COL.when, "When" },
		{ COL.kind, "Change" },
		{ COL.who, "Member" },
		{ COL.detail, "Details" },
	}) do
		local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetPoint("TOPLEFT", panel, "TOPLEFT", h[1].x, -38)
		fs:SetText(h[2])
		UI.SetColor(fs, T.textMuted)
	end
	local rule = panel:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -54)
	rule:SetSize(PANEL_WIDTH, 1)
	UI.Fill(rule, T.border)

	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, ROWS_TOP)
	rows:SetSize(PANEL_WIDTH, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -72)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		"Nothing recorded yet. The first roster scan is only a baseline; "
			.. "joins, leaves, rank changes, level-ups and note edits are "
			.. "recorded from then on, even while this window is closed."
	)
	UI.SetColor(ui.empty, T.textMuted)

	ui.footer = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)
	UI.SetColor(ui.footer, T.textMuted)

	panel:SetScript("OnShow", function()
		LogView.Reload()
		Changelog.MarkSeen()
	end)
	Changelog.Subscribe(function()
		if panel:IsShown() then
			LogView.Reload()
			Changelog.MarkSeen()
		end
	end)
	ui.panel = panel
	return panel
end
