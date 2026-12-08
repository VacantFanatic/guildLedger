-- Activity tab: a heatmap of when the guild is online. Days of the week
-- across, times of day down, shaded by the average number of members online.
-- The data is shared between everyone running GuildLedger (see Activity.lua).
local _, GL = ...

local Activity = GL.Activity
local UI = GL.UI
local T = UI.TOKENS
local TW = UI.TW

local ActivityView = {}
GL.ActivityView = ActivityView

local LABEL_W, HEAD_H, GAP = 104, 18, 4
local GRID_TOP, INSET = 44, 8
local CELL_MIN_H, CELL_MAX_H = 44, 84
local LEGEND_STEPS = 5

local ui = { cells = {}, dayLabels = {}, partLabels = {}, swatches = {} }
local state = {}

------------------------------------------------------------------------
-- Model
------------------------------------------------------------------------

-- Everything the tab shows. `fields` turns a timestamp into date fields
-- (the local clock unless the tests say otherwise).
function ActivityView.Model(now, fields)
	local cells, top, weeks = Activity.Grid(fields)
	return {
		cells = cells,
		top = top,
		weeks = weeks,
		hours = Activity.SlotCount(),
		peers = Activity.PeerCount(now),
		lastSync = Activity.stats.lastSync,
		nextSync = Activity.sync.next,
		comm = Activity.commStatus,
		now = now,
	}
end

function ActivityView.GetModel()
	return state.model
end

local function ago(seconds)
	if seconds < 90 then
		return "just now"
	elseif seconds < 5400 then
		return string.format("%d min ago", math.floor(seconds / 60 + 0.5))
	elseif seconds < 2 * 86400 then
		return string.format("%d h ago", math.floor(seconds / 3600 + 0.5))
	end
	return string.format("%d days ago", math.floor(seconds / 86400))
end

-- The line under the grid.
function ActivityView.StatusText(model)
	if model.hours == 0 then
		return "No data yet. The grid fills in as people log in, one "
			.. "reading per hour."
	end
	local parts = {
		string.format(
			"%d hours recorded over %s.",
			model.hours,
			GL.Util.plural(model.weeks, "week")
		),
	}
	if model.comm:sub(1, 6) == "failed" then
		parts[#parts + 1] = "Sharing failed (" .. model.comm .. ")."
	elseif model.lastSync then
		parts[#parts + 1] = string.format(
			"Shared with %s, last update %s.",
			GL.Util.plural(model.peers, "other member"),
			ago(math.max(0, model.now - model.lastSync))
		)
	else
		parts[#parts + 1] = "Nothing received from other members yet "
			.. "(type /glprobe4 to test sharing)."
	end
	if model.nextSync then
		parts[#parts + 1] = string.format(
			"Syncs automatically every hour, next in %d min.",
			Activity.MinutesLeft(model.nextSync - model.now)
		)
	end
	return table.concat(parts, " ")
end

-- How a cell reads in its tooltip.
function ActivityView.CellLines(day, part, cell)
	local p = Activity.DAYPARTS[part]
	local title = string.format(
		"%s %s (%d-%d)",
		Activity.DAYS[day],
		p.name:lower(),
		p.from,
		p.to
	)
	if not cell then
		return { { title }, { "No data yet." } }
	end
	return {
		{ title },
		{ string.format("Average %.1f online", cell.avg) },
		{ string.format("Busiest hour: %d online", cell.peak) },
		{ GL.Util.plural(cell.hours, "hour") .. " recorded" },
	}
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function blend(a, b, t)
	return {
		a[1] + (b[1] - a[1]) * t,
		a[2] + (b[2] - a[2]) * t,
		a[3] + (b[3] - a[3]) * t,
	}
end

-- The shade for a value from 0 (quiet) to 1 (busiest).
function ActivityView.Shade(t)
	return blend(TW.gray700, T.accent, GL.Util.clamp(t, 0, 1))
end

local function paint()
	local model = state.model
	if not model then
		return
	end
	for day = 1, 7 do
		for part = 1, 4 do
			local cell = ui.cells[day][part]
			local data = model.cells[day][part]
			if data and model.top > 0 then
				local t = data.avg / model.top
				UI.Fill(cell.bg, ActivityView.Shade(t))
				cell.label:SetText(string.format("%.0f", data.avg))
				UI.SetColor(cell.label, t > 0.55 and TW.gray950 or T.text)
			else
				UI.Fill(cell.bg, UI.Alpha(TW.gray700, 0.3))
				cell.label:SetText("")
			end
			cell.data = data
		end
	end
	ui.status:SetText(ActivityView.StatusText(model))
	ui.top:SetText(
		model.top > 0 and string.format("busiest: %.0f on average", model.top)
			or ""
	)
end

function ActivityView.Reload()
	state.model = ActivityView.Model(Activity.Now())
	paint()
end

------------------------------------------------------------------------
-- Building
------------------------------------------------------------------------

local function small(panel, template)
	local fs = panel:CreateFontString(nil, "OVERLAY", template)
	return fs
end

local function buildHeader(panel)
	local head = small(panel, "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -4)
	head:SetText("When the guild is online (your local time)")
	UI.SetColor(head, T.textMuted)

	ui.top = small(panel, "GameFontHighlightSmall")
	ui.top:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -20)
	UI.SetColor(ui.top, T.textFaint)
end

local function buildLabels(panel)
	for day = 1, 7 do
		local fs = small(panel, "GameFontNormalSmall")
		fs:SetJustifyH("CENTER")
		fs:SetText(Activity.DAYS[day])
		UI.SetColor(fs, T.textMuted)
		ui.dayLabels[day] = fs
	end
	for part = 1, 4 do
		local p = Activity.DAYPARTS[part]
		local fs = small(panel, "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		fs:SetText(string.format("%s\n%d-%d", p.name, p.from, p.to))
		UI.SetColor(fs, T.text)
		ui.partLabels[part] = fs
	end
end

local function buildCells(panel)
	-- an empty frame the border is drawn around; Relayout sizes it
	ui.gridFrame = CreateFrame("Frame", nil, panel)
	UI.BoxAround(panel, ui.gridFrame, 0)
	for day = 1, 7 do
		ui.cells[day] = {}
		for part = 1, 4 do
			local cell = CreateFrame("Frame", nil, panel)
			cell.bg = cell:CreateTexture(nil, "BACKGROUND")
			cell.bg:SetAllPoints()
			cell.label = small(cell, "GameFontHighlightSmall")
			cell.label:SetPoint("CENTER", cell, "CENTER", 0, 0)
			cell:SetScript("OnEnter", function(self)
				UI.ShowTooltip(
					self,
					"ANCHOR_RIGHT",
					ActivityView.CellLines(day, part, self.data)
				)
			end)
			cell:SetScript("OnLeave", UI.HideTooltip)
			ui.cells[day][part] = cell
		end
	end
end

local function buildLegend(panel)
	ui.quiet = small(panel, "GameFontHighlightSmall")
	ui.quiet:SetText("Quiet")
	UI.SetColor(ui.quiet, T.textMuted)
	ui.busy = small(panel, "GameFontHighlightSmall")
	ui.busy:SetText("Busy")
	UI.SetColor(ui.busy, T.textMuted)
	for i = 1, LEGEND_STEPS do
		local sw = panel:CreateTexture(nil, "ARTWORK")
		UI.Fill(sw, ActivityView.Shade((i - 1) / (LEGEND_STEPS - 1)))
		ui.swatches[i] = sw
	end

	ui.status = small(panel, "GameFontHighlightSmall")
	ui.status:SetJustifyH("LEFT")
	ui.status:SetJustifyV("TOP")
	UI.SetColor(ui.status, T.textMuted)
end

-- Day headings and cells, column by column.
local function layoutColumns(panel, cellW, cellH, gridTop)
	for day = 1, 7 do
		local x = INSET + LABEL_W + (day - 1) * (cellW + GAP)
		local label = ui.dayLabels[day]
		label:ClearAllPoints()
		label:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -GRID_TOP)
		label:SetWidth(cellW)
		for part = 1, 4 do
			local cell = ui.cells[day][part]
			cell:ClearAllPoints()
			cell:SetPoint(
				"TOPLEFT",
				panel,
				"TOPLEFT",
				x,
				-(gridTop + (part - 1) * (cellH + GAP))
			)
			cell:SetSize(cellW, cellH)
		end
	end
end

local function layoutPartLabels(panel, cellH, gridTop)
	for part = 1, 4 do
		local label = ui.partLabels[part]
		label:ClearAllPoints()
		label:SetPoint(
			"TOPLEFT",
			panel,
			"TOPLEFT",
			INSET,
			-(gridTop + (part - 1) * (cellH + GAP) + math.floor(cellH / 2) - 12)
		)
		label:SetWidth(LABEL_W - 8)
	end
end

-- Legend swatches and the status line under the grid.
local function layoutLegend(panel, w, below)
	ui.quiet:ClearAllPoints()
	ui.quiet:SetPoint("TOPLEFT", panel, "TOPLEFT", LABEL_W, -below)
	ui.quiet:SetWidth(34)
	for i, sw in ipairs(ui.swatches) do
		sw:ClearAllPoints()
		sw:SetPoint(
			"TOPLEFT",
			panel,
			"TOPLEFT",
			LABEL_W + 40 + (i - 1) * 22,
			-(below + 1)
		)
		sw:SetSize(18, 10)
	end
	ui.busy:ClearAllPoints()
	ui.busy:SetPoint(
		"TOPLEFT",
		panel,
		"TOPLEFT",
		LABEL_W + 40 + LEGEND_STEPS * 22 + 4,
		-below
	)
	ui.busy:SetWidth(34)
	ui.status:ClearAllPoints()
	ui.status:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(below + 26))
	ui.status:SetSize(w, 34)
end

-- Spreads the grid over the panel's current size.
function ActivityView.Relayout()
	local panel = ActivityView.panel
	local w, h = panel:GetWidth(), panel:GetHeight()
	if type(w) ~= "number" or w <= 0 then
		w = UI.CONTENT_W
	end
	if type(h) ~= "number" or h <= 0 then
		h = 424
	end
	local cellW = math.floor((w - 2 * INSET - LABEL_W - 6 * GAP) / 7)
	local cellH =
		GL.Util.clamp(math.floor((h - 170) / 4) - GAP, CELL_MIN_H, CELL_MAX_H)
	local gridTop = GRID_TOP + HEAD_H
	layoutColumns(panel, cellW, cellH, gridTop)
	layoutPartLabels(panel, cellH, gridTop)
	local cellsBottom = gridTop + 4 * cellH + 3 * GAP
	local boxTop = GRID_TOP - 8
	ui.gridFrame:ClearAllPoints()
	ui.gridFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -boxTop)
	ui.gridFrame:SetSize(w, cellsBottom + 8 - boxTop)
	layoutLegend(panel, w, cellsBottom + 8 + 10)
end

function ActivityView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ActivityView.panel = panel
	buildHeader(panel)
	buildLabels(panel)
	buildCells(panel)
	buildLegend(panel)
	panel:SetScript(
		"OnSizeChanged",
		UI.Guard("Activity layout", ActivityView.Relayout)
	)
	ActivityView.Relayout()

	panel:SetScript("OnShow", UI.Guard("Activity", ActivityView.Reload))
	Activity.Subscribe(function()
		if panel:IsShown() then
			ActivityView.Reload()
		end
	end)
	panel:Hide()
	return panel
end
