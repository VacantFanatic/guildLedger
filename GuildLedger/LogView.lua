-- Log tab: the change log, newest first, with a category filter.
local _, GL = ...

local Changelog = GL.Changelog
local UI = GL.UI

local LogView = {}
GL.LogView = LogView

local VISIBLE = 17
local ROW_H = 20
local PANEL_WIDTH = 612 -- window width 640 minus the panel margins
local WHEEL_STEP = 3

local KIND_COLORS = {
	joined = { 0.4, 1, 0.4 },
	rejoined = { 0.4, 1, 0.4 },
	left = { 1, 0.4, 0.4 },
	promoted = { 0.5, 0.8, 1 },
	demoted = { 1, 0.65, 0.2 },
	level = { 0.8, 0.8, 0.8 },
	renamed = { 1, 0.9, 0.4 },
	note = { 0.9, 0.9, 0.6 },
	officerNote = { 0.6, 0.85, 1 },
}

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
			row.time:SetText(date("%m-%d %H:%M", e.t))
			row.text:SetText(Changelog.Describe(e))
			local c = KIND_COLORS[e.kind] or { 1, 1, 1 }
			row.text:SetTextColor(c[1], c[2], c[3])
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
	row.time = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.time:SetPoint("LEFT", 4, 0)
	row.time:SetWidth(90)
	row.time:SetJustifyH("LEFT")
	row.time:SetTextColor(0.6, 0.6, 0.6)
	row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.text:SetPoint("LEFT", 100, 0)
	row.text:SetWidth(PANEL_WIDTH - 110)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row:SetScript("OnMouseUp", function(self)
		if self.entry and self.entry.guid then
			GL.ProfileView.Open(self.entry.guid)
		end
	end)
	row:SetScript("OnEnter", showTooltip)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:Hide()
	return row
end

function LogView.Build(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -64)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -14, 14)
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
	hint:SetTextColor(0.6, 0.6, 0.6)

	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -34)
	rows:SetSize(PANEL_WIDTH, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -50)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		"Nothing recorded yet. The first roster scan is only a baseline; "
			.. "joins, leaves, rank changes, level-ups and note edits are "
			.. "recorded from then on, even while this window is closed."
	)
	ui.empty:SetTextColor(0.7, 0.7, 0.7)

	ui.footer = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 2)
	ui.footer:SetTextColor(0.7, 0.7, 0.7)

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
